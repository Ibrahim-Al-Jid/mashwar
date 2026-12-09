extends SceneTree
## The boom, the height and the field of view come from the vehicle's own spec row, and a vehicle
## with no row gets what the game set.
##   godot --headless --path . --script res://tests/camera_spec_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _carrier(spec: Variant) -> Node3D:
	var script := GDScript.new()
	script.source_code = "extends Node3D\nvar spec = null\n"
	script.reload()
	var node := Node3D.new()
	node.set_script(script)
	node.set("spec", spec)
	root.add_child(node)
	return node


func _initialize() -> void:
	print("== camera spec test")
	var specs: Dictionary = VehicleSpec.load_all()
	var camera := ChaseCamera.new()
	camera.fov = 68.0
	root.add_child(camera)
	await physics_frame
	var seen := 0
	for id in ["motorcycle", "tuk_tuk", "microbus"]:
		if not specs.has(id):
			continue
		seen += 1
		var row: Dictionary = specs[id]
		var carrier := _carrier(row)
		await physics_frame
		camera.follow(carrier)
		var want_distance := float(row["camera_distance_m"])
		var want_height := float(row["camera_height_m"])
		check(absf(camera.global_position.y - want_height) < 0.01,
			"%s: the eye sits at its own height (%.2f m, spec %.2f)" % [id, camera.global_position.y, want_height])
		check(absf(camera.global_position.z - want_distance) < 0.01,
			"%s: the eye sits at its own boom (%.2f m back, spec %.2f)" % [id, camera.global_position.z, want_distance])
		check(absf(camera.fov - float(row["camera_fov_deg"])) < 0.001,
			"%s: the field of view is its own (%.1f, spec %.1f)" % [id, camera.fov, float(row["camera_fov_deg"])])
		carrier.queue_free()
	check(seen == 3, "all three vehicle rows were found (%d)" % seen)
	var bare := _carrier({"id": "bare"})
	await physics_frame
	camera.follow(bare)
	check(absf(camera.global_position.z - ChaseCamera.DISTANCE) < 0.01 and absf(camera.fov - 68.0) < 0.001,
		"a vehicle with no camera keys gets the constants and the game's own field of view (z %.2f, fov %.1f), not the previous vehicle's" % [camera.global_position.z, camera.fov])
	print("== camera spec test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
