class_name Walker
extends CharacterBody3D
## The player on foot: one capsule against the same chunk collision the vehicle stops on.
##
## The vehicle drives the city and this walks it. The walker owns no camera, no prompt and no
## ticket money: main.gd calls it in and out of the vehicle, the shoulder rig follows
## `head_anchor` in both modes, and the gates call MetroTicket themselves. That is the split
## docs/PHASES.md 4.9 draws, and it keeps the state machine testable without a scene.
##
## The city is flat, so height is not a gameplay variable: the capsule is pinned to the road
## and a kerb is stepped over rather than climbed.

signal entered_vehicle()
signal left_vehicle()
signal door_in_range(door: Dictionary)
signal door_left_range()

enum State {
	IN_VEHICLE,
	ON_FOOT,
	AT_DOOR,
	# Reserved for 6.10, which owns the gates and the train. Nothing sets these yet.
	AT_ENTRY_GATE,
	RIDING,
	AT_EXIT_GATE,
}

const WALK_SPEED := 1.3
const SPRINT_SPEED := 2.4
const ACCELERATION := 6.0
const BRAKING := 10.0
const TURN_RATE := 8.0
const BODY_HEIGHT := 1.70
const BODY_RADIUS := 0.35
const HEAD_HEIGHT := 1.62
const SEAT_HEIGHT := 1.15
const STEP_UP_M := 0.30
const DOOR_RADIUS_M := 1.8
const ENTER_RANGE_M := 2.0
## Rings searched for somewhere to stand when the player steps out, in metres from the door point.
const CLEAR_RINGS := [1.4, 1.8, 2.2, 2.6, 3.0, 3.4, 3.9, 4.4, 5.0]
## Angles tried around the vehicle, in fifteenths of a turn, the door side first.
const CLEAR_ANGLES := [0, 1, -1, 2, -2, 3, -3, 4, -4, 6, -6, 8, -8, 12, -12, 18, -18, 24]
const ROAD_Y := 0.0

var state: State = State.IN_VEHICLE
var speed := 0.0
var heading := 0.0
var doors: Array = []
var move_input := Vector2.ZERO
var _travel := Vector3.ZERO
## Print why a step probe gave up. A diagnostic, off in the game.
var debug_steps := false
var sprinting := false
var reference_yaw := 0.0
var vehicle: Vehicle = null
var current_door: Dictionary = {}
var head_anchor: Node3D
var gate_sentence := ""

var _body: MeshInstance3D
var _walk_poses: Array = []
var _idle_poses: Array = []
var _walked := 0.0
var _idle_seconds := 0.0
var _capsule: CollisionShape3D
var _gravity: float = 9.8
var _had_door := false


func _ready() -> void:
	_build_body()
	_apply_mode()


## One body awake at a time. On foot the capsule is the body that steps physics and the vehicle
## sits parked with its own processing off; driving, the vehicle owns the physics tick and this
## only rides along, following the seat each frame so the rig still tracks one body all day.
func _apply_mode() -> void:
	var driving := state == State.IN_VEHICLE
	set_physics_process(not driving)
	set_process(driving)
	# A body in the driver's seat is not an obstacle in the road. The capsule used to stay in the
	# world while he drove, standing on the vehicle's own origin, and the vehicle's first collision
	# was with its own driver: move_and_slide found three contacts with the walker every frame and
	# the vehicle could not move at all, which read in the game as a throttle that does nothing
	# while steering still turned the nose. The shape is switched off while he is in the vehicle
	# and back on when he steps out, so the walker collides with the city on foot and with nothing
	# while driving.
	if _capsule != null:
		_capsule.disabled = driving
	if vehicle != null:
		vehicle.set_physics_process(driving)


func _process(_delta: float) -> void:
	if state == State.IN_VEHICLE:
		_follow_vehicle()


func setup(vehicle_data: Vehicle = null, door_list: Array = []) -> void:
	vehicle = vehicle_data
	doors = door_list
	_build_body()
	_apply_mode()


## The baked walk the player is drawn with: eight phases over the clip's own stride, and the idle
## clip in poses of about a third of a second.
const WALK_POSES := 8
const IDLE_POSES := 3
const WALK_STRIDE_M := 1.30
const IDLE_SECONDS_PER_POSE := 0.7


func _build_body() -> void:
	if _capsule != null:
		return
	collision_layer = 1
	collision_mask = 1
	floor_snap_length = STEP_UP_M
	up_direction = Vector3.UP
	_capsule = CollisionShape3D.new()
	_capsule.name = "Body"
	var shape := CapsuleShape3D.new()
	shape.radius = BODY_RADIUS
	shape.height = BODY_HEIGHT
	_capsule.shape = shape
	_capsule.position = Vector3(0, BODY_HEIGHT * 0.5, 0)
	add_child(_capsule)
	_body = MeshInstance3D.new()
	_body.name = "Figure"
	# The player is drawn from the same baked walk the pavement uses: a capsule is the last
	# placeholder in the character half, and the body the player looks at all day is this one. The
	# collision capsule above is unchanged, so this changes what is drawn, not what is stepped.
	_load_poses()
	_body.mesh = _walk_poses[0] if not _walk_poses.is_empty() else CapsuleMesh.new()
	_body.position = Vector3.ZERO
	add_child(_body)
	head_anchor = Node3D.new()
	head_anchor.name = "HeadAnchor"
	head_anchor.position = Vector3(0, HEAD_HEIGHT, 0)
	add_child(head_anchor)
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))


## What main.gd feeds it: a direction in the rig's own frame, and whether sprint is held.
func set_move_input(input: Vector2, is_sprinting: bool, rig_yaw: float = 0.0) -> void:
	move_input = input
	sprinting = is_sprinting
	reference_yaw = rig_yaw


func facing() -> Vector3:
	return Vector3(-sin(heading), 0.0, -cos(heading))


## The baked poses, the same files street_life.gd draws the pavement with. Empty when the bake has
## not run, and then the figure is the capsule it used to be rather than nothing at all.
func _load_poses() -> void:
	_walk_poses.clear()
	_idle_poses.clear()
	for pose in WALK_POSES:
		var path := "res://assets/models/characters/walk_pose_0_%02d.res" % pose
		if ResourceLoader.exists(path):
			_walk_poses.append(load(path))
	for pose in IDLE_POSES:
		var path := "res://assets/models/characters/idle_pose_0_%02d.res" % pose
		if ResourceLoader.exists(path):
			_idle_poses.append(load(path))


## The pose he wears: the walk cycle at the distance he has covered, so his feet move with him,
## and the idle clip when he stands still.
func _wear_pose(delta: float) -> void:
	if _body == null:
		return
	if speed > 0.05 and not _walk_poses.is_empty():
		var phase := fmod(_walked / WALK_STRIDE_M, 1.0)
		var pose: int = int(floor(phase * float(_walk_poses.size()))) % _walk_poses.size()
		_body.mesh = _walk_poses[pose]
		_idle_seconds = 0.0
	elif not _idle_poses.is_empty():
		_idle_seconds += delta
		var pose: int = int(_idle_seconds / IDLE_SECONDS_PER_POSE) % _idle_poses.size()
		_body.mesh = _idle_poses[pose]


func _physics_process(delta: float) -> void:
	if state == State.IN_VEHICLE:
		_follow_vehicle()
		return
	if state != State.ON_FOOT:
		speed = 0.0
		velocity = Vector3.ZERO
		_watch_doors()
		return
	var wanted := Vector3.ZERO
	if move_input.length() > 0.1:
		wanted = (Basis(Vector3.UP, reference_yaw) * Vector3(move_input.x, 0.0, -move_input.y)).normalized()
	# Where he is trying to go, kept for the step probes: velocity is zeroed by a blocked slide, so
	# a probe that reads it looks nowhere exactly when the walker is pressed against a riser.
	_travel = wanted
	var target := 0.0
	if wanted != Vector3.ZERO:
		target = SPRINT_SPEED if sprinting else WALK_SPEED
	speed = move_toward(speed, target, (ACCELERATION if target > speed else BRAKING) * delta)
	if wanted != Vector3.ZERO:
		var wanted_heading := atan2(-wanted.x, -wanted.z)
		heading = rotate_toward(heading, wanted_heading, TURN_RATE * delta)
	# Gravity accumulates: the fall speed used to be rebuilt from zero every frame, so the player
	# sank at about a fifth of a metre a second instead of falling, and never landed hard enough to
	# be on the floor. A step down onto a stair tread needs a real fall behind it.
	var falling := velocity.y
	velocity = facing() * speed
	velocity.y = maxf(falling - _gravity * delta, -TERMINAL_FALL_MPS)
	if is_on_floor() and velocity.y < 0.0:
		velocity.y = -0.2
	move_and_slide()
	if speed > 0.05:
		_walked += speed * delta
		_try_step_up()
		_try_step_down()
		# He faces where he is walking, so the head anchor the camera follows turns with him.
		rotation.y = heading
	_pin_to_road()
	_wear_pose(delta)
	_watch_doors()


## The player rides inside the vehicle, so the rig has one body to follow all day: in the
## vehicle the walker sits at the seat and is not drawn, on foot it is where he stands.
func _follow_vehicle() -> void:
	if vehicle == null:
		return
	global_position = vehicle.global_position + Vector3(0.0, SEAT_HEIGHT, 0.0)
	heading = vehicle.rotation.y
	if _body != null:
		_body.visible = false


func _pin_to_road() -> void:
	# The city is flat and the chunk collision is boxes, so the feet belong on the road plane.
	# A capsule pushed inside a building could otherwise be shoved below it, where the whole
	# world sits above the camera and nothing brings it back.
	# Only from below: a kerb or a station step is a place the feet belong, and pinning to the
	# road plane would make every step unwalkable.
	if not is_on_floor() or global_position.y >= ROAD_Y - 0.001:
		return
	# A station floor is a floor wherever it is: the concourse sits under the street and the
	# platform four metres below it, and pinning the feet to the road plane there would make every
	# tunnel station unwalkable.
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		if hit == null:
			continue
		var collider := hit.get_collider()
		if collider is Node and (collider as Node).is_in_group("station_floor"):
			return
	global_position.y = ROAD_Y


## A stair is a descent, not a fall. Walking forward with the surface ahead up to a stride's drop
## below the feet, the walker steps down onto it and stays on the tread instead of dropping off the
## edge and catching on the next riser. This is the descent half of the same rule the step-up uses,
## and it leaves the street's kerb tolerance alone: going up still takes a 30 cm step, coming down
## takes anything up to 45 cm that is inside the stride.
const STEP_DOWN_M := 0.75
## The fastest a body falls. A walker that keeps accelerating past this passes through a floor
## slab between two physics steps, which is what happened at the foot of a station stair.
const TERMINAL_FALL_MPS := 12.0


func _try_step_down() -> bool:
	if speed < 0.05 or not is_on_floor():
		return false
	var world := get_world_3d()
	if world == null:
		return false
	var space := world.direct_space_state
	if space == null:
		return false
	var travel := _travel
	if travel.length() < 0.01:
		travel = Vector3(facing().x, 0.0, facing().z)
	var ahead := travel.normalized() * (BODY_RADIUS + 0.10)
	var from := global_position + ahead + Vector3(0.0, 0.25, 0.0)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -(STEP_DOWN_M + 0.30), 0.0))
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return false
	var at: Vector3 = hit["position"]
	var drop := global_position.y - at.y
	if drop <= 0.02 or drop > STEP_DOWN_M:
		return false
	global_position.y = at.y + 0.02
	return true


## A kerb is a step and a stair riser is a step: the surface ahead is sampled at the height a foot
## could reach, and if it is up to 30 cm above the feet with room to stand on it, the walker is put
## on it and keeps walking. The old rule only fired against a wall, which a 29 cm riser is not - the
## capsule reads it as an edge of the floor, so climbing a station stair never started.
func _try_step_up() -> bool:
	if speed < 0.05:
		_step_note("speed")
		return false
	var world := get_world_3d()
	if world == null:
		return false
	var space := world.direct_space_state
	if space == null:
		return false
	# The direction he is trying to walk, not the drawn facing: the step probes have to look where
	# he is going, and a blocked slide zeroes the velocity they used to read.
	var travel := _travel
	if travel.length() < 0.01:
		travel = Vector3(facing().x, 0.0, facing().z)
	var ahead := travel.normalized() * (BODY_RADIUS + 0.10)
	var from := global_position + ahead + Vector3(0.0, STEP_UP_M + 0.06, 0.0)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -(STEP_UP_M + 0.12), 0.0))
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		_step_note("nothing ahead")
		return false
	var at: Vector3 = hit["position"]
	var rise := at.y - global_position.y
	if rise <= 0.02 or rise > STEP_UP_M:
		_step_note("rise %.3f out of band" % rise)
		return false
	# Up onto the step and a stride along it: a capsule that only rises ends up hovering over the
	# riser and falls back, because its own radius will not let it clear a 0.30 m tread. Moving it
	# forward with the lift puts it on the tread, which is what a person does on a stair.
	var lift := Vector3(0.0, rise + 0.02, 0.0)
	var stride := travel.normalized() * 0.30
	if not test_move(Transform3D(global_transform.basis, global_position + lift + stride), Vector3.ZERO):
		_step_note("step up and on to %.3f" % at.y)
		global_position += lift + stride
		return true
	if test_move(Transform3D(global_transform.basis, global_position + lift), Vector3.ZERO):
		_step_note("no room at %.3f" % at.y)
		return false
	_step_note("step up to %.3f" % at.y)
	global_position += lift
	return true


func _step_note(what: String) -> void:
	if debug_steps:
		print("[step] %s at y %.3f z %.2f travel %s" % [what, global_position.y, global_position.z, str(_travel)])


# --- the vehicle handoff -------------------------------------------------------------------

## Step out at the parked position. main.gd calls this; the vehicle is left where it stands.
func exit_vehicle(at: Vector3) -> void:
	_build_body()
	state = State.ON_FOOT
	if _body != null:
		_body.visible = true
	_apply_mode()
	# The door point is where he steps out, not always where he can stand: a wall, a kerb or the
	# vehicle's own box can be there, and a body placed inside geometry cannot walk out of it.
	# The step-out is searched for a body-sized gap, nearest the door first.
	global_position = _clear_spot(at)
	speed = 0.0
	velocity = Vector3.ZERO
	left_vehicle.emit()


## The first spot where a body fits, tried at the door point first and then in rings around the
## vehicle, the door side first. A vehicle parked against a wall has its door point inside the wall,
## so the search walks around the vehicle rather than deeper into the wall. Falls back to the door
## point when nothing within reach is clear, which is the old behaviour and no worse. Called from the
## physics step, where the space state is readable.
func _clear_spot(at: Vector3) -> Vector3:
	var world := get_world_3d()
	if world == null:
		return at
	var space := world.direct_space_state
	if space == null:
		return at
	if _fits(space, at):
		return at
	var centre: Vector3 = vehicle.global_position if vehicle != null else at
	var door := at - centre
	door.y = 0.0
	if door.length() < 0.01:
		door = Vector3(1.0, 0.0, 0.0)
	door = door.normalized()
	for radius in CLEAR_RINGS:
		for step in CLEAR_ANGLES:
			var turn := Basis(Vector3.UP, deg_to_rad(float(step) * 15.0))
			var candidate: Vector3 = centre + (turn * door) * radius
			candidate.y = at.y
			if _fits(space, candidate):
				return candidate
	return at


## Whether a body stands in that spot without touching anything but the ground.
func _fits(space: PhysicsDirectSpaceState3D, at: Vector3) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = BODY_RADIUS + 0.06
	shape.height = BODY_HEIGHT
	var exclude: Array[RID] = [get_rid()]
	if vehicle != null:
		exclude.append(vehicle.get_rid())
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.collision_mask = collision_mask
	# A little clear of the ground, so the road the feet stand on is not read as an obstruction.
	params.transform = Transform3D(Basis(), at + Vector3(0.0, BODY_HEIGHT * 0.5 + 0.06, 0.0))
	params.exclude = exclude
	return space.intersect_shape(params, 1).is_empty()


## Get back in, from anywhere the driver's door can be reached.
func enter_vehicle() -> void:
	state = State.IN_VEHICLE
	_apply_mode()
	speed = 0.0
	velocity = Vector3.ZERO
	move_input = Vector2.ZERO
	entered_vehicle.emit()


## The point outside the driver's door: a step to the side and a little forward of the vehicle's
## origin. Which side is the spec's, not this script's.
func driver_door_point() -> Vector3:
	if vehicle == null:
		return global_position
	var spec: Dictionary = vehicle.spec
	var lateral := VehicleSpec.dimension(spec, "width_m") * 0.5 + 0.55
	var forward := VehicleSpec.dimension(spec, "length_m") * 0.2
	var basis := Basis(Vector3.UP, vehicle.rotation.y)
	return vehicle.global_position + basis * Vector3(lateral, 0.0, -forward)


## Whether he can get back in from where he stands: at the driver's door, not across the road.
func can_enter(max_m: float = ENTER_RANGE_M) -> bool:
	if state != State.ON_FOOT:
		return false
	if vehicle == null:
		return false
	return global_position.distance_to(driver_door_point()) <= max_m


# --- doors ---------------------------------------------------------------------------------

## Doors arrive as a published list keyed by node id, never as a tree walk: the world builds
## them, this reads them.
func set_doors(door_list: Array) -> void:
	doors = door_list


func nearest_door(max_m: float = DOOR_RADIUS_M) -> Dictionary:
	var best := {}
	var best_distance := max_m
	for door in doors:
		var point: Vector2 = door.get("position", Vector2.ZERO)
		var distance := Vector2(global_position.x, global_position.z).distance_to(point)
		if distance <= best_distance:
			best_distance = distance
			best = door
	return best


func _watch_doors() -> void:
	if state != State.ON_FOOT:
		return
	var door := nearest_door()
	if door.is_empty() and _had_door:
		_had_door = false
		current_door = {}
		door_left_range.emit()
	elif not door.is_empty():
		_had_door = true
		current_door = door
		door_in_range.emit(door)


## Stand at the door. Whether that goes inside is the door's business, not the walker's: this
## is the state 4.9's done-when watches for.
func use_door(door: Dictionary = {}) -> bool:
	var target := door if not door.is_empty() else current_door
	if target.is_empty():
		return false
	current_door = target
	state = State.AT_DOOR
	speed = 0.0
	velocity = Vector3.ZERO
	return true


func leave_door() -> void:
	if state != State.AT_DOOR:
		return
	state = State.ON_FOOT


func at_door() -> bool:
	return state == State.AT_DOOR


# --- the gates, for 6.10 ----------------------------------------------------------------

## The entry machine records the journey and hands the ticket back; it takes no money. The
## window sells the ticket. Both are MetroTicket's calls, and the sentence it returns is shown
## as given.
func at_entry_gate(ticket, station: String, for_stations: int = -1) -> Dictionary:
	var answer: Dictionary = ticket.enter(station, for_stations) if ticket != null else {}
	gate_sentence = String(answer.get("reason", ""))
	if bool(answer.get("ok", false)):
		state = State.AT_ENTRY_GATE
	return answer


func ride() -> void:
	state = State.RIDING
	speed = 0.0
	velocity = Vector3.ZERO


## Off the train and at the exit gate, where the ticket is checked a second time.
func at_exit_gate(ticket, travelled_stations: int) -> Dictionary:
	var answer: Dictionary = ticket.exit(travelled_stations) if ticket != null else {}
	gate_sentence = String(answer.get("reason", ""))
	state = State.AT_EXIT_GATE
	return answer


## Giving up a journey spends the ticket where it is.
func abandon_journey(ticket) -> Dictionary:
	var answer: Dictionary = ticket.abandon() if ticket != null else {}
	gate_sentence = String(answer.get("reason", ""))
	if state == State.AT_ENTRY_GATE or state == State.RIDING or state == State.AT_EXIT_GATE:
		state = State.ON_FOOT
	return answer


# --- what the save carries --------------------------------------------------------------

## 4.9 asks the save to carry whether the player is in the vehicle or on foot. This is the
## walker's half; main.gd puts it in the payload.
func to_dict() -> Dictionary:
	return {
		"mode": "foot" if state != State.IN_VEHICLE else "drive",
		"x": global_position.x,
		"z": global_position.z,
		"yaw": heading,
	}


func from_dict(data: Dictionary) -> void:
	if data.is_empty():
		return
	var mode := String(data.get("mode", "drive"))
	heading = float(data.get("yaw", 0.0))
	if mode == "foot":
		state = State.ON_FOOT
		if _body != null:
			_body.visible = true
		global_position = Vector3(float(data.get("x", 0.0)), ROAD_Y, float(data.get("z", 0.0)))
	else:
		state = State.IN_VEHICLE
	_apply_mode()
