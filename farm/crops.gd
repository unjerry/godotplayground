## All dimensions are local to a 1.52 m plot. Stage 3 denotes a ripe crop.
extends RefCounted

const Geo = preload("res://farm/geometry.gd")
const Sim = preload("res://farm/simulation.gd")
const GREEN = [Color("428549"), Color("7ab939"), Color("a1cb39"), Color("4a9d4e")]
const WOOD = Color("ac653d")
const DARK = Color("234655")
const MINT = Color("31cbb2")
const YELLOW = Color("ffaf3b")

var cache := {}
var _fruit_scale: float
var _hue_shift: float

## Optional variant for a group of plants. The flat farm and mesh baker use the originals.
func _init(fruit_scale := 1.0, hue_shift := 0.0) -> void:
	_fruit_scale = fruit_scale
	_hue_shift = hue_shift

func _tint(base: Color) -> Color:
	if _hue_shift == 0.0:
		return base
	return Color.from_hsv(fposmod(base.h + _hue_shift, 1.0), base.s, base.v)

func get_model(kind: int, stage: int) -> Mesh:
	var key := kind * 10 + stage
	if not cache.has(key):
		var g := Geo.new()
		match kind:
			0: _potatoes(g, stage)
			1: _tomatoes(g, stage)
			2, 3: _grain(g, stage, kind == 3)
			Sim.SPRINKLER: _sprinkler(g)
			Sim.REAPER: _reaper(g)
		cache[key] = g.mesh()
	return cache[key]

func _potatoes(g: Geo, stage: int) -> void:
	var scale_factor := 0.26 + 0.23 * stage
	for i in 4:
		var root := Vector3((i % 2 - 0.5) * 0.72, 0.02, (floori(i / 2.0) - 0.5) * 0.68)
		var center := root + Vector3.UP * 0.24 * scale_factor
		g.rod(root, center, 0.031, GREEN[0], 0.02, 4)
		for j in 9:
			var a := i + j * 2.4
			var dir := Vector3(cos(a), 0.15 * (j % 4) - 0.12, sin(a))
			g.leaf(center, center + dir * 0.38 * scale_factor, 0.13 * scale_factor, GREEN[j % 4], 0.1 * scale_factor)
		if stage > 0:
			g.lump(center + Vector3.UP * 0.11, Vector3(0.18, 0.14, 0.19) * scale_factor, GREEN[1], 5)
		if stage >= 2:
			for j in 3:
				var pos := center + Vector3(0.13 * cos(j * 2.1), 0.22, 0.13 * sin(j * 2.1))
				g.lump(pos, Vector3(0.069, 0.058, 0.067), Color("fff7de"), 4)
				g.lump(pos + Vector3.UP * 0.04, Vector3.ONE * 0.031, YELLOW, 4)
		if stage == 3:
			for j in 2:
				var pos := root + Vector3(j * 0.27 - 0.16, 0.085, 0.19 + sin(i) * 0.06)
				g.lump(pos, Vector3(0.17, 0.125, 0.145) * _fruit_scale, _tint(Color("ecad59") if j else Color("f6c477")), 7, i)
				g.lump(pos + Vector3(0.06, 0.112, 0.02) * _fruit_scale, Vector3.ONE * 0.023, WOOD, 4)

func _tomatoes(g: Geo, stage: int) -> void:
	var h := 0.19 + stage * 0.29
	if stage > 0:
		for x in [-0.56, 0.56]:
			g.rod(Vector3(x, 0, 0), Vector3(x, 1.24, 0), 0.039, WOOD, 0.032, 5)
		g.box(Vector3(0, 1.1, 0), Vector3(1.34, 0.058, 0.062), Color("e5ad68"))
	for i in 4:
		var root := Vector3((i % 2 - 0.5) * 0.68, 0, (floori(i / 2.0) - 0.5) * 0.57)
		var end := root + Vector3(0.07 * sin(i * 5), h, -root.z * 0.25)
		g.rod(root, end, 0.036, GREEN[0], 0.015, 5)
		for j in 4 + stage * 3:
			var a := i + j * 2.4
			var branch := root.lerp(end, 0.2 + j * 0.8 / (4 + stage * 3))
			var dir := Vector3(cos(a), 0.22, sin(a))
			g.leaf(branch, branch + dir * minf(0.37, h), minf(0.115, h * 0.26), GREEN[(i+j) % 4], 0.075)
			if j % 3 == 2 and stage >= 2:
				var fruit := branch + dir * 0.225
				var r := (0.132 if stage == 3 else 0.081) * _fruit_scale
				g.lump(fruit, Vector3(r, r, r), _tint(Color("fa3826") if stage == 3 else Color("ed9726")), 7)
				g.lump(fruit + Vector3.UP * r, Vector3(r, r * 0.3, r) * 0.56, GREEN[0], 5)

func _grain(g: Geo, stage: int, rice: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 713 if rice else 817
	for i in 16:
		var root := Vector3((i % 4 - 1.5) * 0.34, 0, (floori(i / 4.0) - 1.5) * 0.34)
		for j in 3:
			var a := i + TAU / 3 * j
			var dir := Vector3(cos(a), 0, sin(a))
			var h := (0.13 + stage * (0.21 if rice else 0.25)) * rng.randf_range(0.78, 1.1)
			var tip := root + Vector3.UP * h + dir * 0.104
			var stem := Color("78b83e") if rice else Color("edaa2d")
			if stage < 3:
				stem = GREEN[(i+j) % 4]
			g.rod(root, tip, 0.017, stem, 0.012, 3)
			g.leaf(root, root + dir * 0.22 + Vector3.UP * h * 0.8, 0.046, stem.lightened(0.13), h * 0.2)
			if stage < 2:
				continue
			var gold := Color("ffe585") if rice else Color("ffce46")
			if stage == 2:
				gold = Color("bed657")
			else:
				gold = _tint(gold)
			if rice:
				var bend := tip + dir * 0.104 + Vector3.UP * 0.095
				g.rod(tip, bend, 0.014, stem, 0.01, 3)
				g.rod(bend, bend + dir * 0.095 - Vector3.UP * 0.155, 0.045 * _fruit_scale, gold, 0.02 * _fruit_scale, 5)
			else:
				var end := tip + dir * 0.048 + Vector3.UP * 0.245
				g.rod(tip, end, 0.075 * _fruit_scale, gold, 0.026 * _fruit_scale, 5)
				g.rod(end, end + Vector3.UP * 0.11, 0.015, Color("fff5a0"), 0.0, 3)

func _sprinkler(g: Geo) -> void:
	g.rod(Vector3.ZERO, Vector3.UP * 0.18, 0.44, DARK, 0.37, 8)
	g.rod(Vector3.UP * 0.18, Vector3.UP * 0.75, 0.15, Color("dae9e1"), 0.11)
	g.rod(Vector3.UP * 0.6, Vector3.UP * 0.8, 0.26, MINT, 0.26, 8)
	g.box(Vector3.UP * 0.86, Vector3(1.05, 0.11, 0.13), DARK)
	g.lump(Vector3.UP * 0.96, Vector3(0.19, 0.13, 0.19), YELLOW)
	for x in [-0.48, 0.48]:
		g.box(Vector3(x, 0.92, 0), Vector3(0.14, 0.22, 0.18), MINT)

func _reaper(g: Geo) -> void:
	g.box(Vector3.UP * 0.45, Vector3(0.9, 0.6, 0.72), YELLOW)
	g.box(Vector3(0, 0.79, 0.1), Vector3(0.71, 0.27, 0.53), DARK)
	g.box(Vector3(0, 0.79, 0.37), Vector3(0.52, 0.11, 0.04), MINT)
	g.box(Vector3(0, 0.97, 0.08), Vector3(0.88, 0.1, 0.69), Color("fff7de"))
	g.rod(Vector3(-0.45, 0.32, 0.52), Vector3(0.45, 0.32, 0.52), 0.16, Color("d65229"), 0.16, 8)
	for i in 7:
		g.box(Vector3(i * 0.16 - 0.48, 0.2, 0.55), Vector3(0.058, 0.1, 0.32), DARK)
	for x in [-0.47, 0.47]:
		g.box(Vector3(x, 0.24, 0), Vector3(0.19, 0.41, 0.92), DARK)
		for z in [-0.26, 0.26]:
			g.rod(Vector3(x, 0.23, z), Vector3(x * 1.23, 0.23, z), 0.16, Color("687d82"), 0.16, 8)
