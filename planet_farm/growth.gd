## One deadline per watered, growing plant. No Node or per-frame timer per plot.
extends RefCounted

const Plant = preload("plant.gd")

class Bed:
	var cell: Vector4i
	var wet := false
	var plant: Plant
	var due := 0.0
	var index := -1

	func _init(at: Vector4i) -> void:
		cell = at

	func wait_at(now: float) -> float:
		return maxf(0.0, due - now) if index >= 0 else plant.remaining

var now := 0.0
var heap: Array[Bed] = []

func _swap(i: int, j: int) -> void:
	var temp := heap[i]
	heap[i] = heap[j]
	heap[j] = temp
	heap[i].index = i
	heap[j].index = j

func _rise(i: int) -> void:
	while i > 0:
		var parent := (i - 1) >> 1
		if heap[i].due >= heap[parent].due:
			break
		_swap(i, parent)
		i = parent

func schedule(bed: Bed, rng: RandomNumberGenerator) -> void:
	var p := bed.plant
	if bed.index >= 0 or not bed.wet or not p or p.ticks >= Plant.TICKS:
		return
	bed.due = now + (p.remaining if p.remaining > 0.0 else p.sample_wait(rng))
	p.remaining = 0.0
	bed.index = heap.size()
	heap.append(bed)
	_rise(bed.index)

func remove(bed: Bed) -> void:
	var i := bed.index
	if i == -1:
		return
	bed.plant.remaining = bed.wait_at(now)
	bed.index = -1
	var last: Bed = heap.pop_back()
	if i == heap.size():
		return
	heap[i] = last
	last.index = i
	_rise(i)
	if last.index != i:
		return
	while 2 * i + 1 < heap.size():
		var child := 2 * i + 1
		if child + 1 < heap.size() and heap[child + 1].due < heap[child].due:
			child += 1
		if heap[child].due >= heap[i].due:
			break
		_swap(i, child)
		i = child

func advance(delta: float, rng: RandomNumberGenerator, refresh: Callable) -> void:
	var until := now + delta
	while not heap.is_empty() and heap[0].due <= until:
		var bed := heap[0]
		now = bed.due
		remove(bed)
		bed.plant.ticks += 1
		schedule(bed, rng)
		if bed.plant.ticks % 4 == 0:
			refresh.call(bed.cell)
	now = until
