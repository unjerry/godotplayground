## 可独立实例化的星球。仅生成几何、管理体素和拾取，无相机、输入或存档依赖。
@tool
extends Node3D

const Lattice = preload("lattice.gd")
const Piece = preload("piece.gd")
enum Block { AIR, GRASS, EARTH, STONE, COPPER, CORE }

signal block_changed(cell: Vector4i, before: int, after: int)

## 每个菱形面分成 N × N 格。更改构造参数会重置体素。
@export_range(1, 32, 1) var subdivisions := 8:
	set(value):
		subdivisions = clampi(value, 1, 32)
		_request_reset()
## 星心到任一核心面所在平面的距离（米）。
@export_range(0.5, 20.0, 0.1) var core_inradius := 3.8:
	set(value):
		core_inradius = maxf(0.5, value)
		_request_reset()
## 每个体素的体积（立方米，星球局部坐标）。
@export_range(0.01, 8.0, 0.01) var voxel_volume := 0.65:
	set(value):
		voxel_volume = maxf(0.01, value)
		_request_reset()
## 从星核向外的初始层数。设为 0 从裸核开始，后续搭建不受该值限制。
@export_range(0, 8, 1) var initial_layers := 3:
	set(value):
		initial_layers = clampi(value, 0, 8)
		_request_reset()
## 开启后生成少量梯田起伏。关闭时外表面是完整的菱形十二面体。
@export var terraces := false:
	set(value):
		terraces = value
		_request_reset()
@export var terrain_material: Material:
	set(value):
		terrain_material = value
		if is_node_ready():
			for part in _parts:
				if part.mesh:
					part.mesh.surface_set_material(0, terrain_material)

var grid: Lattice
var _parts: Array[Piece] = []
var _blocks: Array[Dictionary] = []
var _pending := false

func _ready() -> void:
	_parts.clear()
	for label: String in Lattice.FACES:
		_parts.append(get_node("Shell/" + label))
	_parts.append($Core)
	reset()

func _request_reset() -> void:
	if is_node_ready():
		if Engine.is_editor_hint():
			if not _pending:
				_pending = true
				reset.call_deferred()
		else:
			reset()

func reset() -> void:
	_pending = false
	grid = Lattice.new(subdivisions, core_inradius, voxel_volume)
	_blocks.clear()
	for f in Lattice.FACES.size():
		var tiles := {}
		for i in subdivisions:
			for j in subdivisions:
				var count := initial_layers
				if terraces and count > 0:
					# 以空间位置采样，棱两侧的起伏连续。
					var p := (grid.vertex(f, i, j, 0) + grid.vertex(f, i + 1, j + 1, 0)).normalized()
					var wave := sin(7.0 * p.x + 3.0 * p.y) + cos(8.0 * p.z - 4.0 * p.y) + sin(9.0 * p.y)
					count += roundi(0.62 * wave)
				for k in maxi(count, 0):
					var cell := Vector4i(f, i, j, k)
					var kind := Block.COPPER if hash(cell) % 7 == 0 else Block.STONE
					if k == count - 1:
						kind = Block.GRASS
					elif k == count - 2:
						kind = Block.EARTH
					tiles[cell] = kind
		_blocks.append(tiles)
	var core: Piece = $Core
	core.begin()
	for f in Lattice.FACES.size():
		core.add_quad(grid.core_face(f), Vector4i(f, 0, 0, -1), Lattice.OUT, Block.CORE)
		_rebuild(f)
	core.finish(terrain_material)

func _valid_column(cell: Vector4i) -> bool:
	return cell.x >= 0 and cell.x < _blocks.size() and cell.y >= 0 and cell.y < subdivisions \
			and cell.z >= 0 and cell.z < subdivisions

func block_at(cell: Vector4i) -> int:
	if not _valid_column(cell):
		return Block.AIR
	if cell.w < 0:
		return Block.CORE
	return _blocks[cell.x].get(cell, Block.AIR)

# 同一列可以同时拥有实体、空洞和洞顶。只构造与空气相接的四边形。
func _rebuild(f: int) -> void:
	var part := _parts[f]
	part.begin()
	for cell: Vector4i in _blocks[f]:
		for side in 6:
			if block_at(grid.neighbor(cell, side)) == Block.AIR:
				part.add_quad(grid.quad(cell, side), cell, side, _blocks[f][cell])
	part.finish(terrain_material)

## 低层接口，允许直接设置一个合法位置。星核及其内部永远不能修改。
func set_block(cell: Vector4i, kind: int) -> bool:
	if not _valid_column(cell) or cell.w < 0 or kind < Block.AIR or kind >= Block.CORE:
		return false
	var old := block_at(cell)
	if old == kind:
		return false
	if kind == Block.AIR:
		_blocks[cell.x].erase(cell)
	else:
		_blocks[cell.x][cell] = kind
	_rebuild(cell.x)
	if old == Block.AIR or kind == Block.AIR:
		for side in 4:
			var adjacent := grid.neighbor(cell, side)
			if adjacent.x != cell.x and block_at(adjacent) != Block.AIR:
				_rebuild(adjacent.x)
	block_changed.emit(cell, old, kind)
	return true

## 沿命中面的外法向放到邻格。支持侧墙、洞顶、跨棱和裸星核。
func place(cell: Vector4i, side: int, kind: int = Block.GRASS) -> bool:
	if not _valid_column(cell) or side < 0 or side > Lattice.INWARD or block_at(cell) == Block.AIR:
		return false
	if cell.w < -1 or (cell.w == -1 and side != Lattice.OUT):
		return false
	var target := grid.neighbor(cell, side)
	return block_at(target) == Block.AIR and set_block(target, kind)

## 返回挖出的材料。挖到星核、空气或无效坐标时返回 AIR。
func dig(cell: Vector4i) -> int:
	var kind := block_at(cell)
	return kind if set_block(cell, Block.AIR) else Block.AIR

## 输入世界空间射线，返回最近的实际网格面。无需给每个体素添加碰撞节点。
func pick(world_origin: Vector3, world_direction: Vector3) -> Dictionary:
	if world_direction.is_zero_approx():
		return {}
	var origin := to_local(world_origin)
	var direction := (global_transform.basis.inverse() * world_direction).normalized()
	var best := {}
	var nearest := INF
	for part in _parts:
		var hit := part.hit(origin, direction)
		if hit.is_empty():
			continue
		var distance := origin.distance_squared_to(hit.point)
		if distance < nearest:
			nearest = distance
			best = hit
	if not best.is_empty():
		if best.cell.w == -1:
			best.cell = grid.core_cell(best.cell.x, best.point)
		best.point = to_global(best.point)
		best.adjacent = grid.neighbor(best.cell, best.side)
	return best
