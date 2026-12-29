@tool
## 在 400 × 240 的局部画布上绘制。没有每帧重抽的随机数，同一份 DNA 的形态固定。
extends RefCounted

const Genome = preload("genome.gd")
var _c: CanvasItem

func _oval(center: Vector2, radii: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 48:
		points.append(center + Vector2.from_angle(i * TAU / 48.0) * radii)
	_c.draw_colored_polygon(points, color)

func _leaf(root: Vector2, tip: Vector2, width: float, color: Color) -> void:
	var axis := tip - root
	var normal := axis.orthogonal().normalized() * width
	for side: int in [-1, 1]:
		var path := PackedVector2Array()
		for i in 13:
			var t := i / 12.0
			path.append(root + axis * t + normal * (side * sin(PI * t)))
		_c.draw_colored_polygon(path, color if side == 1 else color.darkened(0.31))
	_c.draw_line(root, tip, color.lightened(0.25), 1.2, true)
	for i: float in [0.26, 0.46, 0.66]:
		for side: int in [-1, 1]:
			_c.draw_line(root + axis * i, root + axis * (i + 0.18) + normal * (side * 0.64),
					color.lightened(0.12), 0.85, true)

func _tuft(center: Vector2, length: float, color: Color, count: int) -> void:
	for i in count:
		var angle := lerpf(-2.87, -0.27, float(i) / (count - 1))
		var tip := center + Vector2.from_angle(angle) * length * (1.0 + 0.11 * sin(i * 5.0))
		_c.draw_line(center, tip, Color(color, 0.64), 1.25, true)
		_c.draw_circle(tip, 2.1, color, true, -1.0, true)
		_c.draw_circle(tip, 4.7, Color(color, 0.1))

func paint(canvas: CanvasItem, origin: Vector2, scale: float, plant: Genome.Plant, growth: float) -> void:
	_c = canvas
	var fold := plant.strength(Genome.Trait.FOLD)
	var lift := plant.strength(Genome.Trait.LIFT)
	var stable := plant.strength(Genome.Trait.STABILITY)
	var resonance := plant.strength(Genome.Trait.RESONANCE)
	var base := Vector2(200, 214)
	var fruit := Color("78eee4").lerp(Color("ff9941"), fold)
	var green := Color("399d89").lerp(Color("a7dc77"), stable)
	var glow := Color("bba4ff").lerp(Color("93fff2"), lift)
	var size := scale * lerpf(0.26, 1.0, growth)
	_c.draw_set_transform(origin - base * size, 0.0, Vector2.ONE * size)
	_oval(base, Vector2(98, 11), Color("10252a"))
	_oval(base, Vector2(63, 6), Color("4a8579"))
	# 茎与叶片，稳定性控制叶片的宽度和颜色。
	for side: int in [-1, 1]:
		var fork := Vector2(200 + side * 77, 134 - lift * 29 + side * 9)
		var prev := base
		for i in range(1, 17):
			var t := i / 16.0
			var p := base.bezier_interpolate(base + Vector2(18 * side, -70),
					fork + Vector2(-12 * side, 58), fork, t)
			_c.draw_line(prev, p, green, 4.2, true)
			prev = p
		_leaf(fork + Vector2(0, 10), fork + Vector2(side * 56, -28), 7.0 + 9.0 * stable, green)
		_tuft(fork, 18.0 + 22.0 * lift, glow, 6 + roundi(lift * 9))
		for i in 3:
			var root := base - Vector2(0, 12 + i * 18)
			var tip := root + Vector2(side * (110 - 21 * i), 4 - 31 * i + side * 5)
			_leaf(root, tip, (10 + 12 * stable) * (1 - 0.12 * i), green.darkened(0.12 * i))
	_c.draw_line(base, Vector2(200, 100), green, 6.0, true)
	var center := Vector2(200, 107 - lift * 19)
	# F 控制果实体积，L 控制冠羽，R 控制果皮的发光斑点。
	var radius := Vector2(22 + 39 * fold, 31 + 9 * fold)
	var crown := center - Vector2(0, radius.y - 1)
	_tuft(crown, 15 + lift * 39, glow, 8 + roundi(lift * 14))
	for i in range(3, -1, -1):
		_oval(center, radius * (1.14 + i * 0.15), Color(fruit, 0.05))
	for i: int in [2, -2, 1, -1, 0]:
		var lobe := center + Vector2(i * radius.x * 0.32, 0)
		var dims := Vector2(radius.x * 0.36, radius.y * (1.0 - 0.10 * absi(i)))
		_oval(lobe, dims, fruit.darkened(0.32))
		_oval(lobe - Vector2(0, 2), dims * 0.93, fruit.darkened(0.1 * absi(i)))
		_oval(lobe - dims * Vector2(0.36, 0.33), dims * Vector2(0.17, 0.35), Color("fff7c695"))
	for i in 1 + roundi(resonance * 10):
		var spot := center + Vector2(sin(4.0 * i) * radius.x * 0.76, 8.0 + 8.0 * cos(i * 2.0))
		_c.draw_circle(spot, 2.0, Color("fffbd9"))
	for side: int in [-1, 1]:
		_leaf(crown, crown + Vector2(26 * side, -9), 5, green)
	_c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_c = null
