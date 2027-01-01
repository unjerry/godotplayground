## Native value types preserve integer IDs, Vector4i keys and RNG state.
## Never deserialize objects. Load into a fresh Garden before adopting any changes.
extends RefCounted

const Garden = preload("garden.gd")
const Plant = Garden.Plant
const Layout = Garden.Layout
const VERSION := 1
const GENERATOR := 1
const HEADER := "ORCHARD"

var path: String
var warning := ""
var read_only := false
var from_backup := false
var landing := Vector3.ZERO

func _init(filename: String) -> void:
	path = filename

func _settings(farm: Garden) -> Array:
	var g := farm.grid
	return [GENERATOR, g.core_radius, g.pitch, g.total, g.surface, g.tolerance, farm.noise.seed, farm.relief]

func snapshot(farm: Garden, up: Vector3) -> Dictionary:
	var stock := []
	for group in farm.stock:
		var items := []
		for p: Plant in group:
			items.append(p.data(p.remaining))
		stock.append(items)
	var plots := {}
	for bed: Garden.Bed in farm.beds.values():
		var crop = bed.plant.data(bed.wait_at(farm.growth.now)) if bed.plant else null
		plots[bed.cell] = {"wet": bed.wet, "plant": crop}
	return {
		"version": VERSION, "settings": _settings(farm), "landing": up,
		"changes": farm.changes, "plots": plots, "stock": stock,
		"cash": farm.cash, "sold": farm.sold, "produce": farm.produce,
		"serial": farm.serial, "rng": farm.rng.state,
	}

func _specimen(d: Variant, ids: Dictionary, serial: int) -> Plant:
	if not Plant.valid(d) or ids.has(d.id) or d.id > serial:
		return null
	ids[d.id] = true
	var p := Plant.new(d.kind, Plant.Genome.Plant.new(d.id, []))
	p.restore(d)
	return p

func _restore(farm: Garden, d: Dictionary) -> bool:
	if d.get("version") != VERSION or d.get("settings") != _settings(farm):
		return false
	for field in ["cash", "sold", "serial"]:
		if not d.get(field) is int or d[field] < 0:
			return false
	if not d.get("rng") is int or not d.get("landing") is Vector3 or not d.landing.is_finite():
		return false
	if not d.get("produce") is Array or d.produce.size() != farm.produce.size():
		return false
	for count in d.produce:
		if not count is int or count < 0:
			return false
	if not d.get("stock") is Array or d.stock.size() != farm.stock.size():
		return false
	if not d.get("changes") is Dictionary or not d.get("plots") is Dictionary:
		return false
	for c in d.changes:
		if not c is Vector4i or not d.changes[c] is int or farm.edit(c, d.changes[c]).is_empty():
			return false
	var ids := {}
	for i in d.stock.size():
		if not d.stock[i] is Array:
			return false
		for data in d.stock[i]:
			var p := _specimen(data, ids, d.serial)
			if not p or (i != Garden.TRANSPLANTS and (i != p.kind or p.ticks != 0)):
				return false
			farm.stock[i].append(p)
	for c in d.plots:
		if not c is Vector4i or not farm.site_error(c).is_empty():
			return false
		var plot = d.plots[c]
		if not plot is Dictionary or not plot.get("wet") is bool or not plot.has("plant"):
			return false
		var bed := Garden.Bed.new(c)
		bed.wet = plot.wet
		if plot.plant != null:
			bed.plant = _specimen(plot.plant, ids, d.serial)
			if not bed.plant:
				return false
		farm.add_bed(bed)
	farm.produce = d.produce
	farm.cash = d.cash
	farm.sold = d.sold
	farm.serial = d.serial
	farm.rng.state = d.rng
	farm.dirty = false
	landing = d.landing
	return true

func open(grid: Layout, terrain_seed: int, hills: int) -> Garden:
	warning = ""
	read_only = false
	from_backup = false
	landing = Vector3.ZERO
	var fresh := Garden.new(grid, terrain_seed, hills)
	fresh.rng.randomize()
	if path.is_empty():
		return fresh
	for file in [path, path + ".bak"]:
		if not FileAccess.file_exists(file):
			continue
		var f := FileAccess.open(file, FileAccess.READ)
		if f and f.get_length() > HEADER.length() + 4 and f.get_buffer(HEADER.length()).get_string_from_ascii() == HEADER:
			var data = f.get_var(false)
			f.close()
			# A different world in the primary slot is not a damaged save. Never
			# replace it by silently loading a backup with compatible settings.
			if data is Dictionary and data.has("version") and data.has("settings"):
				if data.version != VERSION or data.settings != _settings(fresh):
					warning = "地形参数或版本不符。请更换 Save Slot，本次不写盘"
					read_only = true
					return fresh
			var candidate := Garden.new(grid, terrain_seed, hills)
			if data is Dictionary and _restore(candidate, data):
				from_backup = file != path
				warning = "已从上一份备份恢复" if from_backup else ""
				read_only = false
				return candidate
		warning = "存档损坏或地形参数不符。为保护原存档，本次不写盘"
		read_only = true
	return fresh

func write(farm: Garden, up: Vector3) -> bool:
	if read_only or path.is_empty():
		return false
	var temp := path + ".tmp"
	var backup := path + ".bak"
	var f := FileAccess.open(temp, FileAccess.WRITE)
	if not f:
		return false
	f.store_buffer(HEADER.to_ascii_buffer())
	f.store_var(snapshot(farm, up), false)
	f.flush()
	var ok := f.get_error() == OK
	f.close()
	if not ok:
		return false
	if FileAccess.file_exists(path) and not from_backup:
		if FileAccess.file_exists(backup) and DirAccess.remove_absolute(backup) != OK:
			return false
		if DirAccess.rename_absolute(path, backup) != OK:
			return false
	if DirAccess.rename_absolute(temp, path) != OK:
		return false
	from_backup = false
	farm.dirty = false
	return true
