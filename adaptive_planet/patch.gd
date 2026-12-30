## 一个局部 Mesh。复用旧版三角形、拾取和碰撞工具，完全不遍历实心内部。
extends "res://cubed_sphere/layer.gd"

const World = preload("world.gd")
const Block = World.Block
const TILE = World.TILE

var triangles := 0

func bake(world: World, key: Vector4i, material: Material) -> void:
	_begin(world.grid)
	var edited: Dictionary = world.affected.get(key, {})
	if key.w == world.grid.band_at(world.grid.surface - 1):
		_surface(world, key, edited)
	for cell: Vector4i in edited:
		var kind := world.block_at(cell)
		if kind == Block.AIR:
			continue
		_exposed_cap(world, cell, kind, true)
		if cell.w < 0:
			continue
		_exposed_cap(world, cell, kind, false)
		for side in 4:
			if world.block_at(_grid.neighbor(cell, side)) == Block.AIR:
				_wall(cell, side, kind)
	triangles = _owners.size()
	_finish(material)
	sync_collision(mesh != null)

## 未修改处只访问每一列的顶面和露在外面的坡壁。多采一圈高度用于跨片比较。
func _surface(world: World, key: Vector4i, edited: Dictionary) -> void:
	var k := world.grid.surface - 1
	var n := _grid.resolution(k)
	var x0 := key.y * TILE
	var y0 := key.z * TILE
	var x1 := mini(n, x0 + TILE)
	var y1 := mini(n, y0 + TILE)
	var heights := {}
	for i in range(x0, x1):
		for j in range(y0, y1):
			var col := Vector4i(key.x, i, j, k)
			heights[col] = world.height(col)
	for col: Vector4i in heights:
		var h: int = heights[col]
		var top := Vector4i(col.x, col.y, col.z, h - 1)
		if not edited.has(top):
			_cap(top, Block.GRASS, true)
		if world.relief == 0:
			continue
		for side in 4:
			var other := _grid.neighbor(col, side)
			var low: int = heights[other] if heights.has(other) else world.height(other)
			for z in range(low, h):
				var cell := Vector4i(col.x, col.y, col.z, z)
				if not edited.has(cell):
					_wall(cell, side, world.natural(cell, h))

## 两层错位时，同一块顶面可能只有一部分通向空气。按两侧网格线的并集裁剪。
func _exposed_cap(world: World, cell: Vector4i, kind: int, outer: bool) -> void:
	var k := cell.w + (1 if outer else -1)
	var n := _grid.resolution(cell.w)
	var m := _grid.resolution(k)
	if n == m:
		if world.block_at(Vector4i(cell.x, cell.y, cell.z, k)) == Block.AIR:
			_cap(cell, kind, outer)
		return
	var us := _grid.cuts(cell.y, cell.w, outer)
	var vs := _grid.cuts(cell.z, cell.w, outer)
	var r := _grid.radius_at(cell.w + int(outer))
	var side := Grid.OUT if outer else Grid.INWARD
	for i in us.size() - 1:
		for j in vs.size() - 1:
			var x := floori(0.5 * (us[i] + us[i + 1]) * m)
			var y := floori(0.5 * (vs[j] + vs[j + 1]) * m)
			if world.block_at(Vector4i(cell.x, x, y, k)) != Block.AIR:
				continue
			var a := _vertices.size()
			for v in [vs[j], vs[j + 1]]:
				for u in [us[i], us[i + 1]]:
					var dir := _grid.direction(cell.x, u, v)
					var uv := Vector2(u * n - cell.y, v * n - cell.z)
					_vertex(dir * r, dir if outer else -dir, uv, Vector2(kind, side))
			if outer:
				_triangle(cell, side, a, a + 1, a + 3)
				_triangle(cell, side, a, a + 3, a + 2)
			else:
				_triangle(cell, side, a, a + 3, a + 1)
				_triangle(cell, side, a, a + 2, a + 3)
