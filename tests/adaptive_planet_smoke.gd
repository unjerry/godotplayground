## godot --headless --path . --fixed-fps 60 --script res://tests/adaptive_planet_smoke.gd
extends SceneTree

const Preview = preload("res://adaptive_planet/preview.gd")
const Scene = preload("res://adaptive_planet/preview.tscn")
const Layout = Preview.Layout
const World = Preview.World
const Block = World.Block
const Stream = Preview.Stream
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _layout() -> void:
	var grid := Layout.new(100, 1, 384, 256, 0.1)
	_check(grid.capacity == 554913252 and grid.nominal_solid == 223922868, "Default cell counts")
	_check(grid.bands.size() == 9 and grid.radius_at(384) == 484, "Default bands")
	for b in grid.bands:
		_check(b.in_range and grid.radius_at(b.first) * Layout.ANGLE / b.n >= 0.9 - 1e-8, "Inner width")
		_check(grid.radius_at(b.end) * Layout.ANGLE / b.n <= 1.1 + 1e-8, "Outer width")
		for k in range(b.first, b.end):
			_check(grid.resolution(k) == b.n and grid.radius_at(k + 1) - grid.radius_at(k) == 1, "Fixed pitch")
	_check(not Layout.new(2, 4, 8, 8, 0.05).bands[0].in_range, "Tiny core fallback")
	_check(not grid.valid(Vector4i(0, 0, 0, 384)), "Above build limit")

func _caves() -> void:
	var grid := Layout.new(100, 1, 384, 256, 0.1)
	var world := World.new(grid, 1701, 0)
	var terrain := Stream.new()
	terrain.setup(world)
	root.add_child(terrain)
	var cave := Vector4i(4, 232, 232, 223)
	var up := grid.center_direction(cave)
	var eye := up * (grid.radius_at(cave.w) + 0.5)
	var above := grid.radial_neighbors(cave, 224)
	_check(above.size() > 1, "One inner tile must span multiple outer tiles")
	for c in above:
		_check(grid.radial_neighbors(c, 223).has(cave), "Symmetric radial overlap")
	terrain.follow(eye)
	var original := world.block_at(cave)
	terrain.change(cave, Block.AIR)
	var hit := terrain.pick(eye, up, 2)
	_check(above.has(hit.get("cell", Layout.INVALID)) and hit.get("adjacent") == cave, "Ceiling across a band")
	if not hit.is_empty():
		var second: Vector4i = hit.cell
		var material := world.block_at(second)
		terrain.change(second, Block.AIR)
		var next := terrain.pick(eye, up, 2)
		_check(next.get("cell", Layout.INVALID).w == 225, "No hidden face across a band")
		terrain.change(second, material)
	terrain.change(cave, original)
	var bottom := Vector4i(4, 87, 87, 0)
	up = grid.center_direction(bottom)
	eye = up * (grid.core_radius + 0.5)
	terrain.follow(eye)
	original = world.block_at(bottom)
	terrain.change(bottom, Block.AIR)
	var core := terrain.pick(eye, -up, 2)
	_check(core.get("cell", Layout.INVALID).w == -1, "Exposed core")
	_check(not terrain.change(Vector4i(4, 87, 87, -1), Block.AIR), "Indestructible core")
	terrain.change(bottom, original)
	_check(world.affected.is_empty() and world.changes.is_empty(), "Clean reversible edits")
	terrain.free()

func _wait_frames(count: int) -> void:
	for i in count:
		await physics_frame

func _run() -> void:
	_layout()
	_caves()
	var scene: Preview = Scene.instantiate()
	scene.start_view = Preview.Mode.SECTION
	root.add_child(scene)
	await _wait_frames(3)
	_check(scene.terrain.resident.is_empty() and scene.terrain.pending.is_empty(), "Section starts without terrain")
	scene.section.magnify(scene.section.size / 2, 5)
	scene._key(KEY_TAB)
	await _wait_frames(150)
	var p := scene.pilot
	var t := scene.terrain
	print("Spawn: %d patches / %d triangles / %.1f MiB engine static memory" % [
		t.resident.size(), t.triangles, OS.get_static_memory_usage() / 1048576.0])
	_check(p.is_on_floor() and absf(p.position.length() - p.height() - 356) < 0.02, "Landing")
	_check(t.pending.is_empty() and t.resident.size() <= Stream.LIMIT and t.triangles > 0, "Local budget")
	p.eyes.rotation.x = -1.55
	scene._click = MOUSE_BUTTON_RIGHT
	await _wait_frames(60)
	_check(p.is_on_floor() and absf(p.position.length() - p.height() - 355) < 0.02, "Dig and fall")
	scene._click = MOUSE_BUTTON_LEFT
	await _wait_frames(3)
	_check(scene.world.changes.size() == 1, "Cannot build inside player")
	scene._key(KEY_G)
	_check(scene.orbit.current and scene.globe.mesh != null, "Orbit")
	scene.land(Vector3.ONE)
	scene._key(KEY_G)
	await _wait_frames(160)
	var faces := {}
	for key: Vector4i in t.resident:
		faces[key.x] = true
	_check(faces.size() == 3 and p.is_on_floor() and t.resident.size() <= Stream.LIMIT, "Three-face corner")
	scene._key(KEY_R)
	await _wait_frames(150)
	_check(p.is_on_floor() and absf(p.position.length() - p.height() - 355) < 0.02, "Dig survives eviction")
	p.eyes.rotation.x = -1.55
	scene._key(KEY_SPACE)
	await _wait_frames(30)
	scene._click = MOUSE_BUTTON_LEFT
	await _wait_frames(60)
	_check(p.is_on_floor() and scene.world.changes.is_empty(), "Jump and replace original block")
	scene.free()
	print("Adaptive planet smoke failures: ", failures)
	quit(1 if failures else 0)
