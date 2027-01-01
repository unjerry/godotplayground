## godot --headless --path . --fixed-fps 60 --script res://tests/planet_farm_smoke.gd
extends SceneTree

const Scene = preload("res://planet_farm/play.tscn")
const Game = preload("res://planet_farm/game.gd")
const Garden = Game.Garden
const Layout = Game.Layout
const Block = Game.World.Block
const Save = Game.Save
const A := Vector4i(4, 281, 282, 255)
const B := Vector4i(4, 283, 282, 255)
const C := Vector4i(4, 282, 284, 255)
var checks := 0
var failures := 0
var tmp := "user://test_islet_%d.farm" % Time.get_ticks_usec()
var game: Game

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)

func _new() -> Garden:
	var g := Garden.new(Layout.new(100, 1, 384, 256, 0.1), 1701, 0)
	g.rng.seed = 1234
	return g

func _sites() -> void:
	var g := _new()
	var boundary := Vector4i(1, 260, 260, 294)
	g.edit(boundary, Block.EARTH)
	_check(not g.shovel(boundary) and g.beds.is_empty(), "Reject mismatched bands even with soil and air")
	_check(not g.shovel(Vector4i(0, 0, 0, 383)), "Build ceiling")
	_check(not g.shovel(Vector4i(0, 0, 0, -1)), "Core")
	g.edit(A + Garden.UP, Block.STONE)
	_check(not g.shovel(A), "Occupied air cell")
	g.edit(A + Garden.UP, Block.AIR)
	g.edit(A, Block.COPPER)
	_check(not g.shovel(A), "Copper is not soil")
	g.edit(A, Block.GRASS)
	_check(g.shovel(A) and g.shovel(A) and g.by_tile.is_empty(), "Dig and restore an empty pit")
	_check(g.shovel(A) and g.buy(2) and g.sow(A, 2), "Sow wheat")
	_check(g.edit(A, Block.AIR).is_empty() and g.edit(A + Garden.UP, Block.EARTH).is_empty(), "Protect support and above")
	_check(g.block_at(A) == Block.GRASS and g.block_at(A + Garden.UP) == Block.AIR, "No extra solid collision")
	_check(g.buy(1) and not g.sow(A, 1) and g.stock[1].size() == 1, "Do not spend a seed on a blocked plot")
	_check(not g.harvest(A) and not g.sell(), "Reject early harvest or sale")
	g.advance(1000)
	_check(g.beds[A].plant.ticks == 0, "Dry soil pauses growth")
	var before := g.cash
	g.cash = 2
	_check(not g.buy(0) and g.cash == 2 and g.stock[0].is_empty(), "No overdraft")
	g.cash = before

func _persistence() -> void:
	var g := _new()
	var s := Save.new(tmp)
	var dig := Vector4i(0, 2, 3, 255)
	g.edit(dig, Block.AIR)
	g.buy(3)
	g.shovel(A)
	g.water(A)
	g.sow(A, 3)
	g.advance(g.beds[A].due + 0.01)
	var rice: Garden.Plant = g.beds[A].plant
	var step := rice.ticks
	var wait: float = g.beds[A].due - g.growth.now
	_check(step > 0 and wait > 0, "Part-grown rice")
	g.shovel(A)
	g.advance(9999)
	_check(g.in_hand(4) == rice and rice.ticks == step and g.growth.heap.is_empty(), "Uproot cancels scheduled ticks")
	g.buy(2)
	_check(s.write(g, Vector3.RIGHT), "Write first save")
	var read := Save.new(tmp)
	var r := read.open(g.grid, 1701, 0)
	_check(not read.read_only and read.landing == Vector3.RIGHT and r.cash == g.cash, "Wallet and landing restored")
	_check(r.block_at(dig) == Block.AIR and r.changes.size() == 1 and not r.affected.is_empty(), "Rebuild terrain index")
	var moved := r.in_hand(4)
	_check(moved and moved.dna.genes == rice.dna.genes and moved.dna.id == rice.dna.id and moved.ticks == step, "Saved transplant identity")
	_check(r.in_hand(2).dna.genes == g.in_hand(2).dna.genes, "Seed DNA not rerolled")
	r.shovel(B)
	r.sow(B, 4)
	r.advance(500)
	_check(r.beds[A].wet and not r.beds[B].wet and moved.ticks == step, "Moisture stays in original pit")
	r.water(B)
	_check(is_equal_approx(r.beds[B].due - r.growth.now, wait), "Resume the same wait without rerolling")
	_check(read.write(r, Vector3.UP), "Second save rotates backup")
	var copy := Save.new(tmp).open(g.grid, 1701, 0)
	_check(copy.beds[B].plant.ticks == step and copy.growth.heap.size() == 1 and copy.stock[4].is_empty(), "Save wet growing bed only once")
	copy.advance(wait + 0.001)
	_check(copy.beds[B].plant.ticks > step, "Resumed deadline fires")
	var wrong := Save.new(tmp)
	wrong.open(g.grid, 333, 0)
	_check(wrong.read_only and not wrong.write(g, Vector3.UP), "Mismatched worlds cannot replace a save")
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	file.store_string("incomplete")
	file.close()
	var recovery := Save.new(tmp)
	var old := recovery.open(g.grid, 1701, 0)
	_check(recovery.from_backup and old.in_hand(4).ticks == step, "Recover older intact backup")
	_check(recovery.write(old, Vector3.UP) and FileAccess.file_exists(tmp+".bak"), "Keep good backup during recovery")
	for path in [tmp, tmp+".bak", tmp+".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)

func _breeding() -> void:
	var g := _new()
	g.mutation_chance = 0.0
	for c in [A, B, C]:
		g.buy(1)
		g.shovel(c)
		g.sow(c, 1)
		g.water(c)
	g.advance(300)
	_check(g.growth.heap.is_empty(), "Mature plants no longer tick")
	g.pollinate(A)
	g.pollinate(A)
	_check(g.stock[1].is_empty() and not g.pollen, "Same parent cancels selection")
	g.pollinate(A)
	_check(g.pollinate(B) and g.stock[1].size() == 1, "Cross a pair")
	var child := g.in_hand(1)
	_check(child.dna.parents == Vector2i(1, 2) and child.dna.generation == 1, "Pedigree")
	for k in 4:
		var a: Vector2i = g.beds[A].plant.dna.genes[k]
		var b: Vector2i = g.beds[B].plant.dna.genes[k]
		var pair := child.dna.genes[k]
		_check(pair.x in [a.x,a.y] and pair.y in [b.x,b.y], "Per-locus inheritance")
	g.shovel(A)
	g.sow(A, 4)
	g.pollinate(C)
	_check(not g.pollinate(A) and g.stock[1].size() == 1, "Cannot reset cross by lifting")
	for c in [A, B, C]:
		_check(g.harvest(c) and not g.harvest(c), "Harvest just once")
	var expected := g.cash + g.sale_value() + Garden.BONUS
	_check(g.sell() and g.cash == expected and not g.sell(), "Revenue and first order")
	_check(g.beds[A].plant.ticks == 4 and not g.beds[A].wet, "Tomato keeps root")
	g.water(A)
	g.advance(300)
	g.harvest(A)
	expected = g.cash + g.sale_value()
	_check(g.sell(1) and g.cash == expected, "No second order bonus")

func _many() -> void:
	var g := _new()
	g.cash = 100000
	for i in 512:
		var c := Vector4i(i%6, i, 9, 255)
		g.shovel(c)
		g.buy(i%4)
		g.sow(c, i%4)
		g.water(c)
	g.advance(0.5)
	for i in range(0,512,3):
		g.shovel(Vector4i(i%6, i, 9, 255))
	var ordered := true
	for i in g.growth.heap.size():
		var bed := g.growth.heap[i]
		ordered = ordered and bed.index == i and (i == 0 or bed.due >= g.growth.heap[(i-1)>>1].due)
	_check(ordered and g.growth.heap.size() == 341, "Indexed heap after removing 171 arbitrary plants")
	g.advance(300)
	var ripe := 0
	for bed: Garden.Bed in g.beds.values():
		if bed.plant and bed.plant.ticks == 12:
			ripe += 1
	_check(ripe == 341 and g.growth.heap.is_empty() and g.stock[4].size() == 171, "All due events, no phantom plants")

func _key(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.pressed = down
		e.keycode = k
		root.push_input(e, true)

func _click(pos := Vector2(400,300), button := MOUSE_BUTTON_LEFT) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = pos
		e.button_index = button
		e.pressed = down
		root.push_input(e, true)

func _button(label: String) -> void:
	_check(game.deck.buttons.has(label), "Button " + label)
	if game.deck.buttons.has(label):
		_click(game.deck.buttons[label].get_center())

func _frames(count := 3) -> void:
	for i in count:
		await physics_frame

func _scene() -> void:
	game = Scene.instantiate()
	var slot := "test_islet_scene_%d" % Time.get_ticks_usec()
	game.save_slot = slot
	root.add_child(game)
	var g := game.farm
	g.rng.seed = 120
	await _frames(130)
	_check(game.pilot.is_on_floor() and game._aim.get("cell") == C, "Spawn aiming at usable ground")
	_key(KEY_B)
	await _frames()
	_button("buy/0")
	await _frames()
	_check(g.cash == 27 and g.stock[0].size() == 1 and g.beds.is_empty(), "Shop click never leaks into world")
	_button("close/0")
	await _frames()
	_click()
	await _frames()
	_check(g.beds.has(C) and game.plots.visible_beds.has(C), "Click dig")
	_key(KEY_3)
	_click()
	await _frames()
	_check(game._aim.get("plant", false) and g.stock[0].is_empty(), "Aim at non-solid plant")
	_key(KEY_Q)
	_click()
	await _frames()
	_click(Vector2(400,300), MOUSE_BUTTON_RIGHT)
	await _frames()
	_check(g.changes.is_empty() and g.beds[C].plant, "Build and dig protection in game")
	var from_side := C + Vector4i(0, 1, 0, 1)
	game.terrain.change(from_side, Block.STONE)
	var side_hit := {"cell": from_side, "side": 3, "adjacent": C + Garden.UP}
	game._use_target(side_hit, MOUSE_BUTTON_LEFT)
	_check(g.changes.size() == 1 and g.block_at(C+Garden.UP) == Block.AIR, "Reject placement from side")
	game.terrain.change(from_side, Block.AIR)
	_key(KEY_Q)
	_key(KEY_2)
	_click()
	await _frames()
	_check(g.beds[C].wet and g.growth.heap.size() == 1, "Water with can")
	_key(KEY_1)
	_click()
	await _frames()
	_check(g.stock[4].size() == 1 and not g.beds[C].plant, "Click uproot")
	_key(KEY_I)
	await _frames()
	_button("equip/0")
	await _frames()
	_check(game.slot == 6 and game._captured and not g.beds[C].plant, "Bag equips without planting")
	_click()
	await _frames()
	_check(g.beds[C].plant and g.stock[4].is_empty(), "Transplant returns to ground")
	_key(KEY_G)
	game.land(Vector3.ONE)
	_key(KEY_G)
	await _frames(150)
	_check(game.plots.visible_beds.is_empty() and g.beds.has(C), "Unload mesh only")
	g.advance(200)
	_key(KEY_R)
	await _frames(150)
	_check(game.plots.visible_beds.has(C) and g.beds[C].plant.ticks == 12, "Restore mature crop after travel")
	var price: int = g.beds[C].plant.amount() * Garden.Sim.VALUE[0]
	_key(KEY_E)
	await _frames()
	_check(not g.beds[C].plant and g.sale_value() == price, "E harvest")
	_key(KEY_B)
	await _frames()
	_button("sell/-1")
	await _frames()
	_check(g.cash == 27 + price + (25 if g.sold >= 3 else 0) and g.sale_value() == 0, "Sell at shop")
	_button("buy/1")
	await _frames()
	_key(KEY_ESCAPE)
	await _frames()
	_check(g.stock[1].size() == 1 and game._captured, "Reinvest and resume")
	_key(KEY_4)
	_click()
	await _frames()
	_key(KEY_1)
	_click()
	await _frames()
	_check(g.stock[4].size() == 1, "Put new tomato into bag")
	var coins := g.cash
	var latest := g.in_hand(4).dna.id
	var path := game.storage.path
	game.free()
	await _frames()
	game = Scene.instantiate()
	game.save_slot = slot
	root.add_child(game)
	await _frames(130)
	_check(game.farm.cash == coins and game.plots.visible_beds.has(C), "Re-enter scene with saved terrain and wallet")
	_check(game.farm.in_hand(4) and game.farm.in_hand(4).dna.id == latest, "Re-enter with the exact transplant")
	_key(KEY_7)
	_click()
	await _frames()
	_check(game.farm.beds[C].plant and game.farm.beds[C].plant.dna.id == latest, "Replant after restart")
	var save_key := InputEventKey.new()
	save_key.pressed = true
	save_key.ctrl_pressed = true
	save_key.keycode = KEY_S
	root.push_input(save_key, true)
	_check(not game.farm.dirty and FileAccess.file_exists(path + ".bak"), "Ctrl+S makes a backup")
	game.free()
	for file in [path, path+".bak", path+".tmp"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)

func _run() -> void:
	_sites()
	_persistence()
	_breeding()
	_many()
	await _scene()
	print("Planet farm: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
