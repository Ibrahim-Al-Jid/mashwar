extends SceneTree
## Roof dressing as the player looks down on it: what a district's roofs actually carry, and
## whether the props stand inside each other.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 \
##       --script res://scripts/dev/roof_shot.gd -- /tmp/roof.png [district]

const SETTLE_FRAMES := 40


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/roof.png"
	var id: String = args[1] if args.size() > 1 else "downtown"
	var spec := DistrictSpec.load_id(id)
	var city := CityGenerator.generate(spec, 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var streamer: ChunkManager = view.streamer
	var size: Vector2 = city["size"]
	var here := Vector2(size.x * 0.5, size.y * 0.5)
	for frame in SETTLE_FRAMES:
		streamer.update_for(here)
	var reach := float(args[2]) if args.size() > 2 else 30.0
	var eye_h := float(args[3]) if args.size() > 3 else 34.0
	var aim_h := float(args[4]) if args.size() > 4 else 7.0
	var fov := float(args[5]) if args.size() > 5 else 55.0
	if args.size() > 6:
		here += Vector2(float(args[6]), float(args[7]))
	var camera := Camera3D.new()
	camera.fov = fov
	root.add_child(camera)
	if args.size() > 8 and String(args[8]) == "top":
		camera.look_at_from_position(Vector3(here.x, eye_h, here.y),
			Vector3(here.x, 0.0, here.y), Vector3(0.0, 0.0, -1.0))
	else:
		camera.global_position = Vector3(here.x - reach, eye_h, here.y - reach)
		camera.look_at(Vector3(here.x, aim_h, here.y), Vector3.UP)
	camera.current = true
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.look_at_from_position(Vector3(here.x - 60.0, 70.0, here.y - 60.0), Vector3(here.x, 0.0, here.y), Vector3.UP)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_SKY
	world.environment.sky = Sky.new()
	world.environment.sky.sky_material = ProceduralSkyMaterial.new()
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	world.environment.ambient_light_energy = 0.8
	root.add_child(world)
	for frame in 12:
		await process_frame
	var image := root.get_texture().get_image()
	image.save_png(out)
	print("[roof] %s eye %.0f m, %.0f m out, aim %.0f m, fov %.0f -> %s" % [id, eye_h, reach, aim_h, fov, out])
	quit(0)
