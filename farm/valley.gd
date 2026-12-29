## Static landscape in world metres. Keep decorative detail out of the simulation.
extends Node3D
const Geo = preload("res://farm/geometry.gd")
const TIMBER = Color("885034")
const PLANK = Color("c5864d")
const PALE = Color("ffe4ac")
const ROOF = Color("bd4032")
const LAWN = Color("83b955")
const BLUE = Color("235360")
const STONE = Color("a8a388")
const WHITE = Color("fff3d4")
const PATH = Color("e5b774")

var rng := RandomNumberGenerator.new()
var g := Geo.new()
var sails: Node3D
var ripples: Node3D
var solid := StaticBody3D.new()

func _ready() -> void:
	rng.seed = 450
	add_child(solid)
	solid.name = "Collisions"
	_ground()
	_river()
	_buildings()
	_fences()
	_woods()
	g.place(self, "Meadow")
	g = null

func _process(delta: float) -> void:
	sails.rotate_z(delta * 0.47)
	ripples.position.z = sin(Time.get_ticks_msec() * 0.00073) * 0.42

func _block(pos: Vector3, size: Vector3) -> void:
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	solid.add_child(collider)
	collider.position = pos

func _ground() -> void:
	g.box(Vector3(-16.75, -0.5, 0), Vector3(52, 1, 84), LAWN)
	g.box(Vector3(29.5, -0.5, 0), Vector3(32, 1, 84), LAWN)
	_block(Vector3(0, -0.5, 0), Vector3(74, 1, 65))
	for x in [-15, 16]:
		_block(Vector3(x, 2, 0), Vector3(0.25, 4, 25))
	for z in [-11, 11]:
		_block(Vector3(0, 2, z), Vector3(33, 4, 0.25))
	g.box(Vector3(-0.2, 0.003, -3.72), Vector3(35, 0.02, 1.28), PATH)
	g.box(Vector3(-7.3, 0.003, 1.4), Vector3(1.42, 0.02, 11.6), PATH)
	g.box(Vector3(-1, 0.004, 7.07), Vector3(14, 0.02, 1.1), PATH)
	g.box(Vector3(0, 0.005, 1.5), Vector3(12.96, 0.02, 10.36), Color("daad70"))
	for i in 270:
		var x := rng.randf_range(-15, 9.18)
		var z := rng.randf_range(-4.37, -3.14)
		if i % 2:
			x = rng.randf_range(-7.85, -6.69)
			z = rng.randf_range(-2.87, 7.36)
		g.box(Vector3(x, 0.019, z), Vector3(rng.randf_range(0.04, 0.27), 0.009, 0.066), Color("d2a168") if i % 3 else Color("f9dc9e"))
	for i in 2550:
		var x := rng.randf_range(-25, 22)
		var z := rng.randf_range(-19, 20)
		if (x > 9.0 and x < 13.65) or absf(z + 3.72) < 0.79:
			continue
		if x > -8.13 and x < 6.7 and z > -4.5 and z < 7.95:
			continue
		var p := Vector3(x, 0.013 + rng.randf() * 0.011, z)
		var c := [Color("73ad49"), Color("9dcc59"), Color("77b357"), Color("abce61")][i % 4] as Color
		if i % 5 == 0:
			g.rod(p - Vector3.UP * 0.04, p, rng.randf_range(0.34, 1.25), c, -1, 8)
		else:
			g.box(p, Vector3(rng.randf_range(0.06, 0.3), 0.02, rng.randf_range(0.05, 0.17)), c)
		if i % 4 == 0:
			_grass(p, i)

func _grass(pos: Vector3, seed_id: int) -> void:
	for j in 4:
		var a := j * 2.4 + seed_id
		var s := rng.randf_range(0.11, 0.32)
		var p := pos + Vector3(sin(a), 0, cos(a)) * s
		g.leaf(p, p + Vector3(0.13 * sin(a), s * 0.86, 0.13 * cos(a)), 0.039, Color("689f37"), 0.07)
		if seed_id % 3 == 0:
			g.lump(p + Vector3.UP * s, Vector3(0.069, 0.05, 0.069), [WHITE, Color("ffa42e"), Color("fe7666")][seed_id % 5 % 3], 4)

func _river() -> void:
	g.box(Vector3(11.38, -0.52, 0), Vector3(4.4, 0.68, 84), Color("36aab4"))
	for x in [9.56, 13.18]:
		g.box(Vector3(x, -0.237, 0), Vector3(0.73, 0.15, 82), Color("6cd4bf"))
		for s in [-1, 1]:
			var end := -10.0 if s < 0 else 11.0
			var start: float = -3.72 + s * 0.75
			_block(Vector3(x, 0, (end + start) * 0.5), Vector3(0.56, 3, absf(end - start)))
		for i in 83:
			var z := i * 0.45 - 18.0
			if absf(z + 3.72) < 1:
				continue
			var p := Vector3(x + rng.randf_range(-0.34, 0.34), -0.135, z)
			g.lump(p, Vector3(0.38, rng.randf_range(0.14, 0.46), 0.45), [STONE, Color("cbba91"), Color("819383")][i % 3], 6, z)
			if i % 3 == 0:
				for j in 3:
					var v := p + Vector3(0.13 * j, 0, 0.12 * j)
					var tip := v + Vector3(0, rng.randf_range(0.52, 0.96), 0.04)
					g.rod(v, tip, 0.022, Color("5e9745"), 0.019, 4)
					g.rod(tip, tip + Vector3.UP * 0.23, 0.052, TIMBER, -1, 5)
	var water := Geo.new()
	for i in 150:
		var p := Vector3(rng.randf_range(9.94, 12.77), -0.153, rng.randf_range(-18, 19))
		water.box(p, Vector3(rng.randf_range(0.064, 0.34), 0.02, 0.046), Color("adf3dc") if i % 3 else Color("81dfd4"))
	ripples = water.place(self, "Ripples")
	for i in 19:
		g.box(Vector3(8.76 + 0.29 * i, 0.042, -3.72), Vector3(0.275, 0.14, 1.72), PLANK if i % 2 else Color("d69a58"))
	for z in [-4.56, -2.91]:
		for i in 5:
			g.box(Vector3(9.0 + 1.2 * i, 0.27, z), Vector3(0.16, 0.87, 0.16), TIMBER)
		g.box(Vector3(11.4, 0.61, z), Vector3(5, 0.105, 0.123), PLANK)
		_block(Vector3(11.4, 0.49, z), Vector3(5, 1.5, 0.15))

func _buildings() -> void:
	var mill := Vector3(-9.65, 0, -1.32)
	g.offset = mill
	g.rotation = Basis(Vector3.UP, 0.63)
	g.rod(Vector3.ZERO, Vector3.UP * 4.07, 1.36, WHITE, 0.87, 12)
	g.rod(Vector3.ZERO, Vector3.UP * 0.37, 1.4, STONE, 1.36, 12)
	g.rod(Vector3.UP * 3.92, Vector3.UP * 4.16, 1.2, ROOF, 1.18, 12)
	g.rod(Vector3.UP * 4.15, Vector3.UP * 5.33, 1.19, Color("ec5732"), 0.12, 12)
	g.lump(Vector3.UP * 5.39, Vector3.ONE * 0.17, Color("ffbc50"))
	g.box(Vector3(0, 0.72, 1.26), Vector3(0.85, 1.44, 0.168), TIMBER)
	for j in 8:
		g.rotation = Basis(Vector3.UP, j * PI / 4.0 + 0.63)
		g.box(Vector3(0, 2.69, 1.04), Vector3(0.39, 0.58, 0.076), BLUE)
		g.box(Vector3(0, 2.38, 1.075), Vector3(0.49, 0.082, 0.19), TIMBER)
		g.box(Vector3(0, 2.7, 1.09), Vector3(0.053, 0.57, 0.04), PALE)
		g.box(Vector3(0, 2.7, 1.09), Vector3(0.39, 0.05, 0.04), PALE)
	var rotor := Geo.new()
	for i in 4:
		rotor.rotation = Basis(Vector3.BACK, PI * 0.5 * i)
		rotor.box(Vector3(0, 1.29, 0), Vector3(0.119, 2.58, 0.143), TIMBER)
		rotor.box(Vector3(0.28, 1.61, 0), Vector3(0.49, 1.85, 0.064), WHITE)
		rotor.box(Vector3(0.55, 1.61, 0), Vector3(0.066, 1.93, 0.09), PLANK)
		for j in 6:
			rotor.box(Vector3(0.29, j * 0.37 + 0.69, 0.054), Vector3(0.56, 0.055, 0.047), PLANK)
	rotor.rod(Vector3(0, 0, -0.81), Vector3(0, 0, 0.24), 0.24, BLUE, 0.21, 12)
	rotor.lump(Vector3(0, 0, 0.24), Vector3.ONE * 0.19, Color("ffb139"))
	sails = rotor.place(self, "Sails", mill + Vector3(0.95, 3.34, 1.31))
	sails.rotation = Vector3(0, 0.63, 0.59)
	_block(mill + Vector3.UP * 1.75, Vector3(2.53, 3.5, 2.53))

	g.offset = Vector3(-11.8, 0, 4.3)
	g.rotation = Basis(Vector3.UP, PI / 2)
	_block(g.offset + Vector3.UP * 1.54, Vector3(4.5, 3.1, 4))
	g.box(Vector3.UP * 1.28, Vector3(4, 2.56, 4.5), Color("c9482b"))
	for j in 17:
		g.box(Vector3(j * 0.24 - 1.92, 1.28, 2.27), Vector3(0.089, 2.56, 0.076), Color("e4613c"))
	for side in [-1, 1]:
		g.box(Vector3(side * 1.08, 3.26, 0), Vector3(2.74, 0.22, 5.06), BLUE, Basis(Vector3.BACK, -side * 0.6))
		g.box(Vector3(side * 1.08, 3.23, 2.52), Vector3(2.76, 0.19, 0.18), WHITE, Basis(Vector3.BACK, -side * 0.6))
		g.box(Vector3(side * 1.92, 1.28, 2.3), Vector3(0.16, 2.64, 0.13), WHITE)
		g.box(Vector3(side * 0.54, 1.02, 2.35), Vector3(1.05, 2.04, 0.1), TIMBER)
		g.box(Vector3(side * 0.54, 1.02, 2.43), Vector3(0.11, 2.16, 0.09), PALE, Basis(Vector3.BACK, side * 0.46))
		g.box(Vector3(side * 1.1, 1.08, 2.4), Vector3(0.12, 2.19, 0.13), WHITE)
	g.triangle(Vector3(-2, 2.52, 2.25), Vector3(2, 2.52, 2.25), Vector3(0, 4, 2.25), ROOF)
	g.box(Vector3(0, 2.24, 2.39), Vector3(2.64, 0.16, 0.18), WHITE)
	g.box(Vector3(0, 3.04, 2.28), Vector3(0.78, 0.7, 0.1), PALE)
	g.box(Vector3(0, 3.04, 2.34), Vector3(0.63, 0.55, 0.1), BLUE)
	g.rotation = Basis.IDENTITY
	for x in [-6.4, -4.48]:
		g.offset = Vector3(x, 0, -7.5)
		g.rod(Vector3.ZERO, Vector3.UP * 3.28, 0.89, WHITE, -1, 12)
		g.rod(Vector3.UP * 3.28, Vector3.UP * 4.04, 1.06, ROOF, 0.1, 12)
		for y in [0.19, 1.4, 2.6, 3.23]:
			g.rod(Vector3.UP * y, Vector3.UP * (y + 0.089), 0.916, BLUE, -1, 12)
		_block(g.offset + Vector3.UP * 1.7, Vector3(1.78, 3.4, 1.78))
	g.offset = Vector3.ZERO
	for i in 6:
		var b := Vector3(-8.66 + (i % 2) * 0.64, 0.31 + (0.57 if i >= 4 else 0.0), 5.56 + (i % 4) * 0.46)
		g.box(b, Vector3(1.15, 0.57, 0.81), Color("e7ad45"))
		for k in [-0.31, 0.31]:
			g.box(b + Vector3.RIGHT * k, Vector3(0.067, 0.59, 0.833), Color("956139"))

func _fence(a: Vector3, b: Vector3, n: int) -> void:
	for i in n + 1:
		var p := a.lerp(b, i / float(n))
		g.box(p + Vector3.UP * 0.426, Vector3(0.148, 0.85, 0.148), PLANK)
		g.box(p + Vector3.UP * 0.844, Vector3(0.167, 0.07, 0.17), PALE)
	var size := (b - a).abs() + Vector3(0.1, 0.14, 0.1)
	for y in [0.28, 0.667]:
		g.box((a+b)*0.5 + Vector3.UP * y, size, Color("edbb78"))
	_block((a+b)*0.5 + Vector3.UP * 0.35, Vector3(size.x, 0.84, size.z))

func _fences() -> void:
	_fence(Vector3(-6.3,0,7.88), Vector3(-1,0,7.88), 4)
	_fence(Vector3(1,0,7.88), Vector3(7,0,7.88), 4)
	_fence(Vector3(7.84,0,-2.36), Vector3(7.84,0,2.52), 4)
	_fence(Vector3(7.84,0,4.3), Vector3(7.84,0,7.88), 3)
	_fence(Vector3(-3.3,0,-8.04), Vector3(7.9,0,-8.04), 8)
	_fence(Vector3(-14.7,0,-3), Vector3(-10.8,0,-3), 3)

func _woods() -> void:
	for i in 370:
		var x := rng.randf_range(-32.0, 31.0)
		var z := rng.randf_range(-27.0, 24.0)
		if (x > -13.8 and x < 8.5 and z > -9.1 and z < 9.7) or absf(z + 3.72) < 1.48 or (x > 8.53 and x < 14.5):
			continue
		var p := Vector3(x, 0, z)
		var size := rng.randf_range(0.65, 1.54)
		var c: Color = [Color("227759"), Color("3c9959"), Color("4fa84e"), Color("7db244"), Color("b0c73f")][i % 5]
		if z > 9.0 and z < 14.0:
			size *= 0.6
		g.rod(p, p + Vector3.UP * 1.66 * size, size * 0.2, TIMBER, 0.085 * size)
		if absf(x) < 16 and absf(z) < 12:
			_block(p + Vector3.UP * 0.97, Vector3(0.52, 1.93, 0.52))
		if i % 3 == 0:
			for n in 3:
				var base := p + Vector3.UP * size * (0.73 + 0.69 * n)
				g.rod(base, base + Vector3.UP * size * 1.69, (1.03 - 0.196 * n) * size, c.lightened(n * 0.055), 0.0, 8)
		else:
			g.lump(p + Vector3.UP * 2.26 * size, Vector3(1.09, 1.39, 1.14) * size, c, 7, x)
			for j in 3:
				var q := p + Vector3(cos(j * 2.1 + x) * 0.73, 1.75, sin(j * 2.1 + x) * 0.73) * size
				g.lump(q, Vector3(0.79, 0.87, 0.81) * size, c.darkened(j * 0.086), 6, x)
	for i in 41:
		var p := Vector3(rng.randf_range(-52, 52), -2, rng.randf_range(-57, -34)).rotated(Vector3.UP, PI * 0.5 * (i % 4))
		g.lump(p, Vector3(16, rng.randf_range(7, 18), 14), Color("659a86"), 9, i)
	for i in 70:
		var p := Vector3(rng.randf_range(8.09, 8.94), 0.081, rng.randf_range(-2.41, 10.1))
		if i % 3 == 0:
			p = Vector3(rng.randf_range(-12, 9.16), 0.11, rng.randf_range(8.56, 9.31))
		g.lump(p, Vector3(0.46, 0.43, 0.54) * rng.randf_range(0.34, 1.14), [Color("579e44"), Color("b5d348"), Color("539644")][i % 3], 6, i)
