## Local decorations and aim-only hitboxes follow the terrain cache.
extends Node3D

const Garden = preload("garden.gd")
const Plant = Garden.Plant
const Geo = preload("res://farm/geometry.gd")
const Crops = preload("res://farm/crops.gd")
const Stream = preload("res://adaptive_planet/stream.gd")
const AIM_LAYER := 4

var farm: Garden
var terrain: Stream
var models := {}
var visible_beds := {}
var soils := [_soil(false), _soil(true)]
var cursor := MeshInstance3D.new()
var cursor_cell := Garden.Layout.INVALID
var outline := StandardMaterial3D.new()
var water_drops: Mesh

func setup(world: Garden, stream: Stream) -> void:
	farm = world
	terrain = stream
	stream.tile_entered.connect(_enter)
	stream.tile_left.connect(_leave)
	world.bed_changed.connect(refresh)
	for key: Vector4i in stream.resident:
		_enter(key)
	var g := Geo.new()
	for i in 4:
		var rot := Basis(Vector3.UP, i * PI / 2.0)
		g.box(rot * Vector3(0, 0.035, -0.49), Vector3(1, 0.018, 0.023), Color.WHITE, rot)
	outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cursor.mesh = g.mesh()
	cursor.material_override = outline
	cursor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cursor.hide()
	add_child(cursor)
	g = Geo.new()
	for i in 10:
		var t := 2.4 * i
		g.lump(Vector3(cos(t) * 0.33, (i % 3) * 0.08, sin(t) * 0.33),
			Vector3(0.023, 0.055, 0.023), Color("70ecff") if i % 2 else Color("def8ff"), 5)
	water_drops = g.mesh()

func _enter(key: Vector4i) -> void:
	for cell: Vector4i in farm.by_tile.get(key, {}):
		refresh(cell)

func _leave(key: Vector4i) -> void:
	for cell: Vector4i in farm.by_tile.get(key, {}):
		_remove(cell)

func _remove(cell: Vector4i) -> void:
	if visible_beds.has(cell):
		visible_beds[cell].free()
		visible_beds.erase(cell)

## Map the unit square onto the tangent parallelogram, including skew near face edges.
func _frame(cell: Vector4i) -> Transform3D:
	var grid := farm.grid
	var frame := grid.surface_transform(cell)
	var n := float(grid.resolution(cell.w))
	var radius := grid.radius_at(cell.w + 1)
	var u := (cell.y + 0.5) / n
	var v := (cell.z + 0.5) / n
	var d := 0.5 / n
	frame.basis.x = (grid.direction(cell.x, u+d, v) - grid.direction(cell.x, u-d, v)) * radius
	frame.basis.z = (grid.direction(cell.x, u, v-d) - grid.direction(cell.x, u, v+d)) * radius
	frame.basis.y *= grid.pitch
	return frame

func highlight(cell: Vector4i, valid: bool) -> void:
	cursor.visible = cell != Garden.Layout.INVALID
	if cursor.visible and cell != cursor_cell:
		cursor.transform = _frame(cell)
	cursor_cell = cell
	outline.albedo_color = Color("ffed92") if valid else Color("ff845d")

func sprinkle(cell: Vector4i) -> void:
	var drops := MeshInstance3D.new()
	drops.mesh = water_drops
	add_child(drops)
	var frame := _frame(cell)
	drops.transform = frame.translated(frame.basis.y * 0.68)
	var tween := drops.create_tween()
	tween.tween_property(drops, "position", frame.origin, 0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(drops.queue_free)

func model(p: Plant) -> Mesh:
	# Bounded palette: share mesh data across DNA, rather than one mesh per specimen.
	var variant := Vector2i(roundi((p.size_factor() - 0.8) * 10), p.pigment())
	if not models.has(variant):
		models[variant] = Crops.new(0.83 + variant.x * 0.17, (variant.y - 2) * 0.045)
	return models[variant].get_model(p.kind, p.stage())

func refresh(cell: Vector4i) -> void:
	_remove(cell)
	var bed: Garden.Bed = farm.beds.get(cell)
	if not bed or not terrain.resident.has(farm.tile_of(cell)):
		return
	var frame := _frame(cell)
	var holder := Node3D.new()
	add_child(holder)
	visible_beds[cell] = holder
	var soil := MeshInstance3D.new()
	holder.add_child(soil)
	soil.mesh = soils[int(bed.wet)]
	soil.transform = frame
	if not bed.plant:
		return
	var crop := MeshInstance3D.new()
	holder.add_child(crop)
	crop.mesh = model(bed.plant)
	var box := crop.mesh.get_aabb()
	var span := maxf(box.size.x, box.size.z)
	var vertical := minf(0.93 / maxf(box.end.y, 0.1), 0.70) * bed.plant.size_factor()
	var horizontal := minf(0.94 / span, 0.65)
	crop.transform = frame.scaled_local(Vector3(horizontal, vertical, horizontal))
	crop.position += frame.basis.y * 0.025
	# This area participates only in tool rays. The player collides with terrain alone.
	var area := Area3D.new()
	area.collision_layer = AIM_LAYER
	area.collision_mask = 0
	area.monitoring = false
	area.set_meta("support", cell)
	holder.add_child(area)
	area.transform = farm.grid.surface_transform(cell)
	var h := maxf(0.12, box.end.y * vertical + 0.025)
	var width := minf(frame.basis.x.length(), frame.basis.z.length()) * 0.78
	area.position += frame.basis.y * h * 0.5
	var shape := CollisionShape3D.new()
	var volume := BoxShape3D.new()
	volume.size = Vector3(width, h * farm.grid.pitch, width)
	shape.shape = volume
	area.add_child(shape)

func pick(origin: Vector3, direction: Vector3, reach: float, ground: Dictionary) -> Dictionary:
	var end: Vector3 = ground.get("point", origin + reach * direction)
	var query := PhysicsRayQueryParameters3D.create(to_global(origin), to_global(end), AIM_LAYER)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var cell: Vector4i = hit.collider.get_meta("support")
		return {"cell": cell, "side": Garden.Layout.OUT, "adjacent": cell + Garden.UP,
			"point": to_local(hit.position), "plant": true}
	return ground

static func _soil(wet: bool) -> Mesh:
	var g := Geo.new()
	var earth := Color("75412f") if wet else Color("bd7740")
	var rim := Color("97563c") if wet else Color("df9957")
	var hollow := Color("49302d") if wet else Color("8c4a31")
	# Faceted, bevelled dirt rim around a shallow depression.
	var edge := [Vector2(-0.39,-0.46), Vector2(-0.46,-0.36), Vector2(-0.46,0.36),
		Vector2(-0.36,0.46), Vector2(0.38,0.46), Vector2(0.46,0.36),
		Vector2(0.46,-0.37), Vector2(0.36,-0.46)]
	for i in edge.size():
		var a := Vector3(edge[i].x, 0, edge[i].y)
		var b := Vector3(edge[(i+1)%8].x, 0, edge[(i+1)%8].y)
		var c := a * 0.87 + Vector3.UP * 0.081
		var d := b * 0.87 + Vector3.UP * 0.081
		var e := a * 0.64 + Vector3.UP * 0.022
		var f := b * 0.64 + Vector3.UP * 0.022
		g.quad(a - Vector3.UP * 0.015, b - Vector3.UP * 0.015, d, c, earth)
		g.quad(c, d, f, e, rim if i % 2 else earth.lightened(0.07))
		g.triangle(e, f, Vector3.UP * 0.021, hollow)
		g.lump(c.lerp(d, 0.34), Vector3(0.043, 0.025, 0.035), earth.darkened(0.16), 5, i)
	if wet:
		for i in 3:
			g.lump(Vector3(i * 0.14 - 0.14, 0.025, 0.16 - i * 0.08),
				Vector3(0.07, 0.008, 0.025), Color("63b7c9"), 6)
	return g.mesh()
