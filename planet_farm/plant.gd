## A seed, a growing plant and a transplant all refer to the same specimen.
extends RefCounted

const Genome = preload("res://flora_lab/genome.gd")
const Sim = preload("res://farm/simulation.gd")
const PRICE := [3, 6, 4, 8]
const TICKS := 12
const STAGES := ["幼苗", "生长", "结实", "成熟"]

var kind: int
var dna: Genome.Plant
var ticks := 0
var crossed := false
# Time remaining to the next tick while dry or in the bag. Zero means unscheduled.
var remaining := 0.0

func _init(species: int, genome: Genome.Plant) -> void:
	kind = species
	dna = genome

func title() -> String:
	return "%s #%d" % [Sim.CROPS[kind], dna.id]

func stage() -> int:
	return floori(ticks / 4.0)

func speed() -> float:
	return 0.75 + 0.5 * dna.strength(Genome.Trait.LIFT)

func amount() -> int:
	return 1 + roundi(2.0 * dna.strength(Genome.Trait.STABILITY))

func size_factor() -> float:
	return 0.80 + 0.20 * dna.strength(Genome.Trait.FOLD)

func pigment() -> int:
	return roundi(4.0 * dna.strength(Genome.Trait.RESONANCE))

func description() -> String:
	var sequence := PackedStringArray()
	for i in Genome.CODES.size():
		var pair := dna.genes[i]
		sequence.append("%s%d%d%s" % [Genome.CODES[i], pair.x, pair.y, "*" if i in dna.mutations else ""])
	return "%s    ×%.2f 速    产 %d 份" % [" ".join(sequence), speed(), amount()]

func sample_wait(rng: RandomNumberGenerator) -> float:
	return -log(maxf(1e-10, 1.0 - rng.randf())) * Sim.SECONDS[kind] / (TICKS * speed())

func data(wait: float) -> Dictionary:
	return {
		"id": dna.id, "kind": kind, "genes": dna.genes, "parents": dna.parents,
		"generation": dna.generation, "mutations": dna.mutations, "ticks": ticks,
		"crossed": crossed, "remaining": wait,
	}

static func valid(data_in: Variant) -> bool:
	if not data_in is Dictionary:
		return false
	var d: Dictionary = data_in
	for field in ["id", "kind", "generation", "ticks"]:
		if not d.get(field) is int or d[field] < 0:
			return false
	if d.id < 1 or d.kind >= PRICE.size() or d.ticks > TICKS:
		return false
	if not d.get("remaining") is float or not is_finite(d.remaining) or d.remaining < 0:
		return false
	if not d.get("parents") is Vector2i or not d.get("mutations") is PackedInt32Array:
		return false
	if not d.get("crossed") is bool or (d.crossed and d.ticks < TICKS):
		return false
	if not d.get("genes") is Array or d.genes.size() != Genome.CODES.size():
		return false
	for pair in d.genes:
		if not pair is Vector2i or pair.x < 0 or pair.y < 0 or pair.x > 9 or pair.y > 9:
			return false
	return true

func restore(d: Dictionary) -> void:
	dna.genes.assign(d.genes)
	dna.generation = d.generation
	dna.parents = d.parents
	dna.mutations = d.mutations
	ticks = d.ticks
	remaining = d.remaining
	crossed = d.crossed
