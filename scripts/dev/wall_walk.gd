extends SceneTree
## The wall half of the gate: put the player on the road in front of a building's own collider and
## walk him straight at it for long enough to arrive. He must stop at the wall, not pass it.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/wall_walk.gd \
##       -- /tmp/wall_walk.png

const WARMUP := 25
const WALK_FRAMES := 60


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

	# The building's own collider in that lot, by ray, so the test walks at the wall and not at the
	# lot's setback line.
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

	game.set_physics_process(false)
	# Out of the vehicle first: while he is a passenger his own _process pins him to the seat.
	game.walker.exit_vehicle(Vector3(lane_x, 0.05, wall_z - 2.0))
	await process_frame
	var from: Vector3 = game.walker.global_position
	for i in WALK_FRAMES:
		game.walker.set_move_input(Vector2(0, 1), false, PI)
		await process_frame
	var to: Vector3 = game.walker.global_position
	game.walker.set_move_input(Vector2.ZERO, false, 0.0)
	var image := root.get_texture().get_image()
	image.save_png(out)
	print("[wall] walked from z %.2f to z %.2f, %.2f m short of the wall at %.2f" % [
		from.z, to.z, wall_z - to.z, wall_z])
	print("[wall] frame -> %s" % out)
	quit(0 if to.z < wall_z - 0.2 else 1)
