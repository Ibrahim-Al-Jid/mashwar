extends SceneTree
## A still of a station's interior as the game draws it: the concourse looking at the gate line, and
## the platform looking along it. No lights added here - the station's own fittings do the work.
##
##   xvfb-run -a godot --path . --script res://scripts/dev/station_interior_shot.gd -- downtown "Sadat"

func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var district := String(args[0]) if args.size() > 0 else "downtown"
	var station_name := String(args[1]) if args.size() > 1 else "Sadat"
	root.size = Vector2i(960, 540)
	var city := CityGenerator.generate(DistrictSpec.load_id(district), 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var report := {}
	for r in view.station_reports:
		if String((r as Dictionary).get("name", "")) == station_name:
			report = r
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46.0, -34.0, 0.0)
	sun.light_energy = 1.3
	root.add_child(sun)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_SKY
	world.environment.sky = Sky.new()
	world.environment.sky.sky_material = ProceduralSkyMaterial.new()
	world.environment.ambient_light_energy = 1.1
	root.add_child(world)
	var centre: Vector2 = report.get("centre", Vector2.ZERO)
	view.relight_for(centre)
	var face := float(report.get("face_yaw", 0.0))
	var out := Vector2(sin(face), cos(face))
	var along := Vector2(-out.y, out.x)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 74.0
	camera.far = 200.0
	camera.current = true
	for i in 20:
		view.streamer.update_for(centre)
	var gate: Vector3 = report.get("gate_pos", Vector3(centre.x, 0.0, centre.y))
	camera.look_at_from_position(Vector3(gate.x + out.x * 7.0 - along.x * 3.0, gate.y + 1.7, gate.z + out.y * 7.0 - along.y * 3.0),
		Vector3(gate.x, gate.y, gate.z), Vector3.UP)
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	# What is above the camera: every metro box near it, with its height, so the dark surface is named.
	var above := 0
	for box_value in view.metro_boxes:
		var box: Dictionary = box_value
		var at: Vector3 = box["pos"]
		if at.y < 2.6 or Vector2(at.x - camera.global_position.x, at.z - camera.global_position.z).length() > 14.0:
			continue
		above += 1
		if above <= 12:
			print("[above] y %.2f at %.1f %.1f size %s colour %s interior %s" % [at.y, at.x, at.z,
				str(box["size"]), str(box["colour"]), str(box.get("interior", false))])
	print("[above] %d boxes over the camera" % above)
	var hall_image := root.get_texture().get_image()
	hall_image.save_png("/downloads/station-hall.png")
	for probe_at in [Vector2i(480, 40), Vector2i(480, 140), Vector2i(120, 60), Vector2i(480, 300)]:
		print("[pixel] %s = %s" % [str(probe_at), str(hall_image.get_pixelv(probe_at))])
	# What is actually up there: three rays from the camera into the black band, named.
	var space := camera.get_world_3d().direct_space_state
	for tilt in [8.0, 20.0, 40.0]:
		var dir := -camera.global_transform.basis.z
		dir = dir.rotated(camera.global_transform.basis.x.normalized(), deg_to_rad(tilt))
		var q := PhysicsRayQueryParameters3D.create(camera.global_position, camera.global_position + dir * 60.0)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			print("[band] tilt %.0f: nothing (sky)" % tilt)
		else:
			var col: Variant = hit["collider"]
			print("[band] tilt %.0f: %s at %s" % [tilt, str((col as Node).get_path()) if col is Node else str(col),
				str(hit["position"])])
	var platforms: Array = report.get("platforms", [])
	if not platforms.is_empty():
		var platform: Vector3 = platforms[0]
		camera.look_at_from_position(Vector3(platform.x + out.x * 0.4 - along.x * 12.0, platform.y + 1.7,
			platform.z + out.y * 0.4 - along.y * 12.0), Vector3(platform.x + along.x * 26.0 - out.x * 0.5,
			platform.y + 1.6, platform.z + along.y * 26.0 - out.y * 0.5), Vector3.UP)
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/downloads/station-platform.png")
		var near := 0
		for node in view.find_children("*", "OmniLight3D", true, false):
			var light := node as OmniLight3D
			var gap := Vector2(light.global_position.x - platform.x, light.global_position.z - platform.z).length()
			if gap < 14.0:
				near += 1
				if near <= 8:
					print("[lamp] %s energy %.1f range %.1f at %s gap %.1f" % [light.name, light.light_energy,
						light.omni_range, str(light.global_position.round()), gap])
		print("[lamp] %d lamps within 14 m of the platform centre, platform at %s" % [near, str(platform.round())])
	print("[interior] saved")
	quit(0)
