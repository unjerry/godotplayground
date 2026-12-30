extends Node

const Crops = preload("res://farm/crops.gd")
const Grid = preload("res://cubed_sphere/grid.gd")

@onready var planet = $"../Sector"
@onready var player = $"../Walker"

@export_enum("土豆", "番茄", "小麦", "水稻") var crop_kind := 1

var crops := Crops.new()

func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return

	if event.keycode != KEY_E or not event.pressed or event.echo:
		return

	if player.planet != planet or not player.captured:
		return

	var hit: Dictionary = player.aim()

	if hit.is_empty() or hit.side != Grid.OUT:
		return

	var cell: Vector4i = hit.cell

	var crop := MeshInstance3D.new()
	crop.mesh = crops.get_model(crop_kind, 3)

	planet.add_child(crop)
	crop.transform = planet.grid.surface_transform(cell)
