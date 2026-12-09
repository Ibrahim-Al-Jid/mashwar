extends SceneTree
## Is the spawn inside a block, and is the block's collider the block's own rectangle? One run, the
## data and the collision side by side, plus a drive to prove the vehicle really moves.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/spawn_diag.gd

const WARMUP := 40


func _initialize() -> void:
	await process_frame
	var game: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	for i in WARMUP:
		await process_frame

	var spawn: Vector2 = game.city["spawn"]
	print("[spawn] city spawn %s, vehicle at %s" % [spawn, game.vehicle.global_position])
	var here := Vector2(game.vehicle.global_position.x, game.vehicle.global_position.z)
	var blocks: Array = game.city["blocks"]
	for i in blocks.size():
		var block: Dictionary = blocks[i]
		var rect: Rect2 = block["rect"]
		if rect.grow(6.0).has_point(here):
			print("[spawn] block %d rect %s size %s contains the vehicle: %s" % [
				i, rect, rect.size, rect.has_point(here)])

	# What the chunk actually built as collision, in world space, near the vehicle.
	var space: PhysicsDirectSpaceState3D = game.vehicle.get_world_3d().direct_space_state
	var from: Vector3 = game.vehicle.global_position + Vector3(0, 8, 0)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -12, 0))
	var hit: Dictionary = space.intersect_ray(query)
	if not hit.is_empty():
		var body = hit["collider"]
		var point: Vector3 = hit["position"]
		for owner_id in body.get_shape_owners():
			var shape = body.shape_owner_get_shape(owner_id, 0)
			if not (shape is BoxShape3D):
				continue
			var at: Transform3D = body.shape_owner_get_transform(owner_id)
			var box: BoxShape3D = shape
			var centre: Vector3 = body.global_transform * at.origin
			if absf(point.x - centre.x) <= box.size.x * 0.5 + 0.05 \
					and absf(point.z - centre.z) <= box.size.z * 0.5 + 0.05:
				print("[spawn] collider under the vehicle: box %s centre %s -> footprint x %.2f..%.2f z %.2f..%.2f" % [
					box.size, centre, centre.x - box.size.x * 0.5, centre.x + box.size.x * 0.5,
					centre.z - box.size.z * 0.5, centre.z + box.size.z * 0.5])
				break

	# Does the vehicle actually move? Ten frames of throttle is not 10 m on this box, so hold the
	# action for a fixed number of frames and report what changed.
	var before: Vector3 = game.vehicle.global_position
	Input.action_press("drive_accelerate")
	for i in 40:
		await process_frame
	Input.action_release("drive_accelerate")
	var after: Vector3 = game.vehicle.global_position
	print("[spawn] vehicle drove from %s to %s: %.2f m" % [before, after, before.distance_to(after)])
	quit(0)
