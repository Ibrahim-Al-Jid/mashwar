extends SceneTree
## Four prints that settle whether the walker's mask or the body is wrong: the body the ray names,
## the walker itself, three rays from one origin with three masks, and the shape owners of the body.

func _initialize() -> void:
	await process_frame
	var city := CityGenerator.generate(DistrictSpec.load_id("downtown"), 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var report := {}
	for r in view.station_reports:
		if String((r as Dictionary).get("name", "")) == "Sadat":
			report = r
	var flight: Dictionary = report.get("flight_platform", {})
	var mouth: Vector3 = flight.get("mouth", Vector3.ZERO)
	var bottom: Vector3 = flight.get("bottom", Vector3.ZERO)
	var walker := Walker.new()
	root.add_child(walker)
	walker.setup(null, [])
	for i in 4:
		await physics_frame
	var space := walker.get_world_3d().direct_space_state
	var at := mouth.lerp(bottom, 0.25)
	var from := at + Vector3(0.0, 2.0, 0.0)
	var to := from + Vector3(0.0, -12.0, 0.0)
	for label in ["all", "layer1", "walker"]:
		var mask := 0xFFFFFFFF
		if label == "layer1":
			mask = 1
		elif label == "walker":
			mask = walker.collision_mask
		var q := PhysicsRayQueryParameters3D.create(from, to)
		q.collision_mask = mask
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			print("[diag] ray %s: nothing" % label)
			continue
		var collider: Variant = hit["collider"]
		print("[diag] ray %s: %s at y %.2f" % [label, str((collider as Node).get_path()) if collider is Node else str(collider),
			float((hit["position"] as Vector3).y)])
		if collider is CollisionObject3D:
			var body := collider as CollisionObject3D
			print("[diag]   class %s layer %d mask %d in_tree %s rid_valid %s" % [body.get_class(),
				body.collision_layer, body.collision_mask, str(body.is_inside_tree()), str(body.get_rid().is_valid())])
			print("[diag]   owners %d" % body.get_shape_owners().size())
			for owner_id in body.get_shape_owners():
				print("[diag]   owner %d shapes %d owner_node %s" % [owner_id, body.shape_owner_get_shape_count(owner_id),
					str(body.shape_owner_get_owner(owner_id))])
	print("[diag] walker layer %d mask %d path %s" % [walker.collision_layer, walker.collision_mask, str(walker.get_path())])
	quit(0)
