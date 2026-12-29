## godot --headless --path . --script res://tests/cubed_sphere_smoke.gd
extends SceneTree

const Sector = preload("res://cubed_sphere/sector.gd")
const Grid = preload("res://cubed_sphere/grid.gd")
const Layer = preload("res://cubed_sphere/layer.gd")
const Block = Sector.Block
const SECTOR = preload("res://cubed_sphere/sector.tscn")
const PLANET = preload("res://cubed_sphere/planet.tscn")
const PREVIEW = preload("res://cubed_sphere/preview.tscn")

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 12:
			push_error(label)

func _grid() -> void:
	var g := Grid.new(20.0, 1.8, true)
	for count in [2, 3, 5, 8]:
		var layout := Grid.new(10.0, 1.8, true, 5.0, count)
		for b in 8:
			var first: int = b * count
			var start := 10.0 + b * 5.0
			var ratio := pow((start + 5.0) / start, 1.0 / count)
			_check(is_equal_approx(layout.radius_at(first), start), "Band start")
			for j in count:
				var k: int = first + j
				_check(layout.resolution(k) == layout.resolution(first), "Constant angular grid")
				_check(is_equal_approx(layout.radius_at(k + 1) / layout.radius_at(k), ratio), "Similar layers")
		_check(is_equal_approx(layout.radius_at(8 * count), 50.0), "Independent outer radius")
	_check(g.resolution(0) == 16 and g.resolution(3) == 20 and g.resolution(6) == 24, "Grid changes at bands")
	for k in [0, 1, 2, 4, 10, 30]:
		var n := g.resolution(k)
		var width := sqrt(TAU / 3.0) * g.band_start(k) / n
		_check(absf(width - g.pitch) < 0.06, "Stable mean size")
		for f in 6:
			for t in n:
				var border := [Vector4i(f, t, 0, k), Vector4i(f, n - 1, t, k),
						Vector4i(f, t, n - 1, k), Vector4i(f, 0, t, k)]
				for side in 4:
					var cell: Vector4i = border[side]
					var other := g.neighbor(cell, side)
					var joined := false
					for back in 4:
						if g.neighbor(other, back) == cell:
							var edge := g.edge(other, back, true)
							edge.reverse()
							joined = edge == g.edge(cell, side, true)
					_check(other.x != f and joined, "Reciprocal seam %s -> %s" % [cell, other])
		var anchor := g.surface_transform(Vector4i(0, n - 1, 0, k))
		_check(g.cell_in_direction(anchor.origin, k) == Vector4i(0, n - 1, 0, k), "Direction to spawn cell")
		_check(anchor.basis.y.is_equal_approx(anchor.origin.normalized()) and
				anchor.basis.get_scale().is_equal_approx(Vector3.ONE) and
				is_equal_approx(anchor.basis.determinant(), 1.0), "Unit building frame")
	var single := Grid.new(20.0, 1.8, false)
	_check(single.neighbor(Vector4i.ZERO, 3) == Grid.INVALID, "No wrap in one sector")

# 检查实际三角形的每条有向边是否恰有一条反向边，连弧上的分割点也必须一致。
func _closed(parts: Array) -> void:
	var points := PackedVector3Array()
	for layer: Layer in parts:
		points.append_array(layer.mesh.get_faces())
	var ids := {}
	var directed := {}
	var good := true
	for i in range(0, points.size(), 3):
		var a := points[i]
		var normal := (points[i + 2] - a).cross(points[i + 1] - a)
		good = good and not normal.is_zero_approx()
		for j in 3:
			var u := points[i + j]
			var v := points[i + (j + 1) % 3]
			if not ids.has(u):
				ids[u] = ids.size()
			if not ids.has(v):
				ids[v] = ids.size()
			var key := Vector2i(ids[u], ids[v])
			good = good and not directed.has(key)
			directed[key] = true
	for key: Vector2i in directed:
		good = good and directed.has(Vector2i(key.y, key.x))
	_check(good, "Closed surface without T-junctions: " + parts[0].name)

func _triangles(layer: Layer, side: int) -> Dictionary:
	var points := layer.mesh.get_faces()
	var result := {}
	for i in layer._sides.size():
		if layer._sides[i] == side:
			var a := points[i * 3]
			var b := points[i * 3 + 1]
			var c := points[i * 3 + 2]
			result[[a, b, c] if side == Grid.OUT else [a, c, b]] = true
	return result

func _mesh(full: bool) -> void:
	var s: Sector = PLANET.instantiate() if full else SECTOR.instantiate()
	s.core_radius = 6.0
	s.initial_layers = 4
	root.add_child(s)
	_check(s.full_sphere == full, "Scene preset")
	var core: Layer = s.get_node("Core")
	_closed([core])
	var outer := _triangles(core, Grid.OUT)
	for k in s.initial_layers:
		var parts := []
		var inner := {}
		var next := {}
		for f in s.grid.face_count:
			var layer: Layer = s._layers[Vector2i(k, f)]
			parts.append(layer)
			inner.merge(_triangles(layer, Grid.INWARD))
			next.merge(_triangles(layer, Grid.OUT))
			for side in 4:
				_check(layer._sides.has(side) != full, "Only sector has boundary walls")
		_closed(parts)
		_check(outer.size() > 0 and outer == inner, "Coincident opposing caps are retained")
		outer = next
	if full:
		var seam := Vector4i(0, 0, 1, 0)
		var adjoining := s.grid.neighbor(seam, 3)
		var touched: Layer = s._layers[Vector2i(0, adjoining.x)]
		var other: Layer = s._layers[Vector2i(0, 2)]
		var untouched := other.mesh
		s.dig(seam)
		_check(touched._sides.has(1) and other.mesh == untouched, "Expose just the adjoining wall")
		s.set_block(seam, Block.GRASS)
		_check(not touched._sides.has(1), "Restore across the seam")
	s.free()

func _radial(s: Sector, face: int, uv: Vector2) -> Dictionary:
	var dir := s.grid.direction(face, uv.x, uv.y)
	return s.pick(s.to_global(dir * 100.0), s.global_basis * -dir)

func _edits() -> void:
	var s: Sector = SECTOR.instantiate()
	s.core_radius = 20.0
	s.initial_layers = 0
	s.position = Vector3(3, -9, 15)
	s.rotation = Vector3(0.17, 0.76, 0.12)
	s.scale = Vector3(0.8, 1.4, 1.2)
	root.add_child(s)
	var log := []
	s.block_changed.connect(func(cell, old, kind): log.append([cell, old, kind]))
	var uv := Vector2(4.5, 4.5) / 16.0
	var bare := _radial(s, 0, uv)
	var base := Vector4i(0, 4, 4, 0)
	_check(bare.cell.w == -1 and bare.adjacent == base, "Transformed bare core ray")
	_check(s.dig(bare.cell) == Block.AIR and not s.set_block(bare.cell, Block.EARTH), "Core stays intact")
	_check(s.place(bare, Block.STONE) and not s.place(bare), "Start from core, no overwrite")
	_check(log == [[base, Block.AIR, Block.STONE]], "Signal only on a real edit")
	var layer: Layer = s.get_node("Layers").get_child(0)
	var base_mesh := layer.mesh
	var second := Vector4i(0, 4, 4, 1)
	var first_hit := _radial(s, 0, uv)
	_check(first_hit.adjacent == second and s.place(first_hit), "Aligned within band")
	_check(s.dig(second) == Block.GRASS, "Mine back within band")
	# 区间交界同一块 16 × 16 的顶面可搭到外侧 20 × 20 的四个不同目标。
	var boundary := Vector4i(0, 5, 5, 2)
	s.set_block(boundary, Block.STONE)
	for i in 2:
		for j in 2:
			var spot := (Vector2(5.15, 5.15) + Vector2(i, j) * 0.70) / 16.0
			var hit := _radial(s, 0, spot)
			var target := Vector4i(0, 6 + i, 6 + j, 3)
			_check(hit.cell == boundary and hit.side == Grid.OUT and hit.adjacent == target, "Point-dependent target")
			_check(s.place(hit, Block.COPPER) and _radial(s, 0, spot).cell == target, "Build across layers")
			_check(s.dig(target) == Block.COPPER and _radial(s, 0, spot).cell == boundary, "Mine back")
	s.dig(boundary)
	_check(layer.mesh == base_mesh and s.layer_count() == 1, "Only changed layer regenerated")
	var neighbor := s.grid.neighbor(base, 1)
	s.set_block(neighbor, Block.GRASS)
	_closed([layer])
	for i in layer._owners.size():
		var side := layer._sides[i]
		_check(not (layer._owners[i] == base and side == 1 or layer._owners[i] == neighbor and side == 3),
				"No shared wall")
	s.dig(neighbor)
	var direction := s.grid.direction(0, uv.x, uv.y)
	for k in range(1, 7):
		_check(s.place(_radial(s, 0, uv), Block.STONE), "Expand outward")
	var mid := s.grid.neighbor(base, Grid.OUT, direction)
	s.dig(mid)
	var start := s.to_global(direction * (s.grid.radius_at(1) + 0.5 * s.cell_size))
	var ceiling := s.pick(start, s.global_basis * direction)
	_check(ceiling.cell.w == 2 and ceiling.side == Grid.INWARD and ceiling.adjacent == mid, "Cave roof")
	_check(s.place(ceiling, Block.EARTH) and s.block_at(mid) == Block.EARTH, "Backfill from roof")
	_check(not s.set_block(Grid.INVALID, Block.STONE) and not s.set_block(base, Block.CORE), "Reject invalid edits")
	_check(s.pick(s.to_global(Vector3(0, 0, 55)), s.global_basis.z).is_empty(), "Miss")
	s.free()

func _key(scene, code: Key, down := true) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	scene._unhandled_input(event)

func _click(scene, pos: Vector2, button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.position = pos
	event.button_index = button
	for down in [true, false]:
		event.pressed = down
		scene._unhandled_input(event)

func _preview() -> void:
	var scene = PREVIEW.instantiate()
	scene.get_node("Sector").initial_layers = 5
	root.add_child(scene)
	await process_frame
	var sector: Sector = scene.model
	var pos: Vector2 = root.get_visible_rect().size * 0.5
	_check(not scene._hit(pos).is_empty(), "Preview frames the sector")
	_key(scene, KEY_PAGEDOWN)
	_check(sector.visible_layers == 4 and sector.layer_count() == 5, "Peel without deleting")
	_key(scene, KEY_PAGEUP)
	_check(sector.visible_layers == -1, "Restore entire shell")
	_key(scene, KEY_C)
	_check(scene._hit(pos).cell.w == -1, "Inspect core")
	_key(scene, KEY_C, false)
	_key(scene, KEY_0)
	_key(scene, KEY_4)
	scene._yaw = 0.0
	scene._pitch = 0.0
	scene._orbit()
	pos += Vector2(5, 6)
	var target: Vector4i = scene._hit(pos).adjacent
	_click(scene, pos, MOUSE_BUTTON_LEFT)
	_check(sector.block_at(target) == Block.COPPER, "Click from bare core")
	_key(scene, KEY_TAB)
	_check(scene.model.full_sphere and scene.model.terrain_material != sector.terrain_material, "Independent planet")
	_key(scene, KEY_TAB)
	_check(scene.model == sector and sector.block_at(target) == Block.COPPER, "Tab retains edits")
	_click(scene, pos, MOUSE_BUTTON_RIGHT)
	_check(sector.layer_count() == 0, "Remove last block")
	_key(scene, KEY_R)
	_check(sector.layer_count() == 5, "Restore initial layers")
	scene.free()

func _run() -> void:
	_grid()
	_mesh(false)
	_mesh(true)
	_edits()
	await _preview()
	print("Cubed sphere: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
