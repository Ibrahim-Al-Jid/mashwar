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
## Foot slide is a rate, not a distance: the planted foot must travel backwards at the speed the
## body walks, which is the stride the cycle covers over the cycle's own length. The clip carries no
## root motion, so this is measured in world space on a standing figure and compared with that rate.
const SLIDE_PERCENT := 15.0
const SAMPLES := 60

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

	var knees: Array = []
	for tag in ["l", "r"]:
		var knee := scene.find_child("Knee_%s" % tag, true, false)
		check(knee != null, "the %s knee joint exists" % tag)
		if knee != null:
			knees.append(knee)
	var hips_node := scene.find_child("Hips", true, false)

	player.play(WALK)
	player.seek(0.0, true)
	var lowest_seen := 0.0
	var highest_low := -INF
	var worst_percent := 0.0
	var rate_samples := 0
	var rate_sum := 0.0
	var knee_min := 180.0
	var knee_max := 0.0
	var hip_low := INF
	var hip_high := -INF
	var previous: Array = []
	var previous_planted := -1
	var dt := CYCLE_S / float(SAMPLES)
	var target_rate := STRIDE_M / CYCLE_S
	for i in SAMPLES:
		var t := float(i) / float(SAMPLES) * CYCLE_S
		player.seek(t, true)
		await process_frame
		var contacts: Array = []
		var places: Array = []
		for ankle: Node3D in ankles:
			contacts.append(_lowest(ankle, ankle.get_parent().get_global_transform()))
			places.append(ankle.get_global_transform().origin)
		# The lower of the two feet is the planted one, and it is the one that has to be on the road.
		var planted: int = 0 if float(contacts[0]) <= float(contacts[1]) else 1
		var lowest: float = float(contacts[planted])
		lowest_seen = minf(lowest_seen, lowest)
		for knee: Node3D in knees:
			knee_min = minf(knee_min, absf(rad_to_deg(knee.rotation.x)))
			knee_max = maxf(knee_max, absf(rad_to_deg(knee.rotation.x)))
		if hips_node != null:
			hip_low = minf(hip_low, hips_node.position.y)
			hip_high = maxf(hip_high, hips_node.position.y)
		highest_low = maxf(highest_low, lowest)
		if previous_planted == planted and not previous.is_empty():
			# World space, the clip carrying no root motion: the planted foot travels backwards at
			# the rate the body would walk, which is the stride over the cycle.
			# Backwards is +Z, so the foot moving away from the direction of travel is positive here.
			var rate: float = ((places[planted] as Vector3).z - (previous[planted] as Vector3).z) / dt
			worst_percent = maxf(worst_percent, absf(rate - target_rate) / target_rate * 100.0)
			rate_sum += rate
			rate_samples += 1
		previous = places
		previous_planted = planted

	print("  knee bend over the cycle: %.1f to %.1f degrees" % [knee_min, knee_max])
	print("  hips height over the cycle: %.3f to %.3f m (bob %.3f m)" % [hip_low, hip_high, hip_high - hip_low])
	check(knee_min >= 2.0, "the knee never straightens into hyperextension (%.1f degrees at its straightest)" % knee_min)
	check(knee_max <= 145.0, "the knee never folds past 145 degrees (%.1f)" % knee_max)
	check(hip_high - hip_low <= 0.09, "the hips bob is not a puppet walk (%.3f m)" % (hip_high - hip_low))
	print("  lower foot: lowest %.4f m, worst %.4f m above the road (tolerance %.3f)" % [lowest_seen, highest_low, CONTACT_TOLERANCE])
	print("  planted foot rate: target %.3f m/s, mean %.3f m/s, worst error %.1f%% over %d samples (tolerance %.0f%%)" % [target_rate, rate_sum / maxf(1.0, float(rate_samples)), worst_percent, rate_samples, SLIDE_PERCENT])
	check(lowest_seen >= -CONTACT_TOLERANCE and highest_low <= CONTACT_TOLERANCE,
		"the lower foot stays on the road through the walk (%.4f to %.4f m)" % [lowest_seen, highest_low])
	check(worst_percent <= SLIDE_PERCENT, "the planted foot travels at the stride rate (%.1f%% out)" % worst_percent)

	print("character_rig_test: %d checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)
