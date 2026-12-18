extends SceneTree
## One still of the at-grade corridor between Ezbet El-Nakhl and Ain Shams, from above the line,
## looking along it: the two tracks, the masts and wire, the wall on each side and the road beyond
## each wall. Renders the real district; it does not stage anything.
##
##   xvfb-run -a godot --path . --script res://scripts/dev/corridor_shot.gd -- /downloads/corridor.png

func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/downloads/mashwar-corridor.png"
	root.size = Vector2i(1152, 648)
	var city := CityGenerator.generate(DistrictSpec.load_id("ain_shams"), 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var runs: Array = view.metro_corridor_runs
	if runs.is_empty():
		print("[corridor] no at-grade corridor was built")
		quit(1)
		return
	var graph: CityGraph = city["graph"]
	var metro: MetroAlignment = view.metro
	var a: Vector2 = (metro.station_named("Ezbet El-Nakhl")["pos"] as Vector2)
	var b: Vector2 = (metro.station_named("Ain Shams")["pos"] as Vector2)
	var mid := a.lerp(b, 0.5)
	for i in 40:
		view.streamer.update_for(mid)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46.0, -34.0, 0.0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	root.add_child(sun)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_SKY
	world.environment.sky = Sky.new()
	world.environment.sky.sky_material = ProceduralSkyMaterial.new()
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	world.environment.ambient_light_energy = 0.75
	root.add_child(world)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 62.0
	camera.far = 480.0
	var dir := a.direction_to(b)
	camera.look_at_from_position(Vector3(mid.x - dir.x * 60.0, 26.0, mid.y - dir.y * 60.0),
		Vector3(mid.x + dir.x * 40.0, 0.0, mid.y + dir.y * 40.0), Vector3.UP)
	camera.current = true
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var code := root.get_texture().get_image().save_png(out)
	print("[corridor] %d at-grade runs, %d lots cleared, %s" % [runs.size(), view.corridor_lots_removed, error_string(code)])
	print("[corridor] %s" % str(runs))
	quit(0 if code == OK else 1)
