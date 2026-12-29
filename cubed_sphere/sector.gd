## 默认是一片沿 +Z 伸出的方锥。启用 full_sphere 后六片共享同一个分层网格。
@tool
extends Node3D

const Grid = preload("grid.gd")
const Layer = preload("layer.gd")
enum Block { AIR, GRASS, EARTH, STONE, COPPER, CORE }

signal block_changed(cell: Vector4i, before: int, after: int)
signal regenerated

@export_group("Planet")
@export var full_sphere := false:
	set(value):
		full_sphere = value
		_request_reset()
## 不可挖掘的球形星核半径。
@export_range(2.0, 30.0, 0.1, "suffix:m") var core_radius := 10.0:
	set(value):
		core_radius = clampf(value, 2.0, 30.0)
		_request_reset()
## 一个同质区间的径向宽度。初始外半径 = 星核半径 + 区间数 × 宽度（额外层数为零时）。
@export_range(2.0, 10.0, 0.1, "suffix:m") var band_width := 5.0:
	set(value):
		band_width = clampf(value, 2.0, 10.0)
		_request_reset()
## 区间内按等比数列划分的层数。每层沿用同一组角坐标。
@export_range(2, 8) var layers_per_band := 3:
	set(value):
		layers_per_band = clampi(value, 2, 8)
		if extra_layers >= layers_per_band:
			extra_layers = layers_per_band - 1
		else:
			_request_reset()
## 区间起点的目标切向边长，越小格子越密。不会改变径向厚度。
@export_range(1.0, 5.0, 0.05, "suffix:m") var cell_size := 1.8:
	set(value):
		cell_size = clampf(value, 1.0, 5.0)
		_request_reset()
## 初始填满的整个区间数。搭建仍可越过初始外半径。
@export_range(0, 12) var initial_bands := 8:
	set(value):
		initial_bands = clampi(value, 0, 12)
		_request_reset()
## 最外区间额外生成几层，最多为 Layers Per Band 减一。
@export_range(0, 7) var extra_layers := 0:
	set(value):
		extra_layers = clampi(value, 0, layers_per_band - 1)
		_request_reset()

## 兼容直接按总层数配置的脚本。
var initial_layers: int:
	get:
		return initial_bands * layers_per_band + extra_layers
	set(value):
		var count := clampi(value, 0, 13 * layers_per_band - 1)
		_setting_depth = true
		@warning_ignore("integer_division")
		initial_bands = count / layers_per_band
		_setting_depth = false
		extra_layers = count % layers_per_band

## 初始外半径、总层数和每片方锥最外层的网格尺寸。随上面的参数更新。
@export_custom(PROPERTY_HINT_NONE, "", PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_READ_ONLY)
var initial_size: String:
	get:
		var layout := Grid.new(core_radius, cell_size, full_sphere, band_width, layers_per_band)
		var n := layout.resolution(initial_layers - 1)
		return "R %.2f m  ·  %d 层  ·  %d × %d" % [layout.radius_at(initial_layers), initial_layers, n, n]

## 使用地形实际三角形生成静态碰撞。第一人称试玩会自动开启。
@export var collision_enabled := false:
	set(value):
		if value == collision_enabled:
			return
		collision_enabled = value
		if is_node_ready() and not Engine.is_editor_hint():
			$Core.sync_collision(value)
			for layer: Layer in _layers.values():
				layer.sync_collision(value)

@export_group("View")
## 仅控制显示和拾取。-1 显示全部，0 仅显示星核，正整数从内到外显示指定层数。
@export_range(-1, 32, 1, "or_greater") var visible_layers := -1:
	set(value):
		visible_layers = maxi(-1, value)
		for key: Vector2i in _layers:
			_layers[key].visible = visible_layers < 0 or key.x < visible_layers
@export var terrain_material: Material:
	set(value):
		terrain_material = value
		if is_node_ready():
			$Core.mesh.surface_set_material(0, value)
			for layer: Layer in _layers.values():
				layer.mesh.surface_set_material(0, value)

var grid: Grid
var _blocks := {} # k -> {Vector4i(face, i, j, k): Block}
var _layers := {} # Vector2i(k, face) -> 非空分区的 MeshInstance3D
var _setting_depth := false
var _pending: SceneTreeTimer

func _ready() -> void:
	reset()

func _request_reset() -> void:
	if _setting_depth or not is_node_ready():
		return
	if Engine.is_editor_hint():
		# 拖动 Inspector 滑块时，等最后一次改动再生成网格。
		if _pending:
			_pending.time_left = 0.25
		else:
			_pending = get_tree().create_timer(0.25)
			_pending.timeout.connect(reset, CONNECT_ONE_SHOT)
	else:
		reset()

func reset() -> void:
	_pending = null
	if not is_inside_tree():
		return
	grid = Grid.new(core_radius, cell_size, full_sphere, band_width, layers_per_band)
	for layer: Layer in _layers.values():
		layer.free()
	_layers.clear()
	_blocks.clear()
	var core: Layer = $Core
	core.build_core(grid, Block.CORE, terrain_material)
	core.sync_collision(collision_enabled)
	for k in initial_layers:
		var tiles := {}
		var n := grid.resolution(k)
		for f in grid.face_count:
			for i in n:
				for j in n:
					var cell := Vector4i(f, i, j, k)
					var kind := Block.COPPER if hash(cell) % 9 == 0 else Block.STONE
					if k == initial_layers - 1:
						kind = Block.GRASS
					elif k == initial_layers - 2:
						kind = Block.EARTH
					tiles[cell] = kind
		_blocks[k] = tiles
		for f in grid.face_count:
			_rebuild(k, f)
	regenerated.emit()

func _rebuild(k: int, face: int) -> void:
	var key := Vector2i(k, face)
	var layer: Layer = _layers.get(key)
	if not layer:
		layer = Layer.new()
		layer.name = "Layer_%02d_F%d_N%d" % [k, face, grid.resolution(k)]
		$Layers.add_child(layer)
		_layers[key] = layer
	layer.visible = visible_layers < 0 or k < visible_layers
	layer.build(grid, face, _blocks[k], terrain_material)
	if not layer.mesh:
		_layers.erase(key)
		layer.free()
	else:
		layer.sync_collision(collision_enabled)

func layer_count() -> int:
	return 0 if _blocks.is_empty() else _blocks.keys().max() + 1

func block_at(cell: Vector4i) -> int:
	if not grid.valid(cell):
		return Block.AIR
	if cell.w == -1:
		return Block.CORE
	return _blocks[cell.w].get(cell, Block.AIR) if _blocks.has(cell.w) else Block.AIR

## 可直接设置合法位置，包括悬空格。单次编辑只重建指定层。
func set_block(cell: Vector4i, kind: int) -> bool:
	if not grid.valid(cell) or cell.w < 0 or kind < Block.AIR or kind >= Block.CORE:
		return false
	var old := block_at(cell)
	if old == kind:
		return false
	if kind == Block.AIR:
		_blocks[cell.w].erase(cell)
	else:
		if not _blocks.has(cell.w):
			_blocks[cell.w] = {}
		_blocks[cell.w][cell] = kind
	_rebuild(cell.w, cell.x)
	if old == Block.AIR or kind == Block.AIR:
		for side in 4:
			var other := grid.neighbor(cell, side)
			if other.x != cell.x and _blocks[cell.w].has(other):
				_rebuild(cell.w, other.x)
	if _blocks[cell.w].is_empty():
		_blocks.erase(cell.w)
	block_changed.emit(cell, old, kind)
	return true

func dig(cell: Vector4i) -> int:
	var kind := block_at(cell)
	return kind if set_block(cell, Block.AIR) else Block.AIR

## hit 必须来自本实例的 pick。通过鼠标命中位置区分同一面上的多个候选邻居。
func place(hit: Dictionary, kind := Block.GRASS) -> bool:
	if hit.is_empty() or kind == Block.AIR or block_at(hit.cell) == Block.AIR:
		return false
	var target: Vector4i = hit.adjacent
	if visible_layers >= 0 and target.w >= visible_layers:
		return false
	return block_at(target) == Block.AIR and set_block(target, kind)

## 输入世界空间射线，返回最近的实际网格面和可放置的邻格坐标。
func pick(world_origin: Vector3, world_direction: Vector3, reach := INF) -> Dictionary:
	if world_direction.is_zero_approx():
		return {}
	var origin := to_local(world_origin)
	var local_ray := global_basis.inverse() * world_direction.normalized()
	var direction := local_ray.normalized()
	var best := {}
	var distance_limit := reach * local_ray.length()
	var nearest := distance_limit * distance_limit
	var parts: Array[Layer] = []
	for key: Vector2i in _layers:
		# 球壳中的所有顶点都不超过该层外半径，短射线可直接跳过深层。
		if grid.radius_at(key.x + 1) + distance_limit >= origin.length():
			parts.append(_layers[key])
	if core_radius + distance_limit >= origin.length():
		parts.append($Core)
	for part in parts:
		var hit := part.hit(origin, direction)
		if hit.is_empty():
			continue
		var distance := origin.distance_squared_to(hit.point)
		if distance < nearest:
			nearest = distance
			best = hit
	if not best.is_empty():
		best.adjacent = grid.neighbor(best.cell, best.side, best.point)
		best.point = to_global(best.point)
	return best
