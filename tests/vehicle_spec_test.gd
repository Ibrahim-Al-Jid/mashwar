extends SceneTree
## Each vehicle in data/vehicle_specs.json is driven on a flat floor, and its 0 to 40 time,
## top speed and braking distance are measured against its own spec.
##   godot --headless --path . --script res://tests/vehicle_spec_test.gd

const IDS := ["motorcycle", "tuk_tuk", "microbus"]

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== vehicle spec test")
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2000, 1, 2000)
	shape.shape = box
	shape.position = Vector3(0, -0.5, 0)
	floor_body.add_child(shape)
	root.add_child(floor_body)

	for id in IDS:
		await _run(id)

	print("== vehicle spec test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)


func _run(id: String) -> void:
	var vehicle := VehicleSpec.make(id)
	if vehicle == null:
		check(false, "%s exists in the spec file" % id)
		return
	root.add_child(vehicle)
	vehicle.position = Vector3(0, 0.05, 0)
	var spec: Dictionary = vehicle.spec
	var step := 1.0 / float(Engine.physics_ticks_per_second)

	# 0 to 40 km/h
	vehicle.set_input(1.0, 0.0, false)
	var elapsed := 0.0
	while vehicle.speed_kmh() < 40.0 and elapsed < 25.0:
		await physics_frame
		elapsed += step
	var expected: float = float(spec.get("accel_0_40_s", 6.0))
	var accel_error := absf(elapsed - expected) / expected
	check(accel_error <= 0.10, "%s: 0 to 40 in %.2f s against %.1f s in the spec (%.0f%% out)" % [
		id, elapsed, expected, accel_error * 100.0])

	# Top speed
	var last := -1.0
	var steady := 0
	for i in 1200:
		await physics_frame
		if absf(vehicle.speed_kmh() - last) < 0.02:
			steady += 1
			if steady > 30:
				break
		else:
			steady = 0
		last = vehicle.speed_kmh()
	var top: float = float(spec.get("top_speed_kmh", 50.0))
	check(absf(vehicle.speed_kmh() - top) / top <= 0.05, "%s: top speed %.1f km/h against %.0f in the spec" % [
		id, vehicle.speed_kmh(), top])

	# Braking distance from top speed
	var braking := float(spec.get("braking_mps2", 7.0))
	var speed_mps := vehicle.speed * 1.0
	var from := vehicle.global_position
	vehicle.set_input(0.0, 0.0, true)
	var travelled := 0.0
	var guard := 0.0
	while absf(vehicle.speed) > 0.05 and guard < 20.0:
		await physics_frame
		guard += step
		travelled = Vector2(vehicle.global_position.x - from.x, vehicle.global_position.z - from.z).length()
	var expected_distance := (speed_mps * speed_mps) / (2.0 * braking)
	var brake_error := absf(travelled - expected_distance) / maxf(expected_distance, 0.1)
	check(brake_error <= 0.20, "%s: stops in %.1f m from %.0f km/h against %.1f m expected (%.0f%% out)" % [
		id, travelled, speed_mps * 3.6, expected_distance, brake_error * 100.0])

	vehicle.queue_free()
	await physics_frame
