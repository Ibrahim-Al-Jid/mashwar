extends SceneTree
## Builds the street characters from primitives on a jointed rig, so a pedestrian walks instead of
## sliding. 6.3, character half.
##
##   godot --headless --path . --script res://scripts/dev/build_characters.gd
##
## The rig is joints, not a skinned mesh: every limb is a Node3D at its joint with the limb's box
## hanging off it, so an animation is a set of rotations and the export is a plain node hierarchy
## with an AnimationPlayer. That is what makes a walk cheap enough to ship on a phone and what makes
## a foot's position measurable: the ankle joint's world position is a real number the test can read.
##
##   Pedestrian (root, pivot on the ground between the feet)
##     Body
##       Hips
##         Torso, Head, Neck
##         Shoulder_L/R -> UpperArm -> Elbow -> Forearm -> Hand
##         Hip_L/R -> Thigh -> Knee -> Shin -> Ankle -> Foot
##
## Heights are a 1.70 m adult: hip joint 0.95, knee 0.52, ankle 0.09, shoulder 1.42, crown 1.70.

const OUT := "res://assets/models/characters"
const SKIN := Color(0.62, 0.45, 0.33)
const SHIRT := Color(0.28, 0.40, 0.52)
const TROUSERS := Color(0.22, 0.22, 0.26)
const SHOES := Color(0.12, 0.11, 0.10)

const HIP_Y := 0.95
const KNEE_Y := 0.52
const ANKLE_Y := 0.09
const SHOULDER_Y := 1.42
## The foot's height, with the sole a full ANKLE_Y below the joint so the IK's ankle target and the
## sole's resting height are the same number.
const FOOT_HEIGHT := 0.085
const CROWN_Y := 1.70

## One walk cycle at 1.0 s, and the stride it covers. The test measures the feet against these.
const WALK_SECONDS := 1.0
const STRIDE_M := 1.30

var _materials := {}


func _initialize() -> void:
	_save("pedestrian_01", _pedestrian())
	quit(0)


func _pedestrian() -> Node3D:
	var root := Node3D.new()
	root.name = "Pedestrian"
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)

	var hips := Node3D.new()
	hips.name = "Hips"
	hips.position = Vector3(0, HIP_Y, 0)
	body.add_child(hips)

	# Torso: from the hips up to the shoulders, and a smaller chest block so the silhouette is not a
	# single slab from the side.
	_box(hips, Vector3(0.30, 0.34, 0.19), Vector3(0, 0.16, 0), TROUSERS, "pelvis")
	_box(hips, Vector3(0.33, 0.24, 0.19), Vector3(0, 0.45, 0), SHIRT, "chest")
	_box(hips, Vector3(0.26, 0.16, 0.165), Vector3(0, 0.25, 0), SHIRT, "waist")
	# The slope from the neck down to the shoulders, which is what stops the top of the figure
	# reading as a flat shelf.
	for side in [-1.0, 1.0]:
		_box(hips, Vector3(0.13, 0.075, 0.175), Vector3(0.115 * side, 0.555, 0), SHIRT,
			"trapezius_%s" % ("l" if side < 0.0 else "r"), Vector3(0, 0, 26.0 * side))
	_box(hips, Vector3(0.09, 0.07, 0.09), Vector3(0, 0.545, 0), SKIN, "neck")
	_box(hips, Vector3(0.165, 0.16, 0.18), Vector3(0, 0.655, 0), SKIN, "skull")
	_box(hips, Vector3(0.125, 0.075, 0.165), Vector3(0, 0.545, -0.008), SKIN, "jaw")
	_box(hips, Vector3(0.175, 0.045, 0.19), Vector3(0, 0.7275, 0.006), SHOES, "hair")

	for side in [-1.0, 1.0]:
		var tag: String = "l" if side < 0.0 else "r"
		# Arm: shoulder joint at the top, upper arm hanging, elbow at 0.30 m, forearm, hand.
		var shoulder := Node3D.new()
		shoulder.name = "Shoulder_%s" % tag
		shoulder.position = Vector3(0.215 * side, SHOULDER_Y - HIP_Y, 0)
		hips.add_child(shoulder)
		_box(shoulder, Vector3(0.078, 0.30, 0.085), Vector3(0, -0.15, 0), SHIRT, "upper_arm_%s" % tag)
		var elbow := Node3D.new()
		elbow.name = "Elbow_%s" % tag
		elbow.position = Vector3(0, -0.30, 0)
		shoulder.add_child(elbow)
		_box(elbow, Vector3(0.066, 0.28, 0.072), Vector3(0, -0.14, 0), SKIN, "forearm_%s" % tag)
		_box(elbow, Vector3(0.062, 0.10, 0.055), Vector3(0, -0.32, 0), SKIN, "hand_%s" % tag)

		# Leg: hip joint, thigh to the knee, shin to the ankle, foot on the ground.
		var hip := Node3D.new()
		hip.name = "Hip_%s" % tag
		hip.position = Vector3(0.095 * side, 0.0, 0)
		hips.add_child(hip)
		_box(hip, Vector3(0.118, HIP_Y - KNEE_Y, 0.135), Vector3(0, -(HIP_Y - KNEE_Y) * 0.5, 0),
			TROUSERS, "thigh_%s" % tag)
		var knee := Node3D.new()
		knee.name = "Knee_%s" % tag
		knee.position = Vector3(0, KNEE_Y - HIP_Y, 0)
		hip.add_child(knee)
		_box(knee, Vector3(0.096, KNEE_Y - ANKLE_Y, 0.11), Vector3(0, -(KNEE_Y - ANKLE_Y) * 0.5, 0),
			TROUSERS, "shin_%s" % tag)
		var ankle := Node3D.new()
		ankle.name = "Ankle_%s" % tag
		ankle.position = Vector3(0, ANKLE_Y - KNEE_Y, 0)
		knee.add_child(ankle)
		# The sole sits exactly ANKLE_Y below the ankle joint, the same number the IK aims the joint
		# at, so the sole lands on the road by construction instead of by luck. The joint is above
		# the box rather than at its middle for the same reason: a joint at the box's centre makes
		# the sole's height a property of the box's height, which nothing else knows about.
		_box(ankle, Vector3(0.095, FOOT_HEIGHT, 0.29),
			Vector3(0, -(ANKLE_Y - FOOT_HEIGHT * 0.5), 0.0), SHOES, "foot_%s" % tag)

	root.add_child(_animations())
	return root


## Two clips: a walk whose cycle covers one stride, and an idle that is the walk's standing pose with
## a slow breath in it. Both are rotations on the joints above, so the exporter writes them as
## glTF animation channels with no skinning to go wrong.
func _animations() -> AnimationPlayer:
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	var library := AnimationLibrary.new()

	var idle := Animation.new()
	idle.length = 2.4
	idle.loop_mode = Animation.LOOP_LINEAR
	_key_rotation(idle, "Body/Hips", 0.0, Vector3.ZERO)
	_key_rotation(idle, "Body/Hips", 1.2, Vector3(1.5, 0.0, 0.0))
	_key_rotation(idle, "Body/Hips", 2.4, Vector3.ZERO)
	for tag in ["l", "r"]:
		_key_rotation(idle, "Body/Hips/Shoulder_%s" % tag, 0.0, Vector3.ZERO)
		_key_rotation(idle, "Body/Hips/Shoulder_%s" % tag, 1.2, Vector3(-2.0, 0.0, 0.0))
		_key_rotation(idle, "Body/Hips/Shoulder_%s" % tag, 2.4, Vector3.ZERO)
		_key_rotation(idle, "Body/Hips/Shoulder_%s/Elbow_%s" % [tag, tag], 0.0, Vector3(-6.0, 0.0, 0.0))
		_key_rotation(idle, "Body/Hips/Shoulder_%s/Elbow_%s" % [tag, tag], 2.4, Vector3(-6.0, 0.0, 0.0))
	library.add_animation("idle", idle)

	var walk := Animation.new()
	walk.length = WALK_SECONDS
	walk.loop_mode = Animation.LOOP_LINEAR
	# The cycle is driven from the ankle's ground path, not from joint angles: the foot is the thing
	# that has to stay still on the road while the body passes over it, so the foot is the thing that
	# is keyed, and the hip and knee angles are solved from it. Keying angles and hoping the foot
	# lands where the stride says is what made the first walk slide.
	_walk_from_feet(walk)
	library.add_animation("walk", walk)

	player.add_animation_library("", library)
	return player


## One walk cycle built from the foot's path. Each leg stands for half the cycle, travelling
## backwards from 0.65 m in front of the hip to 0.65 m behind it while the ground holds it, then
## swings forward again with the foot lifted. The hips ride at whatever height the standing leg can
## reach, which is what a walk does and why it bobs.
func _walk_from_feet(anim: Animation) -> void:
	var samples := 96
	# Two cycles are keyed and the middle one is kept, so no track is ever interpolated across the
	# wrap: a leg keyed only over one cycle has its stance running off the end of the clip, and the
	# interpolation there is between a pose and a pose half a cycle away.
	for cycle in 2:
		for i in samples + 1:
			var u := float(i) / float(samples)
			var t := float(cycle) + u
			for leg in [["l", 0.0], ["r", 0.5]]:
				var tag: String = leg[0]
				var phase: float = leg[1]
				var leg_u := fposmod(u + phase, 1.0)
				var target := _ankle_target(leg_u)
				# The hips ride on the absolute time of the cycle, not on this leg's own phase:
				# feeding each leg its own phase put the right leg's keys half a cycle out of step
				# with the hips, which is what drove its foot 2.3 cm under the road.
				var hip := _hip_height_at(fposmod(t, 1.0))
				var angles := _leg_angles(target.x, target.y - hip)
				_key_rotation(anim, "Body/Hips/Hip_%s" % tag, t, Vector3(rad_to_deg(angles.x), 0.0, 0.0))
				_key_rotation(anim, "Body/Hips/Hip_%s/Knee_%s" % [tag, tag], t,
					Vector3(rad_to_deg(angles.y), 0.0, 0.0))
				# The ankle takes back everything the hip and knee put in, so the sole stays flat on
				# the road through the stance instead of digging a corner in at the ends of the stride.
				var toe: float = 0.0
				if leg_u >= 0.5:
					toe = 12.0 * sin(PI * (leg_u - 0.5) / 0.5)
				_key_rotation(anim, "Body/Hips/Hip_%s/Knee_%s/Ankle_%s" % [tag, tag, tag], t,
					Vector3(-rad_to_deg(angles.x + angles.y) + toe, 0.0, 0.0))
			for arm in [["l", 0.0], ["r", 0.5]]:
				var tag: String = arm[0]
				var arm_u := fposmod(u + float(arm[1]), 1.0)
				var swing: float = sin(arm_u * TAU) * 18.0
				_key_rotation(anim, "Body/Hips/Shoulder_%s" % tag, t, Vector3(-swing, 0.0, 0.0))
				_key_rotation(anim, "Body/Hips/Shoulder_%s/Elbow_%s" % [tag, tag], t,
					Vector3(-16.0, 0.0, 0.0))
			_key_position(anim, "Body/Hips", t, Vector3(0.0, _hip_height_at(fposmod(t, 1.0)), 0.0))
			_key_rotation(anim, "Body/Hips", t, Vector3(0.0, 0.0, 0.0))
	_keep_middle_cycle(anim)


## Throw away everything outside the middle cycle and shift what is left back to zero, so the clip
## is one cycle whose every track has a key either side of its own wrap.
func _keep_middle_cycle(anim: Animation) -> void:
	for i in anim.get_track_count():
		for k in range(anim.track_get_key_count(i) - 1, -1, -1):
			var at: float = anim.track_get_key_time(i, k)
			if at < 0.5 - 0.0001 or at > 1.5 + 0.0001:
				anim.track_remove_key(i, k)
		for k in anim.track_get_key_count(i):
			anim.track_set_key_time(i, k, anim.track_get_key_time(i, k) - 0.5)
	anim.length = WALK_SECONDS


## The ankle's position in the hips' frame at a point in the leg's own cycle: (z, y) in metres,
## forward being -Z. Stance is the first half, swing the second.
func _ankle_target(u: float) -> Vector2:
	# The foot travels half the stride while it is planted: the body covers the whole stride in the
	# cycle, half of it during this foot's stance.
	var half := STRIDE_M * 0.25
	if u < 0.5:
		var s := u / 0.5
		return Vector2(-half + 2.0 * half * s, ANKLE_Y)
	var s := (u - 0.5) / 0.5
	return Vector2(half - 2.0 * half * s, ANKLE_Y + 0.09 * sin(PI * s))


## How high the hips can ride with the standing foot where it is: the leg is a straight line at the
## extremes of the stride and folded under the body in the middle, which is the bob.
func _hip_height_at(t: float) -> float:
	var u := fposmod(t, 1.0)
	var stance := u if u < 0.5 else u - 0.5
	var z := absf(-STRIDE_M * 0.25 + 2.0 * STRIDE_M * 0.25 * (stance / 0.5))
	# Two percent short of a straight leg, so the IK never runs out of reach at the ends of the
	# stride: a leg keyed to exactly its own length lands the foot short and reads as a slide.
	var reach := ((HIP_Y - KNEE_Y) + (KNEE_Y - ANKLE_Y)) * 0.995
	# Six millimetres of bend kept in the standing leg at every phase, so the IK is never at the edge
	# of its reach: a leg solved exactly at full extension lands on its target only by coincidence.
	return ANKLE_Y + sqrt(maxf(0.0004, reach * reach - z * z)) - 0.006


## Two-link IK for the leg: the hip angle that puts the knee on the way to the ankle, and the knee
## angle that closes the triangle. Both are rotations about X, positive swinging forward.
func _leg_angles(z: float, y: float) -> Vector2:
	var l1 := HIP_Y - KNEE_Y
	var l2 := KNEE_Y - ANKLE_Y
	var distance := clampf(sqrt(z * z + y * y), absf(l1 - l2) + 0.001, l1 + l2 - 0.001)
	var line := atan2(-z, -y)
	var alpha := acos(clampf((l1 * l1 + distance * distance - l2 * l2) / (2.0 * l1 * distance), -1.0, 1.0))
	var knee := PI - acos(clampf((l1 * l1 + l2 * l2 - distance * distance) / (2.0 * l1 * l2), -1.0, 1.0))
	return Vector2(line + alpha, -knee)


func _key_rotation(anim: Animation, path: String, at: float, degrees: Vector3) -> void:
	# The track path carries the property as well as the node, or the exporter writes a channel that
	# drives nothing and the walk arrives as a still pose.
	var track := anim.find_track(NodePath(path + ":rotation"), Animation.TYPE_ROTATION_3D)
	if track < 0:
		track = anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(track, NodePath(path + ":rotation"))
	anim.rotation_track_insert_key(track, at, Quaternion.from_euler(degrees * (PI / 180.0)))


func _key_position(anim: Animation, path: String, at: float, position: Vector3) -> void:
	var track := anim.find_track(NodePath(path + ":position"), Animation.TYPE_POSITION_3D)
	if track < 0:
		track = anim.add_track(Animation.TYPE_POSITION_3D)
		anim.track_set_path(track, NodePath(path + ":position"))
	anim.position_track_insert_key(track, at, position)


func _box(parent: Node3D, size: Vector3, at: Vector3, colour: Color, name: String,
		rotate_degrees := Vector3.ZERO) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _mat(colour)
	var instance := MeshInstance3D.new()
	instance.name = name
	instance.mesh = mesh
	instance.position = at
	instance.rotation_degrees = rotate_degrees
	parent.add_child(instance)


func _mat(colour: Color) -> StandardMaterial3D:
	if _materials.has(colour):
		return _materials[colour]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = 0.7
	_materials[colour] = mat
	return mat


func _save(name: String, root: Node3D) -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(root, state)
	var path := "%s/%s.glb" % [OUT, name]
	if err == OK:
		err = doc.write_to_filesystem(state, path)
	print("[build] %s -> %s (%s), animations in the state: %d" % [
		name, path, "ok" if err == OK else "error %d" % err, state.get_animations().size()])
	root.free()
