extends SceneTree
## Platform direction boards, from the platform a rider stands on. 3.8.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/board_shot.gd \
##       -- <out.png> [district] [count]
##
## Writes <out>_<n>.png, one frame per board, square on and from the platform side.

func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/board.png"
	var id: String = args[1] if args.size() > 1 else "downtown"
	var count: int = int(args[2]) if args.size() > 2 else 4
	var spec := DistrictSpec.load_id(id)
	var city := CityGenerator.generate(spec, 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	view.streamer.build_all_full()

	var boards: Array = []
	for value in view.station_reports:
		var report: Dictionary = value
		for board_value in (report.get("platform_boards", []) as Array):
			var board: Dictionary = board_value
			board["station"] = String(report.get("name", ""))
			boards.append(board)
	if boards.is_empty():
		print("[board] no boards in %s" % id)
		quit(1)
		return
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_SKY
	world.environment.sky = Sky.new()
	world.environment.sky.sky_material = ProceduralSkyMaterial.new()
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	world.environment.ambient_light_energy = 1.1
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	var shots: Array = []
	for i in mini(count, boards.size()):
		var board: Dictionary = boards[i]
		var at: Vector3 = board["pos"]
		var yaw := float(board["yaw"])
		var face := Vector3(sin(yaw), 0.0, cos(yaw))
		sun.look_at_from_position(at + face * 7.0 + Vector3(0.0, 14.0, 0.0), at, Vector3.UP)
		# A rider's view: standing on the platform, a little to one side of the board, looking up
		# at it. The board hangs over the platform's track side, so there is no room to stand square
		# on to it, and the view a passenger actually gets is this one.
		var along := Vector3(-face.z, 0.0, face.x)
		var camera := Camera3D.new()
		root.add_child(camera)
		camera.fov = 70.0
		camera.global_position = at + face * 1.7 + along * 3.2 + Vector3(0.0, -1.2, 0.0)
		camera.look_at(at, Vector3.UP)
		shots.append({"camera": camera, "out": out.replace(".png", "_%d.png" % i),
			"note": "%s %s %.2f m" % [String(board["station"]), String(board["line"]), float(board["width"])]})
	(shots[0]["camera"] as Camera3D).current = true
	for frame in 10:
		await process_frame
	for entry in shots:
		(entry["camera"] as Camera3D).current = true
		for frame in 3:
			await process_frame
		root.get_texture().get_image().save_png(String(entry["out"]))
		print("[board] %s -> %s" % [String(entry["note"]), String(entry["out"])])
	quit(0)
