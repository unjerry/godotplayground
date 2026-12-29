extends SceneTree

const Field = preload("res://farm/field.gd")

func _initialize():
	var field = Field.new()

	for i in range(5):
		var mesh = field._soil(i)
		var path = "res://farm/soil_%d.tres" % i
		print(path, ": ", ResourceSaver.save(mesh, path))

	field.parcel.free()
	field.produce.free()
	field.pivot.free()
	field.free()
	quit()
