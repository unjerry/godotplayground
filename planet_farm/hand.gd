## First-person models in camera space. Motion is cosmetic and never changes the aim ray.
extends MeshInstance3D

const Geo = preload("res://farm/geometry.gd")
const Plant = preload("plant.gd")
const LABELS := ["铲子", "水壶", "土豆", "番茄", "小麦", "水稻", "移栽"]
const TINT := [Color("c4d9d4"), Color("60dbdf"), Color("efa956"), Color("ff806b"),
	Color("ffcf61"), Color("b4dc7b"), Color("71d990")]
const BRASS := Color("f5b946")
const INK := Color("234450")
const AQUA := Color("28b8b2")
const WOOD := Color("a65a30")

var slot := -1
var held: Plant
var models: Array[Mesh] = []
var swing := 0.0

func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	models.append(_spade())
	models.append(_can())
	for i in 4:
		models.append(_packet(TINT[i + 2]))
	models.append(_pot())

func equip(index: int, plant: Plant) -> void:
	if index == slot and plant == held:
		return
	slot = index
	held = plant
	mesh = models[slot] if slot < 2 or held else null
	swing = 0.14

func use_tool() -> void:
	swing = 0.38

func _process(delta: float) -> void:
	if not is_visible_in_tree() or not mesh:
		return
	swing = maxf(0, swing - delta)
	var t := sin(PI * swing / 0.38)
	var screen := get_viewport().get_visible_rect().size
	var aspect := clampf(screen.x / maxf(1,screen.y), 0.9, 2.0)
	position = Vector3(0.255 * aspect, -0.245 - 0.046 * t, -0.52 - t * 0.05)
	rotation = Vector3(-0.15 - t * 0.5, 0.25, (0.50 if slot == 0 else 0.09) + t * 0.35)

func _spade() -> Mesh:
	var g := Geo.new()
	g.rod(Vector3(0,-0.36,0), Vector3(0,0.12,0), 0.019, WOOD, 0.016, 8)
	for y in [-0.05, 0.046]:
		g.rod(Vector3(0,y,0), Vector3(0,y+0.021,0), 0.022, BRASS, 0.022, 8)
	var center := Vector3(0,0.149,0.027)
	var edge := [Vector3(-0.067,0.08,0), Vector3(0.067,0.08,0), Vector3(0.064,0.19,0),
		Vector3(0,0.26,0), Vector3(-0.064,0.19,0)]
	for i in edge.size():
		var a: Vector3 = edge[i]
		var b: Vector3 = edge[(i+1) % edge.size()]
		g.triangle(a, b, center, Color("8baebb") if i % 2 else Color("bcd6d8"))
		g.rod(a, b, 0.0045, Color("e6ffff"), 0.0045, 5)
	g.rod(Vector3(0,0.066,0), center, 0.024, INK, 0.008)
	return g.mesh()

func _can() -> Mesh:
	var g := Geo.new()
	g.rod(Vector3(0,-0.105,0), Vector3(0,0.085,0), 0.113, AQUA, 0.096, 12)
	for y in [-0.095, 0.075]:
		g.rod(Vector3(0,y,0), Vector3(0,y+0.011,0), 0.117 if y < 0 else 0.102, INK, -1, 12)
	g.rod(Vector3(0,0.087,0), Vector3(0,0.090,0), 0.081, Color("63ecff"), -1, 12)
	var spout := Vector3(-0.24,0.087,0)
	g.rod(Vector3(-0.055,-0.056,0), spout, 0.043, AQUA, 0.017, 8)
	g.rod(spout, spout + Vector3(-0.035,0.03,0), 0.02, BRASS, 0.046, 9)
	for side in [-1,1]:
		g.rod(Vector3(0.089*side,0.06,0), Vector3(0.063*side,0.184,0), 0.011, INK)
	g.rod(Vector3(-0.072,0.184,0), Vector3(0.072,0.184,0), 0.017, BRASS, -1, 8)
	g.lump(Vector3(0.0,0.0,0.11), Vector3(0.033,0.043,0.009), Color("fff1bf"))
	return g.mesh()

func _packet(color: Color) -> Mesh:
	var g := Geo.new()
	g.box(Vector3.ZERO, Vector3(0.17,0.21,0.035), Color("ffedc1"))
	g.box(Vector3(0,0.085,0), Vector3(0.18,0.044,0.041), color)
	g.box(Vector3(0,-0.07,0.018), Vector3(0.12,0.013,0.004), INK)
	g.lump(Vector3(0,-0.009,0.02), Vector3(0.046,0.044,0.012), color, 8)
	g.lump(Vector3(0.018,0.034,0.024), Vector3(0.025,0.014,0.009), Color("58ac52"))
	return g.mesh()

func _pot() -> Mesh:
	var g := Geo.new()
	g.rod(Vector3(0,-0.09,0), Vector3(0,0.035,0), 0.062, Color("ba5c39"), 0.094, 9)
	g.rod(Vector3(0,0.024,0), Vector3(0,0.049,0), 0.10, Color("f39e5d"), -1, 9)
	g.rod(Vector3(0,0.05,0), Vector3(0,0.051,0), 0.083, Color("60362a"), -1, 9)
	g.rod(Vector3.ZERO, Vector3(0,0.17,0), 0.009, Color("4b961f"))
	for i in 5:
		g.leaf(Vector3(0,0.082+i*0.018,0), Vector3(cos(i*2.4)*0.116,0.14+i*0.012,sin(i*2.4)*0.116),
			0.035, Color("93d953") if i%2 else Color("4db552"), 0.027)
	return g.mesh()
