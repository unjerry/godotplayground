## 一个可见分区。每个暴露四边形对应连续两个三角形和一个 (cell, side)。
@tool
extends MeshInstance3D

var _cells: Array[Vector4i] = []
var _sides := PackedByteArray()
var _tree: TriangleMesh
var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _uv := PackedVector2Array()
var _tags := PackedVector2Array()
var _indices := PackedInt32Array()

# 几何可在编辑器中看见，但保存场景时不把派生的网格写进 .tscn。
func _validate_property(property: Dictionary) -> void:
	if property.name == "mesh":
		property.usage = PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_READ_ONLY

func add_quad(points: PackedVector3Array, cell: Vector4i, side: int, kind: int) -> void:
	var start := _vertices.size()
	var normal := (points[1] - points[0]).cross(points[2] - points[0]).normalized()
	_vertices.append_array(points)
	for i in 4:
		_normals.append(normal)
		_tags.append(Vector2(kind, side))
	_uv.append_array(PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]))
	# Godot 使用顺时针正面。
	for i: int in [0, 2, 1, 0, 3, 2]:
		_indices.append(start + i)
	_cells.append(cell)
	_sides.append(side)

func begin() -> void:
	_cells.clear()
	_sides.clear()

func finish(material: Material) -> void:
	if _vertices.is_empty():
		mesh = null
		_tree = null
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
	_tree = surface.generate_triangle_mesh()
	_vertices.clear()
	_normals.clear()
	_uv.clear()
	_tags.clear()
	_indices.clear()

func hit(origin: Vector3, direction: Vector3) -> Dictionary:
	if _tree == null or not is_visible_in_tree():
		return {}
	var intersection := _tree.intersect_ray(origin, direction)
	if intersection.is_empty():
		return {}
	var index: int = intersection.face_index >> 1
	return {"cell": _cells[index], "side": _sides[index], "point": intersection.position}
