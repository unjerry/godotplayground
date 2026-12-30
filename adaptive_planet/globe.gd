## 远景只对同一份高度函数采样，不读取全星球的逐格数据或构建碰撞。
extends MeshInstance3D

const World = preload("world.gd")
const SAMPLES := 40

var yaw := 0.65
var tilt := 0.6
var zoom := 1.0
var radius: float

func build(world: World) -> void:
	var grid := world.grid
	radius = grid.radius_at(grid.surface)
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for face in 6:
		for j in SAMPLES + 1:
			for i in SAMPLES + 1:
				var up := grid.direction(face, float(i) / SAMPLES, float(j) / SAMPLES)
				var h := world.height_along(up)
				var a := verts.size()
				verts.append(up * grid.radius_at(h))
				normals.append(up)
				var value := 0.5 + float(h - grid.surface) / (2.0 * maxf(1, world.relief))
				var color := Color("25535c").lerp(Color("71ad63"), minf(1.0, value * 2.0))
				colors.append(color.lerp(Color("ecd097"), maxf(0.0, value * 2.0 - 1.0)))
				if i < SAMPLES and j < SAMPLES:
					var b := a + SAMPLES + 1
					indices.append_array(PackedInt32Array([a, b + 1, a + 1, a, b, b + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var globe := ArrayMesh.new()
	globe.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = globe

func frame(camera: Camera3D) -> void:
	camera.position = Vector3(sin(yaw) * cos(tilt), sin(tilt), cos(yaw) * cos(tilt)) * radius * 4
	camera.look_at(global_position, global_basis.y)
	camera.far = radius * 8.0
	var size := get_viewport().get_visible_rect().size
	camera.size = radius * zoom * 2.65 * maxf(1.0, size.y / maxf(size.x, 1))

func drag(motion: Vector2) -> void:
	yaw -= motion.x * 0.007
	tilt = clampf(tilt + motion.y * 0.007, -1.54, 1.54)
