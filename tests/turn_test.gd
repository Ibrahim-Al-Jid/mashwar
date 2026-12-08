extends SceneTree
## The tuk-tuk's short wheelbase is the reason it works in a 6 m street. This drives it into
## a corridor six metres wide and turns it around without reversing.
##   godot --headless --path . --script res://tests/turn_test.gd

const STREET_WIDTH := 6.0

var _failures := 0
var _vehicle: Vehicle
var _start_yaw := 0.0
var _turned := 0.0
var _last_yaw := 0.0
var _phase := "enter"
var _t := 0.0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== turn test")
	var ground := StaticBody3D.new()
	var ground_shape := CollisionShape3D.new()
	var ground_box := BoxShape3D.new()
	ground_box.size = Vector3(200, 1, 200)
	ground_shape.shape = ground_box
	ground_shape.position = Vector3(0, -0.5, 0)
	ground.add_child(ground_shape)
	root.add_child(ground)

	for side in [-1.0, 1.0]:
		var wall := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.6, 6, 120)
		shape.shape = box
		wall.add_child(shape)
		wall.position = Vector3(side * (STREET_WIDTH * 0.5 + 0.3), 3, -30)
		root.add_child(wall)

	_vehicle = VehicleSpec.make("tuk_tuk")
	root.add_child(_vehicle)
	_vehicle.position = Vector3(0, 0.05, 0)
	_start_yaw = _vehicle.rotation.y
	_last_yaw = _start_yaw


func _process(delta: float) -> bool:
	_t += delta
	var yaw := _vehicle.rotation.y
	_turned += absf(angle_difference(_last_yaw, yaw))
	_last_yaw = yaw

	match _phase:
		"enter":
			_vehicle.set_input(0.6, 0.0, false)
			if _t > 1.2:
				_phase = "turn"
				_t = 0.0
		"turn":
			# Full lock, gentle throttle: the way a tuk-tuk driver turns in a narrow street.
			_vehicle.set_input(0.35, 1.0, false)
			if _t > 6.0:
				_report()
				return true
	return false


func _report() -> void:
	check(_turned > PI * 0.95, "the tuk-tuk turns around inside a 6 m street (%.0f degrees in 6 s)" % rad_to_deg(_turned))
	check(_vehicle.global_position.y > -1.0, "it stayed on the ground while turning")
	var moved := Vector2(_vehicle.global_position.x, _vehicle.global_position.z).length()
	check(moved < 30.0, "it turned on the spot rather than running down the street (%.1f m from the start)" % moved)
	print("== turn test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
