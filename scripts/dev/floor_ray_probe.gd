extends SceneTree
## What is under the player on the way down a station stair: a ray straight down from the mouth and
## from along the flight, naming the body it hits and the layer that body is on, next to the layer
## the walker's body masks.

func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var district := String(args[0]) if args.size() > 0 else "downtown"
	var station_name := String(args[1]) if args.size() > 1 else "Sadat"
	var city := CityGenerator.generate(DistrictSpec.load_id(district), 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var report := {}
	for r in view.station_reports:
		if String((r as Dictionary).get("name", "")) == station_name:
			report = r
	if report.is_empty():
		print("[ray] no station")
		quit(1)
		return
	var walker := Walker.new()
	root.add_child(walker)
	walker.setup(null, [])
	print("[ray] walker mask %d layer %d" % [walker.collision_mask, walker.collision_layer])
	var floor_body: Node = null
	for child in view.get_children():
		if child is StaticBody3D and (child as Node).is_in_group("station_floor"):
			floor_body = child
	print("[ray] station floor body %s layer %d shapes %d" % [str(floor_body.name) if floor_body else "none",
		(floor_body as CollisionObject3D).collision_layer if floor_body else -1,
		floor_body.get_child_count() if floor_body else 0])
	var flight: Dictionary = report.get("flight_platform", {})
	var mouth: Vector3 = flight.get("mouth", Vector3.ZERO)
	var bottom: Vector3 = flight.get("bottom", Vector3.ZERO)
	for i in 4:
		await physics_frame
	var space := walker.get_world_3d().direct_space_state
	for t in [0.0, 0.25, 0.5, 0.75, 1.0]:
		var at := mouth.lerp(bottom, t)
		var from := at + Vector3(0.0, 2.0, 0.0)
		var query := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -12.0, 0.0))
		query.collision_mask = 0xFFFFFFFF
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			print("[ray] t %.2f  nothing under it" % t)
		else:
			var collider: Variant = hit["collider"]
			var layer := (collider as CollisionObject3D).collision_layer if collider is CollisionObject3D else -1
			print("[ray] t %.2f  hits %s at y %.2f  layer %d  group %s" % [t, str(collider.name) if collider else "?",
				float((hit["position"] as Vector3).y), layer,
				str((collider as Node).is_in_group("station_floor")) if collider is Node else "?"])
	quit(0)
