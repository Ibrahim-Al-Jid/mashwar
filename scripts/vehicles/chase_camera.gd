class_name ChaseCamera
extends Camera3D
## Follows a vehicle from behind and above, smoothed so a kerb does not shake the view.

const DISTANCE := 7.2
const HEIGHT := 3.4
const LOOK_HEIGHT := 1.2
const MIN_DISTANCE := 2.4
const WALL_CLEARANCE := 0.35
## A collision shake is this long and moves the eye at most this far: enough to feel, not enough to
## lose the road.
const SHAKE_SECONDS := 0.35
const SHAKE_METRES := 0.22

## The boom and the field of view belong to the vehicle: a motorcycle is 0.70 m wide, and a boom
## short enough to make it read puts the road out of frame unless the field narrows with it. The
## constants above, and whatever fov the game set, stay the fallback for a vehicle with no spec.
var _distance := DISTANCE
var _height := HEIGHT
var _game_fov := -1.0

var target: Node3D
## The body the target belongs to, when the target is not itself a body. On foot the rig follows the
## walker's head anchor, which sits inside the walker's own capsule; without this the clearance ray
## starts inside that capsule, hits the player, and lifts the camera over him.
var exclude_target: CollisionObject3D
## How high the boom starts above the target and how high it sits at its far end. The defaults are
## the vehicle's: a person is 1.7 m tall, so the same numbers put the boom origin above his head and
## inside the top of a low building the moment he stands next to one.
var boom_lift := LOOK_HEIGHT + 0.7
var boom_height := HEIGHT
var _look_at_point := Vector3.ZERO
## The impact shake: a hit moves the view for a moment, so a collision is felt as well as heard.
## A player who asked for reduced motion gets none of it, and the shake decays on its own.
var _shake := 0.0
var _shake_time := 0.0


func follow(node: Node3D) -> void:
	target = node
	if target != null:
		if _game_fov < 0.0:
			_game_fov = fov
		_distance = DISTANCE
		_height = HEIGHT
		fov = _game_fov
		var own: Variant = target.get("spec")
		if own is Dictionary:
			var row := own as Dictionary
			_distance = float(row.get("camera_distance_m", DISTANCE))
			_height = float(row.get("camera_height_m", HEIGHT))
			fov = float(row.get("camera_fov_deg", _game_fov))
			# A vehicle's boom is the spec's, at the height it asks for. Only a target with no spec
			# (a person) keeps the boom the caller set.
			boom_lift = LOOK_HEIGHT + 0.7
			boom_height = _height
		_look_at_point = target.global_position + Vector3(0, LOOK_HEIGHT, 0)
		global_position = _desired_position()
		look_at(_look_at_point, Vector3.UP)


## How hard the last hit was, 0 to 1. The camera keeps the strength and spends it over the next
## third of a second.
func kick(strength: float) -> void:
	if A11y.shared().reduced_motion:
		return
	_shake = maxf(_shake, clampf(strength, 0.0, 1.0))
	_shake_time = SHAKE_SECONDS


func _desired_position() -> Vector3:
	var head: Vector3 = target.global_position + Vector3(0, boom_lift, 0)
	var back: Vector3 = target.global_transform.basis.z
	var wanted: Vector3 = target.global_position + back * _distance + Vector3(0, boom_height, 0)
	# Reversing into a wall used to put the camera inside it. Cast from the vehicle's head
	# to where the camera wants to sit, and stop short of whatever is in the way.
	var space: PhysicsDirectSpaceState3D = null
	if is_inside_tree():
		space = get_world_3d().direct_space_state
	if space != null:
		var exclude: Array[RID] = []
		if target is CollisionObject3D:
			exclude.append((target as CollisionObject3D).get_rid())
		elif exclude_target != null:
			exclude.append(exclude_target.get_rid())
		var query := PhysicsRayQueryParameters3D.create(head, wanted, 0xFFFFFFFF, exclude)
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			var point: Vector3 = hit["position"]
			var direction := (wanted - head).normalized()
			var safe := point - direction * WALL_CLEARANCE
			# Never push back out through the wall: if the clear space is shorter than the
			# comfortable boom, take the clear space.
			if head.distance_to(safe) >= MIN_DISTANCE:
				return safe
			# Too tight to sit behind the vehicle: climb over the obstruction instead of
			# squeezing into it. Sitting inside a wall is what turned the view into a flat
			# sheet of building colour in the narrow districts.
			var clear := maxf(head.distance_to(safe), 0.4)
			# A little height, not a crane: enough to see over the obstruction, little enough that
			# the player stays in the frame instead of being looked down on from above his head.
			var lift := clampf(MIN_DISTANCE - clear, 0.0, 1.4)
			return head + direction * (clear * 0.5) + Vector3(0, lift, 0)
	return wanted


func _physics_process(delta: float) -> void:
	if target == null:
		return
	global_position = global_position.lerp(_desired_position(), 1.0 - exp(-9.0 * delta))
	if _shake_time > 0.0 and not A11y.shared().reduced_motion:
		# A short, decaying offset rather than a random jitter: the view leans with the hit and
		# settles, which reads as an impact instead of as a broken frame.
		_shake_time = maxf(_shake_time - delta, 0.0)
		var falloff: float = _shake_time / SHAKE_SECONDS
		var offset := Vector3(sin(_shake_time * 61.0), cos(_shake_time * 47.0), 0.0) * _shake * SHAKE_METRES * falloff
		global_position += global_transform.basis * offset
		if _shake_time <= 0.0:
			_shake = 0.0
	var look_target: Vector3 = target.global_position + Vector3(0, LOOK_HEIGHT, 0) - target.global_transform.basis.z * 4.0
	# Against a wall that look-ahead point is inside the building, which is how the view ended up
	# filled by a wall with the player out of frame. Close in, look at him.
	if global_position.distance_to(target.global_position) < MIN_DISTANCE + 0.6:
		look_target = target.global_position + Vector3(0, LOOK_HEIGHT, 0)
	_look_at_point = _look_at_point.lerp(look_target, 1.0 - exp(-7.0 * delta))
	look_at(_look_at_point, Vector3.UP)
