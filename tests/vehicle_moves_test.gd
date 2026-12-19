extends SceneTree
## The player's vehicle moves when the throttle is held, and it moves because of the input the
## player gives it, in the real scene.
##
## The suite had acceleration and braking tests and they passed: they call `Vehicle.set_input`
## directly on a bare vehicle. The game could still be unplayable, because nothing checked that
## the input a finger gives reaches the vehicle and that the vehicle then goes somewhere. It did
## not: the walker's collision capsule stayed in the world while he drove, sitting on the
## vehicle's own origin, and every frame the vehicle's first three contacts were with its own
## driver. Speed climbed, position never changed, and steering still turned the nose, which is
## exactly what "the throttle does nothing but turning works" looks like from the driver's seat.
##
##   godot --headless --path . --script res://tests/vehicle_moves_test.gd

const DRIVE_FRAMES := 90
const BRAKE_FRAMES := 90

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	Locale.shared().set_language("en")
	print("== vehicle moves test")
	var packed: PackedScene = load("res://scenes/main.tscn")
	var game: Node = packed.instantiate()
	root.add_child(game)
	for i in 8:
		await physics_frame
	var vehicle: Vehicle = game.get("vehicle")
	var touch: TouchControls = game.get("touch")
	check(vehicle != null, "the scene builds a vehicle")
	check(touch != null, "the scene builds the on-screen controls")
	if vehicle == null or touch == null:
		print("== vehicle moves test: %d failures" % _failures)
		quit(1)
		return
	touch.visible = true

	# The pad is the only thing pressed: nothing here calls set_input, so what is measured is the
	# path a finger takes through the pad and main.gd's input step.
	var start: Vector3 = vehicle.global_position
	touch._on_accelerate(true)
	for i in DRIVE_FRAMES:
		await physics_frame
	var driven: float = start.distance_to(vehicle.global_position)
	check(driven > 1.5, "holding the throttle moves the vehicle (%.2f m in %d frames)" % [driven, DRIVE_FRAMES])
	check(vehicle.speed > 1.0, "and it is moving, not sliding (%.2f m/s)" % vehicle.speed)
	check(vehicle.get_slide_collision_count() == 0,
		"nothing is blocking it at the start (%d contacts)" % vehicle.get_slide_collision_count())

	# The brake stops it. It is released the moment the vehicle is stopped, because holding it
	# past that point is the reverse below.
	touch._on_accelerate(false)
	touch._on_brake(true)
	var stopped := false
	for i in BRAKE_FRAMES:
		await physics_frame
		if absf(vehicle.speed) < 0.05:
			stopped = true
			break
	check(stopped, "the brake brings it to a stop (%.3f m/s)" % vehicle.speed)
	touch._on_brake(false)
	for i in 4:
		await physics_frame

	# Reverse: the brake held from a standstill is the way back, and the vehicle has to go
	# backwards rather than nowhere.
	var before_reverse: Vector3 = vehicle.global_position
	touch._on_brake(true)
	for i in DRIVE_FRAMES:
		await physics_frame
	var reversed: float = before_reverse.distance_to(vehicle.global_position)
	check(reversed > 1.0, "holding the brake from a standstill reverses (%.2f m)" % reversed)
	check(vehicle.speed < -0.5, "and the speed is negative (%.2f m/s)" % vehicle.speed)
	touch._on_brake(false)

	# The walker is in the vehicle, so its body is not an obstacle in the road.
	var walker: Walker = game.get("walker")
	check(walker != null, "the scene builds the player on foot")
	if walker != null:
		var capsule := walker.get_node_or_null("Body") as CollisionShape3D
		check(capsule != null and capsule.disabled,
			"the walker's capsule is switched off while he drives")

	print("== vehicle moves test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
