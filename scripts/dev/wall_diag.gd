extends SceneTree
## Is the building's collider where the lot says it is? One lot, its rect, and the first collider
## ahead of a body walking at it.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/wall_diag.gd

const WARMUP := 30


func _initialize() -> void:
	await process_frame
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
	print("[wall] lot %s (edge z %.2f), vehicle at %s" % [best_lot, best_lot.position.y, here])

	var space: PhysicsDirectSpaceState3D = game.walker.get_world_3d().direct_space_state
	var start := Vector3(best_lot.get_center().x, 0.9, best_lot.position.y - 3.0)
	var query := PhysicsRayQueryParameters3D.create(start, Vector3(start.x, 0.9, best_lot.end.y + 3.0))
	query.collision_mask = 0xFFFFFFFF
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		print("[wall] nothing in the lot's path at 0.9 m")
	else:
		var point: Vector3 = hit["position"]
		print("[wall] first collider at z %.2f, which is %.2f m inside the lot's near edge (%.2f m from the start)" % [
			point.z, point.z - best_lot.position.y, start.distance_to(point)])
		var body = hit["collider"]
		for owner_id in body.get_shape_owners():
			var shape = body.shape_owner_get_shape(owner_id, 0)
			if not (shape is BoxShape3D):
				continue
			var at: Transform3D = body.shape_owner_get_transform(owner_id)
			var box: BoxShape3D = shape
			var centre: Vector3 = body.global_transform * at.origin
			if absf(point.x - centre.x) <= box.size.x * 0.5 + 0.05 and absf(point.z - centre.z) <= box.size.z * 0.5 + 0.05:
				print("[wall] collider box %s centre %s -> z %.2f..%.2f" % [
					box.size, centre, centre.z - box.size.z * 0.5, centre.z + box.size.z * 0.5])
				break
	quit(0)
