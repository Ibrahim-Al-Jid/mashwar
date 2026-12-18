extends SceneTree
## The station sequence from the pavement: the hall, the machines along its back wall and the gate
## line across it, seen from outside the station at head height.
##
##   xvfb-run -a godot --path . --script res://scripts/dev/hall_shot.gd -- /downloads/hall.png

func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/downloads/mashwar-hall.png"
	root.size = Vector2i(1152, 648)
	var city := CityGenerator.generate(DistrictSpec.load_id("ain_shams"), 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var runs: Array = view.metro_corridor_runs
	if runs.is_empty():
		print("[hall] no corridor to photograph")
		quit(1)
		return
	var run: Dictionary = runs[0]
	var a: Vector2 = run["a"]
	var b: Vector2 = run["b"]
	var dir := a.direction_to(b)
	var across := Vector2(dir.y, -dir.x)
	var here := a
	for i in 30:
		view.streamer.update_for(here)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -30.0, 0.0)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	root.add_child(sun)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_SKY
	world.environment.sky = Sky.new()
	world.environment.sky.sky_material = ProceduralSkyMaterial.new()
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	world.environment.ambient_light_energy = 0.85
	root.add_child(world)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 62.0
	camera.far = 480.0
	# Stand on the street side of the corridor, at eye height, looking into the hall.
	var eye := here - across * 14.0 + dir * 4.0
	camera.look_at_from_position(Vector3(eye.x, 2.8, eye.y),
		Vector3(here.x - across.x * 5.0, 2.2, here.y - across.y * 5.0), Vector3.UP)
	camera.current = true
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var code := root.get_texture().get_image().save_png(out)
	print("[hall] %s" % error_string(code))
	quit(0 if code == OK else 1)
