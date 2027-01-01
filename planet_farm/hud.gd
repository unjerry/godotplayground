## Canvas is in project pixels (1152 × 648 minimum, expand). Menu rectangles also drive hit testing.
extends Control

const Garden = preload("garden.gd")
const Plant = Garden.Plant
const Sim = Plant.Sim
const Hand = preload("hand.gd")
const INK := Color("102b32")
const TEAL := Color("12574f")
const GLASS := Color("102832ec")
const MILK := Color("fff5d8")
const MUTED := Color("bad1c5")
const GOLD := Color("ffd568")
const MINT := Color("91ebbc")
const PAGE_SIZE := 4
enum Menu { NONE, SHOP, BAG }

signal requested(action: String, index: int)
var farm: Garden
var panel := Menu.NONE
var page := 0
var buttons := {}
var rows := []
var hover := ""
var slot := 0
var material_id := 0
var hint := ""
var detail := ""
var toast := ""
var save_warning := ""
var life := 0.0
var captured := true
var font: Font
var boxes := {}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = ThemeDB.fallback_font

func show_panel(which: Menu) -> void:
	panel = which
	page = 0
	hover = ""
	mouse_filter = Control.MOUSE_FILTER_STOP if panel != Menu.NONE else Control.MOUSE_FILTER_IGNORE
	buttons.clear()
	toast = ""
	update_bag()

func update_bag() -> void:
	rows.clear()
	if panel == Menu.BAG:
		for group in [4, 0, 1, 2, 3]:
			for i in farm.stock[group].size():
				rows.append(Vector2i(group, i))
	queue_redraw()

func notify(text: String) -> void:
	toast = text
	life = 2.8
	queue_redraw()

func _process(delta: float) -> void:
	if life > 0.0:
		life -= delta
		if life <= 0.0:
			toast = ""
			queue_redraw()

func _box(rect: Rect2, color: Color, radius := 10) -> void:
	var key := Vector2i(color.to_rgba32(), radius)
	if not boxes.has(key):
		var style := StyleBoxFlat.new()
		style.bg_color = color
		style.set_corner_radius_all(radius)
		boxes[key] = style
	draw_style_box(boxes[key], rect)

func _label(pos: Vector2, text: String, pixels := 16, color := MILK, width := -1.0, center := false) -> void:
	var align := HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT
	draw_string(font, pos + Vector2(0, pixels), text, align, width, pixels, color)

func _button(rect: Rect2, action: String, index: int, title: String, fill: Color, active := true) -> void:
	var key := action + "/" + str(index)
	if active:
		buttons[key] = rect
	_box(rect, (fill.lightened(0.24) if hover == key else fill) if active else Color("365052"), 8)
	_label(rect.position + Vector2(0, (rect.size.y-18)/2), title, 15, INK if active else MUTED, rect.size.x, true)

func _at(point: Vector2) -> String:
	for key: String in buttons:
		if buttons[key].has_point(point):
			return key
	return ""

func _gui_input(event: InputEvent) -> void:
	if panel == Menu.NONE:
		return
	if event is InputEventMouseMotion:
		var under := _at(event.position)
		if under != hover:
			hover = under
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		accept_event()
		if panel == Menu.BAG and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_page(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			var parts := _at(event.position).split("/")
			if parts.size() == 2:
				if parts[0] == "page":
					_page(int(parts[1]))
				else:
					requested.emit(parts[0], int(parts[1]))

func _page(direction: int) -> void:
	page = clampi(page + direction, 0, maxi(0, ceili(rows.size()/float(PAGE_SIZE)) - 1))
	buttons.clear()
	queue_redraw()

func _icon(at: Vector2, which: int) -> void:
	var c: Color = Hand.TINT[which]
	match which:
		0:
			draw_line(at + Vector2(9,-10), at + Vector2(-4,4), Color("feb572"), 4, true)
			draw_colored_polygon(PackedVector2Array([at+Vector2(-12,10), at+Vector2(-11,1),
				at+Vector2(-6,-3), at+Vector2(2,5), at+Vector2(-4,11)]), c)
		1:
			draw_arc(at + Vector2(1,-3), 7, PI, TAU, 12, c, 2, true)
			draw_line(at, at + Vector2(-13,-5), c, 4, true)
			_box(Rect2(at+Vector2(-7,-3), Vector2(17,13)), c, 3)
			draw_circle(at+Vector2(-13,2), 1.8, Color("b0edff"))
		2:
			draw_circle(at,10,c)
			draw_circle(at+Vector2(3,3),2,Color("bd6b40"))
			draw_circle(at-Vector2(3,4),2,Color("ffdc87"))
		3:
			draw_circle(at+Vector2(0,1),10,c)
			draw_circle(at+Vector2(-4,-2),2,Color("ffd8a1"))
			draw_line(at+Vector2(-5,-10),at+Vector2(4,-6),MINT,4,true)
			draw_line(at+Vector2(-2,-6),at+Vector2(5,-11),MINT,4,true)
		4, 5:
			draw_line(at+Vector2(-4,11),at+Vector2(3,-9),c,2,true)
			for i in 3:
				var p := at + Vector2(-1 + 2*i,4-5*i)
				draw_line(p, p+Vector2(-5,-6), c, 3, true)
				draw_line(p, p+Vector2(7,-3), MILK if which == 5 else c, 3, true)
		6:
			draw_line(at+Vector2(0,6),at+Vector2(0,-6),MINT,2,true)
			draw_circle(at+Vector2(-5,-5),5,c)
			draw_circle(at+Vector2(4,-8),5,c)
			_box(Rect2(at+Vector2(-7,1),Vector2(14,10)),Color("ee9655"),3)

func _draw() -> void:
	if not farm:
		return
	buttons.clear()
	var cx := size.x * 0.5
	if panel != Menu.NONE:
		draw_rect(Rect2(Vector2.ZERO,size),Color("061927aa"))
		_menu(Vector2(roundf(cx-382), roundf(size.y*0.5-238)))
		return
	_box(Rect2(18,16,254,79), GLASS, 13)
	_icon(Vector2(43,39),6)
	_label(Vector2(65,24),"芽屿   /   星球农场",18)
	_label(Vector2(65,55),"首单   %d / %d    奖励 +%d" % [farm.sold,Garden.ORDER,Garden.BONUS]
		if farm.sold < Garden.ORDER else "首单完成    累计售出 %d 份" % farm.sold,14,MINT)
	_box(Rect2(size.x-271,16,253,79), GLASS, 13)
	_label(Vector2(size.x-253,24),"%d 金币" % farm.cash,19,GOLD)
	_label(Vector2(size.x-145,27),"收成 %d 份" % _total(),15)
	_label(Vector2(size.x-253,57),"B 商店    I 背包    Q %s" % ("农具" if material_id else "建造"),14,MUTED)
	if not toast.is_empty():
		var w := minf(size.x-40, maxf(260,font.get_string_size(toast,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+38))
		_box(Rect2(cx-w/2,104,w,38),GLASS)
		_label(Vector2(cx-w/2,113),toast,16,GOLD,w,true)
	if farm.pollen:
		_box(Rect2(18,150,224,36),TEAL)
		_label(Vector2(30,158),"亲本 A    " + farm.pollen.title(),15)
	if not save_warning.is_empty():
		_box(Rect2(cx-235,18,470,40),Color("893e2d"))
		_label(Vector2(cx-235,29),save_warning,15,MILK,470,true)
	if not captured:
		_box(Rect2(cx-100,size.y/2-24,200,48),GLASS)
		_label(Vector2(cx-100,size.y/2-13),"单击返回地面操作",18,GOLD,200,true)
	var y := size.y-100
	if not hint.is_empty() and captured:
		var h := 38 if detail.is_empty() else 62
		var text_w := maxf(font.get_string_size(hint,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x,
			font.get_string_size(detail,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x)
		var w := minf(size.x-40, maxf(270,text_w+44))
		_box(Rect2(cx-w/2,y-h-8,w,h),GLASS)
		_label(Vector2(cx-w/2,y-h),hint,16,GOLD,w,true)
		_label(Vector2(cx-w/2,y-h+25),detail,14,MILK,w,true)
	if material_id:
		_box(Rect2(cx-243,y,486,51),GLASS)
		_label(Vector2(cx-243,y+13),"建造   1 草地    2 泥土    3 岩石    4 铜矿      Q 返回农具",16,MINT,486,true)
	else:
		for i in 7:
			var x := cx - 277 + i*80
			var rect := Rect2(x,y,74,60)
			if i == slot:
				_box(rect.grow(3), GOLD, 12)
			_box(rect, TEAL if i == slot else GLASS)
			_label(Vector2(x+7,y+3),str(i+1),13,GOLD if i == slot else MUTED)
			_icon(Vector2(x+35,y+19),i)
			_label(Vector2(x,y+34),Hand.LABELS[i],15,MILK,74,true)
			if i >= 2:
				_label(Vector2(x+49,y+4),str(farm.stock[i-2].size()),13,MINT,23,true)
	var guide := "左键使用   E 收获   F 选两株杂交   滚轮换工具" if not material_id else "左键搭建   右键挖掘"
	_box(Rect2(cx-300,size.y-32,600,27),GLASS,8)
	_label(Vector2(cx-300,size.y-29),guide + "    R 回家   G 整球   Esc 释放",13,MUTED,600,true)

func _total() -> int:
	var total := 0
	for count in farm.produce:
		total += count
	return total

func _menu(o: Vector2) -> void:
	var shop := panel == Menu.SHOP
	_box(Rect2(o+Vector2(0,7),Vector2(764,476)),Color("06171877"),20)
	_box(Rect2(o,Vector2(764,476)),INK,20)
	_icon(o+Vector2(39,37),6)
	_label(o+Vector2(63,19),"芽屿种子铺" if shop else "随身背包",24)
	_label(o+Vector2(238,24),"%d 金币" % farm.cash,18,GOLD)
	_button(Rect2(o+Vector2(477,18),Vector2(130,38)),"tab",0,"I   背包" if shop else "B   商店",MINT)
	_button(Rect2(o+Vector2(618,18),Vector2(124,38)),"close",0,"Esc   返回",MILK)
	if shop:
		_label(o+Vector2(25,75),"作物和种子库存",15,MUTED)
		_label(o+Vector2(226,75),"基础均时",15,MUTED)
		_label(o+Vector2(344,75),"单价 / 份",15,MUTED)
		_label(o+Vector2(471,75),"购买一粒",15,MUTED)
		_label(o+Vector2(625,75),"出售该作物",15,MUTED)
		for i in 4:
			var p := o + Vector2(22,107+i*66)
			_box(Rect2(p,Vector2(720,58)),Color("20434a"))
			_icon(p+Vector2(25,29),i+2)
			_label(p+Vector2(49,16),"%s  × %d" % [Sim.CROPS[i],farm.stock[i].size()],17)
			_label(p+Vector2(205,16),"%d 秒" % Sim.SECONDS[i],17)
			_label(p+Vector2(326,16),"%d 金" % Sim.VALUE[i],17,GOLD)
			var cost: int = Plant.PRICE[i]
			_button(Rect2(p+Vector2(415,9),Vector2(133,40)),"buy",i,"买入   −%d" % cost,GOLD,farm.cash>=cost)
			_button(Rect2(p+Vector2(560,9),Vector2(148,40)),"sell",i,"卖出 ×%d   +%d" % [
				farm.produce[i], farm.produce[i]*Sim.VALUE[i]],MINT,farm.produce[i]>0)
		_label(o+Vector2(25,381),"卖出 3 份收成可领首单奖励 25 金币" if farm.sold < Garden.ORDER else "首单已完成    累计售出 %d 份" % farm.sold,16)
		_button(Rect2(o+Vector2(496,371),Vector2(246,42)),"sell",-1,"出售全部收成   +%d" % farm.sale_value(),MINT,farm.sale_value()>0)
	else:
		_label(o+Vector2(25,73),"F 果实大小    L 速度    S 产量    R 色相    * 突变       装备后，左键种到空坑",15,MUTED)
		if rows.is_empty():
			_label(o+Vector2(0,206),"还没有种子或整株植物，按 B 去种子铺",19,MILK,764,true)
		for n in PAGE_SIZE:
			var index := page*PAGE_SIZE+n
			if index >= rows.size():
				break
			var item: Vector2i = rows[index]
			var plant: Plant = farm.stock[item.x][item.y]
			var p := o + Vector2(22,107+n*66)
			_box(Rect2(p,Vector2(720,58)),Color("20434a"))
			_icon(p+Vector2(24,28),plant.kind+2)
			var state := "种子" if item.x < 4 else "整株  %d/12" % plant.ticks
			_label(p+Vector2(47,4),"%s    %s    第 %d 代" % [plant.title(),state,plant.dna.generation],16)
			_label(p+Vector2(47,30),plant.description(),14,MINT)
			if plant.dna.generation > 0:
				_label(p+Vector2(390,6),"亲本 #%d × #%d" % [plant.dna.parents.x,plant.dna.parents.y],14,GOLD)
			_button(Rect2(p+Vector2(588,9),Vector2(119,40)),"equip",index,"装备",MINT)
		var pages := maxi(1, ceili(rows.size()/float(PAGE_SIZE)))
		_label(o+Vector2(25,381),"收成    土豆 %d    番茄 %d    小麦 %d    水稻 %d" % farm.produce,15)
		_button(Rect2(o+Vector2(457,374),Vector2(95,38)),"page",-1,"上一页",MILK,page>0)
		_label(o+Vector2(552,382),"%d / %d" % [page+1,pages],15,MILK,95,true)
		_button(Rect2(o+Vector2(647,374),Vector2(95,38)),"page",1,"下一页",MILK,page+1<pages)
	var tip := "1 铲子开坑    3–6 播种    2 浇水    E 收获    B 出售" if shop else "铲子可以带走整株。背包内暂停生长，移栽后检查新坑水分。"
	_label(o+Vector2(14,433),toast if toast else tip,15,GOLD if toast else MUTED,736,true)
