class_name Vehicle
extends CharacterBody3D
## Arcade vehicle: one speed, one heading, ten numbers from data. Not a wheel simulation.
##
## Input is three plain fields (throttle, steer, braking) so the keyboard, the touch
## buttons and, later, the AI all drive the same vehicle.

signal collided(impact_speed: float)

var spec: Dictionary = {}
var throttle := 0.0
var steer := 0.0
var braking := false
var speed := 0.0  # metres per second, signed: negative is reverse

var _top_speed := 0.0
var _acceleration := 0.0
var _braking := 7.0
var _turn_rate := 2.0
var _reverse := 5.0
var _body_root: Node3D


func setup(spec_data: Dictionary) -> void:
	spec = spec_data
	_top_speed = VehicleSpec.top_speed_mps(spec)
	_acceleration = VehicleSpec.acceleration_mps2(spec)
	_braking = float(spec.get("braking_mps2", 7.0))
	_turn_rate = float(spec.get("turn_rate_rad_s", 2.0))
	_reverse = float(spec.get("reverse_kmh", 18.0)) / 3.6
	_build_body()


func _build_body() -> void:
	var length := float(spec.get("length_m", 2.7))
	var width := float(spec.get("width_m", 1.4))
	var height := float(spec.get("height_m", 1.75))

	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, height, length)
	shape.shape = box
	shape.position = Vector3(0, height * 0.5, 0)
	add_child(shape)

	_body_root = Node3D.new()
	_body_root.name = "Body"
	add_child(_body_root)

	var colour := Color(String(spec.get("body_colour", "#3f7d4f")))
	_box(Vector3(width, height * 0.55, length), Vector3(0, height * 0.45, 0), colour)
	_box(Vector3(width * 0.94, height * 0.34, length * 0.55), Vector3(0, height * 0.9, -length * 0.12), colour.lightened(0.25))
	_box(Vector3(0.18, 0.55, 0.55), Vector3(width * 0.5, 0.28, -length * 0.32), Color(0.08, 0.08, 0.08))
	_box(Vector3(0.18, 0.55, 0.55), Vector3(-width * 0.5, 0.28, -length * 0.32), Color(0.08, 0.08, 0.08))
	_box(Vector3(0.2, 0.55, 0.55), Vector3(0, 0.28, length * 0.36), Color(0.08, 0.08, 0.08))


func _box(size: Vector3, pos: Vector3, colour: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.6
	instance.material_override = material
	instance.position = pos
	_body_root.add_child(instance)


func speed_kmh() -> float:
	return absf(speed) * 3.6


func _physics_process(delta: float) -> void:
	if braking:
		speed = move_toward(speed, 0.0, _braking * delta)
	elif throttle > 0.01:
		speed = minf(speed + _acceleration * throttle * delta, _top_speed)
	elif throttle < -0.01:
		speed = maxf(speed - _acceleration * 0.6 * delta, -_reverse)
	else:
		speed = move_toward(speed, 0.0, _acceleration * 0.45 * delta)

	# Full steering authority at walking pace, less as speed builds: this is what lets a
	# tuk-tuk turn inside its own length and still feel stable at 50 km/h.
	var speed_ratio: float = clampf(absf(speed) / maxf(_top_speed, 0.1), 0.0, 1.0)
	var authority: float = clampf(absf(speed) / 5.0, 0.0, 1.0) * (1.0 - 0.45 * speed_ratio)
	if absf(speed) > 0.05:
		rotate_y(-steer * _turn_rate * authority * delta * signf(speed))

	velocity = -global_transform.basis.z * speed
	move_and_slide()
	_apply_feel(delta)

	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		var normal := collision.get_normal()
		var heading := global_transform.basis.z * signf(speed if absf(speed) > 0.01 else 1.0)
		var into: float = -normal.dot(heading)
		if into > 0.2:
			var impact := absf(speed)
			speed *= 0.25
			if impact > 4.0:
				collided.emit(impact)


## Subclasses add the character of their vehicle here: lean, roll, pitch.
func _apply_feel(_delta: float) -> void:
	pass


func set_input(new_throttle: float, new_steer: float, is_braking: bool) -> void:
	throttle = clampf(new_throttle, -1.0, 1.0)
	steer = clampf(new_steer, -1.0, 1.0)
	braking = is_braking
