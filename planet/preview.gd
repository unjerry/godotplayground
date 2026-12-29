## F6 试玩台。输入、镜头和高亮都留在这里，Planet 可以单独拖入别的场景。
extends Node3D

const Planet = preload("planet.gd")
const NAMES := ["空气", "草地", "土层", "岩石", "铜矿", "星核"]
@onready var planet: Planet = $Planet
@onready var _start_layers := planet.initial_layers
@onready var camera: Camera3D = $Camera3D
@onready var cursor: MeshInstance3D = $Planet/Cursor
@onready var status: Label = $Guide/Status

var yaw := 0.32
var pitch := 0.35
var zoom := 1.0
var material_id := Planet.Block.GRASS
var _button := MOUSE_BUTTON_NONE
var _pressed_at := Vector2.ZERO
var _dragging := false
var _inspect_core := false
var _last_cell := Vector4i(-1, 0, 0, 0)
var _last_side := -1

func _ready() -> void:
	get_viewport().size_changed.connect(_orbit)
	_orbit()

func _orbit() -> void:
	var size := get_viewport().get_visible_rect().size
	var extent := planet.grid.radius_at(planet.initial_layers + 1) * sqrt(2.0)
	var direction := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	camera.position = direction * (extent * 4.0)
	camera.look_at(Vector3.ZERO)
	camera.far = extent * 10.0
	camera.size = extent * 2.45 * maxf(1.0, size.y / maxf(size.x, 1.0)) * zoom
	_hover(get_viewport().get_mouse_position())

func _hit(pos: Vector2) -> Dictionary:
	return planet.pick(camera.project_ray_origin(pos), camera.project_ray_normal(pos))

func _hover(pos: Vector2) -> void:
	cursor.hide()
	status.text = "搭建  ·  " + NAMES[material_id]
	if _inspect_core:
		status.text = "星核剖视    松开 C 返回"
		return
	if _dragging:
		return
	var hit := _hit(pos)
	if hit.is_empty():
		return
	var cell: Vector4i = hit.cell
	var label: String = Planet.Lattice.FACES.keys()[cell.x]
	var layer := "不可挖掘" if cell.w == -1 else "第 %d 层" % (cell.w + 1)
	status.text += "       /       %s   (%d, %d)    %s  ·  %s" % [
			label, cell.y, cell.z, NAMES[planet.block_at(cell)], layer]
	if cell != _last_cell or hit.side != _last_side:
		_last_cell = cell
		_last_side = hit.side
		_outline(planet.grid.quad(cell, hit.side))
	cursor.show()

func _outline(q: PackedVector3Array) -> void:
	var ring := ImmediateMesh.new()
	var center := (q[0] + q[1] + q[2] + q[3]) * 0.25
	var lift := (q[1] - q[0]).cross(q[2] - q[0]).normalized() * 0.004
	ring.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:
		var a := q[i] + lift
		var b := q[(i + 1) % 4] + lift
		var c := b.lerp(center + lift, 0.095)
		var d := a.lerp(center + lift, 0.095)
		for point: Vector3 in [a, b, c, a, c, d]:
			ring.surface_add_vertex(point)
	ring.surface_end()
	cursor.mesh = ring

func _edit(pos: Vector2, button: int) -> void:
	if _inspect_core:
		return
	var hit := _hit(pos)
	if hit.is_empty():
		return
	if button == MOUSE_BUTTON_LEFT:
		planet.place(hit.cell, hit.side, material_id)
	elif button == MOUSE_BUTTON_RIGHT:
		planet.dig(hit.cell)

func _show_core(enabled: bool) -> void:
	_inspect_core = enabled
	planet.get_node("Shell").visible = not enabled
	_button = MOUSE_BUTTON_NONE
	_dragging = false
	_hover(get_viewport().get_mouse_position())

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and is_node_ready():
		_show_core(false)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and not event.echo:
		if event.keycode == KEY_C:
			_show_core(event.pressed)
		elif event.pressed and event.keycode in [KEY_0, KEY_R]:
			planet.initial_layers = 0 if event.keycode == KEY_0 else _start_layers
			zoom = 1.0
			_orbit()
			_show_core(false)
		elif event.pressed and event.keycode >= KEY_1 and event.keycode <= KEY_4:
			material_id = event.keycode - KEY_1 + 1
			_hover(get_viewport().get_mouse_position())
	elif event is InputEventMouseMotion:
		if _button != MOUSE_BUTTON_NONE:
			if not _dragging and event.position.distance_to(_pressed_at) > 4.0:
				_dragging = true
			if _dragging:
				yaw -= event.relative.x * 0.009
				pitch = clampf(pitch + event.relative.y * 0.009, -1.56, 1.56)
				_orbit()
				return
		_hover(event.position)
	elif event is InputEventMouseButton:
		var button: MouseButton = event.button_index
		if button in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
			zoom = clampf(zoom * (0.87 if button == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.87), 0.22, 3.0)
			_orbit()
		elif button in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
			if event.pressed:
				_pressed_at = event.position
				_button = button
				_dragging = false
			elif button == _button:
				if not _dragging and event.position.distance_to(_pressed_at) <= 4.0:
					_edit(event.position, button)
				_button = MOUSE_BUTTON_NONE
				_dragging = false
				_hover(event.position)
