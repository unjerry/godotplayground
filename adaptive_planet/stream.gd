## 局部地形缓存。每帧只提交少量小网格，不在打开编辑器时生成世界。
extends Node3D

signal tile_entered(key: Vector4i)
signal tile_left(key: Vector4i)

const World = preload("world.gd")
const Patch = preload("patch.gd")
const Layout = World.Layout
const TILE = World.TILE
const LIMIT := 144

@export var material: Material
## 地表加载半径，单位为格。每个片最多覆盖 12×12 个地表列。
@export_range(16, 64, 1) var view_cells := 36
## 软时间预算：完成一个片后才检查耗时。每次渲染帧另有片数硬上限。
@export_range(1.0, 8.0, 0.5) var budget_ms := 3.0
@export_range(1, 6, 1) var tiles_per_frame := 2

var world: World
var grid: Layout
var resident := {} # key -> Patch；无可见面的空片记为 null
var pending: Array[Vector4i] = []
var triangles := 0
var peak_tile_us := 0
var _focus := Vector3.INF
var _distance := {}

func setup(data: World) -> void:
	world = data
	grid = world.grid
	view_cells = clampi(view_cells, 16, 64)
	tiles_per_frame = clampi(tiles_per_frame, 1, 6)
	budget_ms = clampf(budget_ms, 1, 8)

func _cell_index(angle: float, n: int) -> int:
	return clampi(floori((angle / Layout.ANGLE + 0.5) * n), 0, n - 1)

## 包围盒投影到每一个可能相交的方锥。棱角处同时请求两面或三面。
func _surface_tiles(eye: Vector3, reach: float) -> void:
	var r := grid.radius_at(grid.surface)
	if absf(eye.length() - r) > reach + world.relief * grid.pitch:
		return
	var k := grid.surface - 1
	var n := grid.resolution(k)
	for f in 6:
		var p: Vector3 = Layout.FRAMES[f].transposed() * eye
		var far_z := p.z + reach
		if far_z <= 0 or maxf(absf(p.x), absf(p.y)) > far_z + reach:
			continue
		var near_z := maxf(p.z - reach, 0.0001)
		var x0 := _cell_index(atan2(p.x - reach, near_z if p.x < reach else far_z), n)
		var x1 := _cell_index(atan2(p.x + reach, far_z if p.x < -reach else near_z), n)
		var y0 := _cell_index(atan2(p.y - reach, near_z if p.y < reach else far_z), n)
		var y1 := _cell_index(atan2(p.y + reach, far_z if p.y < -reach else near_z), n)
		var first := world.tile_of(Vector4i(f, x0, y0, k))
		var last := world.tile_of(Vector4i(f, x1, y1, k))
		for i in range(first.y, last.y + 1):
			for j in range(first.z, last.z + 1):
				_consider(Vector4i(f, i, j, first.w), eye, reach, r)

func _consider(key: Vector4i, eye: Vector3, reach: float, r: float) -> void:
	var n := grid.bands[key.w].n
	var u := minf((key.y + 0.5) * TILE / n, 1.0)
	var v := minf((key.z + 0.5) * TILE / n, 1.0)
	var d := eye.distance_to(grid.direction(key.x, u, v) * r)
	if d <= reach + TILE * grid.pitch:
		_distance[key] = d

func follow(eye: Vector3, force := false) -> void:
	if not force and _focus.distance_squared_to(eye) < 9.0 * grid.pitch * grid.pitch:
		return
	_focus = eye
	_distance.clear()
	var reach := view_cells * grid.pitch
	_surface_tiles(eye, reach)
	# 深井、洞口、悬空建筑只在存在改动的位置才有几何。
	for key: Vector4i in world.affected:
		var b := grid.bands[key.w]
		var r := clampf(eye.length(), grid.radius_at(b.first), grid.radius_at(b.end))
		_consider(key, eye, reach, r)
	var wanted: Array[Vector4i] = []
	wanted.assign(_distance.keys())
	wanted.sort_custom(func(a: Vector4i, b: Vector4i) -> bool: return _distance[a] < _distance[b])
	if wanted.size() > LIMIT:
		for i in range(LIMIT, wanted.size()):
			_distance.erase(wanted[i])
		wanted.resize(LIMIT)
	for key: Vector4i in resident.keys():
		if not _distance.has(key):
			_drop(key)
	pending.clear()
	for key in wanted:
		if not resident.has(key):
			pending.append(key)

func pump() -> void:
	var start := Time.get_ticks_usec()
	for i in mini(tiles_per_frame, pending.size()):
		_bake(pending.pop_front())
		if Time.get_ticks_usec() - start >= budget_ms * 1000:
			break

func can_move() -> bool:
	# 出生、传送、低帧率快速移动时，先等脚下的碰撞体；不会等远景全部完成。
	return pending.is_empty() or _distance[pending.front()] > grid.pitch * (TILE + 4)

func _drop(key: Vector4i) -> void:
	var patch: Patch = resident[key]
	if patch:
		triangles -= patch.triangles
		patch.free()
	resident.erase(key)
	tile_left.emit(key)

func _bake(key: Vector4i) -> void:
	var start := Time.get_ticks_usec()
	var patch: Patch = resident.get(key)
	if patch:
		triangles -= patch.triangles
	else:
		patch = Patch.new()
		add_child(patch)
	patch.bake(world, key, material)
	triangles += patch.triangles
	if not patch.mesh:
		patch.free()
		patch = null
	var first := not resident.has(key)
	resident[key] = patch
	if first:
		tile_entered.emit(key)
	peak_tile_us = maxi(peak_tile_us, Time.get_ticks_usec() - start)

## 玩家交互需要当场换碰撞体。仅更新本格和与它实际共面的格子所在的片。
func change(cell: Vector4i, kind: int) -> bool:
	var keys := world.edit(cell, kind)
	if keys.is_empty():
		return false
	follow(_focus, true)
	for key in keys:
		if _distance.has(key):
			pending.erase(key)
			_bake(key)
	return true

func pick(origin: Vector3, ray: Vector3, reach: float) -> Dictionary:
	var best := {}
	var limit := reach * reach
	for patch: Patch in resident.values():
		if not patch or not patch.mesh.get_aabb().grow(reach).has_point(origin):
			continue
		var hit := patch.hit(origin, ray)
		if not hit.is_empty() and origin.distance_squared_to(hit.point) < limit:
			best = hit
			limit = origin.distance_squared_to(hit.point)
	if not best.is_empty():
		best.adjacent = grid.neighbor(best.cell, best.side, best.point)
	return best
