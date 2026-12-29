## 玩家在全球坐标系中运动。只有首次进入和手动复位时设置落点。
extends CharacterBody3D

const Sector = preload("sector.gd")
const Grid = preload("grid.gd")

@export_group("Spawn")
## 星球局部方向，落点对齐初始地表的格心。
@export var spawn_direction := Vector3.UP
@export_range(0.25, 30.0, 0.25, "suffix:m") var drop_height := 3.0
@export_range(-180.0, 180.0, 1.0, "suffix:°") var spawn_yaw := 0.0
@export_range(-85.0, 85.0, 1.0, "suffix:°") var look_down := 23.0

@export_group("Body")
## 胶囊的总高度，宽度最多等于高度。
@export_range(0.5, 4.0, 0.01, "suffix:m") var body_height := 1.8:
	set(value):
		body_height = value
		if is_node_ready():
			_fit_body()
@export_range(0.1, 1.0, 0.01, "suffix:m") var body_radius := 0.34:
	set(value):
		body_radius = value
		if is_node_ready():
			_fit_body()
## 离脚底的高度，视点始终保持在身体内部。
@export_range(0.1, 4.0, 0.01, "suffix:m") var eye_height := 1.62:
	set(value):
		eye_height = value
		if is_node_ready():
			_fit_body()

@export_group("Movement")
## 恒定向心加速度，角色会在挖空处自由落体。
@export_range(0.1, 50.0, 0.1, "suffix:m/s²") var gravity := 9.8
@export_range(0.5, 16.0, 0.1, "suffix:m/s") var walk_speed := 5.0
@export_range(1.0, 24.0, 0.1, "suffix:m/s") var sprint_speed := 9.0
@export_range(0.0, 10.0, 0.05, "suffix:m") var jump_height := 2.4
@export_range(1.0, 100.0, 1.0) var ground_acceleration := 38.0
@export_range(0.0, 50.0, 1.0) var air_acceleration := 9.0

@export_group("View")
@export_range(0.01, 0.5, 0.005, "suffix:°/px") var mouse_sensitivity := 0.12
@export_range(40.0, 110.0, 1.0, "suffix:°") var field_of_view := 75.0:
	set(value):
		field_of_view = value
		if is_node_ready():
			camera.fov = value
@export_range(45.0, 90.0, 1.0, "suffix:°") var pitch_limit := 89.0
@export_range(1.0, 20.0, 0.25, "suffix:m") var reach := 7.5

@onready var camera: Camera3D = $Eyes
@onready var capsule: CollisionShape3D = $Capsule
var planet: Sector
var captured := false
var _jump := false
var _had_collision := false
var _overlap_grid: Grid
var _overlap_cell := Grid.INVALID
var _block_shape := ConvexPolygonShape3D.new()

func _ready() -> void:
	camera.fov = field_of_view
	_fit_body()
	set_physics_process(false)

func _exit_tree() -> void:
	if captured:
		capture(false)

func _fit_body() -> void:
	var shape: CapsuleShape3D = capsule.shape
	shape.radius = minf(body_radius, body_height * 0.5)
	shape.height = body_height
	camera.position.y = minf(eye_height, body_height - camera.near) - half_height()

func half_height() -> float:
	return capsule.shape.height * 0.5

func land_on(body: Sector) -> void:
	if planet:
		leave()
	planet = body
	_had_collision = planet.collision_enabled
	planet.visible_layers = -1
	planet.collision_enabled = true
	planet.regenerated.connect(respawn)
	capsule.disabled = false
	respawn()
	camera.make_current()
	set_physics_process(true)
	capture(true)

func leave() -> void:
	set_physics_process(false)
	capture(false)
	capsule.disabled = true
	if planet:
		planet.regenerated.disconnect(respawn)
		planet.collision_enabled = _had_collision
	planet = null
	_overlap_grid = null

func capture(enabled: bool) -> void:
	captured = enabled
	_jump = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if enabled else Input.MOUSE_MODE_VISIBLE

func respawn() -> void:
	var direction := Vector3.UP if spawn_direction.is_zero_approx() else spawn_direction
	var cell := planet.grid.cell_in_direction(direction, planet.initial_layers - 1)
	if cell == Grid.INVALID:
		cell = planet.grid.cell_in_direction(Vector3.BACK, planet.initial_layers - 1)
	var local_up := planet.grid.center_direction(cell)
	var up := (planet.global_basis * local_up).normalized()
	var reference := Vector3.RIGHT if absf(local_up.z) > 0.95 else Vector3.FORWARD
	var radius := planet.grid.radius_at(planet.layer_count())
	global_position = planet.to_global(local_up * radius) + up * (half_height() + drop_height)
	var forward := (planet.global_basis * reference).slide(up).normalized()
	global_basis = Basis.looking_at(forward, up).rotated(up, deg_to_rad(spawn_yaw))
	up_direction = up
	camera.rotation.x = -deg_to_rad(clampf(look_down, -pitch_limit, pitch_limit))
	velocity = Vector3.ZERO
	_jump = false
	reset_physics_interpolation()

func look(motion: Vector2) -> void:
	var angles := motion * deg_to_rad(mouse_sensitivity)
	global_basis = global_basis.rotated(up_direction, -angles.x).orthonormalized()
	var limit := deg_to_rad(pitch_limit)
	camera.rotation.x = clampf(camera.rotation.x - angles.y, -limit, limit)

func request_jump() -> void:
	if captured and is_on_floor():
		_jump = true

func _physics_process(delta: float) -> void:
	var wish := Vector2.ZERO
	if captured:
		wish.x = int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A))
		wish.y = int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W))
	advance(delta, wish, Input.is_key_pressed(KEY_SHIFT), _jump)
	_jump = false

func _align_up() -> void:
	var radial := (global_position - planet.global_position).normalized()
	# 把当前朝向平行移动到新的切平面。穿过南北极时无需切换参考轴。
	var rotation_to_up := Quaternion(global_basis.y, radial)
	global_basis = (Basis(rotation_to_up) * global_basis).orthonormalized()
	up_direction = radial

## 在物理帧内调用。切向速度由输入控制，径向速度由起跳、重力和接触求解。
func advance(delta: float, wish: Vector2, sprint: bool, jump: bool) -> void:
	_align_up()
	var up := up_direction
	var heading := global_basis * Vector3(wish.x, 0.0, wish.y).limit_length()
	var speed := sprint_speed if sprint else walk_speed
	var accel := ground_acceleration if is_on_floor() else air_acceleration
	var lateral := velocity.slide(up).move_toward(heading * speed, accel * delta)
	var vertical := velocity.dot(up)
	if is_on_floor():
		vertical = sqrt(2.0 * gravity * jump_height) if jump else 0.0
	velocity = lateral + up * (vertical - gravity * delta)
	move_and_slide()
	_align_up()

func aim() -> Dictionary:
	return planet.pick(camera.global_position, -camera.global_basis.z, reach)

func _fit_block(cell: Vector4i) -> void:
	var points := PackedVector3Array()
	for outer in [false, true]:
		var radius := planet.grid.radius_at(cell.w + int(outer))
		var us := planet.grid.cuts(cell.y, cell.w, outer)
		var vs := planet.grid.cuts(cell.z, cell.w, outer)
		for u in us:
			for v in vs:
				points.append(planet.grid.direction(cell.x, u, v) * radius)
	_block_shape.points = points
	_overlap_grid = planet.grid
	_overlap_cell = cell

## 在物理帧检查预览和实际放置。包含界面上的所有分点，避免新块穿入胶囊。
func would_overlap(cell: Vector4i) -> bool:
	if planet.grid != _overlap_grid or cell != _overlap_cell:
		_fit_block(cell)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _block_shape
	query.transform = planet.global_transform
	query.collision_mask = collision_layer
	return not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()
