## Optional standalone GridMap palette. The game itself draws the same meshes
## from crops.gd. Run with a display to include thumbnail images.
extends SceneTree

const Crops = preload("res://farm/crops.gd")
const Sim = preload("res://farm/simulation.gd")
const STAGES = ["幼苗", "生长", "开花", "成熟"]

func _initialize() -> void:
	call_deferred("_export")

func _export() -> void:
	var crops := Crops.new()
	var library := MeshLibrary.new()
	var args := OS.get_cmdline_user_args()
	var output := "res://farm/harvest.tres" if args.is_empty() else args[0]
	var with_icons := DisplayServer.get_name() != "headless"
	var viewport := SubViewport.new()
	viewport.size = Vector2i(128, 128)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(viewport)
	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.34
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-48, -35, 0)
	light.light_energy = 0.62
	viewport.add_child(light)
	var fill := Environment.new()
	fill.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	fill.ambient_light_color = Color.WHITE
	fill.ambient_light_energy = 0.52
	camera.environment = fill
	var plant := MeshInstance3D.new()
	viewport.add_child(plant)
	for i in 18:
		var k := floori(i / 4.0) if i < 16 else i - 12
		var stage := i % 4 if i < 16 else 0
		plant.mesh = crops.get_model(k, stage)
		library.create_item(i)
		library.set_item_name(i, Sim.CROPS[k] + " · " + STAGES[stage] if i < 16 else ("喷灌器" if i == 16 else "收割机"))
		library.set_item_mesh(i, plant.mesh)
		if i >= 16:
			var shape := BoxShape3D.new()
			shape.size = Vector3(1.04, 1.23, 1.04)
			library.set_item_shapes(i, [shape, Transform3D(Basis.IDENTITY, Vector3.UP * 0.615)])
		if with_icons:
			var target := Vector3.UP * plant.mesh.get_aabb().get_center().y
			camera.position = target + Vector3(1.7, 3.2, 4)
			camera.look_at(target)
			viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			var icon := PortableCompressedTexture2D.new()
			icon.keep_compressed_buffer = true
			icon.create_from_image(viewport.get_texture().get_image(), PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
			library.set_item_preview(i, icon)
	var err := ResourceSaver.save(library, output)
	if err != OK:
		push_error("Cannot export " + output + " (" + error_string(err) + ")")
	viewport.queue_free()
	quit(err)
