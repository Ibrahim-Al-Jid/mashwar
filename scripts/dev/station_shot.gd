extends SceneTree
## Render one station from the street, so its name board and its front can be looked at rather
## than assumed.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/station_shot.gd \
##       -- downtown /downloads/station.png 0 14

const SETTLE_FRAMES := 40
const CAMERA_HEIGHT := 2.6


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var id := String(args[0]) if args.size() > 0 else "downtown"
	var out := String(args[1]) if args.size() > 1 else "/tmp/station.png"
	var index := int(args[2]) if args.size() > 2 else 0
	var standoff := float(args[3]) if args.size() > 3 else 14.0

	var spec := DistrictSpec.load_id(id)
	var city := CityGenerator.generate(spec, 555000111)
	var view := CityView.new()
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

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -38.0, 0.0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	root.add_child(sun)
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
	camera.global_position = sign + across * standoff + Vector3(0, CAMERA_HEIGHT - sign.y, 0)
	camera.look_at(sign, Vector3.UP)
	camera.current = true
	for frame in 8:
		await process_frame
	var image := root.get_texture().get_image()
	image.save_png(out)
	print("[shot] %s %s -> %s (%dx%d), layout %s, %d platforms" % [id, String(report["name"]), out,
		image.get_width(), image.get_height(), String(report["layout"]), (report["platforms"] as Array).size()])
	quit(0)
