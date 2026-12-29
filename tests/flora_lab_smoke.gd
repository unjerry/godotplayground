## godot --headless --path . --fixed-fps 60 --script res://tests/flora_lab_smoke.gd
extends SceneTree

const Lab = preload("res://flora_lab/lab.tscn")
const Model = preload("res://flora_lab/lab_model.gd")
const Genome = preload("res://flora_lab/genome.gd")
const Rules = preload("res://flora_lab/rules.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _inheritance() -> void:
	var pair := Genome.founders()
	var rng := RandomNumberGenerator.new()
	rng.seed = 110
	var totals := Vector3i.ZERO
	var inherited := true
	for i in 4096:
		var child := Genome.cross(pair[0], pair[1], i + 3, Genome.Trait.FOLD, 0.8, 0.0, rng)
		totals.x += int(child.genes[0].x == 9)
		totals.y += int(child.genes[0].y == 3)
		totals.z += int(child.genes[1].y == 9)
		for j in 4:
			for k in 2:
				var p := pair[k].genes[j]
				inherited = inherited and child.genes[j][k] in [p.x, p.y]
	var rates := Vector3(totals) / 4096.0
	print("High rolls (F on A, F on B, L on B): ", rates)
	_check(inherited, "Without mutation each value comes from its own parent")
	_check(absf(rates.x - 0.8) < 0.03 and absf(rates.y - 0.8) < 0.03, "Both parents receive bias")
	_check(absf(rates.z - 0.5) < 0.03, "Untargeted locus stays unbiased")
	var bounded := true
	for i in 100:
		var child := Genome.cross(pair[0], pair[1], i + 3, 0, 0.5, 1.0, rng)
		for k in 4:
			var p := child.genes[k]
			bounded = bounded and mini(p.x, p.y) >= 0 and maxi(p.x, p.y) <= 9
		pair[0] = child
	_check(bounded, "Repeated mutation stays within 0..9")

func _economy() -> void:
	var r := Rules.new()
	var m := Model.new(r)
	var twin := Model.new(r)
	_check(m.plant.genes == twin.plant.genes, "Seeded first sample")
	_check(m.trial() == 4 and m.limits() == Vector2i(4, 4), "Unmodified bag")
	_check(not m.build(0) and not m.sow(), "No free upgrade or accidental replacement")
	var lineage := m.plant
	_check(m.keep(0) and not m.keep(1), "Keep a cutting only once")
	_check(m.harvest() and not m.harvest() and not m.keep(1), "Harvest consumes the crop")
	_check(not m.build(-1) and not m.build(3), "Reject invalid slots")
	var expected := lineage.extract(r)
	_check(m.build(Model.Device.RESONATOR) and m.inventory == Vector3.ZERO, "One fruit feeds one machine")
	_check(not m.build(Model.Device.BAG) and not m.discard(), "No duplicate spending")
	_check(is_equal_approx(m.bias(), 0.5 + expected.z * r.maximum_bias), "Instrument affects future draws")
	_check(m.sow() and not m.harvest(), "Cannot harvest during growth")
	_check(m.plant.parents.x == lineage.id and m.plant.generation == 2, "Retained parent is used")
	m.advance(-1.0)
	_check(m.progress == 0.0, "Negative time has no effect")
	m.advance(10.0)
	_check(m.harvest() and m.discard() and m.sow(), "Discard and plant again")
	var maxed := Genome.Plant.new(11, [Vector2i(9,9), Vector2i(9,9), Vector2i(9,9), Vector2i(9,9)])
	_check(maxed.extract(r) == Vector3.ONE, "Maximum strength")
	m.plant = maxed
	m.advance(10)
	m.harvest()
	m.build(Model.Device.BAG)
	_check(m.trial() == 4, "More capacity cannot lift heavier freight")
	m.sow()
	m.advance(10)
	m.harvest()
	_check(not m.build(Model.Device.BAG) and m.can_build(Model.Device.COATER), "Weaker item stays usable")
	_check(m.build(Model.Device.COATER) and m.trial() > 4, "Coating actually changes load limit")

func _click(scene: Node, name: String) -> void:
	var b: Button = scene.get_node("Desk/" + name)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = b.get_global_transform_with_canvas() * (b.size / 2.0)
		event.pressed = down
		root.push_input(event, true)

func _scene() -> void:
	var scene = Lab.instantiate()
	scene.rules = Rules.new()
	root.add_child(scene)
	await process_frame
	var m: Model = scene.model
	_check(scene.desk._get_tooltip(Vector2(400, 407)).contains("/ 18"), "Inspect formula")
	_click(scene, "Lift")
	_check(m.target == Genome.Trait.FOLD, "No instrument yet")
	_click(scene, "Action")
	_check(m.phase == Model.Phase.HARVESTED, "Click harvest")
	_click(scene, "Instrument")
	_click(scene, "Lift")
	_check(m.bias() > 0.5 and m.target == Genome.Trait.LIFT, "Select a target after crafting")
	_click(scene, "Action")
	_check(m.phase == Model.Phase.GROWING, "Start a cross")
	scene._process(3.0)
	_click(scene, "KeepB")
	_check(m.parents[1] == m.plant, "Use current plant as B")
	_click(scene, "Restore")
	_check(m.parents[1].id == 2 and m.sources.z == 3, "Restore parents, retain machine")
	_check(not m.keep(0), "Resetting parent stock does not duplicate cuttings")
	_click(scene, "Action")
	_click(scene, "Coater")
	_click(scene, "Fold")
	_click(scene, "Action")
	scene._process(3.0)
	_click(scene, "Action")
	_click(scene, "Bag")
	_click(scene, "Trial")
	print(scene.desk.note)
	_check(m.sources == Vector3i(5, 4, 3) and scene.desk.note.begins_with("试装"), "All three devices and trial")
	scene.free()

func _run() -> void:
	_inheritance()
	_economy()
	await _scene()
	print("Flora lab: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
