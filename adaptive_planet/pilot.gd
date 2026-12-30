## 演示角色。以星心为局部原点，身体的 +Y 每一步都沿着半径朝外。
extends CharacterBody3D

const Layout = preload("grid.gd")

@export_range(0.1, 50.0, 0.1) var gravity := 9.8
@export_range(1.0, 15.0, 0.5) var speed := 5.0
@export_range(1.0, 20.0, 0.5) var reach := 7.5
@onready var eyes: Camera3D = $Eyes
@onready var body: CollisionShape3D = $Body
var jump := false

func spawn(up: Vector3, radius: float) -> void:
	up_direction = (get_parent_node_3d().global_basis * up).normalized()
	var north := Vector3.RIGHT if absf(up.z) > 0.95 else Vector3.FORWARD
	basis = Basis.looking_at(north.slide(up).normalized(), up)
	position = up * (radius + height() + 2.0)
	velocity = Vector3.ZERO
	eyes.rotation.x = deg_to_rad(-17.0)
	jump = false
	reset_physics_interpolation()

func height() -> float:
	return body.shape.height * 0.5

func look(motion: Vector2) -> void:
	global_basis = global_basis.rotated(up_direction, -motion.x * 0.002).orthonormalized()
	eyes.rotation.x = clampf(eyes.rotation.x - motion.y * 0.002, -1.55, 1.55)

func advance(delta: float, captured: bool) -> void:
	var wish := Vector3.ZERO
	if captured:
		wish.x = float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		wish.z = float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	var pace := speed * (1.8 if Input.is_key_pressed(KEY_SHIFT) else 1.0)
	var target := global_basis * wish.limit_length() * pace
	var acceleration := 40.0 if is_on_floor() else 10.0
	var lateral := velocity.slide(up_direction).move_toward(target, acceleration * delta)
	var vertical := velocity.dot(up_direction)
	if is_on_floor():
		vertical = sqrt(2.0 * gravity * 1.6) if jump else 0.0
	jump = false
	velocity = lateral + up_direction * (vertical - gravity * delta)
	move_and_slide()
	# 大半径下每帧转角很小。每次直接投影到新的切平面，避免微小转角累积丢失。
	var radial := (global_position - get_parent_node_3d().global_position).normalized()
	global_basis = Basis.looking_at((-global_basis.z).slide(radial).normalized(), radial)
	up_direction = radial

## 搭建前用目标格八角（包括错层切点）与玩家胶囊检测重叠。
func overlaps(grid: Layout, cell: Vector4i) -> bool:
	var points := PackedVector3Array()
	for outer in [false, true]:
		for side in 4:
			points.append_array(grid.edge(cell, side, outer))
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = get_parent_node_3d().global_transform
	query.collision_mask = collision_layer
	return not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()
