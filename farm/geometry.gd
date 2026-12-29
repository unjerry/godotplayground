## Small flat-shaded mesh builder. Bake a whole static feature or one crop stage
## into a single surface, so individual leaves never need their own nodes.
extends RefCounted

var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var offset := Vector3.ZERO
var rotation := Basis.IDENTITY

func triangle(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	for pos: Vector3 in [a, c, b]:
		_vertices.push_back(rotation * pos + offset)
		_normals.push_back(rotation * n)
		_colors.push_back(color)

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	triangle(a, b, c, color)
	triangle(a, c, d, color)

func box(pos: Vector3, size: Vector3, paint: Color, basis := Basis.IDENTITY) -> void:
	var half := [basis.x * size.x * 0.5, basis.y * size.y * 0.5, basis.z * size.z * 0.5]
	for i in 3:
		var u: Vector3 = half[(i + 1) % 3]
		var v: Vector3 = half[(i + 2) % 3]
		var front: Vector3 = pos + half[i]
		var back: Vector3 = pos - half[i]
		quad(front - u - v, front + u - v, front + u + v, front - u + v, paint)
		quad(back - u - v, back - u + v, back + u + v, back + u - v, paint)

func rod(a: Vector3, b: Vector3, r: float, color: Color, top := -1.0, sides := 6) -> void:
	if top < 0:
		top = r
	var axis := (b - a).normalized()
	var x := axis.cross(Vector3.BACK if absf(axis.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(axis)
	for i in sides:
		var t := TAU * i / sides
		var u := x * cos(t) + z * sin(t)
		var v := x * cos(t + TAU / sides) + z * sin(t + TAU / sides)
		var p := a + u * r
		var q := a + v * r
		var s := b + u * top
		var w := b + v * top
		triangle(p, s, q, color)
		triangle(a, p, q, color)
		if top > 0.0:
			triangle(s, w, q, color)
			triangle(b, w, s, color)

## Alternating rings make the silhouettes slightly irregular in every direction.
func lump(pos: Vector3, radii: Vector3, color: Color, sides := 6, phase := 0.0) -> void:
	var lo := PackedVector3Array()
	var hi := PackedVector3Array()
	for i in sides:
		var a := TAU * i / sides + phase
		var b := a + 2.4 / sides
		lo.append(pos + radii * Vector3(0.94 * cos(a), -0.37, 0.94 * sin(a)))
		hi.append(pos + radii * Vector3(0.84 * cos(b), 0.49, 0.84 * sin(b)))
	for i in sides:
		var j := (i + 1) % sides
		triangle(pos - Vector3.UP * radii.y, lo[i], lo[j], color.darkened(0.12))
		triangle(lo[i], hi[i], lo[j], color)
		triangle(hi[i], hi[j], lo[j], color)
		triangle(pos + Vector3.UP * radii.y, hi[j], hi[i], color.lightened(0.06))

func leaf(base: Vector3, tip: Vector3, width: float, color: Color, arch := 0.1) -> void:
	var across := (tip - base).cross(Vector3.UP).normalized() * width
	var mid := (base + tip) * 0.5 + Vector3.UP * arch
	var ridge := mid + Vector3.UP * width * 0.45
	triangle(base, ridge, mid + across, color)
	triangle(ridge, tip, mid + across, color)
	triangle(base, mid - across, ridge, color.darkened(0.14))
	triangle(ridge, mid - across, tip, color.darkened(0.14))

func mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	result.surface_set_material(0, mat)
	return result

func place(parent: Node, title: String, pos := Vector3.ZERO) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = title
	part.mesh = mesh()
	parent.add_child(part)
	part.position = pos
	return part
