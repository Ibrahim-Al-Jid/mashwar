extends SceneTree
func _initialize() -> void:
	await process_frame
	var city := CityGenerator.generate(DistrictSpec.load_id("downtown"), 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var rows: Array = []
	for child in view.find_children("*", "CollisionShape3D", true, false):
		var shape: CollisionShape3D = child
		if not (shape.shape is BoxShape3D):
			continue
		var box := shape.shape as BoxShape3D
		var p := shape.global_position
		if Vector2(p.x - 234.5, p.z - 278.0).length() > 22.0:
			continue
		rows.append({"y": p.y, "x": p.x, "z": p.z, "sx": box.size.x, "sy": box.size.y, "sz": box.size.z})
	rows.sort_custom(func(a, b): return float(a["y"]) < float(b["y"]))
	for r in rows:
		print("walk y %6.2f  at %.1f %.1f  size %.1f %.2f %.1f" % [r["y"], r["x"], r["z"], r["sx"], r["sy"], r["sz"]])
	print("total near: %d" % rows.size())
	quit(0)
