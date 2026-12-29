## godot --headless --path . --fixed-fps 60 --script res://tests/cubed_walk_smoke.gd
extends SceneTree

const FIRST_PERSON = preload("res://cubed_sphere/first_person.tscn")
const Preview = preload("res://cubed_sphere/preview.gd")
const Walker = preload("res://cubed_sphere/walker.gd")
const Sector = preload("res://cubed_sphere/sector.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _key(code: Key, pressed := true) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _tap(code: Key) -> void:
	_key(code)
	_key(code, false)

func _click(button: MouseButton) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()

func _tick(count: int) -> void:
	for i in count:
		await physics_frame

func _height(w: Walker) -> float:
	return w.global_position.distance_to(w.planet.global_position) - w.half_height()

func _dig_and_jump(scene: Preview) -> void:
	var w := scene.walker
	var planet := scene.model
	var start := _height(w)
	var motion := InputEventMouseMotion.new()
	motion.screen_relative = Vector2(0, 1000)
	Input.parse_input_event(motion)
	Input.flush_buffered_events()
	await _tick(2)
	_check(-w.camera.global_basis.z.dot(w.up_direction) < -0.99, "Mouse looks down")
	var hit := w.aim()
	_check(not hit.is_empty(), "Surface lies under the reticle")
	if hit.is_empty():
		return
	var cell: Vector4i = hit.cell
	_check(cell.w == planet.initial_layers - 1 and w.would_overlap(hit.adjacent), "Reject a block at feet")
	_click(MOUSE_BUTTON_LEFT)
	await _tick(2)
	_check(planet.block_at(hit.adjacent) == Sector.Block.AIR, "No self-entombment")
	_tap(KEY_ESCAPE)
	await _tick(2)
	_check(not w.captured, "Release mouse")
	_click(MOUSE_BUTTON_RIGHT)
	await _tick(2)
	_check(w.captured and planet.block_at(cell) == Sector.Block.GRASS, "Recapture without digging")
	_click(MOUSE_BUTTON_RIGHT)
	await _tick(55)
	var bottom := _height(w)
	_check(planet.block_at(cell) == Sector.Block.AIR and w.is_on_floor(), "Dig and land inside the hole")
	_check(absf(bottom - planet.grid.radius_at(cell.w)) < 0.06, "New collision surface")
	_tap(KEY_SPACE)
	var peak := bottom
	for i in 42:
		await physics_frame
		peak = maxf(peak, _height(w))
	_check(absf(peak - bottom - w.jump_height) < 0.1 and not w.is_on_floor(), "Jump height")
	_check(not w.would_overlap(cell), "Room below the airborne capsule")
	_tap(KEY_3)
	_click(MOUSE_BUTTON_LEFT)
	await _tick(65)
	_check(planet.block_at(cell) == Sector.Block.STONE, "Backfill while jumping")
	_check(w.is_on_floor() and absf(_height(w) - start) < 0.025, "Land on the new block")
	print("Feet: %.3f -> %.3f -> %.3f -> %.3f m" % [start, bottom, peak, _height(w)])
	_tap(KEY_G)
	await _tick(2)
	_check(scene.camera.current and not w.captured and not planet.collision_enabled, "Orbit mode")
	_tap(KEY_G)
	await _tick(65)
	_check(w.camera.current and w.is_on_floor() and planet.block_at(cell) == Sector.Block.STONE,
			"Switching modes retains edits")

func _lap(w: Walker) -> void:
	var start := w.up_direction
	var last := w.global_position
	var distance := 0.0
	var min_dot := 1.0
	var aligned := true
	var off := 0
	_key(KEY_W)
	_key(KEY_SHIFT)
	for i in 2300:
		await physics_frame
		distance += last.distance_to(w.global_position)
		last = w.global_position
		var up := (last - w.planet.global_position).normalized()
		min_dot = minf(min_dot, up.dot(start))
		aligned = aligned and w.global_basis.y.dot(up) > 0.99999
		if not w.is_on_floor():
			off += 1
	_key(KEY_W, false)
	_key(KEY_SHIFT, false)
	print("Lap: %.2f m, min dot %.6f, off ground %d/2300" % [distance, min_dot, off])
	_check(distance > 320.0 and min_dot < -0.995 and w.up_direction.dot(start) > 0.8, "Run past the antipode")
	_check(off == 0 and aligned, "Keep ground contact and radial up across seams")
	_tap(KEY_R)
	await _tick(2)
	_check(not w.is_on_floor() and w.up_direction.dot(start) > 0.999, "Respawn above the original tile")

func _custom_world() -> void:
	var scene: Preview = FIRST_PERSON.instantiate()
	var body: Sector = scene.get_node("Sector")
	body.position = Vector3(12.0, -3.0, 8.0)
	body.rotation = Vector3(0.7, 0.4, -0.5)
	body.core_radius = 7.0
	body.band_width = 6.0
	body.layers_per_band = 4
	body.initial_bands = 2
	body.extra_layers = 1
	body.cell_size = 2.2
	var w: Walker = scene.get_node("Walker")
	w.spawn_direction = Vector3.DOWN
	w.drop_height = 2.0
	w.gravity = 5.5
	w.body_height = 1.5
	w.body_radius = 0.25
	w.eye_height = 1.34
	w.field_of_view = 63.0
	w.reach = 1.0
	root.add_child(scene)
	var outer := 19.0 * pow(25.0 / 19.0, 0.25)
	_check(body.initial_layers == 9 and is_equal_approx(_height(w), outer + w.drop_height), "Partial band")
	_check(w.up_direction.dot(body.global_basis * Vector3.DOWN) > 0.99, "Local spawn on rotated planet")
	_check(is_equal_approx(w.camera.fov, 63.0) and is_equal_approx(w.half_height(), 0.75) and
			is_equal_approx(w.camera.position.y, 0.59) and is_equal_approx(w.capsule.shape.radius, 0.25),
			"Camera and capsule dimensions")
	await _tick(16)
	_check(absf(w.velocity.length() - 16.0 / 60.0 * w.gravity) < 0.12, "Custom gravity")
	await _tick(60)
	_check(w.is_on_floor() and absf(_height(w) - outer) < 0.12, "Land after custom dimensions")
	w.look(Vector2(0, 1000))
	_check(w.aim().is_empty(), "Respect short reach")
	w.reach = 7.0
	_check(not w.aim().is_empty(), "Reach can be retuned")
	body.initial_layers = 0
	_check(is_equal_approx(_height(w), body.core_radius + w.drop_height), "Resize repositions the player")
	await _tick(90)
	_check(w.is_on_floor() and _height(w) <= body.core_radius + 0.01, "Unbreakable core has collision")
	scene.free()

func _run() -> void:
	var scene: Preview = FIRST_PERSON.instantiate()
	root.add_child(scene)
	var w := scene.walker
	_check(scene.model.full_sphere and w.camera.current and w.captured, "F6 starts in first person")
	_check(is_equal_approx(_height(w), 50.0 + w.drop_height), "Initial height")
	await _tick(18)
	_check(not w.is_on_floor() and w.velocity.dot(w.up_direction) < -2.0, "Inward acceleration")
	await _tick(55)
	_check(w.is_on_floor() and absf(_height(w) - 50.0) < 0.04, "Stable landing")
	await _dig_and_jump(scene)
	await _lap(w)
	scene.free()
	await _custom_world()
	print("Cubed walk: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
