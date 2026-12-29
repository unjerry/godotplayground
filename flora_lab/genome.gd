@tool
## 虚构的成对数值。第一个数字来自亲本 A，第二个来自 B。
extends RefCounted

const Rules = preload("rules.gd")
enum Trait { FOLD, LIFT, STABILITY, RESONANCE }
const CODES := ["F", "L", "S", "R"]
const NAMES := ["折叠", "浮力", "稳定", "共鸣"]

class Plant:
	var id: int
	var generation: int
	var parents: Vector2i
	var genes: Array[Vector2i]
	var mutations := PackedInt32Array()

	func _init(number: int, alleles: Array[Vector2i]) -> void:
		id = number
		genes = alleles.duplicate()

	# 两个数取平均，再归一化到 [0, 1]。
	func strength(index: int) -> float:
		var pair := genes[index]
		return (pair.x + pair.y) / 18.0

	func efficiency(rules: Rules) -> float:
		return lerpf(rules.minimum_yield, 1.0, strength(Trait.STABILITY))

	# 成熟后可提取的三种效果。不同设备只读取自己需要的分量。
	func extract(rules: Rules) -> Vector3:
		return Vector3(strength(Trait.FOLD), strength(Trait.LIFT), strength(Trait.RESONANCE)) * efficiency(rules)

static func founders() -> Array[Plant]:
	return [
		Plant.new(1, [Vector2i(9, 7), Vector2i(1, 3), Vector2i(4, 8), Vector2i(2, 4)]),
		Plant.new(2, [Vector2i(1, 3), Vector2i(7, 9), Vector2i(8, 4), Vector2i(6, 8)])
	]

static func inherit_value(pair: Vector2i, high_probability: float, rng: RandomNumberGenerator) -> int:
	if rng.randf() < high_probability:
		return maxi(pair.x, pair.y)
	return mini(pair.x, pair.y)

static func cross(a: Plant, b: Plant, id: int, target: int, probability: float,
		mutation: float, rng: RandomNumberGenerator) -> Plant:
	var child := Plant.new(id, [])
	child.generation = maxi(a.generation, b.generation) + 1
	child.parents = Vector2i(a.id, b.id)
	for k in CODES.size():
		var p := probability if k == target else 0.5
		var pair := Vector2i(inherit_value(a.genes[k], p, rng), inherit_value(b.genes[k], p, rng))
		if rng.randf() < mutation:
			var side := rng.randi_range(0, 1)
			var step := 1 if rng.randi_range(0, 1) else -1
			var changed := clampi(pair[side] + step, 0, 9)
			if changed != pair[side]:
				child.mutations.append(k)
			pair[side] = changed
		child.genes.append(pair)
	return child
