extends SceneTree
## Render one station from the street, so its name board and its front can be looked at rather
## than assumed.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/station_shot.gd \
##       -- downtown /downloads/station.png 0 14

const SETTLE_FRAMES := 40
const CAMERA_HEIGHT := 1.7        # a pedestrian's eye, which is the height the sign has to work at


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var id := String(args[0]) if args.size() > 0 else "downtown"
	var out := String(args[1]) if args.size() > 1 else "/tmp/station.png"
	var index := int(args[2]) if args.size() > 2 else 0
	var standoff := float(args[3]) if args.size() > 3 else 12.0
	var eye := float(args[4]) if args.size() > 4 else CAMERA_HEIGHT
	var angle := float(args[5]) if args.size() > 5 else 0.0

	var live := args.has("live")
	var view: CityView
	if live:
		var game := (load("res://scenes/main.tscn") as PackedScene).instantiate()
		root.add_child(game)
		view = game.view
		game.life.clock.set_minutes(480.0)
		for frame in 34:
			await physics_frame
	else:
		var spec := DistrictSpec.load_id(id)
		var city := CityGenerator.generate(spec, 555000111)
		view = CityView.new()
		root.add_child(view)
		view.build(city)
	var streamer: ChunkManager = view.streamer
	var reports: Array = view.station_reports
	if reports.is_empty():
		print("[shot] %s has no station" % id)
		quit(1)
		return
	var report: Dictionary = reports[clampi(index, 0, reports.size() - 1)]
	var sign: Vector3 = report["sign_pos"]
	var face := float(report["face_yaw"])
	var across := Vector3(sin(face), 0.0, cos(face))
	var here := Vector2(sign.x, sign.z)
	for frame in SETTLE_FRAMES:
		streamer.update_for(here)

	# The sun stands on the street side of the sign and high, so the painted face is lit and can
	# be judged for what it is instead of read through a shadow.
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	root.add_child(sun)
	sun.global_position = sign + across * 40.0 + Vector3(0.0, 34.0, 0.0)
	sun.look_at(sign, Vector3.UP)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_SKY
	world.environment.sky = Sky.new()
	world.environment.sky.sky_material = ProceduralSkyMaterial.new()
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	world.environment.ambient_light_energy = 0.7
	root.add_child(world)

	var camera := Camera3D.new()
	camera.fov = 68.0
	root.add_child(camera)
	var frontage: Dictionary = report["frontage"]
	var road: Vector2 = frontage["road_centre"]
	var tangent: Vector2 = frontage["tangent"]
	if is_zero_approx(angle):
		camera.global_position = sign + across * standoff + Vector3(0, eye - sign.y, 0)
	else:
		var sample := road + tangent * angle
		camera.global_position = Vector3(sample.x, eye, sample.y)
	camera.look_at(sign, Vector3.UP)
	camera.current = true
	for frame in 8:
		await process_frame
	var image := root.get_texture().get_image()
	image.save_png(out)
	print("[shot] %s %s -> %s (%dx%d), layout %s, eye %.1f m at %.1f m, face %.1f by %.1f m" % [id,
		String(report["name"]), out, image.get_width(), image.get_height(), String(report["layout"]),
		eye, standoff, float(report.get("face_width", 0.0)), float(report.get("face_height", 0.0))])
	quit(0)
