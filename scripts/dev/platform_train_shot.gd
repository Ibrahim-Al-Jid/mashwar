extends SceneTree
## A set standing at the platform, as the passenger sees it. Forces one train into a dwell at the
## named station and shoots the platform.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/platform_train_shot.gd \
##       -- [district] [station] [out.png]

func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var district := String(args[0]) if args.size() > 0 else "downtown"
	var wanted := String(args[1]) if args.size() > 1 else "Sadat"
	var out := String(args[2]) if args.size() > 2 else "/downloads/platform-train.png"
	root.size = Vector2i(960, 540)
	var city := CityGenerator.generate(DistrictSpec.load_id(district), 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var report := {}
	for r in view.station_reports:
		if String((r as Dictionary).get("name", "")) == wanted:
			report = r
	if report.is_empty():
		print("[train] no station %s" % wanted)
		quit(1)
		return
	var tt := Timetable.new()
	tt.load_file("res://data/time/metro_service.json")
	var service := TrainService.new()
	service.setup(tt)
	var line := ""
	var station_m := -1.0
	var route_index := -1
	for i in service.routes.size():
		var route: Dictionary = service.routes[i]
		for stop_value in (route["stations"] as Array):
			var stop: Dictionary = stop_value
			if String(stop["name"]) == wanted and route_index < 0:
				station_m = float(stop["m"])
				route_index = i
				line = String(route["line"])
	if route_index < 0:
		print("[train] no route for %s on line %s" % [wanted, line])
		quit(1)
		return
	var marker := Node3D.new()
	var centre: Vector2 = report.get("centre", Vector2.ZERO)
	marker.position = Vector3(centre.x, 0.0, centre.y)
	root.add_child(marker)
	var trains := preload("res://scripts/metro/metro_trains.gd").new()
	root.add_child(trains)
	trains.setup(view.metro, service, view.station_reports, marker)
	var route_data: Dictionary = service.routes[route_index]
	service.trains = [{"id": "shot", "route": route_index, "state": TrainService.State.DWELLING,
		"dir": 1, "d": station_m, "timer": float(route_data["dwell_s"]) * 0.5}]
	trains._process(0.0)
	print("[train] route %d (%s) station m %.1f, %d sets drawn, deck y %.2f" % [route_index, line, station_m,
		trains.get_child_count(), trains.segments.size()])
	for rail in trains.segments:
		if int(rail["route"]) == route_index:
			print("[train] segment %s..%s y %.2f" % [str(rail["from"]), str(rail["to"]), float(rail["y"])])
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46.0, -34.0, 0.0)
	sun.light_energy = 1.3
	root.add_child(sun)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_SKY
	world.environment.sky = Sky.new()
	world.environment.sky.sky_material = ProceduralSkyMaterial.new()
	world.environment.ambient_light_energy = 0.6
	root.add_child(world)
	var platforms: Array = report.get("platforms", [])
	var platform: Vector3 = platforms[0]
	for child in trains.get_children():
		if not child.has_method("pose"):
			continue
		print("[train] set %s has %d parts stock '%s' cars %d" % [child.name, child.get_child_count(),
			str(child.get("stock_name")), int(child.get("car_count"))])
		for part in child.get_children():
			var multi := part as MultiMeshInstance3D
			if multi != null:
				print("[train] part '%s' instance0 at %s" % [multi.name, str(multi.multimesh.get_instance_transform(0).origin.round())])
	print("[train] platform at %s centre %s" % [str(platform.round()), str(Vector3(centre.x, 0.0, centre.y))])

	var face := float(report.get("face_yaw", 0.0))
	var out_dir := Vector2(sin(face), cos(face))
	var along := Vector2(-out_dir.y, out_dir.x)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 74.0
	camera.far = 200.0
	camera.current = true
	# Stand at the open doorway and look in: the frame a passenger sees as he steps aboard.
	var boarding := trains.get_node_or_null("Boarding")
	if boarding != null and boarding.get_child_count() > 0:
		var floor_shape := boarding.get_child(0) as CollisionShape3D
		var door_at := floor_shape.global_transform.origin
		var track_toward: Vector2 = (report["platform_tracks"][0] as Dictionary)["toward_track"]
		var along_track: Vector2 = (report["platform_tracks"][0] as Dictionary)["points"][1] - \
			(report["platform_tracks"][0] as Dictionary)["points"][0]
		along_track = along_track.normalized()
		camera.look_at_from_position(Vector3(door_at.x - track_toward.x * 4.6 + along_track.x * 5.0, platform.y + 1.75,
			door_at.z - track_toward.y * 4.6 + along_track.y * 5.0), Vector3(door_at.x + track_toward.x * 0.6,
			platform.y + 1.45, door_at.z + track_toward.y * 0.6), Vector3.UP)
		print("[train] doorway at %s" % str(door_at.round()))
	else:
		camera.look_at_from_position(Vector3(platform.x - out_dir.x * 1.0 - along.x * 26.0, platform.y + 2.2,
			platform.z - out_dir.y * 1.0 - along.y * 26.0), Vector3(platform.x + out_dir.x * 2.2 + along.x * 8.0,
			platform.y + 1.2, platform.z + out_dir.y * 2.2 + along.y * 8.0), Vector3.UP)
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	print("[train] saved %s" % out)
	quit(0)
