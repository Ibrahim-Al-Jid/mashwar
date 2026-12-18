extends SceneTree
## A load is weight in the back, and weight is what the brakes feel. The microbus is the vehicle
## the plan gives the penalty to, so it is driven empty and then with a full load, and the two
## stops are compared through the vehicle's own braking code.
##   godot --headless --path . --script res://tests/load_brake_test.gd

const SPEED_KMH := 40.0

var _failures := 0
var _floor: StaticBody3D


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== load brake test")
	_floor = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4000, 1, 4000)
	shape.shape = box
	shape.position = Vector3(0, -0.5, 0)
	_floor.add_child(shape)
	root.add_child(_floor)

	var furniture := Cargo.from_data({"id": "furniture", "name": "Furniture", "slots": 3, "weight_kg": 90, "fragile": false})
	var water := Cargo.from_data({"id": "water_crates", "name": "Water crates", "slots": 2, "weight_kg": 40, "fragile": false})
	var parcel := Cargo.from_data({"id": "parcel", "name": "Parcel", "slots": 1, "weight_kg": 4, "fragile": false})

	# A full load has to be a state the player can actually reach, or the 15 percent the box
	# asks for is a number nothing can observe.
	var bus := VehicleSpec.make("microbus")
	root.add_child(bus)
	check(bus.load_fraction == 0.0, "an empty microbus starts with no load")
	bus.carry(furniture)
	check(absf(bus.load_fraction - 1.0) < 0.001, "furniture fills the microbus (%.2f of a load)" % bus.load_fraction)
	bus.carry(water)
	check(bus.load_fraction > 0.0 and bus.load_fraction < 1.0, "water crates are a part load (%.2f)" % bus.load_fraction)
	bus.carry(parcel)
	check(bus.load_fraction > 0.0 and bus.load_fraction < 0.2, "a parcel barely loads it (%.2f)" % bus.load_fraction)

	# The load is on the vehicle where the player can see it, one crate per slot, and it leaves
	# when the cargo is handed over.
	bus.carry(furniture)
	var load := bus.load_node()
	check(load != null, "a loaded vehicle draws its load")
	if load != null:
		check(load.get_child_count() == furniture.slots,
			"the load is one crate per slot (%d crates for %d slots)" % [load.get_child_count(), furniture.slots])
		var first := load.get_child(0) as MeshInstance3D
		check(first != null and first.mesh is BoxMesh and (first.mesh as BoxMesh).size.length() > 0.05,
			"each crate has a size on it")
		check((first.material_override as StandardMaterial3D) != null, "and a colour of its own")
	bus.carry(null)
	check(bus.load_node() == null, "an empty vehicle draws no load")

	# The stop, empty and full, through the real braking code.
	var empty := await _braking_distance(bus, null)
	var full := await _braking_distance(bus, furniture)
	var penalty := float(bus.spec.get("load_brake_distance_penalty", 0.15))
	var measured := full / maxf(empty, 0.01) - 1.0
	check(absf(measured - penalty) <= 0.02,
		"a full microbus stops %.0f percent longer than an empty one (%.1f m against %.1f m, the plan says %.0f percent)" % [
			measured * 100.0, full, empty, penalty * 100.0])

	# The other two carry a lighter penalty, and the same code reads it from their own table.
	for id in ["tuk_tuk", "motorcycle"]:
		var v := VehicleSpec.make(id)
		root.add_child(v)
		var own_empty := await _braking_distance(v, null)
		var own_full := await _braking_distance(v, furniture)
		var own_penalty := float(v.spec.get("load_brake_distance_penalty", 0.05))
		var own_measured := own_full / maxf(own_empty, 0.01) - 1.0
		check(absf(own_measured - own_penalty) <= 0.02,
			"%s: a full load stops %.0f percent longer (%.1f m against %.1f m, the table says %.0f percent)" % [
				id, own_measured * 100.0, own_full, own_empty, own_penalty * 100.0])
		v.queue_free()

	print("== load brake test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)


## Brakes the vehicle from 40 km/h with the given load aboard and returns the metres it took.
func _braking_distance(vehicle: Vehicle, cargo: Cargo) -> float:
	vehicle.carry(cargo)
	vehicle.position = Vector3(0, 0.05, 0)
	vehicle.rotation.y = 0.0
	vehicle.speed = 0.0
	vehicle.set_input(1.0, 0.0, false)
	var guard := 0
	while vehicle.speed_kmh() < SPEED_KMH and guard < 3000:
		await physics_frame
		guard += 1
	var from := vehicle.global_position
	var speed_mps := vehicle.speed
	vehicle.set_input(0.0, 0.0, true)
	var travelled := 0.0
	var seconds := 0.0
	while absf(vehicle.speed) > 0.05 and seconds < 30.0:
		await physics_frame
		seconds += 1.0 / float(Engine.physics_ticks_per_second)
		travelled = Vector2(vehicle.global_position.x - from.x, vehicle.global_position.z - from.z).length()
	return travelled
