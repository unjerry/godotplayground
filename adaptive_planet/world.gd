## 全星球的唯一数据源。缓存片的边界只影响重建，不改变格子坐标或邻接。
extends RefCounted

const Layout = preload("grid.gd")
const Block = preload("res://cubed_sphere/sector.gd").Block
const TILE := 12

var grid: Layout
var relief: int
var noise := FastNoiseLite.new()
var changes := {}  # Vector4i -> 方块种类，挖掉的天然石头显式记 AIR。
var affected := {} # 片地址 -> {受编辑影响的格子: 引用次数}

func _init(layout: Layout, terrain_seed: int, hills: int) -> void:
	grid = layout
	var b := grid.bands[grid.band_at(grid.surface - 1)]
	# 把天然起伏限制在地表同质区间，深处跨区间的洞穴由编辑记录描述。
	relief = clampi(hills, 0, mini(grid.surface - b.first - 1, b.end - grid.surface))
	noise.seed = terrain_seed
	noise.frequency = 0.036
	noise.fractal_octaves = 2

func height_along(direction: Vector3) -> int:
	if relief == 0:
		return grid.surface
	var point := direction * (grid.radius_at(grid.surface) / grid.pitch)
	var value := noise.get_noise_3dv(point)
	# 北极出生点留出一片平地，方便比较地块边长。
	var distance := (direction - Vector3.UP).length() * point.length()
	return grid.surface + roundi(clampf(value * 1.65, -1.0, 1.0) * relief * smoothstep(4, 12, distance))

func height(cell: Vector4i) -> int:
	return height_along(grid.center_direction(cell)) if relief > 0 else grid.surface

func natural(cell: Vector4i, h: int) -> int:
	if cell.w < 0:
		return Block.CORE
	if cell.w >= h:
		return Block.AIR
	if cell.w == h - 1:
		return Block.GRASS
	if cell.w >= h - 3:
		return Block.EARTH
	return Block.COPPER if (hash(cell) ^ noise.seed) % 13 == 0 else Block.STONE

func block_at(cell: Vector4i) -> int:
	if not grid.valid(cell):
		return Block.AIR
	if changes.has(cell):
		return changes[cell]
	return natural(cell, height(cell))

## 缓存按同质区间分开，避免错层后相同的 i,j 指向不同的方向。
func tile_of(cell: Vector4i) -> Vector4i:
	@warning_ignore("integer_division")
	return Vector4i(cell.x, cell.y / TILE, cell.z / TILE, grid.band_at(cell.w))

## 返回要更新的缓存片。复原天然材料时一并移除多余的索引。
func edit(cell: Vector4i, kind: int) -> Array[Vector4i]:
	var dirty: Array[Vector4i] = []
	if cell.w < 0 or not grid.valid(cell) or kind < Block.AIR or kind >= Block.CORE:
		return dirty
	var base := natural(cell, height(cell))
	if changes.get(cell, base) == kind:
		return dirty
	var was_changed := changes.has(cell)
	if kind == base:
		changes.erase(cell)
	else:
		changes[cell] = kind
	var neighbors: Array[Vector4i] = [cell]
	for side in 4:
		neighbors.append(grid.neighbor(cell, side))
	neighbors.append_array(grid.radial_neighbors(cell, cell.w - 1))
	neighbors.append_array(grid.radial_neighbors(cell, cell.w + 1))
	var change := int(kind != base) - int(was_changed)
	for other in neighbors:
		var key := tile_of(other)
		if not dirty.has(key):
			dirty.append(key)
		if change == 0:
			continue
		var refs: Dictionary = affected.get_or_add(key, {})
		refs[other] = refs.get(other, 0) + change
		if refs[other] == 0:
			refs.erase(other)
		if refs.is_empty():
			affected.erase(key)
	return dirty
