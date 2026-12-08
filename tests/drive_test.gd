extends SceneTree
## Drives the tuk-tuk on a flat floor and checks the numbers in data/vehicle_specs.json
## actually happen. Run with:
##   godot --headless --path . --script res://tests/drive_test.gd

const ACCEL_WINDOW := 6.0

var vehicle: Vehicle
var _time := 0.0
var _start := Vector3.ZERO
var _measured_speed := -1.0
var _measured_heading := 0.0
var _min_height := 999.0
var _drive_min_height := 999.0
var _steer_from := 0.0
var _failures := 0
var _phase := "accelerate"


func _initialize() -> void:
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 1, 400)
	shape.shape = box
	shape.position = Vector3(0, -0.5, 0)
	floor_body.add_child(shape)
	root.add_child(floor_body)

	vehicle = Vehicle.new()
	vehicle.setup(VehicleSpec.load_one("tuk_tuk"))
	root.add_child(vehicle)
	vehicle.position = Vector3(0, 0.05, 0)
	_start = vehicle.position
	print("== drive test: %s" % vehicle.spec.get("name", "?"))


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _process(delta: float) -> bool:
	_time += delta
	_min_height = minf(_min_height, vehicle.global_position.y)

	if _phase == "accelerate":
		vehicle.set_input(1.0, 0.0, false)
		if _time >= ACCEL_WINDOW:
			_measured_speed = vehicle.speed_kmh()
			_steer_from = vehicle.rotation.y
			_phase = "steer"
	elif _phase == "steer":
		vehicle.set_input(1.0, 1.0, false)
		if _time >= ACCEL_WINDOW + 1.5:
			_measured_heading = absf(angle_difference(_steer_from, vehicle.rotation.y))
			_phase = "brake"
	elif _phase == "brake":
		vehicle.set_input(0.0, 0.0, true)
		if _time >= ACCEL_WINDOW + 4.0:
			# Shoved under the road the way a bad collision recovery can, the vehicle has to
			# come back up: the city is flat and height is not a gameplay variable.
			_drive_min_height = _min_height
			vehicle.position.y = -2.0
			_phase = "sink"
	elif _phase == "sink":
		if _time >= ACCEL_WINDOW + 4.4:
			check(absf(vehicle.global_position.y - Vehicle.ROAD_Y) < 0.01,
				"a vehicle pushed under the road comes back to road height (y %.2f)" % vehicle.global_position.y)
			_report()
			return true
	return false


func _report() -> void:
	var distance := _start.distance_to(vehicle.global_position)
	var spec: Dictionary = vehicle.spec
	var expected := 40.0
	check(absf(_measured_speed - expected) <= expected * 0.2,
		"0 to 40 km/h in %.1f s, measured %.0f km/h at that point (spec %.0f, tolerance 20 percent)" % [ACCEL_WINDOW, _measured_speed, expected])
	check(_measured_speed <= float(spec.get("top_speed_kmh", 55.0)) + 0.5,
		"speed stays under the %.0f km/h top speed (%.0f)" % [float(spec.get("top_speed_kmh", 55.0)), _measured_speed])
	check(distance > 20.0, "the vehicle actually travelled (%.1f m)" % distance)
	check(_drive_min_height > -0.5, "it never fell through the ground (lowest y %.2f)" % _drive_min_height)
	check(_measured_heading > 0.4, "steering turns the vehicle (%.2f rad in 1.5 s)" % _measured_heading)
	check(vehicle.speed_kmh() < 3.0, "braking stops it (%.1f km/h after 2.5 s of brake)" % vehicle.speed_kmh())
	print("== drive test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
