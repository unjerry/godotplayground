## F6 试玩台。方锥和完整星球各有自己的数据，切换视图时保留挖建结果。
extends Node3D

const Sector = preload("sector.gd")
const Grid = preload("grid.gd")
const Walker = preload("walker.gd")
const SLICE = preload("sector.tscn")
const SPHERE = preload("planet.tscn")
const NAMES := ["空气", "草地", "土层", "岩石", "铜矿", "星核"]

@export var start_on_surface := false
@export_group("Orbit")
@export_range(-180.0, 180.0, 0.1, "radians_as_degrees") var initial_yaw := 1.18
@export_range(-89.0, 89.0, 0.1, "radians_as_degrees") var initial_pitch := 0.63
@export_range(0.16, 3.0, 0.01) var initial_zoom := 1.0
@export_range(0.05, 2.0, 0.01, "suffix:°/px") var orbit_sensitivity := 0.52
@export_range(0.01, 0.5, 0.01) var zoom_step := 0.13

@onready var model: Sector = $Sector
@onready var camera: Camera3D = $Camera3D
@onready var walker: Walker = $Walker
@onready var cursor: MeshInstance3D = $Cursor
@onready var status: Label = $Guide/Status
@onready var controls: Label = $Guide/Controls
@onready var _orbit_help := controls.text
@onready var _sky: ShaderMaterial = $Backdrop/Space.material
@onready var _initial := model.initial_layers

var _other: Sector
var _other_had_collision := false
var _walking := false
var _edit_button := MOUSE_BUTTON_NONE
var _last_cell := Grid.INVALID
var _last_side := -1
var _last_target := Grid.INVALID
var _material := Sector.Block.GRASS
var _button := MOUSE_BUTTON_NONE
var _pressed_at := Vector2.ZERO
var _dragging := false
var _core_only := false
@onready var _yaw := initial_yaw
@onready var _pitch := initial_pitch
var _zoom: float
var _span: float

func _ready() -> void:
	get_viewport().size_changed.connect(_orbit)
	if start_on_surface:
		_walk(true)
	else:
		_frame()

func _frame() -> void:
	_span = model.grid.radius_at(model.layer_count())
	_zoom = initial_zoom
	_orbit()

func _orbit() -> void:
	if _walking:
		return
	var size := get_viewport().get_visible_rect().size
	var span := model.core_radius if _core_only else _span
	var focus := Vector3.ZERO if model.full_sphere else Vector3.BACK * (0.60 * span)
	var direction := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch))
	camera.global_position = model.to_global(focus + direction * (span * 4.0))
	camera.look_at(model.to_global(focus), model.global_basis.y)
	camera.far = span * 10.0
	var diameter := span * (2.55 if model.full_sphere else 2.12)
	var zoom := 1.0 if _core_only else _zoom
	camera.size = diameter * zoom * maxf(1.0, size.y / maxf(size.x, 1.0))
	_hover(get_viewport().get_mouse_position())

func _hit(pos: Vector2) -> Dictionary:
	return model.pick(camera.project_ray_origin(pos), camera.project_ray_normal(pos))

func _address(cell: Vector4i) -> String:
	var layer := "星核" if cell.w == -1 else "区间 %d · L%d" % [model.grid.band_at(cell.w) + 1, cell.w + 1]
	var n := model.grid.resolution(cell.w)
	return "%s   %s   %d×%d  (%d, %d)" % [Grid.LABELS[cell.x], layer, n, n, cell.y, cell.z]

func _hover(pos: Vector2) -> void:
	cursor.hide()
	var mode := "整球" if model.full_sphere else "方锥"
	var title := "%s    ·    搭建 %s" % [mode, NAMES[_material]]
	if _core_only:
		status.text = "星核    ·    松开 C 返回"
		return
	if model.visible_layers >= 0:
		title += "    ·    剖视到第 %d 层" % model.visible_layers
	_show_hit({} if _dragging else _hit(pos), title)

func _show_hit(hit: Dictionary, title: String) -> void:
	if hit.is_empty():
		cursor.hide()
		status.text = title
		return
	var cell: Vector4i = hit.cell
	title += "       |       %s    %s" % [_address(cell), NAMES[model.block_at(cell)]]
	if cell.w < 0 and hit.side != Grid.OUT:
		cursor.hide()
		status.text = title
		return
	var target: Vector4i = hit.adjacent
	var allowed := model.grid.valid(target) and model.block_at(target) == Sector.Block.AIR
	if _walking and allowed and walker.would_overlap(target):
		allowed = false
	if allowed and (model.visible_layers < 0 or target.w < model.visible_layers):
		if not _walking:
			title += "      →      " + _address(target)
	else:
		target = Grid.INVALID
	status.text = title
	if cursor.visible and cell == _last_cell and hit.side == _last_side and target == _last_target:
		return
	_last_cell = cell
	_last_side = hit.side
	_last_target = target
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
	cursor.global_transform = model.global_transform
	var outline := ImmediateMesh.new()
	outline.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_ring(outline, cell, side, Color("ffe47c"))
	if target != Grid.INVALID and side >= Grid.OUT:
		# 站在地表时画新块的落脚范围，避免外沿与视线齐平、悬在天上。
		var target_side := side
		if _walking:
			target_side = Grid.INWARD if side == Grid.OUT else Grid.OUT
		if not _walking or model.grid.resolution(cell.w) != model.grid.resolution(target.w):
			_ring(outline, target, target_side, Color("62fff2"))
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
	if not _other:
		_other = SLICE.instantiate() if model.full_sphere else SPHERE.instantiate()
		_other.core_radius = model.core_radius
		_other.cell_size = model.cell_size
		_other.band_width = model.band_width
		_other.layers_per_band = model.layers_per_band
		_other.initial_layers = _initial
		_other.transform = model.transform
		if model.terrain_material:
			_other.terrain_material = model.terrain_material.duplicate()
		add_child(_other)
	var previous := model
	# hide() 不会停用物理体。隐藏的方锥不能在整球的洞里留下地板。
	var restore_collision := _other_had_collision
	_other_had_collision = model.collision_enabled
	model.collision_enabled = false
	model.hide()
	model = _other
	_other = previous
	model.collision_enabled = restore_collision
	model.show()
	_frame()

func _walk(enabled: bool) -> void:
	_button = MOUSE_BUTTON_NONE
	_edit_button = MOUSE_BUTTON_NONE
	_dragging = false
	_core_only = false
	model.get_node("Layers").show()
	cursor.hide()
	_walking = enabled
	$Guide/Reticle.visible = enabled
	_sky.set_shader_parameter("on_surface", enabled)
	if enabled:
		if not model.full_sphere:
			_switch()
		walker.land_on(model)
		controls.text = "WASD 移动    Shift 跑    空格跳    左建右挖    1–4 换材料    R 重新降落    G 俯瞰    Esc 释放鼠标"
	else:
		walker.leave()
		camera.make_current()
		controls.text = _orbit_help
		_frame()

func _physics_process(_delta: float) -> void:
	if not _walking:
		return
	var eye := walker.camera
	_sky.set_shader_parameter("view_axes", eye.global_basis)
	_sky.set_shader_parameter("radial_up", walker.up_direction)
	_sky.set_shader_parameter("view_scale", tan(deg_to_rad(eye.fov) * 0.5))
	if not walker.captured:
		status.text = "单击继续行走    ·    G 返回俯瞰"
		cursor.hide()
		return
	var hit := walker.aim()
	if _edit_button != MOUSE_BUTTON_NONE and not hit.is_empty():
		if _edit_button == MOUSE_BUTTON_RIGHT:
			model.dig(hit.cell)
		elif model.grid.valid(hit.adjacent) and not walker.would_overlap(hit.adjacent):
			model.place(hit, _material)
		hit = walker.aim()
	_edit_button = MOUSE_BUTTON_NONE
	var state := "着地" if walker.is_on_floor() else "腾空"
	var radius := walker.global_position.distance_to(model.global_position) - walker.half_height()
	var title := "%s   ·   脚下半径 %.1f m   ·   搭建 %s" % [state, radius, NAMES[_material]]
	_show_hit(hit, title)

func _walk_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				_edit_button = MOUSE_BUTTON_NONE
				walker.capture(false)
			KEY_R:
				walker.respawn()
			KEY_SPACE:
				walker.request_jump()
			KEY_1, KEY_2, KEY_3, KEY_4:
				_material = event.keycode - KEY_1 + 1
	elif event is InputEventMouseMotion and walker.captured:
		walker.look(event.screen_relative)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			if walker.captured:
				_edit_button = event.button_index
			else:
				walker.capture(true)

func _key(event: InputEventKey) -> void:
	if event.keycode == KEY_C:
		_core_only = event.pressed
		model.get_node("Layers").visible = not _core_only
		_button = MOUSE_BUTTON_NONE
		_dragging = false
		_orbit()
		return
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
		if _walking:
			_edit_button = MOUSE_BUTTON_NONE
			walker.capture(false)
		_button = MOUSE_BUTTON_NONE
		_dragging = false
		_core_only = false
		model.get_node("Layers").show()
		_orbit()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_G:
		_walk(not _walking)
		return
	if _walking:
		_walk_input(event)
		return
	if event is InputEventKey and not event.echo:
		_key(event)
	elif event is InputEventMouseMotion:
		if _button != MOUSE_BUTTON_NONE and event.position.distance_to(_pressed_at) > 4.0:
			_dragging = true
		if _dragging:
			_yaw -= event.relative.x * deg_to_rad(orbit_sensitivity)
			_pitch = clampf(_pitch + event.relative.y * deg_to_rad(orbit_sensitivity), -1.56, 1.56)
			_orbit()
		else:
			_hover(event.position)
	elif event is InputEventMouseButton:
		var button: MouseButton = event.button_index
		if button in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
			var factor := 1.0 - zoom_step
			_zoom = clampf(_zoom * (factor if button == MOUSE_BUTTON_WHEEL_UP else 1.0 / factor), 0.16, 3.0)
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
