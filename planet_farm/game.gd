## F6 standalone game, built on the 384-layer preview's world, movement and terrain.
extends "res://adaptive_planet/preview.gd"

const Garden = preload("garden.gd")
const Save = preload("save.gd")
const Plots = preload("plots.gd")
const Hand = preload("hand.gd")
const Hud = preload("hud.gd")
const Menu = Hud.Menu
const Plant = Garden.Plant

@export_group("Farm")
## Separate files for different world settings. Empty disables disk writes.
@export var save_slot := "islet_01"
@export_range(0.1, 50.0, 0.1) var growth_speed := 1.0
@export_range(0.0, 1.0, 0.01) var mutation_chance := 0.04

var farm: Garden
var storage: Save
var deck := Hud.new()
var plots := Plots.new()
var hand := Hand.new()
var building := false
var slot := 0
var save_elapsed := 0.0
var last_up := Vector3.ZERO

func _create_world() -> World:
	var path := "" if save_slot.is_empty() else "user://%s.farm" % save_slot.validate_filename()
	storage = Save.new(path)
	farm = storage.open(grid, terrain_seed, relief)
	farm.mutation_chance = mutation_chance
	farm.message.connect(deck.notify)
	deck.farm = farm
	return farm

func _ready() -> void:
	super()
	terrain.add_child(plots)
	plots.setup(farm, terrain)
	pilot.eyes.add_child(hand)
	$HUD.add_child(deck)
	deck.requested.connect(_menu_action)
	deck.save_warning = storage.warning if storage.read_only else ""
	if storage.landing != Vector3.ZERO:
		land(storage.landing)
	if not storage.warning.is_empty():
		deck.notify(storage.warning)
	elif not farm.serial:
		deck.notify("欢迎登岛    按 B 买种，或用铲子在草地开坑")
	_sync()

func land(direction: Vector3) -> void:
	super(direction)
	pilot.eyes.rotation.x = deg_to_rad(-34.0)
	last_up = pilot.position.normalized()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_WM_WINDOW_FOCUS_OUT] and is_node_ready():
		_save()

func _exit_tree() -> void:
	_save()
	super()

func _save(manual := false) -> void:
	if not farm or (not manual and not farm.dirty):
		return
	if storage.read_only or storage.path.is_empty():
		if manual:
			deck.notify(storage.warning if storage.read_only else "本局未启用存档")
		return
	if not storage.write(farm, last_up):
		deck.save_warning = "保存失败，请检查存档目录与磁盘空间"
		deck.notify(deck.save_warning)
	else:
		deck.save_warning = ""
		if manual:
			deck.notify("已存档    " + storage.path)
	save_elapsed = 0.0

func _view(next: int) -> void:
	super(next)
	deck.visible = mode == Mode.WALK
	info.visible = not deck.visible
	help.visible = not deck.visible
	stats.offset_top = 150 if deck.visible else 14
	if hand.is_inside_tree():
		_sync()

func _process(delta: float) -> void:
	super(delta)
	farm.advance(delta * growth_speed)
	save_elapsed += delta
	if save_elapsed >= 5.0:
		_save()
		save_elapsed = 0.0

func _physics_process(delta: float) -> void:
	super(delta)
	if mode != Mode.WALK:
		return
	last_up = pilot.position.normalized()
	var target := Layout.INVALID
	var valid := false
	if _captured and not _aim.is_empty() and _aim.side == Layout.OUT and _aim.cell.w >= 0:
		target = _aim.cell
		if building:
			valid = farm.blocked(_aim.adjacent).is_empty()
		else:
			valid = farm.site_error(target).is_empty()
	plots.highlight(target, valid)
	if _captured != deck.captured:
		_sync()

func _pick(origin: Vector3, ray: Vector3) -> Dictionary:
	return plots.pick(origin, ray, pilot.reach, super(origin, ray))

func _use_target(hit: Dictionary, button: MouseButton) -> void:
	var cell: Vector4i = hit.cell
	if building:
		var reason := farm.blocked(cell if button == MOUSE_BUTTON_RIGHT else hit.adjacent)
		if not reason.is_empty():
			deck.notify(reason)
		else:
			super(hit, button)
	elif button == MOUSE_BUTTON_LEFT:
		if hit.side != Layout.OUT:
			deck.notify("请对准土块朝外的顶面")
		elif slot == 0:
			if farm.shovel(cell):
				hand.use_tool()
		elif slot == 1:
			if farm.water(cell):
				hand.use_tool()
				plots.sprinkle(cell)
		elif farm.sow(cell, slot-2):
			hand.use_tool()
	_sync()

func _open(which: Hud.Menu) -> void:
	deck.show_panel(which)
	_capture(which == Menu.NONE)
	_sync()

func _menu_action(action: String, index: int) -> void:
	match action:
		"tab":
			_open(Menu.BAG if deck.panel == Menu.SHOP else Menu.SHOP)
		"close":
			_open(Menu.NONE)
		"buy":
			farm.buy(index)
		"sell":
			farm.sell(index)
		"equip":
			var item: Vector2i = deck.rows[index]
			farm.select(item.x, item.y)
			slot = item.x + 2
			building = false
			_open(Menu.NONE)
	_sync()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_S and event.ctrl_pressed:
			_save(true)
			return
		if mode == Mode.WALK and event.keycode in [KEY_B, KEY_I]:
			var which := Menu.SHOP if event.keycode == KEY_B else Menu.BAG
			_open(Menu.NONE if deck.panel == which else which)
			return
		if deck.panel != Menu.NONE and event.keycode == KEY_ESCAPE:
			_open(Menu.NONE)
			return
	if deck.panel != Menu.NONE:
		return
	if event is InputEventMouseButton and event.pressed and mode == Mode.WALK and _captured:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var step := 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
			if building:
				_material = 1 + posmod(_material-1+step, 4)
			else:
				slot = posmod(slot+step, 7)
			_sync()
			return
	super(event)

func _key(code: Key) -> void:
	if mode != Mode.WALK:
		super(code)
		return
	if code == KEY_Q:
		building = not building
	elif not building and code >= KEY_1 and code <= KEY_7:
		slot = code - KEY_1
	elif _captured and not building and code in [KEY_E, KEY_F]:
		if _aim.is_empty() or _aim.side != Layout.OUT:
			deck.notify("请瞄准成熟作物")
		elif code == KEY_E:
			farm.harvest(_aim.cell)
		else:
			farm.pollinate(_aim.cell)
	else:
		super(code)
	_sync()

func _hud() -> void:
	super()
	if deck.is_inside_tree() and mode == Mode.WALK:
		_sync()

func _sync() -> void:
	deck.captured = _captured
	deck.material_id = _material if building else 0
	deck.slot = slot
	hand.visible = _captured and not building
	hand.equip(slot, farm.in_hand(slot-2) if slot >= 2 else null)
	deck.detail = ""
	deck.hint = _prompt()
	deck.queue_redraw()

func _prompt() -> String:
	if building:
		return "搭建   %s" % MATERIALS[_material]
	if _aim.is_empty() or _aim.side != Layout.OUT:
		return "向下看，对准地块顶面    ·    按 B 购买种子"
	var c: Vector4i = _aim.cell
	var bed: Garden.Bed = farm.beds.get(c)
	if not bed:
		var reason := farm.site_error(c)
		if not reason.is_empty():
			return reason
		if not farm.serial:
			deck.detail = "先按 B 买种，卖出 3 份收成可得 25 金币"
		elif slot == 6 and hand.held:
			deck.detail = "移栽 %s 需要一个空坑" % hand.held.title()
		elif farm.sale_value() > 0:
			deck.detail = "按 B 出售收成    +%d 金币" % farm.sale_value()
		return "左键  ·  铲子开坑" if slot == 0 else "按 1 选铲子，左键开坑"
	var water := "湿润" if bed.wet else "干燥"
	if not bed.plant:
		if slot >= 2 and hand.held:
			deck.detail = hand.held.description()
			return "%s    左键%s  %s" % [water, "移栽" if slot == 6 else "播种", hand.held.title()]
		if slot == 1 and not bed.wet:
			return "空坑    左键浇水，或先播种"
		if slot == 0:
			deck.detail = "左键填平   ·   B 买种   ·   I 选取指定植株"
		return "%s空坑    3–6 选种，7 移栽，左键种下" % water
	var p := bed.plant
	var tip := "1 铲子可整株带走"
	if p.ticks == Plant.TICKS:
		tip = "E 收获 ×%d    %s" % [p.amount(), "本轮已杂交" if p.crossed else "F 选亲本"]
	elif not bed.wet:
		tip = "左键浇水" if slot == 1 else "按 2 选水壶，左键浇水"
	if slot == 0:
		if bed.wet and p.ticks < Plant.TICKS:
			tip = "左键整株移走"
		else:
			tip = "左键整株移走    " + tip
	deck.detail = p.description()
	return "%s    %s %d/12    %s    %s" % [p.title(), Plant.STAGES[p.stage()], p.ticks, water, tip]
