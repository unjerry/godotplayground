## godot --headless --path . --script res://tests/planet_smoke.gd
extends SceneTree

const Planet = preload("res://planet/planet.gd")
const Grid = preload("res://planet/lattice.gd")
const Block = Planet.Block
const PLANET = preload("res://planet/planet.tscn")
const PREVIEW = preload("res://planet/preview.tscn")

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 12:
			push_error(label)

func _center(q: PackedVector3Array) -> Vector3:
	return (q[0] + q[1] + q[2] + q[3]) * 0.25

# 从六面三角形的有向四面体体积独立验证，不复用半径公式。
func _volume(grid: Grid, cell: Vector4i) -> float:
	var origin := grid.quad(cell, Grid.OUT)[0]
	var total := 0.0
	for side in 6:
		var q := grid.quad(cell, side)
		for j in [1, 2]:
			total += (q[0] - origin).dot((q[j] - origin).cross(q[j + 1] - origin)) / 6.0
	return total

func _geometry(n: int) -> void:
	var grid := Grid.new(n, 3.8, 0.65)
	var crossings := 0
	var vertices := {}
	for f in 12:
		for i in n:
			for j in n:
				var cell := Vector4i(f, i, j, 2)
				for v in grid.quad(cell, Grid.OUT):
					vertices[v] = true
				for side in 4:
					var other := grid.neighbor(cell, side)
					if other.x == f:
						continue
					crossings += 1
					var matched := false
					for back in 4:
						if grid.neighbor(other, back) == cell:
							var shared := grid.quad(other, back)
							matched = true
							for v in grid.quad(cell, side):
								matched = matched and shared.has(v)
					_check(matched, "Reciprocal seamless edge %s #%d" % [cell, side])
				for k in [0, 3, 11]:
					cell.w = k
					_check(absf(_volume(grid, cell) - 0.65) < 0.00005, "Volume %s" % cell)
	_check(crossings == 48 * n, "All 24 seams tested in both directions")
	_check(vertices.size() == 12 * n * n + 2, "Closed quad shell")
	_check(grid.radius_at(1) - grid.radius_at(0) > grid.radius_at(2) - grid.radius_at(1), "Thinner outer layers")

func _quads(p: Planet) -> int:
	var total := 0
	for part in p.get_node("Shell").get_children():
		if part.mesh:
			total += part.mesh.get_faces().size()
	return int(total / 6.0)

func _ray(p: Planet, cell: Vector4i, side: int) -> Dictionary:
	var q := p.grid.quad(cell, side)
	var normal := (q[1] - q[0]).cross(q[2] - q[0]).normalized()
	return p.pick(p.to_global(_center(q) + normal * 0.03), p.global_basis * -normal)

func _edits() -> void:
	var p: Planet = PLANET.instantiate()
	p.subdivisions = 4
	p.initial_layers = 0
	p.position = Vector3(3, -9, 15)
	p.rotation = Vector3(0.17, 0.76, 0.12)
	p.scale = Vector3(0.8, 1.4, 1.2)
	root.add_child(p)
	_check(p.get_node("Core").mesh.get_faces().size() == 72 and _quads(p) == 0, "Bare core")
	for f in 12:
		for i in 4:
			for j in 4:
				var core := Vector4i(f, i, j, -1)
				var hit := _ray(p, core, Grid.OUT)
				_check(hit.get("cell") == core and hit.get("adjacent") == Vector4i(f, i, j, 0), "Transformed core ray %s" % core)
	var a := Vector4i(0, 1, 0, 0)
	var base := Vector4i(0, 1, 0, -1)
	var b := p.grid.neighbor(a, 0)
	var updates := []
	p.block_changed.connect(func(cell, old, kind): updates.append([cell, old, kind]))
	_check(not p.set_block(base, Block.STONE) and p.dig(base) == Block.AIR, "Indestructible core")
	_check(not p.set_block(Vector4i(3, 1, 2, -2), Block.GRASS), "No interior edits")
	_check(not p.set_block(a, Block.CORE) and not p.set_block(Vector4i(2, 4, 0, 0), Block.STONE), "Invalid block and coordinates")
	_check(p.place(base, Grid.OUT, Block.COPPER) and _quads(p) == 5, "Start on bare core")
	for side in 5:
		var hit := _ray(p, a, side)
		_check(hit.get("cell") == a and hit.get("side") == side, "Pick exact exposed side %d" % side)
	_check(b.x != a.x and p.place(a, 0) and p.block_at(b) == Block.GRASS, "Build across seam")
	_check(_quads(p) == 8 and not p.place(a, 0), "Both shared quads culled, cannot overwrite")
	_check(p.dig(b) == Block.GRASS and _quads(p) == 5, "Restore seam wall")
	_check(p.dig(a) == Block.COPPER and _quads(p) == 0, "Mine copper back to bare core")
	_check(updates.size() == 4 and updates.back() == [a, Block.COPPER, Block.AIR], "One signal per real edit")
	_check(p.pick(p.to_global(Vector3(90, 90, 90)), Vector3.UP).is_empty(), "Miss")
	p.initial_layers = 3
	var full := 12 * 4 * 4
	_check(_quads(p) == full, "Only outside of full shells is drawn")
	var hole := Vector4i(0, 2, 2, 1)
	var roof := p.grid.neighbor(hole, Grid.OUT)
	var other: Planet = PLANET.instantiate()
	other.subdivisions = 4
	root.add_child(other)
	_check(p.terrain_material != other.terrain_material, "Per-instance material")
	var untouched: Mesh = p.get_node("Shell/XnYn").mesh
	_check(p.dig(hole) == Block.EARTH and _quads(p) == full + 6, "Enclosed cavity, six inner walls")
	_check(p.get_node("Shell/XnYn").mesh == untouched, "Unrelated face not rebuilt")
	_check(other.block_at(hole) == Block.EARTH, "Independent instances")
	_check(_ray(p, roof, Grid.INWARD).get("cell") == roof, "Cave ceiling ray")
	_check(p.place(roof, Grid.INWARD, Block.EARTH) and _quads(p) == full, "Rebuild from ceiling")
	for k in 6:
		roof.w = 2 + k
		_check(p.place(roof, Grid.OUT), "Grow past original surface")
	for k in range(8, -1, -1):
		roof.w = k
		_check(p.dig(roof) != Block.AIR, "Excavate all the way down")
	roof.w = -1
	_check(_ray(p, roof, Grid.OUT).get("cell") == roof and p.dig(roof) == Block.AIR, "Core remains")
	other.free()
	p.free()

func _mouse(scene, pos: Vector2, button: MouseButton, press: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = pos
	event.pressed = press
	scene._unhandled_input(event)

func _key(scene, code: Key, press := true) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = press
	scene._unhandled_input(event)

func _preview() -> void:
	var scene = PREVIEW.instantiate()
	root.add_child(scene)
	await process_frame
	var pos: Vector2 = root.get_visible_rect().size * Vector2(0.52, 0.46)
	var hit: Dictionary = scene._hit(pos)
	_check(not hit.is_empty(), "Orbit camera targets visible planet")
	if not hit.is_empty():
		var count := _quads(scene.planet)
		_mouse(scene, pos, MOUSE_BUTTON_LEFT, true)
		_mouse(scene, pos, MOUSE_BUTTON_LEFT, false)
		_check(scene.planet.block_at(hit.adjacent) == Block.GRASS, "Left click places block")
		_mouse(scene, pos, MOUSE_BUTTON_RIGHT, true)
		_mouse(scene, pos, MOUSE_BUTTON_RIGHT, false)
		_check(scene.planet.block_at(hit.adjacent) == Block.AIR and _quads(scene.planet) == count, "Right click removes it")
		var old: Vector3 = scene.camera.position
		_mouse(scene, pos, MOUSE_BUTTON_LEFT, true)
		var motion := InputEventMouseMotion.new()
		motion.relative = Vector2(66, 24)
		motion.position = pos + motion.relative
		scene._unhandled_input(motion)
		_mouse(scene, motion.position, MOUSE_BUTTON_LEFT, false)
		_check(scene.camera.position != old and _quads(scene.planet) == count, "Drag orbits without placing")
		var size: float = scene.camera.size
		_mouse(scene, pos, MOUSE_BUTTON_WHEEL_UP, true)
		_check(scene.camera.size < size, "Zoom")
		_key(scene, KEY_C)
		_check(scene._hit(pos).cell.w == -1, "Core-only inspection")
		_key(scene, KEY_C, false)
		_check(_quads(scene.planet) == count and scene._hit(pos).cell.w >= 0, "Restore after inspection")
		_key(scene, KEY_0)
		var bare: Dictionary = scene._hit(pos)
		_check(_quads(scene.planet) == 0 and bare.cell.w == -1, "Start with bare core")
		_key(scene, KEY_4)
		_mouse(scene, pos, MOUSE_BUTTON_LEFT, true)
		_mouse(scene, pos, MOUSE_BUTTON_LEFT, false)
		_check(scene.planet.block_at(bare.adjacent) == Block.COPPER, "Material selector and first block")
		_key(scene, KEY_R)
		_check(_quads(scene.planet) == count, "Reset preview terrain")
	scene.free()

func _run() -> void:
	for n in [1, 5, 8]:
		_geometry(n)
	_edits()
	await _preview()
	print("Planet: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
