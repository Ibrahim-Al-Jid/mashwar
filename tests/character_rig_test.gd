extends SceneTree
## The character rig, measured: the clips exist on the shipped file, and through a walk the lower foot
## stays on the road and the planted foot does not slide.
##
##   godot --headless --path . --script res://tests/character_rig_test.gd
##
## Foot slide is the one that matters for a street full of people. It is measured the way the eye
## sees it: the planted foot's ground position against the distance the walk cycle covers, per frame.

const MODEL := "res://assets/models/characters/pedestrian_01.glb"
const WALK := "walk"
const CYCLE_S := 1.0
const STRIDE_M := 1.30
const CONTACT_TOLERANCE := 0.02
const SLIDE_TOLERANCE := 0.02
const SAMPLES := 24

var checks := 0
var failures := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("  FAIL %s" % what)


func _lowest(node: Node, parent_xf: Transform3D) -> float:
	var here := parent_xf
	if node is Node3D:
		here = parent_xf * (node as Node3D).transform
	var lowest := INF
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		lowest = (here * (node as MeshInstance3D).get_aabb()).position.y
	for child in node.get_children():
		lowest = minf(lowest, _lowest(child, here))
	return lowest


func _foot_root(node: Node) -> Node3D:
	if node is Node3D and String(node.name).begins_with("Ankle"):
		return node as Node3D
	for child in node.get_children():
		var found := _foot_root(child)
		if found != null:
			return found
	return null


func _initialize() -> void:
	print("== character rig test")
	var packed: PackedScene = load(MODEL)
	check(packed != null, "the pedestrian loads (%s)" % MODEL)
	if packed == null:
		print("character_rig_test: %d checks, %d failed" % [checks, failures])
		quit(1)
		return
	var scene: Node3D = packed.instantiate()
	root.add_child(scene)
	await process_frame

	var player: AnimationPlayer = scene.find_child("AnimationPlayer", true, false)
	check(player != null, "the file carries an AnimationPlayer")
	if player == null:
		print("character_rig_test: %d checks, %d failed" % [checks, failures])
		quit(1)
		return
	check(player.has_animation(WALK), "the walk clip is in the file (%s)" % str(player.get_animation_list()))
	check(player.has_animation("idle"), "the idle clip is in the file")

	var ankles: Array = []
	for tag in ["l", "r"]:
		var ankle := scene.find_child("Ankle_%s" % tag, true, false)
		check(ankle != null, "the %s ankle joint exists" % tag)
		if ankle != null:
			ankles.append(ankle)
	if ankles.size() < 2:
		print("character_rig_test: %d checks, %d failed" % [checks, failures])
		quit(1)
		return

	player.play(WALK)
	player.seek(0.0, true)
	var worst_contact := 0.0
	var slide := 0.0
	var previous: Array = []
	for i in SAMPLES + 1:
		var t := float(i) / float(SAMPLES) * CYCLE_S
		player.seek(t, true)
		await process_frame
		var contacts: Array = []
		var places: Array = []
		for ankle: Node3D in ankles:
			contacts.append(_lowest(ankle, ankle.get_parent().get_global_transform()))
			places.append(ankle.get_global_transform().origin)
		# The lower of the two feet is the planted one, and it is the one that has to be on the road.
		var lowest: float = minf(float(contacts[0]), float(contacts[1]))
		worst_contact = maxf(worst_contact, absf(lowest))
		if not previous.is_empty():
			# The planted foot must move backwards relative to the body at exactly the speed the body
			# moves forwards. Measured here as the planted foot's own ground travel per frame against
			# the stride the cycle covers.
			var planted: int = 0 if float(contacts[0]) <= float(contacts[1]) else 1
			var moved: float = absf((places[planted] as Vector3).z - (previous[planted] as Vector3).z)
			var expected: float = STRIDE_M / 2.0 / float(SAMPLES)
			slide = maxf(slide, absf(moved - expected))
		previous = places

	print("  lowest foot over the cycle: %.4f m off the road (tolerance %.3f)" % [worst_contact, CONTACT_TOLERANCE])
	print("  planted foot travel per frame: %.4f m worst error (tolerance %.3f)" % [slide, SLIDE_TOLERANCE])
	check(worst_contact <= CONTACT_TOLERANCE, "the lower foot stays on the road through the walk (%.4f m)" % worst_contact)
	check(slide <= SLIDE_TOLERANCE, "the planted foot does not slide (%.4f m per frame)" % slide)

	print("character_rig_test: %d checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)
