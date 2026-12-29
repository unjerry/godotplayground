extends Node3D
const Sim = preload("res://farm/simulation.gd")
const Geo = preload("res://farm/geometry.gd")
const Crops = preload("res://farm/crops.gd")
const SIZE = 1.52
const TOP = 0.175
const PALETTE = [Color("dc9346"), Color("f44632"), Color("ffbf30"), Color("e4facc")]

var sim: Sim
var plants := Crops.new()
var soil := []
var patches := []
var contents := []
var equipment := []
var outlines := []
var parcel := MeshInstance3D.new()
var produce := MeshInstance3D.new()
var pivot := MeshInstance3D.new()
var products := []
var signals := []
var spray: Mesh
var sprays := []
var last_hover := -2
var last_tool := -2

func center(i: int) -> Vector3:
	var x := i % Sim.WIDTH
	var y := floori(i / float(Sim.WIDTH))
	return Vector3((x - 3.5) * SIZE + (0.28 if x > 3 else -0.28), TOP, (y - 2.5) * SIZE + 1.5 + (floori(y / 2.0) - 1) * 0.52)

func index_at(p: Vector3) -> int:
	for i in Sim.TOTAL:
		var distance := (p - center(i)).abs()
		if distance.x <= SIZE * 0.5 and distance.z <= SIZE * 0.5:
			return i
	return -1

func _soil(style: int) -> Mesh:
	var g := Geo.new()
	var c: Color = [Color("ac6741"), Color("70412c"), Color("53afad"), Color("97b356"), Color("81908b")][style]
	g.box(Vector3.DOWN * 0.111, Vector3(1.502, 0.143, 1.502), Color("8c4c32") if style < 3 else Color("90805a"))
	g.box(Vector3.DOWN * 0.051, Vector3(1.485, 0.088, 1.485), c)
	if style < 2:
		for j in 4:
			g.box(Vector3(j * 0.35 - 0.525, -0.016, 0), Vector3(0.26, 0.089, 1.37), c.lightened(0.069))
			for k in 4:
				g.box(Vector3(j * 0.355 - 0.51 + sin(j + k)*0.07, 0.035, k * 0.335 - 0.47), Vector3(0.078, 0.025, 0.094), c.darkened(0.06))
	elif style == 2:
		for j in 4:
			g.box(Vector3(cos(j * 4.1) * 0.4, 0.0, j * 0.34 - 0.54), Vector3(0.34, 0.02, 0.046), Color("cde7cc"))
	elif style == 3:
		for j in 12:
			var p := Vector3(cos(j * 2.4) * 0.57, 0.0, sin(j * 1.22) * 0.58)
			g.leaf(p, p + Vector3(0.081, 0.17, 0.053), 0.057, Color("789a46"), 0.04)
			if j % 4 == 2:
				g.lump(p + Vector3.UP * 0.19, Vector3(0.057, 0.054, 0.057), Color("ffe092"), 5)
	else:
		g.box(Vector3.DOWN * 0.016, Vector3(1.24, 0.079, 1.24), Color("b2c8bc"))
	return g.mesh()

func _ring(color: Color) -> Mesh:
	var g := Geo.new()
	for side in [-1, 1]:
		g.box(Vector3(0.72 * side, 0.059, 0), Vector3(0.065, 0.038, 1.51), color)
		g.box(Vector3(0, 0.059, 0.72 * side), Vector3(1.51, 0.038, 0.065), color)
	var result := g.mesh()
	var mat := result.surface_get_material(0) as StandardMaterial3D
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return result

func setup(state: Sim) -> void:
	sim = state
	for style in 5:
		soil.append(_soil(style))
	var ring := _ring(Color("ffe64f"))
	var water := Geo.new()
	for side in [-1, 1]:
		for j in 9:
			var t := (j + 1) / 10.0
			water.lump(Vector3(side * (0.49 + 1.36 * t), 1.03 + 1.14 * t - 2.01 * t * t, 0), Vector3(0.041, 0.062, 0.041), Color("79dcff"), 4)
	spray = water.mesh()
	var border := Geo.new()
	for j in 3:
		var z := (j - 1) * (SIZE * 2 + 0.52) + 1.5
		for x in [-3.32, 3.32]:
			for side in [-1, 1]:
				border.box(Vector3(x, 0.128, z + side * 1.56), Vector3(6.26, 0.195, 0.077), Color("bc8154"))
				border.box(Vector3(x + side * 3.09, 0.128, z), Vector3(0.077, 0.195, 3.16), Color("d09560"))
			for dx in [-3.09, 3.09]:
				for dz in [-1.56, 1.56]:
					border.box(Vector3(x + dx, 0.156, z + dz), Vector3(0.125, 0.285, 0.125), Color("a96e40"))
	border.place(self, "Edging")
	for i in Sim.TOTAL:
		var patch := MeshInstance3D.new()
		patch.name = "Plot%02d" % (i + 1)
		add_child(patch)
		patch.position = center(i)
		patches.append(patch)
		var plant := MeshInstance3D.new()
		patch.add_child(plant)
		plant.position.y = 0.031
		contents.append(plant)
		var water_drops := MeshInstance3D.new()
		water_drops.mesh = spray
		water_drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plant.add_child(water_drops)
		sprays.append(water_drops)
		var outline := MeshInstance3D.new()
		patch.add_child(outline)
		outline.mesh = ring
		outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		outline.hide()
		outlines.append(outline)
		var body := StaticBody3D.new()
		var col := CollisionShape3D.new()
		col.shape = BoxShape3D.new()
		col.shape.size = Vector3(1.04, 1.23, 1.04)
		body.add_child(col)
		patch.add_child(body)
		col.position.y = 0.57
		equipment.append(col)
		refresh(i)
	pivot.mesh = _ring(Color("fffbd3"))
	pivot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pivot)
	pivot.hide()
	_line()
	sim.changed.connect(refresh)

func refresh(i: int) -> void:
	var p: Dictionary = sim.plots[i]
	var style := 1 if p.wet else 0
	if sim.locked(i):
		style = 3
	elif p.kind >= Sim.SPRINKLER:
		style = 4
	elif p.kind == 3 and p.wet:
		style = 2
	patches[i].mesh = soil[style]
	contents[i].mesh = null if p.kind < 0 else plants.get_model(p.kind, floori(p.age * 3))
	sprays[i].visible = p.kind == Sim.SPRINKLER
	contents[i].rotation.y = (i % 4) * PI * 0.5 if p.kind in [0, 2, 3] else 0.0
	equipment[i].set_deferred("disabled", p.kind < 4)
	last_hover = -2

func highlight(i: int, tool: int) -> void:
	if last_hover == i and last_tool == tool:
		return
	last_hover = i
	last_tool = tool
	pivot.visible = i >= 0
	var radius := 0
	if i >= 0:
		pivot.position = center(i) + Vector3.UP * 0.033
		var kind: int = sim.plots[i].kind
		if kind == -1:
			kind = tool
		if kind >= 4 and not sim.locked(i):
			radius = 1 if kind == Sim.SPRINKLER else 2
	for j in outlines.size():
		outlines[j].visible = radius > 0 and not sim.locked(j) and i != j and sim.nearby(j, i, radius)

func _line() -> void:
	var g := Geo.new()
	g.box(Vector3(1.75, 0.058, -6.1), Vector3(11.76, 0.18, 3.28), Color("627378"))
	for i in 9:
		g.box(Vector3(i * 1.25 - 3.25, 0.128, -6.1), Vector3(1.21, 0.059, 3.04), Color("adb1a1"))
		g.box(Vector3(i * 1.25 - 3.25, 0.167, -4.69), Vector3(0.79, 0.033, 0.072), Color("ffbd39"))
	g.place(self, "WorkshopPad")
	# One illuminated indicator per factory level, above the central processor.
	for j in 5:
		var bulb := Geo.new()
		bulb.lump(Vector3.ZERO, Vector3(0.086, 0.074, 0.079), Color("73f6bc"), 6)
		var lamp := bulb.place(self, "LineLight%d" % j, Vector3(1.33 + j * 0.21, 1.26, -4.67))
		signals.append(lamp)
	var library: MeshLibrary = preload("res://farm/works.tres")
	add_child(parcel)
	parcel.mesh = library.get_item_mesh(4)
	parcel.scale = Vector3.ONE * 0.94
	parcel.hide()
	add_child(produce)
	produce.hide()
	var scanner := MeshInstance3D.new()
	scanner.mesh = library.get_item_mesh(5)
	add_child(scanner)
	scanner.position = Vector3(5.5, 0.17, -5.47)
	scanner.scale = Vector3.ONE * 1.27
	for kind in 4:
		var pack := Geo.new()
		for j in 6:
			pack.lump(Vector3((j%3 - 1) * 0.173, 0.57, -0.097 if j < 3 else 0.097), Vector3(0.112, 0.133, 0.119), PALETTE[kind])
		pack.box(Vector3(0, 0.27, 0.265), Vector3(0.25, 0.198, 0.025), PALETTE[kind])
		products.append(pack.mesh())

func _process(delta: float) -> void:
	if sim == null:
		return
	for j in signals.size():
		signals[j].visible = j <= sim.line_level
	for i in Sim.TOTAL:
		if sim.plots[i].kind == Sim.SPRINKLER:
			contents[i].rotate_y(1.87 * delta)
	var active := not sim.queue.is_empty()
	parcel.visible = active
	produce.visible = active
	if active:
		var p := sim.progress
		var x := lerpf(-2.39, 5.94, p)
		parcel.position = Vector3(x, 0.665 + absf(sin(p * 43)) * 0.017, -5.47)
		produce.position = parcel.position
		produce.mesh = products[sim.queue[0]]
