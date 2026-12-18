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
var body_health := 1.0  # 1.0 is straight off the lot, 0.0 is scrap
var fuel_l := 0.0
var fuel_capacity_l := 0.0
var load_fraction := 0.0  # 0 empty, 1 full, from the weight of the cargo in the back
var cargo_kg := 0.0

## Height every vehicle sits at: the city is one flat plane.
const ROAD_Y := 0.05

## The hero models, one per spec id. Built by scripts/dev/build_vehicles.gd from primitives at the
## proportions in the spec table, so the model is the spec box made visible.
const HERO_DIR := "res://assets/models/vehicles/hero"

var _top_speed := 0.0
var _acceleration := 0.0
var _braking := 7.0
var _turn_radius := 3.0
var _turn_rate := 2.0
var _reverse := 5.0
var _body_root: Node3D


func setup(spec_data: Dictionary) -> void:
	spec = spec_data
	_top_speed = VehicleSpec.top_speed_mps(spec)
	_acceleration = VehicleSpec.acceleration_mps2(spec)
	_braking = float(spec.get("braking_mps2", 7.0))
	# The table states the circle the vehicle drives at a reference speed, which is the number a
	# person can picture, and the yaw rate is solved from it. One number in the table means the
	# handling and the figure the phase 1 box measures cannot drift apart.
	_turn_radius = maxf(float(spec.get("turn_radius_m", 3.0)), 0.5)
	var turn_reference := float(spec.get("turn_reference_kmh", 20.0)) / 3.6
	_turn_rate = turn_reference / (_turn_radius * maxf(authority_at(turn_reference), 0.01))
	_reverse = float(spec.get("reverse_kmh", 18.0)) / 3.6
	fuel_capacity_l = float(spec.get("fuel_capacity_l", 12.0))
	fuel_l = fuel_capacity_l
	_build_body()


func _build_body() -> void:
	var length := VehicleSpec.dimension(spec, "length_m")
	var width := VehicleSpec.dimension(spec, "width_m")
	var height := VehicleSpec.dimension(spec, "height_m")

	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, height, length)
	shape.shape = box
	shape.position = Vector3(0, height * 0.5, 0)
	add_child(shape)

	# The hero model carries the shape; the box above stays exactly the size the spec says,
	# because that box is what the vehicle collides with and what the camera is placed from.
	# Nothing here touches the box, the mass or the motion: a model that does not fit is a
	# broken asset, not a reason to move the physics.
	var model := _hero_model()
	if model != null:
		add_child(model)
		# The rig puts the wheels on the root and everything that leans under Body, so the feel
		# code leans the model's own Body and the tyres stay on the road.
		var lean := model.get_node_or_null("Body") as Node3D
		_body_root = lean if lean != null else model
		return

	_body_root = Node3D.new()
	_body_root.name = "Body"
	add_child(_body_root)

	var colour := Color(String(spec.get("body_colour", "#3f7d4f")))
	_box(Vector3(width, height * 0.55, length), Vector3(0, height * 0.45, 0), colour)
	_box(Vector3(width * 0.94, height * 0.34, length * 0.55), Vector3(0, height * 0.9, -length * 0.12), colour.lightened(0.25))
	_box(Vector3(0.18, 0.55, 0.55), Vector3(width * 0.5, 0.28, -length * 0.32), Color(0.08, 0.08, 0.08))
	_box(Vector3(0.18, 0.55, 0.55), Vector3(-width * 0.5, 0.28, -length * 0.32), Color(0.08, 0.08, 0.08))
	_box(Vector3(0.2, 0.55, 0.55), Vector3(0, 0.28, length * 0.36), Color(0.08, 0.08, 0.08))


## The hero model for this spec id, or null when the table names a machine no model was built
## for. A model that is named but will not load is an error, and the boxes still stand in so the
## game runs while the asset is fixed.
func _hero_model() -> Node3D:
	var id := String(spec.get("id", ""))
	if id.is_empty():
		return null
	var path := "%s/%s.glb" % [HERO_DIR, id]
	if not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		push_error("Vehicle: %s has no loadable model at %s" % [id, path])
		return null
	var node := packed.instantiate() as Node3D
	if node == null:
		push_error("Vehicle: the model at %s is not a 3D node" % path)
		return null
	node.name = "Model"
	return node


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


## The load goes in the back: its weight is what the brakes and the sound feel, and it is drawn
## on the vehicle so the player can see what is being carried. Slots decide what fits; weight is
## what makes a full load a different drive from an empty one.
func carry(cargo: Cargo) -> void:
	if cargo == null:
		cargo_kg = 0.0
		load_fraction = 0.0
		_draw_load(null)
		return
	cargo_kg = maxf(cargo.weight_kg, 0.0)
	var payload := maxf(float(spec.get("payload_kg", 50.0)), 1.0)
	load_fraction = clampf(cargo_kg / payload, 0.0, 1.0)
	_draw_load(cargo)


## The node the load is drawn under, or null when nothing is being carried. The tests and the
## HUD ask here rather than guessing the model's own node names.
func load_node() -> Node3D:
	if _body_root == null:
		return null
	return _body_root.get_node_or_null("Load") as Node3D


## The load as the player sees it: one crate per slot the order takes, sitting in the back. It
## hangs off the body root, so it leans and rolls with the rest of the vehicle.
func _draw_load(cargo: Cargo) -> void:
	if _body_root == null:
		return
	var old := _body_root.get_node_or_null("Load")
	if old != null:
		# Removed now, not at the end of the frame: what the vehicle is carrying is a fact
		# about it, and nothing should be able to read a load that has already been handed over.
		_body_root.remove_child(old)
		old.queue_free()
	if cargo == null:
		return
	var load := Node3D.new()
	load.name = "Load"
	_body_root.add_child(load)
	var length := VehicleSpec.dimension(spec, "length_m")
	var width := VehicleSpec.dimension(spec, "width_m")
	var height := VehicleSpec.dimension(spec, "height_m")
	var slots := maxi(cargo.slots, 1)
	var crate := minf(width * 0.34, 0.5)
	var across := 2 if slots > 1 else 1
	for i in slots:
		var mesh := BoxMesh.new()
		mesh.size = Vector3(crate, crate * 0.8, crate)
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		var material := StandardMaterial3D.new()
		material.albedo_color = _cargo_colour(cargo)
		material.roughness = 0.8
		instance.material_override = material
		var column := i % across
		var row := i / across
		instance.position = Vector3(
			(column - (across - 1) * 0.5) * (crate + 0.06),
			height * 0.62 + row * crate * 0.85,
			length * 0.16)
		load.add_child(instance)


func _cargo_colour(cargo: Cargo) -> Color:
	match cargo.id:
		"food": return Color(0.86, 0.72, 0.38)
		"water_crates": return Color(0.32, 0.55, 0.78)
		"gas_cylinder": return Color(0.78, 0.30, 0.24)
		"furniture": return Color(0.55, 0.36, 0.22)
		"electronics": return Color(0.24, 0.26, 0.30)
		_: return Color(0.72, 0.62, 0.46)


func speed_kmh() -> float:
	return absf(speed) * 3.6


func _physics_process(delta: float) -> void:
	# The plan states the load penalty as extra braking distance, not as a rate, so the rate
	# is divided by it: a full microbus takes 15 percent more metres to stop.
	var brake_rate := _braking / (1.0 + float(spec.get("load_brake_distance_penalty", 0.05)) * load_fraction)
	if braking:
		# The pad has one pedal for stopping, and a driver who holds it once the vehicle has
		# stopped is asking to back up: a brake that can never reverse leaves the player unable
		# to leave a wall he has nosed into. Holding it at a standstill reverses; at any speed
		# above that it is a brake.
		if throttle < -0.01 and speed <= 0.01:
			speed = maxf(speed - _acceleration * 0.6 * delta, -_reverse)
		else:
			speed = move_toward(speed, 0.0, brake_rate * delta)
	elif throttle > 0.01:
		speed = minf(speed + _acceleration * throttle * delta, _top_speed)
	elif throttle < -0.01:
		speed = maxf(speed - _acceleration * 0.6 * delta, -_reverse)
	else:
		speed = move_toward(speed, 0.0, _acceleration * 0.45 * delta)

	var authority := authority_at(speed)
	if absf(speed) > 0.05:
		rotate_y(-steer * _turn_rate * authority * delta * signf(speed))

	velocity = -global_transform.basis.z * speed
	move_and_slide()
	# The city is flat, so height is not a gameplay variable. A vehicle shoved inside a
	# building collider could be pushed down through the road, where the whole world sits
	# above the camera and nothing brings it back. Pin it to the road instead.
	if absf(position.y - ROAD_Y) > 0.001:
		position.y = ROAD_Y
	_burn_fuel(delta)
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


## Full steering authority at walking pace, less as speed builds: this is what lets a tuk-tuk
## turn inside its own length and still feel stable at 50 km/h.
func authority_at(speed_mps: float) -> float:
	var speed_ratio: float = clampf(absf(speed_mps) / maxf(_top_speed, 0.1), 0.0, 1.0)
	return clampf(absf(speed_mps) / 5.0, 0.0, 1.0) * (1.0 - 0.45 * speed_ratio)


## The circle the vehicle drives at `turn_reference_kmh` on full lock, as the table states it.
func turn_radius_at_reference() -> float:
	return _turn_radius


## Fuel burns per kilometre driven, and a dry tank means no power.
func _burn_fuel(delta: float) -> void:
	if fuel_l <= 0.0:
		fuel_l = 0.0
		throttle = 0.0
		return
	var km := absf(speed) * delta / 1000.0
	fuel_l = maxf(fuel_l - float(spec.get("fuel_per_100km", 5.5)) / 100.0 * km, 0.0)


func is_empty() -> bool:
	return fuel_l <= 0.001


func refuel() -> void:
	fuel_l = fuel_capacity_l


## A hard hit bends the body. Strength is what decides how much: the microbus shrugs off
## what would fold a motorcycle.
func take_impact(impact_speed: float) -> float:
	var strength := float(spec.get("body_strength", 80.0))
	var loss: float = impact_speed * 0.008 * (120.0 / maxf(strength, 1.0))
	body_health = clampf(body_health - loss, 0.0, 1.0)
	return loss


## Subclasses add the character of their vehicle here: lean, roll, pitch.
func _apply_feel(_delta: float) -> void:
	pass


func set_input(new_throttle: float, new_steer: float, is_braking: bool) -> void:
	throttle = clampf(new_throttle, -1.0, 1.0)
	steer = clampf(new_steer, -1.0, 1.0)
	braking = is_braking
