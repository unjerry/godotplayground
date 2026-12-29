## Run with godot --headless --path . --script res://tests/farm_smoke.gd
extends SceneTree

const Sim = preload("res://farm/simulation.gd")
const FARM = preload("res://farm/farm.tscn")
var failed := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_test")

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failed += 1
		push_error(label)

func _test() -> void:
	for k in 4:
		var s := Sim.new()
		_check(s.use(3, k) == "plant", "plant crop %s" % k)
		s.advance(40.0)
		_check(s.plots[3].age == 0.0, "dry soil waits for irrigation")
		_check(s.use(3, k, "plant") == "", "drag never doubles as watering")
		_check(s.use(3, k) == "water", "water")
		s.advance(Sim.SECONDS[k] - 0.25)
		_check(s.action(3, k) == "grow", "growth duration")
		s.advance(0.26)
		_check(s.use(3, k) == "harvest" and s.queue == [k], "harvest")
		s.advance(s.interval())
		_check(s.delivered[k] == 1 and s.cash == 35 + Sim.VALUE[k], "correct product")
	var state := Sim.new()
	_check(not state.expand() and not state.upgrade(), "cannot overspend")
	_check(state.use(32, 1) == "请在工坊中开垦南田", "locked land")
	_check(state.use(3, 5) != "build" and state.cash == 35, "equipment budget")
	for i in [1, 2, 5]:
		state.use(i, 0)
	state.advance(9.1)
	_check(state.cash == 35 + 7 * 2 + 15 + 25 and state.orders == 1, "starter contract")
	_check(state.order_kind() == 2, "flour contract follows starter")
	state.cash = 300
	_check(state.upgrade() and state.interval() == 2.0, "factory upgrade")
	_check(state.expand() and not state.locked(47) and state.cash == 75, "buy land once")
	_check(not state.expand() and state.cash == 75, "cannot buy land twice")
	var auto := Sim.new()
	auto.cash = 200
	auto.use(3, 4)
	auto.use(4, 5)
	auto.use(11, 0)
	_check(auto.plots[11].wet and auto.robots[11], "coverage overlaps")
	_check(not auto.irrigation[7] and not auto.robots[7], "outside coverage")
	_check(not auto.nearby(7, 8, 1), "no row wrap")
	auto.advance(14.1)
	_check(auto.plots[11].age == 0 and auto.plots[11].kind == 0 and auto.plots[11].wet, "harvest and replant")
	auto.advance(1.0)
	_check(auto.plots[11].age > 0 and auto.reaped > 0, "loop restarts")
	_check(auto.reclaim(3) and auto.cash == 95 and not auto.irrigation[11], "refund and update coverage")
	_check(not auto.reclaim(3) and auto.cash == 95, "no double refund")
	var full := Sim.new()
	full.queue.resize(Sim.CAPACITY)
	full.queue.fill(0)
	full.use(1, 1)
	_check(full.plots[1].age == 1.0 and full.harvested == 0, "full line preserves crop")
	var path := "user://farm_smoke_%d.json" % Time.get_ticks_usec()
	_check(auto.save(path), "save in progress")
	var fresh := Sim.new()
	_check(fresh.read_save(path), "read save")
	_check(fresh.reaped == auto.reaped and fresh.queue == auto.queue and fresh.robots == auto.robots and is_equal_approx(fresh.progress, auto.progress), "round trip")
	fresh.cash += 100
	_check(fresh.save(path), "second save")
	var corrupt := FileAccess.open(path, FileAccess.WRITE)
	corrupt.store_string("{}")
	corrupt.close()
	var restored := Sim.new()
	_check(restored.read_save(path) and restored.cash == auto.cash, "use last good backup")
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	var farm = FARM.instantiate()
	farm.persistent = false
	root.add_child(farm)
	await process_frame
	await physics_frame
	var grid: GridMap = farm.get_node("FactoryGrid")
	_check(grid.get_used_cells().size() == 16 and grid.mesh_library.get_item_list().size() == 6, "factory grid")
	for id in grid.mesh_library.get_item_list():
		_check(not grid.mesh_library.get_item_shapes(id).is_empty(), "factory collisions")
	for i in Sim.TOTAL:
		var pos: Vector2 = farm.view.unproject_position(farm.fields.center(i))
		_check(farm.get_target(pos) == i, "camera target %s" % i)
	var click := InputEventMouseButton.new()
	click.position = farm.view.unproject_position(farm.fields.center(3))
	click.pressed = true
	click.button_index = MOUSE_BUTTON_LEFT
	farm._input(click)
	_check(farm.sim.plots[3].kind == 0, "mouse planting")
	click.pressed = false
	farm._input(click)
	farm._keys(KEY_B)
	_check(farm.hud.panel == "work", "shop")
	farm._keys(KEY_ESCAPE)
	farm._keys(KEY_TAB)
	_check(farm.eyes.current and farm.walk_mode, "walk camera")
	farm._keys(KEY_TAB)
	_check(farm.view.current and not farm.walk_mode, "back to orbit camera")
	await create_timer(0.35).timeout
	farm.queue_free()
	await process_frame
	print("Windmill Valley: ", checks, " checks, ", failed, " failures")
	quit(1 if failed else 0)
