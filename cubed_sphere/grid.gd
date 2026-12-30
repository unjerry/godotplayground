## 等角 Cubed Sphere。Vector4i(face, i, j, k)，k = -1 是星核表面。
@tool
extends RefCounted

const OUT := 4
const INWARD := 5
const INVALID := Vector4i(-1, -1, -1, -2)
const LABELS := ["+Z", "+X", "-Z", "-X", "+Y", "-Y"]
# 每面的局部 u、v、法向，u × v 指向球外。
const FRAMES := [
	Basis(Vector3.RIGHT, Vector3.UP, Vector3.BACK),
	Basis(Vector3.FORWARD, Vector3.UP, Vector3.RIGHT),
	Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD),
	Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT),
	Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP),
	Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN),
]
const STEPS := [Vector4i(0, 0, -1, 0),
				Vector4i(0, 1, 0, 0),
 				Vector4i(0, 0, 1, 0),
 				Vector4i(0, -1, 0, 0)]

var core_radius: float
var pitch: float
var face_count: int
var band_width: float
var layers_per_band: int

func _init(radius: float, size: float, full: bool, width := 5.0, count := 3) -> void:
	core_radius = radius
	pitch = size
	face_count = 6 if full else 1
	band_width = width
	layers_per_band = count

func band_at(k: int) -> int:
	@warning_ignore("integer_division")
	return maxi(0, k) / layers_per_band

func band_start(k: int) -> float:
	return core_radius + band_at(k) * band_width

# 同一区间中的所有径向边界成等比数列。直接从下标计算，避免逐层累积误差。
func radius_at(k: int) -> float:
	var a := band_start(k)
	var step := maxi(0, k) % layers_per_band
	return a * pow((a + band_width) / a, float(step) / layers_per_band)

# 一个分区占 2π/3 球面度。只在区间起点更新格数，区间内部各层按比例放大。
func resolution(k: int) -> int:
	return maxi(1, roundi(sqrt(TAU / 3.0) * band_start(k) / pitch))

func valid(cell: Vector4i) -> bool:
	if cell.x < 0 or cell.x >= face_count or cell.w < -1:
		return false
	var n := resolution(cell.w)
	return cell.y >= 0 and cell.y < n and cell.z >= 0 and cell.z < n

func direction(face: int, u: float, v: float) -> Vector3:
	var cube := Vector3(tan((u - 0.5) * PI / 2.0), tan((v - 0.5) * PI / 2.0), 1.0)
	return (FRAMES[face] * cube).normalized()

func uv_at(face: int, point: Vector3) -> Vector2:
	var p: Vector3 = FRAMES[face].transposed() * point
	return Vector2(atan2(p.x, p.z), atan2(p.y, p.z)) * (2.0 / PI) + Vector2(0.5, 0.5)

func center_direction(cell: Vector4i) -> Vector3:
	var n := resolution(cell.w)
	return direction(cell.x, (cell.y + 0.5) / n, (cell.z + 0.5) / n)

## 地块中心的局部坐标系，Y 轴朝外，三个轴均为单位长度。供普通 Node3D 落位。
func surface_transform(cell: Vector4i) -> Transform3D:
	var up := center_direction(cell)
	var right: Vector3 = FRAMES[cell.x].x.slide(up).normalized()
	return Transform3D(Basis(right, up, right.cross(up)), up * radius_at(cell.w + 1))

func _cell_at(face: int, uv: Vector2, k: int) -> Vector4i:
	var n := resolution(k)
	return Vector4i(face, clampi(floori(uv.x * n), 0, n - 1), clampi(floori(uv.y * n), 0, n - 1), k)

## 按星球局部方向找出所属分区及该层地块。
func cell_in_direction(dir: Vector3, k: int) -> Vector4i:
	if dir.is_zero_approx() or k < -1:
		return INVALID
	var face := 0
	for f in 6:
		if dir.dot(FRAMES[f].z) > dir.dot(FRAMES[face].z):
			face = f
	if face >= face_count:
		return INVALID
	return _cell_at(face, uv_at(face, dir), k)

## 错层时按真实命中点决定目标，脚本未指定命中点时使用面心。
func neighbor(cell: Vector4i, side: int, point := Vector3.ZERO) -> Vector4i:
	if not valid(cell) or side < 0 or side > INWARD or (cell.w == -1 and side != OUT):
		return INVALID
	if side == OUT or side == INWARD:
		var k := cell.w + (1 if side == OUT else -1)
		var n := resolution(cell.w)
		if resolution(k) == n:
			return Vector4i(cell.x, cell.y, cell.z, k)
		var uv := uv_at(cell.x, point if point != Vector3.ZERO else center_direction(cell))
		# 棱上命中时向当前格内部偏一点，避免选中仅与它共边的无关格。
		var low := Vector2(cell.y, cell.z)
		uv = (uv * n).clamp(low + Vector2.ONE * 0.00001, low + Vector2.ONE * 0.99999) / n
		return _cell_at(cell.x, uv, k)
	var candidate: Vector4i = cell + STEPS[side]
	if valid(candidate):
		return candidate
	if face_count == 1:
		return INVALID
	# 共享棱的中点投到邻面，自动处理旋转和翻转。
	var step: Vector4i = STEPS[side]
	var frame: Basis = FRAMES[cell.x]
	var face := FRAMES.find_custom(func(b: Basis) -> bool:
		return b.z == frame.x * step.y + frame.y * step.z)
	var count := resolution(cell.w)
	var mid := direction(cell.x, (cell.y + 0.5 + 0.5 * step.y) / count,
			(cell.z + 0.5 + 0.5 * step.z) / count)
	return _cell_at(face, uv_at(face, mid), cell.w)

## 保留两个径向面。只在界面加对侧网格线，让 N 和 M 两边生成完全一致的三角形。
## 用整数比较排除端点重合，分割与相邻层是否有块无关。
func cuts(index: int, k: int, outer: bool) -> PackedFloat64Array:
	var n := resolution(k)
	var m := resolution(k + (1 if outer else -1))
	if n == m:
		return PackedFloat64Array([float(index) / n, float(index + 1) / n])
	var values := PackedFloat64Array([float(index) / n])
	var j := floori(float(index * m) / n) + 1
	while j * n < (index + 1) * m:
		values.append(float(j) / m)
		j += 1
	values.append(float(index + 1) / n)
	return values

# 按外表面周界逆时针行走。两条弧的分点数量可以不同。
func edge(cell: Vector4i, side: int, outer: bool) -> PackedVector3Array:
	var n := resolution(cell.w)
	var r := radius_at(cell.w + (1 if outer else 0))
	var vertical := side % 2 == 1
	var fixed := float((cell.y if vertical else cell.z) + int(side == 1 or side == 2)) / n
	var result := PackedVector3Array()
	for t in cuts(cell.z if vertical else cell.y, cell.w, outer):
		var dir := direction(cell.x, fixed, t) if vertical else direction(cell.x, t, fixed)
		result.append(dir * r)
	if side >= 2:
		result.reverse()
	return result
