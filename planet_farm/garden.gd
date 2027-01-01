## Sparse farm layer. A bed owns its supporting cell and reserves the cell above.
## The terrain sampler still sees air there, so crops never hide a face or block walking.
extends "res://adaptive_planet/world.gd"

const Growth = preload("growth.gd")
const Bed = Growth.Bed
const Plant = Growth.Plant
const Sim = Plant.Sim
const Genome = Plant.Genome
const UP := Vector4i(0, 0, 0, 1)
const TRANSPLANTS := 4
const ORDER := 3
const BONUS := 25

signal bed_changed(cell: Vector4i)
signal message(text: String)

var cash := 30
var sold := 0
var produce := [0, 0, 0, 0]
# Four seed queues and one list of intact plants. Slot zero in each is in hand.
var stock := [[], [], [], [], []]
var serial := 0
var beds := {}      # support -> Bed
var by_tile := {}   # tile -> set of supports, for streaming
var growth := Growth.new()
var rng := RandomNumberGenerator.new()
var mutation_chance := 0.04
var pollen: Plant
var dirty := false

func in_hand(group: int) -> Plant:
	return null if stock[group].is_empty() else stock[group][0]

func select(group: int, index: int) -> void:
	var item: Plant = stock[group].pop_at(index)
	stock[group].push_front(item)
	dirty = true

func buy(kind: int) -> bool:
	if kind < 0 or kind >= Sim.CROPS.size() or cash < Plant.PRICE[kind]:
		message.emit("金币不足，先出售收成")
		return false
	var genes: Array[Vector2i] = []
	for i in Genome.CODES.size():
		genes.append(Vector2i(rng.randi_range(0, 9), rng.randi_range(0, 9)))
	serial += 1
	var p := Plant.new(kind, Genome.Plant.new(serial, genes))
	stock[kind].append(p)
	cash -= Plant.PRICE[kind]
	dirty = true
	message.emit("购入 %s    %s" % [p.title(), p.description()])
	return true

func sale_value() -> int:
	var total := 0
	for kind in produce.size():
		total += produce[kind] * Sim.VALUE[kind]
	return total

func sell(kind := -1) -> bool:
	if kind < -1 or kind >= produce.size():
		return false
	var earned := 0
	var before := sold
	for i in produce.size():
		if kind == -1 or i == kind:
			earned += produce[i] * Sim.VALUE[i]
			sold += produce[i]
			produce[i] = 0
	if earned == 0:
		message.emit("背包里没有可出售的收成")
		return false
	cash += earned
	dirty = true
	if before < ORDER and sold >= ORDER:
		cash += BONUS
		message.emit("首单完成！  货款 +%d    奖励 +%d 金币" % [earned, BONUS])
	else:
		message.emit("售出 %d 份收成    +%d 金币" % [sold - before, earned])
	return true

func blocked(cell: Vector4i) -> String:
	if beds.has(cell):
		return "请先用铲子移走植株，再填平浅坑" if beds[cell].plant else "请先用铲子填平浅坑"
	if beds.has(cell - UP):
		return "植株占据了这一格" if beds[cell - UP].plant else "浅坑上方需留空，先用铲子填平"
	return ""

func edit(cell: Vector4i, kind: int) -> Array[Vector4i]:
	if not blocked(cell).is_empty():
		return []
	var keys := super.edit(cell, kind)
	if not keys.is_empty():
		dirty = true
	return keys

func site_error(cell: Vector4i) -> String:
	if cell.w < 0 or not grid.valid(cell) or not grid.valid(cell + UP):
		return "已到星核或建造边界"
	if grid.band_at(cell.w) != grid.band_at(cell.w + 1):
		return "上下格跨越同质区间，请换一层"
	if block_at(cell) not in [Block.GRASS, Block.EARTH]:
		return "只能在草地或泥土上开坑"
	if block_at(cell + UP) != Block.AIR:
		return "浅坑上方需要空出一格"
	return ""

func add_bed(bed: Bed) -> void:
	beds[bed.cell] = bed
	var cells: Dictionary = by_tile.get_or_add(tile_of(bed.cell), {})
	cells[bed.cell] = true
	growth.schedule(bed, rng)

func _changed(cell: Vector4i, text: String) -> bool:
	dirty = true
	bed_changed.emit(cell)
	message.emit(text)
	return true

func shovel(cell: Vector4i) -> bool:
	var bed: Bed = beds.get(cell)
	if not bed:
		var reason := site_error(cell)
		if not reason.is_empty():
			message.emit(reason)
			return false
		add_bed(Bed.new(cell))
		return _changed(cell, "浅坑已开好    选 3–6 播种，或 7 移栽")
	if bed.plant:
		var p := bed.plant
		if p == pollen:
			pollen = null
		growth.remove(bed)
		stock[TRANSPLANTS].push_front(p)
		bed.plant = null
		return _changed(cell, "已收好 %s    选 7 在新坑移栽" % p.title())
	beds.erase(cell)
	var key := tile_of(cell)
	by_tile[key].erase(cell)
	if by_tile[key].is_empty():
		by_tile.erase(key)
	return _changed(cell, "已填平，恢复原地形")

func sow(cell: Vector4i, group: int) -> bool:
	var bed: Bed = beds.get(cell)
	if not bed or bed.plant:
		message.emit("请先用铲子开坑" if not bed else "这里已经有一株作物")
		return false
	if group < 0 or group > TRANSPLANTS or not in_hand(group):
		message.emit("背包里没有整株植物" if group == TRANSPLANTS else "种子用完了，按 B 购买")
		return false
	bed.plant = stock[group].pop_front()
	growth.schedule(bed, rng)
	var action := "移栽" if group == TRANSPLANTS else "播种"
	return _changed(cell, "%s  %s    %s" % [action, bed.plant.title(), bed.plant.description()])

func water(cell: Vector4i) -> bool:
	var bed: Bed = beds.get(cell)
	if not bed or bed.wet:
		message.emit("请先用铲子开坑" if not bed else "土壤已经湿润")
		return false
	bed.wet = true
	growth.schedule(bed, rng)
	return _changed(cell, "已浇水    湿润可持续到收获")

func advance(delta: float) -> void:
	if delta > 0 and not growth.heap.is_empty():
		dirty = true
		growth.advance(delta, rng, bed_changed.emit)

func _ripe(cell: Vector4i) -> Plant:
	var bed: Bed = beds.get(cell)
	if not bed or not bed.plant or bed.plant.ticks < Plant.TICKS:
		message.emit("请瞄准已成熟的作物")
		return null
	return bed.plant

func harvest(cell: Vector4i) -> bool:
	var p := _ripe(cell)
	if not p:
		return false
	if pollen == p:
		pollen = null
	var bed: Bed = beds[cell]
	bed.wet = false
	produce[p.kind] += p.amount()
	var hint := "按 B 出售"
	if p.kind == 1:
		p.ticks = 4
		p.crossed = false
		hint = "再浇水可继续结果"
	else:
		bed.plant = null
	return _changed(cell, "收获 %s ×%d    %s" % [Sim.CROPS[p.kind], p.amount(), hint])

## Two distinct ripe plants of one species. Each can contribute only once per harvest.
func pollinate(cell: Vector4i) -> bool:
	var p := _ripe(cell)
	if not p:
		return false
	if p.crossed:
		message.emit("这株本轮已参与杂交")
		return false
	if pollen == p:
		pollen = null
		message.emit("已取消亲本选择")
		return false
	if not pollen or pollen.kind != p.kind:
		pollen = p
		message.emit("亲本 A  %s    对另一株成熟同种作物按 F" % p.title())
		return false
	serial += 1
	var child := Genome.cross(pollen.dna, p.dna, serial, -1, 0.5, mutation_chance, rng)
	stock[p.kind].push_front(Plant.new(p.kind, child))
	p.crossed = true
	pollen.crossed = true
	pollen = null
	dirty = true
	message.emit("杂交成功    第 %d 代 %s #%d 已放在种子队首" % [child.generation, Sim.CROPS[p.kind], serial])
	return true
