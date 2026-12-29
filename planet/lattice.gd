## 菱形十二面体的整数格。cell = Vector4i(面号, i, j, k)，k = -1 是星核表面。
@tool
extends RefCounted

# 每个法向同时确定一个面和场景树中对应的节点。顺序也是存储用的面号。
const FACES := {
	"XpYp": Vector3i(1, 1, 0), "XpYn": Vector3i(1, -1, 0),
	"XnYp": Vector3i(-1, 1, 0), "XnYn": Vector3i(-1, -1, 0),
	"XpZp": Vector3i(1, 0, 1), "XpZn": Vector3i(1, 0, -1),
	"XnZp": Vector3i(-1, 0, 1), "XnZn": Vector3i(-1, 0, -1),
	"YpZp": Vector3i(0, 1, 1), "YpZn": Vector3i(0, 1, -1),
	"YnZp": Vector3i(0, -1, 1), "YnZn": Vector3i(0, -1, -1),
}
# 侧面 0..3 的边按顶面逆时针排列。
const STEPS := [Vector4i(0, 0, -1, 0), Vector4i(0, 1, 0, 0),
		Vector4i(0, 0, 1, 0), Vector4i(0, -1, 0, 0),
		Vector4i(0, 0, 0, 1), Vector4i(0, 0, 0, -1)]
const OUT := 4
const INWARD := 5

var n: int
var inradius: float
var volume: float
var _a: Array[Vector3i] = []
var _u: Array[Vector3i] = []
var _v: Array[Vector3i] = []
var _seams := {}

func _init(count: int, radius: float, block_volume: float) -> void:
	n = count
	inradius = radius
	volume = block_volume
	for normal: Vector3i in FACES.values():
		# 例如 XpYp 的四角为 (2,0,0), (1,1,±1), (0,2,0)。
		var axis := Vector3i(normal.x, 0, 0) if normal.x != 0 else Vector3i(0, normal.y, 0)
		var a := 2 * axis
		var diagonal := Vector3i(Vector3(normal).cross(Vector3(axis)))
		_a.append(a * n)
		_u.append(normal - a + diagonal)
		_v.append(normal - a - diagonal)
	_join_edges()

# 先在整数坐标中计算，再一次性缩放。共享边的两侧得到完全相同的顶点。
func _point(f: int, i: int, j: int) -> Vector3i:
	return _a[f] + i * _u[f] + j * _v[f]

func _join_edges() -> void:
	# 无需浮点容差或手写 24 条棱的翻转表。相同线段的端点之和相同。
	var unmatched := {}
	for f in FACES.size():
		for t in n:
			var border := [Vector4i(f, t, 0, 0), Vector4i(f, n - 1, t, 1),
					Vector4i(f, t, n - 1, 2), Vector4i(f, 0, t, 3)]
			for edge: Vector4i in border:
				var p := _point(f, edge.y, edge.z)
				if edge.w == 1:
					p += _u[f]
				if edge.w == 2:
					p += _v[f]
				var key := 2 * p + (_u[f] if edge.w % 2 == 0 else _v[f])
				if unmatched.has(key):
					var other: Vector4i = unmatched[key]
					_seams[edge] = other
					_seams[other] = edge
					unmatched.erase(key)
				else:
					unmatched[key] = edge
	assert(unmatched.is_empty() and _seams.size() == 48 * n)

func neighbor(cell: Vector4i, side: int) -> Vector4i:
	var adjacent: Vector4i = cell + STEPS[side]
	if adjacent.y >= 0 and adjacent.y < n and adjacent.z >= 0 and adjacent.z < n:
		return adjacent
	var seam: Vector4i = _seams[Vector4i(cell.x, cell.y, cell.z, side)]
	return Vector4i(seam.x, seam.y, seam.z, cell.w)

# 内切半径为 r 的十二面体体积是 4√2 r³。每层增加 12 n² 个等体积块。
func radius_at(k: int) -> float:
	return pow(inradius ** 3 + 3.0 * n * n * volume * k / sqrt(2.0), 1.0 / 3.0)

func vertex(f: int, i: int, j: int, k: int) -> Vector3:
	return Vector3(_point(f, i, j)) * (radius_at(k) / (n * sqrt(2.0)))

func core_face(f: int) -> PackedVector3Array:
	return PackedVector3Array([vertex(f, 0, 0, 0), vertex(f, n, 0, 0),
			vertex(f, n, n, 0), vertex(f, 0, n, 0)])

# 星核渲染仅用十二个四边形，命中时再反解 i、j，允许在裸核上精确放回一格。
func core_cell(f: int, local_point: Vector3) -> Vector4i:
	var basis := Basis(Vector3(_u[f]), Vector3(_v[f]), Vector3(FACES.values()[f]))
	var uv := basis.inverse() * (local_point * (n * sqrt(2.0) / inradius) - Vector3(_a[f]))
	return Vector4i(f, clampi(floori(uv.x), 0, n - 1), clampi(floori(uv.y), 0, n - 1), -1)

func quad(cell: Vector4i, side: int) -> PackedVector3Array:
	var f := cell.x
	var p := _point(f, cell.y, cell.z)
	var corners := [p, p + _u[f], p + _u[f] + _v[f], p + _v[f]]
	var k := cell.w
	var result := PackedVector3Array()
	if side == OUT or side == INWARD:
		var factor := radius_at(k + 1 if side == OUT else k) / (n * sqrt(2.0))
		for q: Vector3i in corners:
			result.append(Vector3(q) * factor)
		if side == INWARD:
			result.reverse()
	else:
		var a := Vector3(corners[side])
		var b := Vector3(corners[(side + 1) % 4])
		var lo := radius_at(k) / (n * sqrt(2.0))
		var hi := radius_at(k + 1) / (n * sqrt(2.0))
		result = PackedVector3Array([a * lo, b * lo, b * hi, a * hi])
	return result
