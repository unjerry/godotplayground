@tool
## 固定画布，整体缩放。只显示模型快照，绘制不消耗实验随机数。
extends Control

const Genome = preload("genome.gd")
const Model = preload("lab_model.gd")
const Specimen = preload("specimen.gd")
const INK := Color("ecf5ed")
const MUTED := Color("aac4c4")
const PANEL := Color("122a33")
const RECESS := Color("0d212a")
const EDGE := Color("28454e")
const MINT := Color("80e6bc")
const COLORS := [Color("ffbd72"), Color("7bddf4"), MINT, Color("c6afff")]
const MACHINES := ["空间背包", "减重镀膜机", "定向共鸣仪"]
var model: Model
var note: String
var _art := Specimen.new()

func _get_tooltip(at_position: Vector2) -> String:
	if not model:
		return ""
	var r := model.rules
	var p := model.plant
	if Rect2(367, 398, 365, 112).has_point(at_position):
		var k := floori((at_position.y - 398) / 28.0)
		var pair := p.genes[k]
		var detail: String = ["果实体积影响空间背包容量。", "冠羽的浮力决定镀膜减重效果。",
				"叶片越宽，晶果的所有效果保留得越好。", "果皮的光点越多，共鸣仪的定向效果越强。"][k]
		return "%s强度 = (%d + %d) / 18 = %.1f%%\n%s" % [
				Genome.NAMES[k], pair.x, pair.y, 100 * p.strength(k), detail]
	if Rect2(367, 513, 365, 44).has_point(at_position):
		return "提取率 = %.0f%% + %.0f%% × 稳定强度" % [
				100 * r.minimum_yield, 100 * (1.0 - r.minimum_yield)]
	if Rect2(782, 139, 275, 270).has_point(at_position):
		var components := p.extract(r)
		match floori((at_position.y - 139) / 90.0):
			0:
				return "总容量 = %.1f L + %.1f L × %.3f" % [r.bag_litres, r.extra_litres, components.x]
			1:
				return "每箱负重 = %.1f kg × (1 − %.2f × %.3f)" % [r.crate_kg, r.maximum_lift, components.y]
			2:
				return "较大数值的遗传概率 = 50%% + %.0f%% × %.3f" % [100 * r.maximum_bias, components.z]
	return ""

func _box(fill: Color, radius: int) -> StyleBoxFlat:
	var bg := StyleBoxFlat.new()
	bg.bg_color = fill
	bg.set_corner_radius_all(radius)
	return bg

func style(button: Button, primary: bool) -> void:
	var bg := MINT if primary else Color("22434a")
	for state in ["normal", "hover", "pressed", "disabled"]:
		var fill: Color = {"normal": bg, "hover": bg.lightened(0.13),
			"pressed": bg.darkened(0.13), "disabled": Color("1b353e")}[state]
		button.add_theme_stylebox_override(state, _box(fill, 9))
	for prop in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(prop, RECESS if primary else INK)
	button.add_theme_color_override("font_disabled_color", Color("81a0a5"))
	button.add_theme_font_size_override("font_size", 16)

func _text(x: float, y: float, value: String, px := 16, ink := INK) -> void:
	draw_string(ThemeDB.fallback_font, Vector2(x, y), value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)

func _line(x: float, y: float, width: float) -> void:
	draw_line(Vector2(x, y), Vector2(x + width, y), EDGE)

func _draw() -> void:
	if not model:
		return
	_text(32, 54, "异常生物见闻录", 28)
	_text(248, 52, "植物实验室    /    01    晶果与重力", 17, MINT)
	_text(820, 51, "实验种子  %d" % model.rules.random_seed, 15, MUTED)
	for area: Rect2 in [Rect2(32, 84, 300, 552), Rect2(348, 84, 404, 552), Rect2(768, 84, 400, 552)]:
		draw_style_box(_box(PANEL, 18), area)
	_parents()
	_nursery()
	_workshop()
	draw_style_box(_box(PANEL, 14), Rect2(32, 652, 1136, 66))
	_text(54, 692, "实验记录", 17, MINT)
	_text(159, 692, note, 16)

func _parents() -> void:
	_text(52, 120, "杂交亲本", 21)
	_text(229, 118, "DNA 配对", 15, MUTED)
	for i in 2:
		var parent := model.parents[i]
		var y := 139 + i * 144
		draw_style_box(_box(RECESS, 11), Rect2(48, y, 268, 134))
		_art.paint(self, Vector2(102, y + 80), 0.34, parent, 1.0)
		var title: String = "杂交晶果" if parent.id > 2 else ["折叠南瓜", "浮空蒲公英"][parent.id - 1]
		_text(159, y + 35, "%s   %s" % ["AB"[i], title], 17, COLORS[i])
		_text(159, y + 63, "#%03d   第 %d 代" % [parent.id, parent.generation], 15, MUTED)
		for j in 4:
			var pair := parent.genes[j]
			_text(58 + j * 65, y + 113, Genome.CODES[j], 15, COLORS[j])
			_text(75 + j * 65, y + 113, "%d·%d" % [pair.x, pair.y], 15)
	_text(52, 458, "定向遗传", 19)
	_text(240, 458, "%.1f%%" % (100 * model.bias()), 19, COLORS[3])
	_text(52, 489, "每个亲本传递较大数值的概率", 14, MUTED)
	var hint := "制造共鸣仪后，可选择偏向的性状。" if not model.sources.z else "偏向仅作用于下一次及后续杂交。"
	_text(52, 579, hint, 14, MUTED)
	_text(52, 606, "每个位点另有 %.1f%% 概率尝试突变。" % (100 * model.rules.mutation_chance), 14, MUTED)

func _nursery() -> void:
	var plant := model.plant
	var state: String = ["生长中", "已成熟", "已采收", "已用完"][model.phase]
	if model.phase == Model.Phase.GROWING:
		state = "%.0f%%" % (100 * model.progress)
	_text(370, 120, "样本 #%03d" % plant.id, 21)
	_text(505, 118, "第 %d 代" % plant.generation, 15, MUTED)
	_text(661, 119, state, 17, MINT)
	var center := Vector2(550, 251)
	for radius in [83, 106]:
		draw_arc(center, radius, 0, TAU, 96, EDGE, 1.0, true)
	for i in 39:
		var p := center + Vector2(cos(i * 3.9) * (89 + i % 8 * 12), sin(i * 3.9) * (60 + i % 5 * 9))
		draw_circle(p, 0.8 + (i % 3) * 0.45, Color(MINT, 0.44))
	_art.paint(self, Vector2(550, 350), 1.05, plant, model.progress)
	_line(369, 366, 361)
	_text(370, 390, "性状", 14, MUTED)
	_text(461, 390, "A   /   B", 14, MUTED)
	_text(532, 390, "强度 · 悬停看公式", 14, MUTED)
	_text(665, 390, "* 突变", 14, COLORS[0])
	for k in 4:
		var pair := plant.genes[k]
		var value := plant.strength(k)
		var y := 416 + k * 28
		_text(370, y, "%s   %s" % [Genome.CODES[k], Genome.NAMES[k]], 16, COLORS[k])
		_text(461, y, "%d   /   %d" % [pair.x, pair.y], 16)
		draw_rect(Rect2(532, y - 11, 104, 7), EDGE)
		draw_rect(Rect2(532, y - 11, 104 * value, 7), COLORS[k])
		_text(648, y, "%4.1f%%" % (100 * value), 15)
		if k in plant.mutations:
			_text(712, y, "*", 18, COLORS[0])
	var efficiency := plant.efficiency(model.rules)
	_text(370, 539, "亲本 #%03d × #%03d" % [plant.parents.x, plant.parents.y], 14, MUTED)
	_text(577, 539, "提取率  %.1f%%" % (100 * efficiency), 16, MINT)

func _readout(i: int, value: float) -> String:
	match i:
		Model.Device.BAG:
			return "%.1f L" % model.litres(value)
		Model.Device.COATER:
			return "%.2f kg" % model.weight(value)
	return "%.1f%%" % (100.0 * model.bias(value))

func _workshop() -> void:
	var material := model.plant.extract(model.rules)
	_text(789, 120, "设备工坊", 21)
	_text(1039, 119, "晶果  × %d" % int(model.phase == Model.Phase.HARVESTED), 16, MINT)
	for i in 3:
		var top := 139 + 90 * i
		var locus: int = [0, 1, 3][i]
		_text(789, top + 28, MACHINES[i], 18)
		_text(906, top + 28, Genome.NAMES[locus] + " × 提取率", 14, COLORS[locus])
		var line := _readout(i, model.installed[i])
		if model.phase != Model.Phase.SPENT:
			line += "   →   " + _readout(i, material[i])
		elif model.sources[i]:
			line += "   来自 #%03d" % model.sources[i]
		_text(789, top + 59, line, 17, INK if material[i] > model.installed[i] else MUTED)
		_line(789, top + 84, 358)
	var n := model.trial()
	var limits := model.limits()
	_text(789, 445, "单次运输", 19)
	_text(995, 446, "%d / %d 箱" % [n, model.rules.goal], 22, MINT if n >= model.rules.goal else COLORS[0])
	_text(789, 480, "容量可装 %d 箱      负重可装 %d 箱" % [limits.x, limits.y], 16, MUTED)
	var slots := mini(model.rules.goal, 18)
	for i in slots:
		var width := 358.0 / slots
		var fill := MINT if i < n * slots / float(model.rules.goal) else EDGE
		draw_style_box(_box(fill, 4), Rect2(789 + i * width, 501, width - 4, 12))
	_text(789, 548, "每箱 %.1f L   ·   有效重量 %.2f kg" % [model.rules.crate_litres, model.weight()], 16)
	_text(789, 594, "负重上限  %.1f kg" % model.rules.load_limit, 16, MUTED)
