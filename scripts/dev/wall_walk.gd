extends SceneTree
## The wall half of the gate, walked the way a player walks: the pad's own forward action, the game's
## own input path, and the chase rig live so the frame shows him against the wall.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/wall_walk.gd \
##       -- /tmp/wall_walk.png

const WARMUP := 25
const SETTLE := 12
const WALK_FRAMES := 45


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/wall_walk.png"
	var game: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	for i in WARMUP:
		await process_frame

	var here: Vector3 = game.vehicle.global_position
	var best_lot := Rect2()
	var best_d := INF
	for block in game.city["blocks"]:
		for value in block.get("lots", []):
			var lot: Rect2 = value
			var d: float = absf(lot.position.y - here.z) + absf(lot.get_center().x - here.x)
			if d < best_d:
				best_d = d
				best_lot = lot

	# The building's own collider in that lot, by ray, so he walks at the wall and not at the lot's
	# setback line.
	var space: PhysicsDirectSpaceState3D = game.walker.get_world_3d().direct_space_state
	var lane_x: float = best_lot.get_center().x
	var ray_from := Vector3(lane_x, 0.9, best_lot.position.y - 6.0)
	var query := PhysicsRayQueryParameters3D.create(ray_from, Vector3(lane_x, 0.9, best_lot.end.y + 6.0))
	query.collision_mask = 0xFFFFFFFF
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		print("[wall] no collider in that lot; nothing to walk into")
		quit(1)
		return
	var wall_z: float = hit["position"].z
	print("[wall] building collider at z %.2f (lot edge z %.2f)" % [wall_z, best_lot.position.y])

	# Out of the vehicle two metres in front of the wall, facing it, so the pad's forward action
	# walks him into it and the rig stays live behind him.
	game.walker.exit_vehicle(Vector3(lane_x, 0.05, wall_z - 2.0))
	game.walker.heading = PI
	game.walker.rotation.y = PI
	await process_frame
	game.camera.exclude_target = game.walker
	game.camera.follow(game.walker.head_anchor)
	for i in SETTLE:
		await process_frame
	var from: Vector3 = game.walker.global_position
	Input.action_press("drive_accelerate")
	for i in WALK_FRAMES:
		await process_frame
	Input.action_release("drive_accelerate")
	for i in 3:
		await process_frame
	var to: Vector3 = game.walker.global_position
	var image := root.get_texture().get_image()
	image.save_png(out)
	print("[wall] walked from z %.2f to z %.2f, %.2f m short of the wall at %.2f" % [
		from.z, to.z, wall_z - to.z, wall_z])
	var cam: Vector3 = game.camera.global_position
	var head: Vector3 = game.walker.global_position
	var forward: Vector3 = -game.camera.global_transform.basis.z
	var to_player: Vector3 = (head + Vector3(0, 1.0, 0)) - cam
	print("[wall] camera at %s, player at %s, %.2f m apart, camera yaw %.2f, player %.2f m in front of the camera (dot %.2f)" % [
		cam, head, cam.distance_to(head), game.camera.global_rotation.y,
		to_player.length(), forward.normalized().dot(to_player.normalized())])
	# What the rig's clearance ray actually hits, so a camera that will not sit behind him has a
	# named cause rather than a guess.
	var boom_head: Vector3 = game.walker.head_anchor.global_position + Vector3(0, ChaseCamera.LOOK_HEIGHT + 0.7, 0)
	var wanted: Vector3 = game.walker.head_anchor.global_position + game.walker.head_anchor.global_transform.basis.z * ChaseCamera.DISTANCE + Vector3(0, ChaseCamera.HEIGHT, 0)
	var q := PhysicsRayQueryParameters3D.create(boom_head, wanted, 0xFFFFFFFF, [game.walker.get_rid()])
	var clear_hit: Dictionary = game.walker.get_world_3d().direct_space_state.intersect_ray(q)
	if clear_hit.is_empty():
		print("[wall] clearance ray: nothing between the head and %s" % wanted)
	else:
		print("[wall] clearance ray hit %s at %s, %.2f m from the head (wanted %s)" % [
			clear_hit["collider"].get_path(), clear_hit["position"],
			boom_head.distance_to(clear_hit["position"]), wanted])
	print("[wall] frame -> %s" % out)
	quit(0 if to.z < wall_z - 0.2 else 1)
