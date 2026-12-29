extends Node3D
const Sim = preload("res://farm/simulation.gd")
const Field = preload("res://farm/field.gd")
const Hud = preload("res://farm/hud.gd")
const Geo = preload("res://farm/geometry.gd")
const HOME = Vector3(0, 0, 0.1)
const ANGLE = 0.325
const RANGE = 4.5
const DEVICE_TIPS = ["喷灌器  ·  45 金币  ·  自动浇水 3×3", "收割机  ·  105 金币  ·  收割补种 5×5"]

@export var persistent := true
@onready var fields: Field = $Fields
@onready var view: Camera3D = $View
@onready var player: CharacterBody3D = $Player
@onready var eyes: Camera3D = $Player/Eyes
var sim := Sim.new()
var hud := Hud.new()
var focus := HOME
var heading := ANGLE
var zoom := 18.5
var stroke := ""
var last := -1
var timer := 0.0
var notes := {}
var ready_for_save := false
var walk_mode := false

func _ready() -> void:
	get_viewport().msaa_3d = Viewport.MSAA_4X
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		$Sun.light_energy = 0.87
		$WorldEnvironment.environment.ambient_light_energy = 0.52
	if persistent:
		sim.read_save()
	fields.setup(sim)
	hud.sim = sim
	$Overlay.add_child(hud)
	_camera()
	_sounds()
	sim.sold.connect(func(_kind: int, _price: int): _play(740))
	sim.award.connect(func(_text: String): _play(988))
	ready_for_save = true

func _save() -> void:
	if ready_for_save and persistent and sim.dirty and not sim.save():
		hud.notify("存档写入失败，请检查可用空间")

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_save()
		stroke = ""

func _exit_tree() -> void:
	_save()
	if walk_mode:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _camera() -> void:
	var aspect := get_viewport().get_visible_rect().size.aspect()
	view.size = maxf(1.0, 1.48 / aspect) * zoom
	view.position = focus + Vector3(sin(heading), 0.97, cos(heading)).normalized() * 36.0
	view.look_at(focus)

func _panel(id: String) -> void:
	stroke = ""
	hud.panel = id
	$Fields.set_process(id.is_empty())
	$Valley.set_process(id.is_empty())
	hud.message_time = 0
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if walk_mode and id.is_empty() else Input.MOUSE_MODE_VISIBLE
	if not id.is_empty():
		_save()
		fields.highlight(-1, hud.tool)

func toggle_view() -> void:
	walk_mode = not walk_mode
	hud.walking = walk_mode
	if walk_mode:
		eyes.make_current()
	else:
		view.make_current()
	_panel("")

func _ui(id: String) -> void:
	match id:
		"help": _panel("guide")
		"work", "orders": _panel("work")
		"view": toggle_view()
		"close", "resume": _panel("")
		"upgrade":
			if sim.upgrade():
				_play(988)
				hud.notify("产线已经升级")
			elif sim.line_level < Sim.UPGRADE.size():
				hud.notify("还差 %d 枚金币" % (Sim.UPGRADE[sim.line_level] - sim.cash))
		"expand":
			if sim.expand():
				_play(988)
				_panel("")
				hud.notify("南田已开放，新增 16 格农田")
			elif not sim.expanded:
				hud.notify("还差 %d 枚金币" % (Sim.EXPAND - sim.cash))
		_:
			if id.is_valid_int():
				hud.tool = int(id)
				_play(440)

func _keys(key: Key) -> void:
	stroke = ""
	match key:
		KEY_ESCAPE, KEY_F1:
			_panel("guide" if hud.panel.is_empty() else "")
		KEY_B:
			_panel("work" if hud.panel.is_empty() else "")
		KEY_TAB:
			if hud.panel.is_empty():
				toggle_view()
		KEY_SPACE:
			if not walk_mode and hud.panel.is_empty():
				focus = HOME
				zoom = 18.5
				heading = ANGLE
				_camera()
		_:
			if key >= KEY_1 and key <= KEY_6 and hud.panel.is_empty():
				_ui(str(key - KEY_1))

func _input(event: InputEvent) -> void:
	if not is_node_ready():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_S and event.is_command_or_control_pressed() and persistent:
			hud.notify("进度已保存" if sim.save() else "无法写入存档，请检查可用空间")
			get_viewport().set_input_as_handled()
			return
		_keys(event.keycode)
	elif event is InputEventMouseMotion and hud.panel.is_empty():
		if walk_mode:
			player.rotation.y -= event.relative.x * 0.0026
			eyes.rotation.x = clampf(eyes.rotation.x - event.relative.y * 0.0026, -1.53, 1.28)
		if stroke != "":
			_stroke(get_target(event.position))
	elif event is InputEventMouseButton:
		if not event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				stroke = ""
			return
		var id := "" if walk_mode and hud.panel.is_empty() else hud.hit(event.position)
		if not id.is_empty():
			if event.button_index == MOUSE_BUTTON_LEFT:
				_ui(id)
			return
		var i := get_target(event.position)
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				var step := -1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1
				if walk_mode:
					hud.tool = posmod(hud.tool + step, 6)
				else:
					_zoom_at(event.position, step)
			MOUSE_BUTTON_LEFT:
				last = -1
				if i >= 0:
					stroke = sim.action(i, hud.tool)
					if stroke == "expand":
						_panel("work")
					else:
						_stroke(i)
				elif _over_factory(event.position):
					_panel("work")
			MOUSE_BUTTON_RIGHT:
				stroke = ""
				if sim.reclaim(i):
					_play(440)
					hud.notify("设备已回收，金币全额返还")
				else:
					hud.tool = 0

func _zoom_at(pos: Vector2, step: int) -> void:
	var old := _ground_point(pos)
	zoom = clampf(zoom + step * 1.5, 6.5, 28.0)
	_camera()
	var target := _ground_point(pos)
	if old.is_finite() and target.is_finite():
		focus += old - target
	_limit_pan()
	_camera()

func _limit_pan() -> void:
	focus.x = clampf(focus.x, -11, 11)
	focus.z = clampf(focus.z, -9, 9)

func _ground_point(pos: Vector2) -> Vector3:
	var lens := eyes if walk_mode else view
	if walk_mode:
		pos = get_viewport().get_visible_rect().size * 0.5
	var ray := lens.project_ray_normal(pos)
	if ray.y >= -0.01:
		return Vector3.INF
	var origin := lens.project_ray_origin(pos)
	var point := origin + ray * ((Field.TOP - origin.y) / ray.y)
	if walk_mode and point.distance_to(origin) > RANGE:
		return Vector3.INF
	return point

func get_target(pos: Vector2) -> int:
	if not hud.panel.is_empty() or (not walk_mode and hud.hit(pos) != ""):
		return -1
	var point := _ground_point(pos)
	if not point.is_finite():
		return -1
	return fields.index_at(point)

func _over_factory(pos: Vector2) -> bool:
	var point := _ground_point(pos)
	return point.x >= -4.1 and point.x <= 7.6 and point.z >= -7.9 and point.z <= -4.48

func _stroke(index: int) -> void:
	if index < 0 or index == last or stroke.is_empty():
		return
	last = index
	var overlap := player.position.distance_to(fields.center(index)) < 1.16
	if stroke == "build" and walk_mode and overlap:
		hud.notify("先把人物移出这块田")
		return
	var result := sim.use(index, hud.tool, stroke)
	var color := Color("9bd746")
	match result:
		"plant": _play(330)
		"water":
			color = Color("74edff")
			_play(550)
		"harvest":
			color = Color("ffcb52")
			_play(660)
		"build":
			if overlap:
				# The invisible walker mustn't block construction from the overhead view.
				player.position = Vector3(0, 0.12, 3.28)
				player.velocity = Vector3.ZERO
			_play(440)
			stroke = ""
		"": return
		_:
			if result != "等待作物成熟":
				hud.notify(result)
			return
	_burst(index, color)

func _hint(index: int, over: String) -> String:
	if over.is_valid_int():
		var item := int(over)
		if item >= 4:
			return DEVICE_TIPS[item - 4]
		return "%s   ·   浇水后 %d 秒成熟   ·   %s售价 %d" % [Sim.CROPS[item], Sim.SECONDS[item], Sim.GOODS[item], Sim.VALUE[item] + sim.line_level]
	if over == "orders":
		return "按订单出货可获得额外金币，点击查看工坊"
	if over == "help":
		return "操作指南  ·  Esc 暂停"
	if over == "work" or (index < 0 and _over_factory(get_viewport().get_mouse_position())):
		return "工坊  ·  点击升级产线或开垦南田"
	if index < 0:
		if hud.tool >= 4:
			return DEVICE_TIPS[hud.tool - 4]
		if sim.harvested < 3:
			return "左键收获成熟作物，工坊会自动加工出售"
		if walk_mode:
			return "对准脚下的田地点击  ·  Tab 返回俯瞰"
		return "拖动批量种植、浇水或收获  ·  滚轮缩放  ·  Q / E 旋转"
	var p: Dictionary = sim.plots[index]
	match sim.action(index, hud.tool):
		"expand": return "南田待开垦   ·   点击查看工坊"
		"device": return "%s   ·   右键回收，返还 %d 金币" % [Hud.TOOLS[p.kind], Sim.COST[p.kind]]
		"plant": return "左键播种%s   ·   %s" % [Hud.TOOLS[hud.tool], "已覆盖喷灌" if sim.irrigation[index] else "种下后再点一次浇水"]
		"build": return DEVICE_TIPS[hud.tool - 4]
		"water": return "%s   ·   左键浇水" % Hud.TOOLS[p.kind]
		"harvest":
			if sim.queue.size() == Sim.CAPACITY:
				return "料仓已满，等工坊出货"
			return "%s已成熟   ·   左键收获   →   %s" % [Hud.TOOLS[p.kind], Sim.GOODS[p.kind]]
		"grow":
			var suffix := "自动收割" if sim.robots[index] else "生长中"
			return "%s   ·   %s   ·   还需 %d 秒" % [Hud.TOOLS[p.kind], suffix, ceili((1.0 - p.age) * Sim.SECONDS[p.kind])]
	return ""

func _move_input() -> Vector2:
	if Input.is_key_pressed(KEY_CTRL):
		return Vector2.ZERO
	return Vector2(float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
		float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W))).limit_length()

func _physics_process(delta: float) -> void:
	if not walk_mode or not hud.panel.is_empty():
		return
	var dir := _move_input()
	var movement := player.basis * Vector3(dir.x, 0, dir.y) * 4.65
	player.velocity.x = movement.x
	player.velocity.z = movement.z
	player.velocity.y -= delta * 16
	if player.is_on_floor() and Input.is_key_pressed(KEY_SPACE):
		player.velocity.y = 5.7
	player.move_and_slide()

func _process(delta: float) -> void:
	var mouse := get_viewport().get_mouse_position()
	hud.pointer = Vector2(-1, -1) if walk_mode and hud.panel.is_empty() else mouse
	if not hud.panel.is_empty():
		return
	if not walk_mode:
		var dir := _move_input()
		heading += (float(Input.is_key_pressed(KEY_E)) - float(Input.is_key_pressed(KEY_Q))) * delta * 1.56
		focus += Vector3(dir.x, 0.0, dir.y).rotated(Vector3.UP, heading) * delta * zoom * 0.51
		_limit_pan()
		_camera()
	sim.advance(delta)
	timer += delta
	if timer >= 5.0:
		timer = 0.0
		_save()
	var i := get_target(mouse)
	fields.highlight(i, hud.tool)
	hud.hint = _hint(i, "" if walk_mode else hud.hit(mouse))
	if stroke != "":
		_stroke(i)

func _burst(i: int, tone: Color) -> void:
	var dots := Geo.new()
	for j in 9:
		var p := Vector3(cos(j * 2.4) * 0.34, j * 0.063, sin(j * 2.4) * 0.34)
		dots.lump(p, Vector3.ONE * 0.063, tone, 4)
	var cloud := dots.place(self, "Spark", fields.center(i))
	var tween := create_tween().set_parallel(true)
	tween.tween_property(cloud, "position:y", 1.28, 0.53).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(cloud, "scale", Vector3.ONE * 0.06, 0.53)
	tween.chain().tween_callback(cloud.queue_free)

func _sounds() -> void:
	for frequency in [330, 440, 550, 660, 740, 988]:
		var data := PackedByteArray()
		for n in 4400:
			var t := n / 22050.0
			var wave := sin(TAU * frequency * t) + 0.26 * sin(TAU * frequency * 2 * t)
			var sample := int(9600 * wave * minf(1, n / 56.0) * exp(-27 * t))
			data.append(sample & 255)
			data.append((sample >> 8) & 255)
		var clip := AudioStreamWAV.new()
		clip.format = AudioStreamWAV.FORMAT_16_BITS
		clip.mix_rate = 22050
		clip.data = data
		var sound := AudioStreamPlayer.new()
		sound.stream = clip
		sound.volume_db = -8
		add_child(sound)
		notes[frequency] = sound

func _play(frequency: int) -> void:
	var sound: AudioStreamPlayer = notes[frequency]
	if not sound.playing:
		sound.play()
