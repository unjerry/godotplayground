## 同一份分层表的 90° 中心剖面。包括尚未搭建的空间，不扫描 3D 体素。
extends Control

const Layout = preload("grid.gd")
const COLORS := [Color("427c80"), Color("a37c55"), Color("507899"), Color("826a96")]
const INK := Color(0.04, 0.11, 0.16, 0.78)
const GOLD := Color("ffcd77")
var grid: Layout
var selected := 0
var zoom := 1.0
var pan := Vector2.ZERO
var _left := -PI / 4
var _right := PI / 4
var _steps := 64
var _near := 0.0
var _far := INF

func fit() -> void:
	pan = Vector2.ZERO
	zoom = 1.0
	selected = grid.surface - 1
	queue_redraw()

func _origin() -> Vector2:
	return Vector2(size.x * 0.5, size.y - 62) + pan

func _scale_factor() -> float:
	var room := maxf(10.0, minf(size.y - 164, (size.x - 64) / sqrt(2.0)))
	return zoom * room / grid.radius_at(grid.total)

func _point(radius: float, angle: float) -> Vector2:
	return _origin() + Vector2.UP.rotated(angle) * radius * _scale_factor()

func inspect(pos: Vector2) -> void:
	var local := pos - _origin()
	if absf(local.x) > -local.y:
		return
	var k := floori((local.length() / _scale_factor() - grid.core_radius) / grid.pitch)
	if k >= 0 and k < grid.total and selected != k:
		selected = k
		queue_redraw()

func magnify(pos: Vector2, factor: float) -> void:
	var old := zoom
	zoom = clampf(zoom * factor, 1.0, 256)
	pan += (pos - _origin()) * (1.0 - zoom / old)
	if zoom == 1.0:
		pan = Vector2.ZERO
	inspect(pos)
	queue_redraw()

func drag(motion: Vector2) -> void:
	pan += motion
	queue_redraw()

# 用包住窗口的圆裁剪角度和半径。放大到单格时不再枚举整条弧。
func _visible_range() -> bool:
	var center := size * 0.5 - _origin()
	var d := center.length()
	var radius := size.length() * 0.5 + 3.0
	_near = maxf(0, d - radius) / _scale_factor()
	_far = (d + radius) / _scale_factor()
	_left = -PI / 4
	_right = PI / 4
	if d > radius:
		var angle := atan2(center.x, -center.y)
		var half := asin(radius / d)
		_left = maxf(_left, angle - half)
		_right = minf(_right, angle + half)
	var outer_px := grid.radius_at(grid.total) * _scale_factor()
	_steps = clampi(ceili((_right - _left) * sqrt(outer_px)), 8, 192)
	return _right > _left and _near <= grid.radius_at(grid.total)

func _arc(r: float, color: Color, width: float) -> void:
	if r >= _near and r <= _far:
		draw_arc(_origin(), r * _scale_factor(), _left - PI / 2, _right - PI / 2,
			_steps + 1, color, width, width > 0.0)

func _strip(inner: float, outer: float, color: Color) -> void:
	if outer < _near or inner > _far:
		return
	var points := PackedVector2Array()
	for i in _steps + 1:
		points.append(_point(outer, lerpf(_left, _right, float(i) / _steps)))
	if inner == 0:
		points.append(_origin())
	else:
		for i in range(_steps, -1, -1):
			points.append(_point(inner, lerpf(_left, _right, float(i) / _steps)))
	draw_colored_polygon(points, color)

func _draw() -> void:
	if not grid:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color("091627"))
	if not _visible_range():
		return
	_strip(0, grid.core_radius, Color("105569"))
	var scale_px := _scale_factor() * grid.pitch
	for i in grid.bands.size():
		var b := grid.bands[i]
		var inner := grid.radius_at(b.first)
		var outer := grid.radius_at(b.end)
		if outer < _near or inner > _far:
			continue
		var color: Color = COLORS[i % COLORS.size()] if b.in_range else Color("be5149")
		if b.first <= selected and selected < b.end:
			color = color.lightened(0.22)
		_strip(inner, outer, color)
		# 太密时先看区间，放大后每条格线都对应一个真实的 i 或 k。
		if scale_px >= 1.8:
			for k in range(b.first + 1, b.end):
				_arc(grid.radius_at(k), INK, -1)
			var start := maxi(1, ceili((_left / Layout.ANGLE + 0.5) * b.n))
			var stop := mini(b.n, floori((_right / Layout.ANGLE + 0.5) * b.n) + 1)
			for j in range(start, stop):
				var t := (float(j) / b.n - 0.5) * Layout.ANGLE
				var a := _point(inner, t)
				var z := _point(outer, t)
				if Rect2(a, z - a).abs().grow(1.0).intersects(Rect2(Vector2.ZERO, size)):
					draw_line(a, z, INK)
		_arc(inner, Color("bbdadb"), 1.0)
	if grid.surface < grid.total:
		_strip(grid.radius_at(grid.surface), grid.radius_at(grid.total), Color(0.02, 0.06, 0.12, 0.52))
	_arc(grid.radius_at(grid.surface), Color("8af9bc"), 2)
	_arc(grid.radius_at(grid.total), Color("dce9ef"), 1.5)
	_arc(grid.radius_at(selected) + grid.pitch * 0.5, GOLD, 1.5)
	if zoom == 1.0 and pan.is_zero_approx() and size.x >= 870:
		_labels()

func _labels() -> void:
	var font := get_theme_default_font()
	var last_y := INF
	for b in grid.bands:
		var r := 0.5 * (grid.radius_at(b.first) + grid.radius_at(b.end))
		var p := _point(r, PI / 4)
		if last_y - p.y < 17 or p.x + 146 > size.x:
			continue
		var text := "%d 层   N=%d" % [b.end - b.first, b.n]
		draw_line(p, p + Vector2(16, 0), Color("7997aa"), 1)
		draw_string(font, p + Vector2(22, 5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("c2d7e2"))
		last_y = p.y
