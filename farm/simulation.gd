## All simulation state is plain data. The scene and UI only present it.
extends RefCounted

signal changed(index: int)
signal sold(kind: int, coins: int)
signal award(message: String)

const WIDTH = 8
const HEIGHT = 6
const TOTAL = WIDTH * HEIGHT
const CROPS = ["土豆", "西红柿", "小麦", "水稻"]
const GOODS = ["薯片", "番茄酱", "面粉", "精米"]
const SECONDS = [14.0, 24.0, 19.0, 32.0]
const VALUE = [5, 10, 7, 15]
const SPRINKLER = 4
const REAPER = 5
const COST = [0, 0, 0, 0, 45, 105]
const EXPAND = 135
const UPGRADE = [90, 245, 540, 980]
const CAPACITY = 64
const EMPTY = -1
const SAVE_VERSION = 1
const FILE = "user://windmill_farm_v1.json"

var plots: Array = []
var cash := 35
var expanded := false
var line_level := 0
var queue: Array = []
var progress := 0.0
var delivered := [0, 0, 0, 0]
var harvested := 0
var orders := 0
var fulfilled := 0
var reaped := 0
var irrigation: Array = []
var robots: Array = []
var dirty := false

func _init() -> void:
	for i in TOTAL:
		var col := i % WIDTH
		var row := floori(i / float(WIDTH))
		var kind := EMPTY
		var age := 0.0
		if row < 4 and col != 3 and col != 4:
			kind = (2 if col < 4 else 3) if row < 2 else (1 if col < 4 else 0)
			age = 1.0 if (col + row * 2) % 4 != 0 else 0.56
		plots.append({"kind": kind, "age": age, "wet": kind != EMPTY})
	_refresh_coverage()

func locked(i: int) -> bool:
	return i >= WIDTH * 4 and not expanded

func nearby(a: int, b: int, radius: int) -> bool:
	return absi(a % WIDTH - b % WIDTH) <= radius and absi(floori(a / float(WIDTH)) - floori(b / float(WIDTH))) <= radius

func _refresh_coverage() -> void:
	irrigation.resize(TOTAL)
	robots.resize(TOTAL)
	irrigation.fill(false)
	robots.fill(false)
	for i in TOTAL:
		var kind: int = plots[i].kind
		if kind < SPRINKLER:
			continue
		for j in TOTAL:
			if kind == SPRINKLER and nearby(i, j, 1):
				irrigation[j] = true
			if kind == REAPER and nearby(i, j, 2):
				robots[j] = true
	for i in TOTAL:
		var p: Dictionary = plots[i]
		if irrigation[i] and p.kind >= 0 and p.kind < SPRINKLER and not p.wet:
			p.wet = true
			changed.emit(i)

func action(i: int, tool: int) -> String:
	if i < 0 or i >= TOTAL:
		return ""
	if locked(i):
		return "expand"
	var p: Dictionary = plots[i]
	if p.kind >= SPRINKLER:
		return "device"
	if p.kind == EMPTY:
		return "build" if tool >= SPRINKLER else "plant"
	if p.age >= 1.0:
		return "harvest"
	return "grow" if p.wet else "water"

## Drag strokes keep the action chosen on mouse-down, so a harvest never
## accidentally replants the next tile or spends money on an expansion.
func use(i: int, tool: int, stroke: String = "") -> String:
	if tool < 0 or tool > REAPER:
		return ""
	var op := action(i, tool)
	if op.is_empty() or (not stroke.is_empty() and stroke != op):
		return ""
	var p: Dictionary = plots[i]
	match op:
		"plant", "build":
			if cash < COST[tool]:
				return "还差 %d 枚金币" % (COST[tool] - cash)
			cash -= COST[tool]
			p.kind = tool
			p.wet = tool < SPRINKLER and irrigation[i]
			if op == "build":
				_refresh_coverage()
		"water":
			p.wet = true
		"harvest":
			if not _harvest(i, false):
				return "料仓已满，等工坊出货"
			return "harvest"
		"device":
			return "右键回收设备，全额返还"
		"grow":
			return "等待作物成熟"
		"expand":
			return "请在工坊中开垦南田"
	dirty = true
	changed.emit(i)
	return op

func reclaim(i: int) -> bool:
	if i < 0 or i >= TOTAL or plots[i].kind < SPRINKLER:
		return false
	cash += COST[plots[i].kind]
	plots[i].kind = EMPTY
	_refresh_coverage()
	dirty = true
	changed.emit(i)
	return true

func _harvest(i: int, auto: bool) -> bool:
	if queue.size() >= CAPACITY:
		return false
	var p: Dictionary = plots[i]
	queue.append(p.kind)
	p.age = 0.0
	p.wet = auto and irrigation[i]
	if auto:
		reaped += 1
	else:
		p.kind = EMPTY
	harvested += 1
	dirty = true
	changed.emit(i)
	return true

func upgrade() -> bool:
	if line_level >= UPGRADE.size() or cash < UPGRADE[line_level]:
		return false
	cash -= UPGRADE[line_level]
	line_level += 1
	dirty = true
	return true

func expand() -> bool:
	if expanded or cash < EXPAND:
		return false
	expanded = true
	cash -= EXPAND
	dirty = true
	for i in range(WIDTH * 4, TOTAL):
		changed.emit(i)
	return true

func interval() -> float:
	return [3.0, 2.0, 1.25, 0.8, 0.5][line_level]

func order_kind() -> int:
	return -1 if orders == 0 else [2, 1, 0, 3][(orders - 1) % 4]

func order_count() -> int:
	return 3 if orders == 0 else mini(24, 4 + floori((orders - 1) / 4.0) * 2)

func order_reward() -> int:
	return 25 if orders == 0 else order_count() * 6

func _ship(kind: int) -> void:
	delivered[kind] += 1
	var price: int = VALUE[kind] + line_level
	cash += price
	sold.emit(kind, price)
	if order_kind() == -1 or kind == order_kind():
		fulfilled += 1
		if fulfilled == order_count():
			var bonus := order_reward()
			cash += bonus
			orders += 1
			fulfilled = 0
			award.emit("订单完成  +%d 金币" % bonus)

func advance(delta: float) -> void:
	if delta <= 0.0:
		return
	if not queue.is_empty():
		dirty = true
		progress += delta / interval()
		while progress >= 1.0 and not queue.is_empty():
			progress -= 1.0
			_ship(queue.pop_front())
		if queue.is_empty():
			progress = 0.0
	for i in TOTAL:
		var p: Dictionary = plots[i]
		if p.kind < 0 or p.kind >= SPRINKLER:
			continue
		if p.wet and p.age < 1.0:
			var before := floori(p.age * 3)
			p.age = minf(1.0, p.age + delta / SECONDS[p.kind])
			dirty = true
			if floori(p.age * 3) != before:
				changed.emit(i)
		if p.age >= 1.0 and robots[i]:
			_harvest(i, true)

func snapshot() -> Dictionary:
	return {
		"version": SAVE_VERSION, "plots": plots, "cash": cash, "expanded": expanded,
		"level": line_level, "queue": queue, "progress": progress, "delivered": delivered,
		"harvested": harvested, "orders": orders, "fulfilled": fulfilled, "reaped": reaped,
	}

func _valid_number(v: Variant, ceiling := 1.0e12) -> bool:
	return (v is int or v is float) and is_finite(v) and v >= 0 and v <= ceiling

func _valid_data(data: Variant) -> bool:
	if not data is Dictionary or data.get("version") != SAVE_VERSION or not data.get("expanded") is bool:
		return false
	for key in ["cash", "level", "harvested", "orders", "fulfilled", "reaped"]:
		if not _valid_number(data.get(key)) or data[key] != floor(data[key]):
			return false
	if data.level > UPGRADE.size() or not _valid_number(data.get("progress"), 1.0):
		return false
	var needed := 3 if data.orders == 0 else mini(24, 4 + floori((data.orders - 1) / 4.0) * 2)
	if data.fulfilled >= needed:
		return false
	if not data.get("delivered") is Array or data.delivered.size() != CROPS.size():
		return false
	for n in data.delivered:
		if not _valid_number(n):
			return false
	if not data.get("queue") is Array or data.queue.size() > CAPACITY:
		return false
	for n in data.queue:
		if not _valid_number(n, 3) or n != floor(n):
			return false
	if not data.get("plots") is Array or data.plots.size() != TOTAL:
		return false
	for i in TOTAL:
		var p: Variant = data.plots[i]
		if not p is Dictionary or not p.get("wet") is bool or not _valid_number(p.get("age"), 1.0):
			return false
		if not (p.get("kind") is int or p.get("kind") is float) or p.kind != floor(p.kind) or p.kind < EMPTY or p.kind > REAPER:
			return false
		if not data.expanded and i >= WIDTH * 4 and p.kind != EMPTY:
			return false
	return true

func read_save(path := FILE) -> bool:
	for suffix in ["", ".bak"]:
		if not FileAccess.file_exists(path + suffix):
			continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path + suffix))
		if not _valid_data(data):
			continue
		plots = data.plots
		for p in plots:
			p.kind = int(p.kind)
		cash = int(data.cash)
		expanded = data.expanded
		line_level = int(data.level)
		queue = data.queue.map(func(v): return int(v))
		progress = data.progress
		delivered = data.delivered.map(func(v): return int(v))
		harvested = int(data.harvested)
		orders = int(data.orders)
		fulfilled = int(data.fulfilled)
		reaped = int(data.reaped)
		_refresh_coverage()
		dirty = false
		return true
	return false

func save(path := FILE) -> bool:
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if not file:
		return false
	file.store_string(JSON.stringify(snapshot()))
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	if not ok or not _valid_data(JSON.parse_string(FileAccess.get_file_as_string(temp))):
		return false
	if FileAccess.file_exists(path) and _valid_data(JSON.parse_string(FileAccess.get_file_as_string(path))):
		if DirAccess.copy_absolute(path, path + ".bak") != OK:
			return false
	if DirAccess.rename_absolute(temp, path) != OK:
		return false
	dirty = false
	return true
