extends SceneTree
## The player on foot: the walking body against chunk collision, the door states and the
## handoff in and out of the vehicle, which is what docs/PHASES.md 4.9 is done when.
##
## The collision here is a floor and a wall of the same shape the chunks build, so the numbers
## the walker reports are the numbers the city gives it. Run with:
##   godot --headless --path . --script res://tests/walker_test.gd

var walker: Walker
var vehicle: Vehicle
var _failures := 0


class StubTicket:
	var ok := true
	var reason := ""
	var entered_station := ""
	var calls: Array = []
	func enter(station: String, for_stations: int = -1) -> Dictionary:
		calls.append(["enter", station, for_stations])
		entered_station = station
		return {"ok": ok, "reason": reason}
	func exit(travelled_stations: int) -> Dictionary:
		calls.append(["exit", travelled_stations])
		return {"ok": ok, "reason": reason, "excess": 4, "excess_fare": 10.0}
	func abandon() -> Dictionary:
		calls.append(["abandon"])
		return {"forfeited": true, "paid": 6.0}


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


var _ran := false
var _frames := 0
var _time := 0.0
var _phase := ""
var _walk_at := -1.0
var _sprint_at := -1.0
var _slide_from := Vector3.ZERO


func _start_motion() -> void:
	walker.setup(null, [])
	walker.exit_vehicle(Vector3(0.0, 0.0, 0.0))
	walker.set_move_input(Vector2(0, 1), false, 0.0)
	_phase = "accelerate"
	_time = 0.0


func _add_wall(size: Vector3, at: Vector3, yaw: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	body.rotation.y = yaw
	root.add_child(body)
	return body


func _process(delta: float) -> bool:
	if not _ran:
		return _run_checks_once()
	if _phase == "":
		return true
	_time += delta
	if _phase == "accelerate":
		if _walk_at < 0.0 and _time >= 0.25:
			_walk_at = walker.speed
			walker.set_move_input(Vector2(0, 1), true, 0.0)
		if _sprint_at < 0.0 and _time >= 0.70:
			_sprint_at = walker.speed
			check(absf(_walk_at - 1.3) < 0.05, "walking settles at 1.3 m/s (%.2f)" % _walk_at)
			check(absf(_sprint_at - 2.4) < 0.05, "sprinting settles at 2.4 m/s (%.2f)" % _sprint_at)
			_add_wall(Vector3(20.0, 4.0, 0.5), Vector3(0.0, 0.0, -5.25), 0.0)
			walker.exit_vehicle(Vector3(0.0, 0.0, -2.0))
			walker.set_move_input(Vector2(0, 1), false, 0.0)
			_phase = "wall"
			_time = 0.0
	elif _phase == "wall":
		if _time >= 3.0:
			var z := walker.global_position.z
			check(z > -5.0 and z < -4.55, "a wall stops him at the capsule's radius (z %.2f against a face at -5.00)" % z)
			_add_wall(Vector3(20.0, 4.0, 0.5), Vector3(0.0, 0.0, -14.0), deg_to_rad(30.0))
			walker.exit_vehicle(Vector3(0.0, 0.0, -10.0))
			walker.set_move_input(Vector2(0, 1), false, 0.0)
			_slide_from = walker.global_position
			_phase = "slide"
			_time = 0.0
	elif _phase == "slide":
		if _time >= 2.0:
			var moved: Vector3 = walker.global_position - _slide_from
			check(moved.length() > 0.5, "a wall at an angle lets him slide along it (%.2f m in two seconds)" % moved.length())
			_add_wall(Vector3(6.0, 0.25, 2.0), Vector3(0.0, 0.125, -20.0), 0.0)
			walker.exit_vehicle(Vector3(0.0, 0.0, -17.0))
			walker.set_move_input(Vector2(0, 1), false, 0.0)
			_phase = "kerb"
			_time = 0.0
	elif _phase == "kerb":
		if _time >= 2.0:
			check(walker.global_position.y > 0.2, "a 25 cm kerb is a step, not a wall (y %.2f)" % walker.global_position.y)
			print("== walker test: %d failures" % _failures)
			if _failures == 0:
				print("== all green")
			_phase = ""
	return false


func _initialize() -> void:
	print("== walker test")
	_build_world()


## The checks wait for the first frame: a node added in _initialize is not in the tree yet, and
## a body that is not in the tree has no position to stand at.
func _run_checks_once() -> bool:
	_ran = true
	walker.exit_vehicle(Vector3.ZERO)
	_check_body()
	_check_gates_and_save()
	_check_doors()
	_check_handoff()
	_start_motion()
	return false


func _build_world() -> void:
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(200, 1, 200)
	floor_shape.shape = floor_box
	floor_shape.position = Vector3(0, -0.5, 0)
	floor_body.add_child(floor_shape)
	root.add_child(floor_body)

	walker = Walker.new()
	root.add_child(walker)
	walker.setup(null, [])


func _check_body() -> void:
	var capsule: CollisionShape3D = null
	for child in walker.get_children():
		if child is CollisionShape3D:
			capsule = child
	check(capsule != null, "the walker carries a collision shape")
	if capsule != null:
		var shape: CapsuleShape3D = capsule.shape
		check(absf(shape.radius - Walker.BODY_RADIUS) < 0.001, "the body is a %.2f m radius capsule" % shape.radius)
		check(absf(shape.height - Walker.BODY_HEIGHT) < 0.001, "the body is %.2f m tall" % shape.height)
	check(walker.head_anchor != null and absf(walker.head_anchor.position.y - 1.62) < 0.001, "the head anchor sits at eye height for the rig")
	var meshes := 0
	for child in walker.get_children():
		if child is MeshInstance3D:
			meshes += 1
	check(meshes == 1, "one mesh for the figure, so one draw call (%d)" % meshes)
	check(walker.state == Walker.State.ON_FOOT, "stepping out leaves him on foot")


func _check_gates_and_save() -> void:
	var ticket := StubTicket.new()
	var answer: Dictionary = walker.at_entry_gate(ticket, "Ain Shams", 5)
	check(bool(answer.get("ok", false)) and walker.state == Walker.State.AT_ENTRY_GATE, "the entry gate records the station and lets him through")
	check(ticket.entered_station == "Ain Shams", "the machine is told the station by name")
	walker.ride()
	check(walker.state == Walker.State.RIDING, "riding is its own state")
	ticket.ok = false
	ticket.reason = "You rode 14 stations and this ticket covers 10. The 4 extra has to be bought at the window."
	var refused: Dictionary = walker.at_exit_gate(ticket, 14)
	check(String(refused.get("reason", "")) == ticket.reason, "a refused exit shows the sentence as the ticket gave it")
	check(walker.gate_sentence == ticket.reason, "the walker keeps the sentence for whoever draws the prompt")
	check(int(refused.get("excess", 0)) == 4, "the refusal carries the stations over the cover")
	ticket.ok = true
	var forfeit: Dictionary = walker.abandon_journey(ticket)
	check(bool(forfeit.get("forfeited", false)) and walker.state == Walker.State.ON_FOOT, "abandoning spends the ticket and puts him back on the concourse")

	var saved: Dictionary = walker.to_dict()
	check(String(saved.get("mode", "")) == "foot", "the save says he is on foot")
	walker.from_dict({"mode": "foot", "x": 12.0, "z": -4.0, "yaw": 0.5})
	check(walker.state == Walker.State.ON_FOOT and absf(walker.global_position.x - 12.0) < 0.001, "a save puts him back where he stood")
	walker.from_dict({"mode": "drive"})
	check(walker.state == Walker.State.IN_VEHICLE, "a save can put him back in the vehicle")


func _check_doors() -> void:
	walker.exit_vehicle(Vector3(100.0, 0.0, 100.0))
	walker.set_doors([
		{"id": "shop:1", "position": Vector2(100.0, 101.0), "yaw": 0.0, "kind": "shop", "enterable": true, "radius_m": 1.8},
		{"id": "station:ain_shams", "position": Vector2(140.0, 100.0), "yaw": 0.0, "kind": "station", "enterable": true, "radius_m": 1.8},
	])
	var near: Dictionary = walker.nearest_door()
	check(String(near.get("id", "")) == "shop:1", "the door inside its radius is the one offered")
	check(walker.nearest_door(0.5).is_empty(), "nothing is offered from further away than its radius")
	check(walker.use_door(near), "the prompt opens the door")
	check(walker.state == Walker.State.AT_DOOR, "standing at a door is its own state")
	walker.leave_door()
	check(walker.state == Walker.State.ON_FOOT, "leaving the door puts him back on foot")


func _check_handoff() -> void:
	vehicle = Vehicle.new()
	vehicle.setup(VehicleSpec.load_one("tuk_tuk"))
	root.add_child(vehicle)
	vehicle.global_position = Vector3(-60.0, 0.0, 40.0)
	vehicle.rotation.y = 0.7
	walker.setup(vehicle, [])
	walker.exit_vehicle(vehicle.global_position + Vector3(0.0, 0.0, 2.0))
	check(walker.state == Walker.State.ON_FOOT, "he steps out at the parked position")
	check(walker.is_physics_processing() and not walker.is_processing(), "on foot the capsule is the body stepping physics")
	check(not vehicle.is_physics_processing(), "and the parked vehicle is not")
	var door: Vector3 = walker.driver_door_point()
	check(door.distance_to(vehicle.global_position) > 0.5, "the driver's door is outside the vehicle body")
	check(not walker.can_enter(), "he cannot get in from two metres behind the vehicle")
	walker.exit_vehicle(door)
	check(walker.can_enter(), "he can get in at the driver's door")
	walker.enter_vehicle()
	check(walker.state == Walker.State.IN_VEHICLE, "and then he is driving")
	check(vehicle.is_physics_processing() and not walker.is_physics_processing(), "driving, the vehicle is the one stepping physics and the walker is asleep")
	check(walker.is_processing(), "and the walker still rides along, following the seat every frame")
	var before: Vector3 = vehicle.global_position
	walker._process(0.016)
	check(absf(walker.global_position.x - before.x) < 0.001 and walker.global_position.y > before.y, "in the vehicle the body rides at the seat, so the rig follows one body all day")
