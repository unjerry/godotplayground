## Mouse and number keys share the same actions. Text stays in screen space
## and uses the platform's CJK font, including on a portable Windows install.
extends Control
const Sim = preload("res://farm/simulation.gd")
const DARK = Color("183d37")
const INK = Color("214238")
const TEXT = Color("fffae9")
const HONEY = Color("ffca52")
const MINT = Color("afefbe")
const PAPER = Color("fff7de")
const SEA = Color("317667")
const TOOLS = ["土豆", "西红柿", "小麦", "水稻", "喷灌器", "收割机"]

var sim: Sim
var tool := 0
var walking := false
var panel := ""
var message := ""
var message_time := 0.0
var font := SystemFont.new()
var heavy := SystemFont.new()
var pointer := Vector2(-1, -1)
var bounds := {}
var work_rect := Rect2()
var hint := ""
var income := ""
var income_time := 0.0
var head := Vector2.ZERO

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for f: SystemFont in [font, heavy]:
		f.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "WenQuanYi Zen Hei", "SimHei", "Arial"])
	heavy.font_weight = 700
	sim.sold.connect(_income)
	sim.award.connect(notify)
	_layout()

func _layout() -> void:
	bounds.clear()
	head = Vector2(size.x * 0.5, size.y - 98)
	for i in 6:
		bounds[str(i)] = Rect2(head.x - 237 + i * 77 + (12 if i > 3 else 0), head.y + 6, 70, 71)
	bounds["work"] = Rect2(size.x - 186, size.y - 78, 165, 56)
	bounds["view"] = Rect2(21, size.y - 77, 146, 55)
	bounds["help"] = Rect2(size.x - 65, 20, 44, 44)
	bounds["orders"] = Rect2(size.x - 322, 20, 248, 72)
	bounds["info"] = Rect2(20, 20, 244, 60)
	work_rect = Rect2((size.x - 542) * 0.5, (size.y - 438) * 0.5, 542, 438)
	if not panel.is_empty():
		var p := work_rect.position
		bounds["close"] = Rect2(p + Vector2(482, 16), Vector2(44, 44))
		if panel == "work":
			bounds["upgrade"] = Rect2(p + Vector2(28, 309), Vector2(237, 61))
			bounds["expand"] = Rect2(p + Vector2(277, 309), Vector2(237, 61))
		else:
			bounds["resume"] = Rect2(p + Vector2(166, 362), Vector2(210, 50))

func hit(pos: Vector2) -> String:
	_layout()
	for id: String in bounds:
		if panel != "" and not id in ["close", "upgrade", "expand", "resume"]:
			continue
		if bounds[id].has_point(pos):
			return id
	if not panel.is_empty() or Rect2(head.x - 247, head.y - 3, 494, 90).has_point(pos):
		return "info"
	return ""

func _income(kind: int, coins: int) -> void:
	income = "%s  +%d" % [Sim.GOODS[kind], coins]
	income_time = 1.65

func notify(text: String) -> void:
	message = text
	message_time = 2.3

func _process(delta: float) -> void:
	message_time = maxf(0, message_time - delta)
	income_time = maxf(0, income_time - delta)
	queue_redraw()

func _panel(r: Rect2, bg: Color, radius := 14, shadow := true, outline := Color.TRANSPARENT) -> void:
	var shape := StyleBoxFlat.new()
	shape.bg_color = bg
	shape.set_corner_radius_all(radius)
	if outline.a > 0.0:
		shape.set_border_width_all(2)
		shape.border_color = outline
	if shadow:
		shape.shadow_size = 4
		shape.shadow_offset = Vector2(0, 3)
		shape.shadow_color = Color(0.055, 0.103, 0.066, 0.32)
	draw_style_box(shape, r)

func _label(pos: Vector2, text: String, height := 16, ink := TEXT, bold := false, centered := false) -> void:
	var f := heavy if bold else font
	var width := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, height).x
	if centered:
		pos.x -= width * 0.5
	pos.y += (f.get_ascent(height) - f.get_descent(height)) * 0.5
	draw_string(f, pos.round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, height, ink)

func _center(pos: Vector2, text: String, height := 16, ink := TEXT, bold := true) -> void:
	_label(pos, text, height, ink, bold, true)

func _stroke(a: Vector2, b: Vector2, color: Color, width := 2.0) -> void:
	draw_line(a, b, color, width, true)

func _circle(at: Vector2, r: float, color: Color) -> void:
	draw_circle(at, r, color, true, -1, true)

func _coin(at: Vector2, scale_factor := 1.0) -> void:
	_circle(at, 11 * scale_factor, Color("c47729"))
	_circle(at - Vector2(0, 1.4) * scale_factor, 10.2 * scale_factor, HONEY)
	_circle(at - Vector2(0, 1.4) * scale_factor, 7.7 * scale_factor, Color("f5a733"))
	var v := Vector2(0, 5) * scale_factor
	draw_colored_polygon([at - v, at + v.orthogonal() * 0.69, at + v, at - v.orthogonal() * 0.69], PAPER)

func _icon(at: Vector2, kind: int) -> void:
	var green := Color("327f45")
	var brown := Color("a86130")
	match kind:
		0:
			for j in 2:
				var p := at + Vector2(12*j - 6, j*6 - 1)
				_circle(p, 11.6, brown)
				_circle(p + Vector2(0,-1), 10, Color("df9545") if j == 0 else Color("f4b65d"))
				_circle(p + Vector2(-3, -4), 2.86, Color("ffdc84"))
				_circle(p + Vector2(4, -1), 1.34, brown)
				_circle(p + Vector2(-2, 4), 1.34, brown)
		1:
			_circle(at + Vector2(0, 2), 14.5, Color("ad3e29"))
			_circle(at, 13.3, Color("f05331"))
			_circle(at + Vector2(-6, -2), 3.8, Color("ff9460"))
			for dx in [-10, 0, 10]:
				_stroke(at + Vector2(0, -9), at + Vector2(dx, -17 if dx == 0 else -6), green, 4)
		2, 3:
			var tone := Color("d98921") if kind == 2 else Color("a29045")
			_stroke(at + Vector2(-8, 15), at + Vector2(6, -11), tone if kind == 2 else green, 2.7)
			for j in 4:
				var k := at + Vector2(3*j - 4, 8 - 6*j)
				var grain := Color("ffbc2c") if kind == 2 else Color("f4df90")
				for dx in [-1, 1]:
					var tip := k + Vector2(dx * 7 + 2, dx * 3 - 6)
					_stroke(k, tip, tone, 6)
					_stroke(k, tip, grain, 3.8)
			if kind == 3:
				_stroke(at + Vector2(-8, 14), at + Vector2(14, 6), green, 3.0)
		4:
			_panel(Rect2(at + Vector2(-11, 8), Vector2(22, 7)), DARK, 3, false)
			_stroke(at + Vector2(0, -3), at + Vector2(0, 8), SEA, 6)
			_panel(Rect2(at + Vector2(-15, -5), Vector2(30, 7)), Color("35a681"), 3, false)
			for j in 5:
				_circle(at + Vector2((j - 2) * 7, -15 + abs(j-2)*3), 2.2, Color("3b9ab8"))
		5:
			_panel(Rect2(at + Vector2(-15, -7), Vector2(30, 20)), Color("f59122"), 4, false)
			_panel(Rect2(at + Vector2(-10, -14), Vector2(20, 13)), DARK, 4, false)
			_stroke(at - Vector2(6,8), at + Vector2(6,-8), MINT, 3)
			for dx in [-12, 12]:
				_circle(at + Vector2(dx, 10), 6, DARK)
				_circle(at + Vector2(dx, 10), 2, PAPER)
			_stroke(at + Vector2(-8,9), at + Vector2(8,9), Color("c6482c"), 6)

func _draw() -> void:
	_layout()
	_panel(bounds.info, DARK, 18)
	var hub := Vector2(49, 50)
	for i in 4:
		var arm := Vector2.UP.rotated(0.55 + i * PI * 0.5)
		_stroke(hub, hub + arm * 17, TEXT, 2.4)
		_stroke(hub + arm * 5 + arm.orthogonal() * 3, hub + arm * 17 + arm.orthogonal() * 3, TEXT, 4)
	_circle(hub, 4.1, HONEY)
	_label(Vector2(78, 49), "风车谷", 21, TEXT, true)
	_stroke(Vector2(159, 36), Vector2(159, 64), SEA)
	_coin(Vector2(182, 50))
	var funds := str(sim.cash) if sim.cash < 100000 else "%.1fk" % (sim.cash / 1000.0)
	_label(Vector2(200, 49), funds, 19 if funds.length() < 5 else 14, HONEY, true)
	var o: Vector2 = bounds.orders.position
	_panel(bounds.orders, DARK, 17)
	var request := "任意产品" if sim.order_kind() < 0 else str(Sim.GOODS[sim.order_kind()])
	_label(o + Vector2(16, 20), "订单  ·  " + request, 16, TEXT, true)
	_label(o + Vector2(157, 20), "+%d" % sim.order_reward(), 17, HONEY, true)
	_coin(o + Vector2(218, 21), 0.76)
	_panel(Rect2(o + Vector2(16, 44), Vector2(147, 9)), SEA, 4, false)
	if sim.fulfilled:
		_panel(Rect2(o + Vector2(16, 44), Vector2(147.0 * sim.fulfilled / sim.order_count(), 9)), HONEY, 4, false)
	_center(o + Vector2(200, 48), "%d / %d" % [sim.fulfilled, sim.order_count()], 15)
	_panel(bounds.help, SEA if bounds.help.has_point(pointer) else DARK, 22)
	_center(bounds.help.get_center(), "?", 24)
	if income_time > 0.0:
		_panel(Rect2(36, 88, 125, 33), SEA, 14)
		_center(Vector2(98, 104), income, 15, TEXT)
	_toolbar()
	if walking:
		var center := size * 0.5
		_circle(center, 4.5, DARK)
		_circle(center, 2.8, PAPER)
	if panel != "":
		_modal()

func _toolbar() -> void:
	_panel(Rect2(head.x - 247, head.y - 3, 494, 90), DARK, 20)
	for i in 6:
		var rect: Rect2 = bounds[str(i)]
		var pos := rect.get_center()
		var selected := i == tool
		var active := selected or rect.has_point(pointer)
		if active:
			rect.position.y -= 4
			pos.y -= 4
		_panel(rect, HONEY if selected else (Color.WHITE if active else PAPER), 12, false)
		_icon(pos + Vector2(3, -6), i)
		_center(pos + Vector2(0, 21), TOOLS[i], 14, INK)
		_label(pos + Vector2(-29, -24), str(i+1), 12, INK, true)
	_stroke(head + Vector2(70, 13), head + Vector2(70, 70), SEA)
	_panel(bounds.view, SEA if bounds.view.has_point(pointer) else DARK, 15)
	var v: Vector2 = bounds.view.get_center()
	_panel(Rect2(v - Vector2(61, 13), Vector2(41, 26)), SEA.lightened(0.11), 7, false)
	_center(v - Vector2(40, 0), "Tab", 14)
	_center(v + Vector2(23, 0), "俯瞰农场" if walking else "走进农田", 15)
	_panel(bounds.work, SEA if bounds.work.has_point(pointer) else DARK, 15)
	v = bounds.work.get_center()
	_center(v + Vector2(0, -11), "工坊  Lv.%d     [B]" % (sim.line_level + 1), 16, HONEY)
	var status := "料仓空闲" if sim.queue.is_empty() else "%s  ·  排队 %d" % [Sim.GOODS[sim.queue[0]], sim.queue.size()]
	_center(v + Vector2(0, 11), status, 13, MINT, false)
	if not sim.queue.is_empty():
		_panel(Rect2(v.x - 65, v.y + 22, 130.0 * sim.progress, 3), HONEY, 1, false)
	var tips := message if message_time > 0.0 else hint
	if not tips.is_empty():
		var length := heavy.get_string_size(tips, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 38
		_panel(Rect2(head.x - length / 2, head.y - 46, length, 35), DARK, 17)
		_center(head - Vector2(0, 29), tips, 15, HONEY if message_time > 0.0 else TEXT)

func _modal() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.028, 0.081, 0.071, 0.44))
	var p := work_rect.position
	var is_shop := panel == "work"
	_panel(work_rect, PAPER, 25)
	_label(p + Vector2(28,38), "丰收工坊" if is_shop else "风车谷  ·  操作指南", 24, INK, true)
	_panel(bounds.close, Color("e6e5c7"), 22, false)
	_center(bounds.close.get_center(), "×", 25, INK)
	if not is_shop:
		var guidance := [
			["左键 / 拖动", "空地播种，干田浇水，成熟后收获"],
			["1 — 4", "选择免费种子，收获后工坊自动加工出售"],
			["5 / 6", "空地安装喷灌器或收割机，右键回收"],
			["自动化", "喷灌覆盖 3×3，收割补种覆盖 5×5"],
			["W A S D", "平移或行走，Tab 切换第一人称"],
			["俯瞰视角", "滚轮缩放，Q / E 旋转，空格回到农场"],
			["B / Esc", "工坊 / 暂停，自动存档或 Ctrl + S 手动保存"],
		]
		for i in guidance.size():
			_label(p + Vector2(31, 93 + i*37), guidance[i][0], 16, SEA, true)
			_label(p + Vector2(156, 93 + i*37), guidance[i][1], 16, INK)
		_panel(bounds.resume, DARK)
		_center(bounds.resume.get_center(), "继续游戏", 17)
		return
	_label(p + Vector2(214, 39), "持有 %d 金币" % sim.cash, 16, SEA, true)
	_panel(Rect2(p + Vector2(28, 74), Vector2(486, 58)), DARK, 12, false)
	_label(p + Vector2(41, 103), "产线 Lv.%d    每 %.2f 秒出货 1 件" % [sim.line_level + 1, sim.interval()], 16, MINT, true)
	_label(p + Vector2(353, 103), "料仓 %d / %d" % [sim.queue.size(),Sim.CAPACITY], 16, TEXT, true)
	for i in 4:
		var y := 156 + i * 41
		_icon(p + Vector2(51,y), i)
		_label(p + Vector2(82,y), "%s   →   %s" % [Sim.CROPS[i], Sim.GOODS[i]], 16, INK, true)
		_label(p + Vector2(279,y), "售价 %d" % (Sim.VALUE[i] + sim.line_level), 15, SEA, true)
		_label(p + Vector2(382,y), "已售 %d" % sim.delivered[i], 15, INK)
	var maxed := sim.line_level == Sim.UPGRADE.size()
	_panel(bounds.upgrade, HONEY if not maxed and sim.cash >= Sim.UPGRADE[sim.line_level] else Color("e5dfbf"))
	_center(bounds.upgrade.get_center() + Vector2(0,-10), "产线满级" if maxed else "升级产线  ·  %d 金币" % Sim.UPGRADE[sim.line_level], 16, INK)
	_center(bounds.upgrade.get_center() + Vector2(0,11), "每件多卖 1 金币，加快出货" if not maxed else "最高产能", 13, INK, false)
	_panel(bounds.expand, HONEY if not sim.expanded and sim.cash >= Sim.EXPAND else Color("e5dfbf"))
	_center(bounds.expand.get_center() + Vector2(0,-10), "南田已开垦" if sim.expanded else "开垦南田  ·  %d 金币" % Sim.EXPAND, 16, INK)
	_center(bounds.expand.get_center() + Vector2(0,11), "共 48 格农田" if sim.expanded else "增加 16 格农田", 13, INK, false)
	_center(p + Vector2(271,402), message if message_time > 0 else "完成了 %d 笔订单   ·   已暂停   ·   按 B 返回" % sim.orders, 15, SEA)
