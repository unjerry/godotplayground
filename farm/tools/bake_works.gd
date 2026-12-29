## Optional authoring tool. See README. The game loads the baked resource directly.
extends SceneTree

const KIT = "res://assets/kenney_factory-kit_3.0/Models/GLB format/"
const MODELS = ["conveyor-stripe", "hopper-high-round", "machine-window", "pipe", "box-small", "scanner-high"]
const OUTPUT = "res://farm/works.tres"

func _initialize() -> void:
	var palette := Image.load_from_file(KIT + "Textures/colormap.png")
	if not palette or palette.is_empty():
		push_error("Extract the Factory Kit archive into assets/kenney_factory-kit_3.0 before baking.")
		quit(1)
		return
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.88
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var library := MeshLibrary.new()
	for i in MODELS.size():
		var model: String = MODELS[i]
		var path := "res://factormeshlib.tscn" if model == "pipe" else KIT + model + ".glb"
		var source := load(path) as PackedScene
		if not source:
			push_error("Import the source assets first: " + path)
			quit(1)
			return
		var node := source.instantiate()
		var part := node.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var mesh := ArrayMesh.new()
		for surface in part.mesh.get_surface_count():
			var arrays := part.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var colors := PackedColorArray()
			for j in vertices.size():
				var uv: Vector2 = arrays[Mesh.ARRAY_TEX_UV][j]
				var px := Vector2i(uv.clampf(0.0, 0.99999) * Vector2(palette.get_size()))
				colors.append(palette.get_pixelv(px))
			arrays[Mesh.ARRAY_COLOR] = colors
			arrays[Mesh.ARRAY_TEX_UV] = null
			arrays[Mesh.ARRAY_TANGENT] = null
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(surface, material)
		library.create_item(i)
		library.set_item_name(i, model)
		library.set_item_mesh(i, mesh)
		# Use the project pipe cell with its original box. Other pieces fit a 1 m grid.
		var scale_factor := 1.0 / maxf(1.0, mesh.get_aabb().size.x)
		if model == "pipe":
			scale_factor = part.scale.x
		var transform := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * scale_factor), Vector3.ZERO)
		library.set_item_mesh_transform(i, transform)
		var shape := BoxShape3D.new()
		var center := mesh.get_aabb().get_center()
		shape.size = mesh.get_aabb().size
		if model == "pipe":
			var collision := part.get_node("StaticBody3D/CollisionShape3D") as CollisionShape3D
			shape.size = collision.shape.size
			center = collision.position
		shape.size *= scale_factor
		library.set_item_shapes(i, [shape, Transform3D(Basis.IDENTITY, center * scale_factor)])
		node.free()
	if ResourceSaver.save(library, OUTPUT) != OK:
		quit(1)
		return
	quit()
