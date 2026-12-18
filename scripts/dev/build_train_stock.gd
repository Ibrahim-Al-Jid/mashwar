extends SceneTree
## Generate the metre-scale, single-surface Cairo Metro car bodies. No source imagery is packed.
const Stock = preload("res://scripts/metro/metro_stock.gd")

func _initialize() -> void:
	for name in Stock.PROFILES:
		var spec: Dictionary = Stock.PROFILES[name]
		for cab in [true, false]:
			var car := Node3D.new()
			car.name = "Car"
			var shell := MeshInstance3D.new()
			shell.name = "Shell"
			shell.mesh = Stock.build_body(spec, cab)
			car.add_child(shell)
			shell.owner = car
			var doc := GLTFDocument.new()
			var state := GLTFState.new()
			var err := doc.append_from_scene(car, state)
			var path := "res://assets/models/trains/series_%s_%s.glb" % [spec["id"], "cab" if cab else "trailer"]
			if err == OK:
				err = doc.write_to_filesystem(state, path)
			print("[stock] %s: %s" % [path, error_string(err)])
			car.free()
			if err != OK:
				quit(1)
				return
	quit()
