extends SceneTree
## What the player is standing in, in the real main scene: the surface under him, what is beside him
## and what is above him, by ray, with the collider and the distance. Answers "is the collider's road
## where the mesh's road is" without a picture.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/walker_diag.gd

const WARMUP := 40


func _initialize() -> void:
	await process_frame
	var packed: PackedScene = load("res://scenes/main.tscn")
	var game: Node = packed.instantiate()
	root.add_child(game)
	for i in WARMUP:
		await process_frame

	var at: Vector3 = game.vehicle.global_position
	print("[diag] vehicle at %s, walker state %d at %s" % [at, game.walker.state, game.walker.global_position])

	Input.action_press("enter_exit")
	await process_frame
	Input.action_release("enter_exit")
	for i in 6:
		await process_frame
	var here: Vector3 = game.walker.global_position
	print("[diag] out at %s (y %.3f), door point y %.3f" % [here, here.y, game.walker.driver_door_point().y])

	var space: PhysicsDirectSpaceState3D = game.walker.get_world_3d().direct_space_state
	_ray(space, "down from 6 m", here + Vector3(0, 6, 0), here + Vector3(0, -3, 0))
	_ray(space, "up from 0.2 m", here + Vector3(0, 0.2, 0), here + Vector3(0, 8, 0))
	for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		_ray(space, "sideways %s at 0.9 m" % d, here + Vector3(0, 0.9, 0), here + Vector3(0, 0.9, 0) + d * 4.0)
		_ray(space, "sideways %s at 0.3 m" % d, here + Vector3(0, 0.3, 0), here + Vector3(0, 0.3, 0) + d * 4.0)

	# The masks, because a vehicle that drives inside the same box the walker is trapped in is either
	# colliding with something else or shaped so it never penetrates the way a capsule does.
	print("[diag] walker layer %d mask %d" % [game.walker.collision_layer, game.walker.collision_mask])
	print("[diag] vehicle layer %d mask %d" % [game.vehicle.collision_layer, game.vehicle.collision_mask])
	var chunk: Dictionary = game.walker.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(here + Vector3(0, 6, 0), here + Vector3(0, -3, 0)))
	if not chunk.is_empty():
		var body = chunk["collider"]
		print("[diag] chunk body %s layer %d" % [body.get_path(), body.collision_layer])
	for child in game.vehicle.get_children():
		if child is CollisionShape3D and child.shape is BoxShape3D:
			var box: BoxShape3D = child.shape
			print("[diag] vehicle shape %s box %s at %s (world top %.2f)" % [
				child.name, box.size, child.position,
				game.vehicle.global_position.y + child.position.y + box.size.y * 0.5])

	# The same downward ray at the vehicle, so the walker's floor and the vehicle's floor are one number
	# apart or not.
	_ray(space, "down under the vehicle", at + Vector3(0, 6, 0), at + Vector3(0, -3, 0))
	quit(0)


func _ray(space: PhysicsDirectSpaceState3D, label: String, from: Vector3, to: Vector3) -> void:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = 0xFFFFFFFF
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		print("[diag] %-28s nothing" % label)
		return
	var collider: Object = hit["collider"]
	var detail := ""
	var body := collider as StaticBody3D
	if body != null:
		# Every collider in a chunk body is its own shape owner, so the box that was hit is the one
		# whose world box contains the hit point.
		var point: Vector3 = hit["position"]
		for owner_id in body.get_shape_owners():
			var shape = body.shape_owner_get_shape(owner_id, 0)
			if not (shape is BoxShape3D):
				continue
			var at: Transform3D = body.shape_owner_get_transform(owner_id)
			var box: BoxShape3D = shape
			var centre: Vector3 = body.global_transform * at.origin
			var half: Vector3 = box.size * 0.5
			if absf(point.x - centre.x) <= half.x + 0.05 and absf(point.y - centre.y) <= half.y + 0.05 \
					and absf(point.z - centre.z) <= half.z + 0.05:
				detail = " box %s centre %s top %.2f" % [box.size, centre, centre.y + half.y]
				break
	print("[diag] %-28s hit %s at %s (%.2f m along)%s" % [
		label, collider.get_path() if collider != null else "?", hit["position"],
		from.distance_to(hit["position"]), detail])
