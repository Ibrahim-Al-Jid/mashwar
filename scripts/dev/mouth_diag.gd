extends SceneTree
## What a body 1.7 m tall and 0.35 m round meets standing at the mouth of a station well: every shape
## overlapping his capsule, named and placed, so the geometry that squeezes him is not a guess.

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
	var walker := Walker.new()
	root.add_child(walker)
	walker.setup(null, [])
	for i in 4:
		await physics_frame
	var space := walker.get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.70
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = 0xFFFFFFFF
	for height in [0.85, 1.4]:
		var at := mouth + Vector3(0.0, height, 0.0)
		query.transform = Transform3D(Basis(), at)
		var hits := space.intersect_shape(query, 16)
		print("[mouth] body centre at y %.2f: %d overlaps" % [at.y, hits.size()])
		for h in hits:
			var collider: Variant = h["collider"]
			var owner_id := int(h.get("shape", 0))
			print("[mouth]   %s owner %d at %s" % [str((collider as Node).get_path()) if collider is Node else str(collider),
				owner_id, str(h.get("rid"))])
	quit(0)
