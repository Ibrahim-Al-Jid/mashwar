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
	world.environment.ambient_light_energy = 0.6
	root.add_child(world)
	var centre: Vector2 = report.get("centre", Vector2.ZERO)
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
	root.get_texture().get_image().save_png("/downloads/station-hall.png")
	var platforms: Array = report.get("platforms", [])
	if not platforms.is_empty():
		var platform: Vector3 = platforms[0]
		camera.look_at_from_position(Vector3(platform.x + out.x * 2.0 - along.x * 9.0, platform.y + 1.7,
			platform.z + out.y * 2.0 - along.y * 9.0), Vector3(platform.x + along.x * 20.0, platform.y + 1.5,
			platform.z + along.y * 20.0), Vector3.UP)
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/downloads/station-platform.png")
	print("[interior] saved")
	quit(0)
