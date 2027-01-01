## F6 独立实验场。参数在运行时读取，编辑器里不执行生成循环。
extends Node3D

const Layout = preload("grid.gd")
const World = preload("world.gd")
const Stream = preload("stream.gd")
const Pilot = preload("pilot.gd")
const Globe = preload("globe.gd")
const Section = preload("section.gd")
const MATERIALS := ["空气", "草地", "土层", "岩石", "铜矿", "星核"]
enum Mode { WALK, ORBIT, SECTION }

@export_group("Planet")
@export_range(2.0, 4000.0, 1.0, "suffix:m") var core_radius := 100.0
@export_range(1, 1024) var total_layers := 384
## 地表是边界。默认地下 k=0..255，地上 k=256..383。
@export_range(1, 1024) var surface_layers := 256
@export_range(0.5, 4.0, 0.1, "suffix:m") var cell_size := 1.0
## 约束中心截面弧长。面角附近有额外的投影畸变。
@export_range(0.05, 0.30, 0.01) var tolerance := 0.10
@export var terrain_seed := 1701
## 设 0 恢复严格平整的 256 层地表。
@export_range(0, 10) var relief := 5
@export var spawn_direction := Vector3.UP
@export_enum("第一人称", "整球", "分层剖面") var start_view := 0

@onready var terrain: Stream = $Terrain
@onready var pilot: Pilot = $Pilot
@onready var globe: Globe = $Globe
@onready var orbit: Camera3D = $Orbit
@onready var section: Section = $HUD/Section
@onready var sky: ShaderMaterial = $Backdrop/Space.material
@onready var env: Environment = $WorldEnvironment.environment
@onready var info: Label = $HUD/Info
@onready var stats: Label = $HUD/Stats
@onready var help: Label = $HUD/Help

var grid: Layout
var world: World
var mode := Mode.WALK
var previous := Mode.WALK
var _material := 1
var _click := MOUSE_BUTTON_NONE
var _aim := {}
var _elapsed := 0.0
var _landed := false
var _captured := false

func _create_world() -> World:
	return World.new(grid, terrain_seed, relief)

func _ready() -> void:
	grid = Layout.new(core_radius, cell_size, total_layers, surface_layers, tolerance)
	world = _create_world()
	terrain.setup(world)
	section.grid = grid
	env.fog_depth_begin = 0.55 * grid.pitch * terrain.view_cells
	env.fog_depth_end = grid.pitch * terrain.view_cells
	$Sun.directional_shadow_max_distance = env.fog_depth_end
	get_viewport().size_changed.connect(_resize)
	print("Adaptive Planet | R=%.1f / %.1f / %.1f m | %d cells | %d nominal solid" % [
		grid.core_radius, grid.radius_at(grid.surface), grid.radius_at(grid.total),
		grid.capacity, grid.nominal_solid])
	for b in grid.bands:
		print("  k=%d..%d  N=%d  depth=%d%s" % [b.first, b.end - 1, b.n, b.end - b.first,
			"" if b.in_range else "  (small-core fallback)"])
	_view(clampi(start_view, Mode.WALK, Mode.SECTION))

func _exit_tree() -> void:
	if _captured:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and is_node_ready():
		_capture(false)

func _resize() -> void:
	if mode == Mode.ORBIT:
		globe.frame(orbit)
	elif mode == Mode.SECTION:
		section.fit()

func _capture(active: bool) -> void:
	_captured = active
	_click = MOUSE_BUTTON_NONE
	pilot.jump = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if active else Input.MOUSE_MODE_VISIBLE
	$HUD/Reticle.visible = active
	_aim.clear()

func land(direction: Vector3) -> void:
	var cell := grid.cell_in_direction(Vector3.UP if direction.is_zero_approx() else direction, grid.surface - 1)
	var up := grid.center_direction(cell)
	var h := world.height(cell)
	for c: Vector4i in world.changes:
		if c.w >= h and world.changes[c] != World.Block.AIR and grid.cell_in_direction(up, c.w) == c:
			h = c.w + 1
	pilot.spawn(up, grid.radius_at(h))
	terrain.follow(pilot.position, true)
	_landed = true

func _view(next: int) -> void:
	if next == Mode.SECTION:
		previous = mode
	mode = next
	terrain.visible = mode == Mode.WALK
	globe.visible = mode == Mode.ORBIT
	section.visible = mode == Mode.SECTION
	env.fog_enabled = mode == Mode.WALK
	sky.set_shader_parameter("on_surface", mode == Mode.WALK)
	_capture(mode == Mode.WALK)
	match mode:
		Mode.WALK:
			if not _landed:
				land(spawn_direction)
			pilot.eyes.make_current()
			help.text = "WASD 移动   Shift 跑   空格 跳   左建右挖   1–4 材料   R 复位   G 整球   Tab 剖面   F3 统计   Esc 释放"
		Mode.ORBIT:
			if not globe.mesh:
				globe.build(world)
			orbit.make_current()
			globe.frame(orbit)
			help.text = "左键拖动旋转   滚轮缩放   右键选点降落   F 取景   G 返回地面   Tab 剖面"
		Mode.SECTION:
			section.fit()
			help.text = "移动鼠标读层   滚轮放大   左键拖动   F 取景   Tab 返回   ·   绿线 地表   暗区 建造空间   金线 观察层"
	_hud()

func _process(delta: float) -> void:
	if mode == Mode.WALK:
		terrain.pump()
	_elapsed += delta
	if _elapsed >= 0.12:
		_elapsed = 0
		_hud()

func _hud() -> void:
	var k := grid.surface - 1
	if mode == Mode.SECTION:
		k = section.selected
	elif mode == Mode.WALK:
		var foot := pilot.position.length() - pilot.height()
		k = clampi(roundi((foot - grid.core_radius) / grid.pitch) - 1, 0, grid.total - 1)
	var b := grid.bands[grid.band_at(k)]
	var line := "k %d–%d   ·   %d 层对齐   ·   %d × %d" % [b.first, b.end - 1, b.end - b.first, b.n, b.n]
	if mode == Mode.SECTION:
		info.text = "方锥剖面   /   %d 个区间   ·   %d 层     %s\n第 %d 格 (k=%d)    R %.1f m    内弧 %.3f m    ×%.1f" % [
			grid.bands.size(), grid.total, line, k + 1, k, grid.radius_at(k),
			Layout.ANGLE * grid.radius_at(k) / b.n, section.zoom]
	elif mode == Mode.ORBIT:
		info.text = "整球远景   /   %d 个方锥   ·   %d 层   ·   %d 个区间\n星核 %.1f m     地表 %.1f m     建造上限 %.1f m     ·     采样地形，不含挖建" % [
			grid.face_count, grid.total, grid.bands.size(), grid.core_radius, grid.radius_at(grid.surface), grid.radius_at(grid.total)]
	else:
		var state := "着地" if pilot.is_on_floor() else "腾空"
		if not terrain.can_move():
			state = "加载落点"
		elif not _captured:
			state = "单击继续"
		var target := ""
		if not _aim.is_empty():
			var c: Vector4i = _aim.cell
			target = "   ·   %s %s  (%d, %d, %d)" % [Layout.LABELS[c.x], MATERIALS[world.block_at(c)], c.y, c.z, c.w]
		info.text = "%s   /   R %.1f m     %s\n搭建 %s%s" % [state, pilot.position.length() - pilot.height(), line, MATERIALS[_material], target]
	stats.text = "%d FPS    ·    静态内存 %.1f MiB\n缓存 %d / %d    待建 %d\n%d 三角面    最慢片 %.1f ms" % [
		Engine.get_frames_per_second(), OS.get_static_memory_usage() / 1048576.0,
		terrain.resident.size(), Stream.LIMIT, terrain.pending.size(), terrain.triangles, terrain.peak_tile_us / 1000.0]

func _physics_process(delta: float) -> void:
	if mode != Mode.WALK:
		return
	terrain.follow(pilot.position)
	if terrain.can_move():
		pilot.advance(delta, _captured)
	if pilot.position.length() < grid.core_radius - 1.0:
		land(spawn_direction)
	var eyes := pilot.eyes
	sky.set_shader_parameter("view_axes", eyes.global_basis)
	sky.set_shader_parameter("radial_up", pilot.up_direction)
	sky.set_shader_parameter("view_scale", tan(deg_to_rad(eyes.fov) * 0.5))
	if not _captured:
		return
	var origin := to_local(eyes.global_position)
	var ray := global_basis.inverse() * (-eyes.global_basis.z)
	_aim = _pick(origin, ray)
	if _click != MOUSE_BUTTON_NONE and not _aim.is_empty():
		_use_target(_aim, _click)
	_click = MOUSE_BUTTON_NONE
	$HUD/Reticle.modulate = Color("ffe6a1") if not _aim.is_empty() else Color.WHITE

func _pick(origin: Vector3, ray: Vector3) -> Dictionary:
	return terrain.pick(origin, ray, pilot.reach)

func _use_target(hit: Dictionary, button: MouseButton) -> void:
	var adjacent: Vector4i = hit.adjacent
	if button == MOUSE_BUTTON_RIGHT:
		terrain.change(hit.cell, World.Block.AIR)
	elif grid.valid(adjacent) and adjacent.w >= 0 and world.block_at(adjacent) == World.Block.AIR and not pilot.overlaps(grid, adjacent):
		terrain.change(adjacent, _material)

func _key(code: Key) -> void:
	match code:
		KEY_TAB:
			_view(previous if mode == Mode.SECTION else Mode.SECTION)
		KEY_G:
			_view(Mode.ORBIT if mode == Mode.WALK else Mode.WALK)
		KEY_F3:
			stats.visible = not stats.visible
		KEY_F:
			globe.zoom = 1.0
			_resize()
		KEY_R:
			if mode == Mode.WALK:
				land(spawn_direction)
		KEY_ESCAPE:
			_capture(false)
		KEY_SPACE:
			if mode == Mode.WALK and _captured:
				pilot.jump = true
		KEY_1, KEY_2, KEY_3, KEY_4:
			_material = code - KEY_1 + 1

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		_key(event.keycode)
	elif event is InputEventMouseMotion:
		var dragging: bool = (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
		if mode == Mode.SECTION:
			if dragging:
				section.drag(event.relative)
			section.inspect(event.position)
		elif mode == Mode.ORBIT and dragging:
			globe.drag(event.relative)
			globe.frame(orbit)
		elif mode == Mode.WALK and _captured:
			pilot.look(event.screen_relative)
	elif event is InputEventMouseButton and event.pressed:
		var button: MouseButton = event.button_index
		if mode == Mode.WALK and button in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			if _captured:
				_click = button
			else:
				_capture(true)
		elif mode == Mode.ORBIT and button == MOUSE_BUTTON_RIGHT:
			# 正交相机用球面近侧交点确定落地方向；落地高度重新查真实列。
			var p := to_local(orbit.project_ray_origin(event.position))
			var ray := -orbit.basis.z
			var offset := p.slide(ray)
			if offset.length() <= globe.radius:
				land(offset - ray * sqrt(maxf(0.0, globe.radius ** 2 - offset.length_squared())))
				_view(Mode.WALK)
		elif button in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var factor := 1.3 if button == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.3
			if mode == Mode.SECTION:
				section.magnify(event.position, factor)
			elif mode == Mode.ORBIT:
				globe.zoom = clampf(globe.zoom / factor, 0.25, 2.0)
				globe.frame(orbit)
