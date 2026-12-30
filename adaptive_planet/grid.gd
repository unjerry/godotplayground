## 固定层高的六面球。只保存分层表，继承原网格的方向、逆映射、跨面邻居和接缝切点。
extends "res://cubed_sphere/grid.gd"

const ANGLE := PI / 2.0

class Band:
	var first: int
	var end: int  # 半开区间 [first, end)
	var n: int
	var in_range: bool

var bands: Array[Band] = []
var _by_layer := PackedInt32Array()
var total: int
var surface: int
var tolerance: float
var capacity := 0
var nominal_solid := 0

func _init(radius: float, size: float, count: int, ground: int, error: float) -> void:
	super(clampf(radius, 2.0, 4000.0), clampf(size, 0.5, 4.0), true)
	total = clampi(count, 1, 1024)
	surface = clampi(ground, 1, total)
	tolerance = clampf(error, 0.05, 0.30)
	_by_layer.resize(total)
	var k := 0
	while k < total:
		var b := _next_band(k)
		# 只按层计算地址容量。这里没有任何 N² 的循环。
		for layer in range(k, b.end):
			_by_layer[layer] = bands.size()
			capacity += 6 * b.n * b.n
			if layer < surface:
				nominal_solid += 6 * b.n * b.n
		bands.append(b)
		k = b.end

func _next_band(k: int) -> Band:
	var b := Band.new()
	b.first = k
	# r 以格为单位。内弧宽 ≥ 1-δ；再尽量向外铺，直到外弧宽达到 1+δ。
	var r := core_radius / pitch + k
	b.n = maxi(1, floori(ANGLE * r / (1.0 - tolerance) + 1e-10))
	var depth := floori((1.0 + tolerance) * b.n / ANGLE - r + 1e-9)
	b.in_range = depth >= 1
	if not b.in_range:
		# 极小的星核可能连一整层也放不下，选最小化内外弧最大偏差的 N。
		var low := maxi(1, floori(ANGLE * (r + 0.5)))
		var high := low + 1
		b.n = low if _error(r, low) <= _error(r, high) else high
		depth = 1
	b.end = mini(k + depth, total)
	return b

func _error(r: float, n: int) -> float:
	return maxf(absf(ANGLE * r / n - 1.0), absf(ANGLE * (r + 1.0) / n - 1.0))

func radius_at(k: int) -> float:
	return core_radius + clampi(k, 0, total) * pitch

func band_at(k: int) -> int:
	# 星核和最外侧空气沿用相邻网格，只为 cuts() 提供边界值。
	return _by_layer[clampi(k, 0, total - 1)]

func band_start(k: int) -> float:
	return radius_at(bands[band_at(k)].first)

func resolution(k: int) -> int:
	return bands[band_at(k)].n

func valid(cell: Vector4i) -> bool:
	return cell.w < total and super.valid(cell)

## 错层界面一个格可能和多个格相邻。枚举正面积交集，忽略只共边的格子。
func radial_neighbors(cell: Vector4i, k: int) -> Array[Vector4i]:
	var result: Array[Vector4i] = []
	if k < -1 or k >= total:
		return result
	var n := resolution(cell.w)
	var m := resolution(k)
	for i in range(floori(float(cell.y * m) / n), ceili(float((cell.y + 1) * m) / n)):
		for j in range(floori(float(cell.z * m) / n), ceili(float((cell.z + 1) * m) / n)):
			result.append(Vector4i(cell.x, i, j, k))
	return result
