extends SceneTree
func _initialize() -> void:
	var city := CityGenerator.generate(DistrictSpec.load_id("downtown"), 555000111)
	print("size %s" % str(city["size"]))
	quit(0)
