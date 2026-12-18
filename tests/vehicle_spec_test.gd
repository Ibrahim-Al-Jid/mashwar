extends SceneTree
## Each vehicle in data/vehicle_specs.json is driven on a flat floor, and its 0 to 40 time,
## top speed, braking distance and turn radius are measured against its own spec.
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
	check(brake_error <= 0.10, "%s: stops in %.1f m from %.0f km/h against %.1f m expected (%.0f%% out)" % [
		id, travelled, speed_mps * 3.6, expected_distance, brake_error * 100.0])

	# The circle it drives on full lock at the reference speed. The path is an arc, so the
	# distance it travels divided by the angle it sweeps is the radius of that arc, measured
	# from where the vehicle actually went rather than from the steering constant.
	var radius_expected := float(spec.get("turn_radius_m", 3.0))
	var reference := float(spec.get("turn_reference_kmh", 20.0)) / 3.6
	vehicle.position = Vector3(300, 0.05, 0)
	vehicle.rotation.y = 0.0
	vehicle.speed = reference
	for i in 30:
		vehicle.set_input(_cruise_throttle(vehicle, reference), 1.0, false)
		await physics_frame
	var arc := 0.0
	var swept := 0.0
	var last_point := Vector2(vehicle.position.x, vehicle.position.z)
	var last_yaw := vehicle.rotation.y
	for i in 240:
		vehicle.set_input(_cruise_throttle(vehicle, reference), 1.0, false)
		await physics_frame
		var here := Vector2(vehicle.position.x, vehicle.position.z)
		arc += here.distance_to(last_point)
		swept += absf(angle_difference(last_yaw, vehicle.rotation.y))
		last_point = here
		last_yaw = vehicle.rotation.y
	var measured_radius := arc / maxf(swept, 0.0001)
	var radius_error := absf(measured_radius - radius_expected) / radius_expected
	check(radius_error <= 0.10, "%s: turns on a %.2f m circle at %.0f km/h against %.1f m in the spec (%.0f%% out)" % [
		id, measured_radius, reference * 3.6, radius_expected, radius_error * 100.0])

	vehicle.queue_free()
	await physics_frame


## Holds the vehicle at the reference speed: no drag model exists, so any throttle at all
## accelerates it and the throttle is pulsed to keep the speed the radius is stated at.
func _cruise_throttle(vehicle: Vehicle, target: float) -> float:
	return 0.35 if absf(vehicle.speed) < target else 0.0
