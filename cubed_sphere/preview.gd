## F6 试玩台。方锥和完整星球各有自己的数据，切换视图时保留挖建结果。
extends Node3D

const Sector = preload("sector.gd")
const Grid = preload("grid.gd")
const SPHERE = preload("planet.tscn")
const NAMES := ["空气", "草地", "土层", "岩石", "铜矿", "星核"]

@onready var model: Sector = $Sector
@onready var camera: Camera3D = $Camera3D
@onready var cursor: MeshInstance3D = $Cursor
@onready var status: Label = $Guide/Status
@onready var _initial := model.initial_layers

var _sphere: Sector
var _material := Sector.Block.GRASS
var _button := MOUSE_BUTTON_NONE
var _pressed_at := Vector2.ZERO
var _dragging := false
var _core_only := false
var _yaw := 1.18
var _pitch := 0.63
var _zoom := 1.0
var _span: float
var _focus: Vector3

func _ready() -> void:
	get_viewport().size_changed.connect(_orbit)
	_frame()

func _frame() -> void:
	_span = model.grid.radius_at(model.layer_count())
	_focus = Vector3.ZERO if model.full_sphere else Vector3.BACK * (0.60 * _span)
	_zoom = 1.0
	_orbit()

func _orbit() -> void:
	var size := get_viewport().get_visible_rect().size
	var direction := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch))
	camera.position = _focus + direction * (_span * 4.0)
	camera.look_at(_focus)
	camera.far = _span * 10.0
	var diameter := _span * (2.55 if model.full_sphere else 2.12)
	camera.size = diameter * _zoom * maxf(1.0, size.y / maxf(size.x, 1.0))
	_hover(get_viewport().get_mouse_position())

func _hit(pos: Vector2) -> Dictionary:
	return model.pick(camera.project_ray_origin(pos), camera.project_ray_normal(pos))

func _address(cell: Vector4i) -> String:
	var layer := "星核" if cell.w == -1 else "L%d" % (cell.w + 1)
	var n := model.grid.resolution(cell.w)
	return "%s   %s   %d×%d  (%d, %d)" % [Grid.LABELS[cell.x], layer, n, n, cell.y, cell.z]

func _hover(pos: Vector2) -> void:
	cursor.hide()
	var mode := "整球" if model.full_sphere else "方锥"
	status.text = "%s    ·    搭建 %s" % [mode, NAMES[_material]]
	if _core_only:
		status.text = "星核    ·    松开 C 返回"
		return
	if model.visible_layers >= 0:
		status.text += "    ·    剖视到第 %d 层" % model.visible_layers
	if _dragging:
		return
	var hit := _hit(pos)
	if hit.is_empty():
		return
	var cell: Vector4i = hit.cell
	status.text += "       |       %s    %s" % [_address(cell), NAMES[model.block_at(cell)]]
	if cell.w < 0 and hit.side != Grid.OUT:
		return
	var target: Vector4i = hit.adjacent
	var allowed := model.grid.valid(target) and model.block_at(target) == Sector.Block.AIR
	if allowed and (model.visible_layers < 0 or target.w < model.visible_layers):
		status.text += "      →      " + _address(target)
	else:
		target = Grid.INVALID
	_outline(cell, hit.side, target)

# 金色为命中面，青色为跨层搭建时的目标格。两者不一定对齐。
func _ring(mesh: ImmediateMesh, cell: Vector4i, side: int, color: Color) -> void:
	var path := PackedVector3Array()
	if side >= Grid.OUT:
		for edge in 4:
			path.append_array(model.grid.edge(cell, edge, side == Grid.OUT))
	else:
		path = model.grid.edge(cell, side, false)
		var upper := model.grid.edge(cell, side, true)
		upper.reverse()
		path.append_array(upper)
	var center := Vector3.ZERO
	for point in path:
		center += point
	center /= path.size()
	mesh.surface_set_color(color)
	for i in path.size():
		var a := path[i]
		var b := path[(i + 1) % path.size()]
		if a == b:
			continue
		var c := b.lerp(center, 0.072)
		var d := a.lerp(center, 0.072)
		for p: Vector3 in [a, b, c, a, c, d]:
			mesh.surface_add_vertex(p)

func _outline(cell: Vector4i, side: int, target: Vector4i) -> void:
	var outline := ImmediateMesh.new()
	outline.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_ring(outline, cell, side, Color("ffe47c"))
	if target != Grid.INVALID and side >= Grid.OUT:
		_ring(outline, target, side, Color("62fff2"))
	outline.surface_end()
	cursor.mesh = outline
	cursor.show()

func _edit(pos: Vector2, button: MouseButton) -> void:
	if _core_only:
		return
	var hit := _hit(pos)
	if hit.is_empty():
		return
	if button == MOUSE_BUTTON_LEFT:
		model.place(hit, _material)
	elif button == MOUSE_BUTTON_RIGHT:
		model.dig(hit.cell)

func _switch() -> void:
	if not _sphere:
		_sphere = SPHERE.instantiate()
		_sphere.core_radius = model.core_radius
		_sphere.cell_size = model.cell_size
		_sphere.initial_layers = _initial
		add_child(_sphere)
	model.hide()
	model = $Sector if model == _sphere else _sphere
	model.show()
	_frame()

func _key(event: InputEventKey) -> void:
	if event.keycode == KEY_C:
		_core_only = event.pressed
		model.get_node("Layers").visible = not _core_only
		_button = MOUSE_BUTTON_NONE
		_dragging = false
	elif not event.pressed or _core_only:
		return
	elif event.keycode == KEY_TAB:
		_switch()
	elif event.keycode == KEY_F:
		_frame()
	elif event.keycode in [KEY_0, KEY_R]:
		model.visible_layers = -1
		model.initial_layers = 0 if event.keycode == KEY_0 else _initial
		_frame()
	elif event.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
		var count := model.layer_count()
		var shown := count if model.visible_layers < 0 else model.visible_layers
		shown += 1 if event.keycode == KEY_PAGEUP else -1
		model.visible_layers = -1 if shown >= count else maxi(0, shown)
	elif event.keycode >= KEY_1 and event.keycode <= KEY_4:
		_material = event.keycode - KEY_1 + 1
	_hover(get_viewport().get_mouse_position())

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and is_node_ready():
		_button = MOUSE_BUTTON_NONE
		_dragging = false
		_core_only = false
		model.get_node("Layers").show()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and not event.echo:
		_key(event)
	elif event is InputEventMouseMotion:
		if _button != MOUSE_BUTTON_NONE and event.position.distance_to(_pressed_at) > 4.0:
			_dragging = true
		if _dragging:
			_yaw -= event.relative.x * 0.009
			_pitch = clampf(_pitch + event.relative.y * 0.009, -1.56, 1.56)
			_orbit()
		else:
			_hover(event.position)
	elif event is InputEventMouseButton:
		var button: MouseButton = event.button_index
		if button in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
			_zoom = clampf(_zoom * (0.87 if button == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.87), 0.16, 3.0)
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
