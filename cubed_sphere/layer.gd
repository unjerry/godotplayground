## 一层中的一个分区共用一个 ArrayMesh 和一个拾取树。只剔除同层相邻格之间的侧墙。
@tool
extends MeshInstance3D

const Grid = preload("grid.gd")

var _grid: Grid
var _tree: TriangleMesh
var _collider: CollisionShape3D
var _owners: Array[Vector4i] = []
var _sides := PackedByteArray()
var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _uv := PackedVector2Array()
var _tags := PackedVector2Array()
var _indices := PackedInt32Array()

# 编辑器保存构造参数即可。星核的派生网格也不写入场景。
func _validate_property(property: Dictionary) -> void:
	if property.name == "mesh":
		property.usage = PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_READ_ONLY

func _vertex(pos: Vector3, normal: Vector3, uv: Vector2, tag: Vector2) -> void:
	_vertices.append(pos)
	_normals.append(normal)
	_uv.append(uv)
	_tags.append(tag)

func _triangle(cell: Vector4i, side: int, a: int, b: int, c: int) -> void:
	# 参数按右手法向给出。Godot 的正面采用顺时针。
	_indices.append(a)
	_indices.append(c)
	_indices.append(b)
	_owners.append(cell)
	_sides.append(side)

func _cap(cell: Vector4i, kind: int, outer: bool) -> void:
	var side := Grid.OUT if outer else Grid.INWARD
	var tag := Vector2(kind, side)
	var offset := _vertices.size()
	var n := _grid.resolution(cell.w)
	var r := _grid.radius_at(cell.w + (1 if outer else 0))
	var us := _grid.cuts(cell.y, cell.w, outer)
	var vs := _grid.cuts(cell.z, cell.w, outer)
	for v in vs:
		for u in us:
			var dir := _grid.direction(cell.x, u, v)
			_vertex(dir * r, dir if outer else -dir, Vector2(u * n - cell.y, v * n - cell.z), tag)
	for j in vs.size() - 1:
		for i in us.size() - 1:
			var a := offset + j * us.size() + i
			var b := a + us.size()
			if outer:
				_triangle(cell, side, a, a + 1, b + 1)
				_triangle(cell, side, a, b + 1, b)
			else:
				_triangle(cell, side, a, b + 1, a + 1)
				_triangle(cell, side, a, b, b + 1)

# 两侧边界的弧都在同一个过球心的平面上。按顺序连接两排分点，避免 T 形裂缝。
func _wall(cell: Vector4i, side: int, kind: int) -> void:
	var upper := _grid.edge(cell, side, true)
	var lower := _grid.edge(cell, side, false) if cell.w >= 0 else PackedVector3Array([Vector3.ZERO])
	var normal := (upper[1] - upper[0]).cross(upper[0] - lower[0]).normalized()
	var tag := Vector2(kind, side)
	var a := _vertices.size()
	var b := a + lower.size()
	for i in lower.size():
		var u := float(i) / (lower.size() - 1) if lower.size() > 1 else 0.5
		_vertex(lower[i], normal, Vector2(u, 0), tag)
	for i in upper.size():
		_vertex(upper[i], normal, Vector2(float(i) / (upper.size() - 1), 1), tag)
	var i := 0
	var j := 0
	while i < lower.size() - 1 or j < upper.size() - 1:
		if i < lower.size() - 1 and (i + 1) * (upper.size() - 1) <= (j + 1) * (lower.size() - 1):
			_triangle(cell, side, a + i, a + i + 1, b + j)
			i += 1
		else:
			_triangle(cell, side, a + i, b + j + 1, b + j)
			j += 1

func build_core(grid: Grid, kind: int, material: Material) -> void:
	_begin(grid)
	var n := grid.resolution(0)
	for f in grid.face_count:
		for i in n:
			for j in n:
				var cell := Vector4i(f, i, j, -1)
				_cap(cell, kind, true)
				if grid.face_count == 1:
					for side in 4:
						if not grid.valid(cell + Grid.STEPS[side]):
							_wall(cell, side, kind)
	_finish(material)

func build(grid: Grid, face: int, blocks: Dictionary, material: Material) -> void:
	_begin(grid)
	for cell: Vector4i in blocks:
		if cell.x != face:
			continue
		var kind: int = blocks[cell]
		_cap(cell, kind, true)
		_cap(cell, kind, false)
		for side in 4:
			if not blocks.has(grid.neighbor(cell, side)):
				_wall(cell, side, kind)
	_finish(material)

func _finish(material: Material) -> void:
	if _vertices.is_empty():
		mesh = null
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_TEX_UV2] = _tags
	arrays[Mesh.ARRAY_INDEX] = _indices
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	surface.surface_set_material(0, material)
	mesh = surface
	_vertices.clear()
	_normals.clear()
	_uv.clear()
	_tags.clear()
	_indices.clear()

func _begin(grid: Grid) -> void:
	_grid = grid
	_owners.clear()
	_sides.clear()
	_tree = null

## 挖建后同步替换这一片的物理表面。运行时生成，编辑器里不保存碰撞数据。
func sync_collision(enabled: bool) -> void:
	if Engine.is_editor_hint():
		return
	if not enabled:
		if _collider:
			_collider.get_parent().free()
			_collider = null
		return
	if not _collider:
		var body := StaticBody3D.new()
		body.name = "Ground"
		_collider = CollisionShape3D.new()
		body.add_child(_collider)
		add_child(body)
	_collider.shape = mesh.create_trimesh_shape()

func hit(origin: Vector3, direction: Vector3) -> Dictionary:
	if not mesh or not is_visible_in_tree() or mesh.get_aabb().intersects_ray(origin, direction) == null:
		return {}
	if not _tree:
		_tree = mesh.generate_triangle_mesh()
	var intersection := _tree.intersect_ray(origin, direction)
	if intersection.is_empty():
		return {}
	var index: int = intersection.face_index
	return {"cell": _owners[index], "side": _sides[index], "point": intersection.position}
