@tool
## 一株在田，一份收获，一份晶果只够制造一个模块。无场景依赖。
extends RefCounted

const Genome = preload("genome.gd")
const Rules = preload("rules.gd")
enum Device { BAG, COATER, RESONATOR }
enum Phase { GROWING, RIPE, HARVESTED, SPENT }

var rules: Rules
var parents := Genome.founders()
var plant: Genome.Plant
var phase := Phase.SPENT
var progress := 0.0
var target := Genome.Trait.FOLD
var inventory := Vector3.ZERO
var installed := Vector3.ZERO
var sources := Vector3i.ZERO
var cutting_taken := false
var _rng := RandomNumberGenerator.new()
var _serial := 2

func _init(config: Rules) -> void:
	rules = config
	_rng.seed = config.random_seed
	# 第一次打开已有一株可操作的成熟杂交样本。
	sow()
	advance(rules.growth_seconds)

func sow() -> bool:
	if phase != Phase.SPENT:
		return false
	_serial += 1
	plant = Genome.cross(parents[0], parents[1], _serial, target, bias(),
			rules.mutation_chance, _rng)
	cutting_taken = false
	progress = 0.0
	phase = Phase.GROWING
	return true

func advance(seconds: float) -> void:
	if phase == Phase.GROWING:
		progress = minf(1.0, progress + maxf(0.0, seconds) / rules.growth_seconds)
		if progress >= 1.0:
			phase = Phase.RIPE

func keep(slot: int) -> bool:
	if phase != Phase.RIPE or slot not in [0, 1] or cutting_taken:
		return false
	parents[slot] = plant
	cutting_taken = true
	return true

func harvest() -> bool:
	if phase != Phase.RIPE:
		return false
	inventory = plant.extract(rules)
	phase = Phase.HARVESTED
	return true

func can_build(device: int) -> bool:
	return phase == Phase.HARVESTED and device in [Device.BAG, Device.COATER, Device.RESONATOR] \
			and inventory[device] > installed[device]

func build(device: int) -> bool:
	if not can_build(device):
		return false
	installed[device] = inventory[device]
	sources[device] = plant.id
	return discard()

func discard() -> bool:
	if phase != Phase.HARVESTED:
		return false
	inventory = Vector3.ZERO
	phase = Phase.SPENT
	return true

func litres(fold: float = installed.x) -> float:
	return rules.bag_litres + rules.extra_litres * fold

func weight(lift: float = installed.y) -> float:
	return rules.crate_kg * (1.0 - rules.maximum_lift * lift)

func bias(signal_strength: float = installed.z) -> float:
	return 0.5 + rules.maximum_bias * signal_strength

# 分别算体积、负重能承受的箱数。取小者才能真的装下。
func limits() -> Vector2i:
	return Vector2i(floori(litres() / rules.crate_litres + 0.000001),
			floori(rules.load_limit / weight() + 0.000001))

func trial() -> int:
	var count := limits()
	return mini(count.x, count.y)
