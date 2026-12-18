extends SceneTree
## Matched street compositions from the seven profile districts used for the style check.
## The photos are actual CityView renders at a fixed seed, camera scale and light.
const DISTRICTS := ["ain_shams", "downtown", "el_marg", "heliopolis", "matariya", "nasr_city", "shubra"]
const SEED := 555000111
const FRAME_SIZE := Vector2i(1152, 648)

func _initialize() -> void:
	await process_frame
	root.size = FRAME_SIZE
	var args := OS.get_cmdline_user_args()
	var out := args[0] if not args.is_empty() else "/downloads/mashwar-districts"
	DirAccess.make_dir_recursive_absolute(out)
	var clock := GameClock.new()
	clock.set_minutes(620.0)
	var sky := SkyLight.new()
	root.add_child(sky)
	sky.setup(JSON.parse_string(FileAccess.get_file_as_string("res://data/time/sky.json")), clock)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	camera.fov = 65.0
	for id in DISTRICTS:
		var city := CityGenerator.generate(DistrictSpec.load_id(id), SEED)
		var view := CityView.new()
		root.add_child(view)
		view.build(city)
		var graph: CityGraph = city["graph"]
		var centre: Vector2 = city["size"] * 0.5
		var start := Vector2.ZERO
		var aim := Vector2.ZERO
		var rank := INF
		for edge in graph.edges:
			if int(edge["kind"]) != CityGraph.EdgeKind.ROAD:
				continue
			var a := graph.node_pos(int(edge["a"]))
			var b := graph.node_pos(int(edge["b"]))
			var dist := a.distance_to(b)
			if dist < 28.0:
				continue
			var mid := a.lerp(b, 0.5)
			var score := mid.distance_to(centre) - float(edge["width"]) * 2.0
			if score >= rank:
				continue
			rank = score
			start = a.lerp(b, 0.24)
			aim = b + (b - a).normalized().orthogonal() * 2.8
		for i in 36:
			view.streamer.update_for(start)
		view.signs.update_from(Vector3(start.x, 0.0, start.y), view.streamer.chunks)
		view.plates.update_from(Vector3(start.x, 0.0, start.y), view.streamer.chunks)
		camera.look_at_from_position(Vector3(start.x, 3.4, start.y), Vector3(aim.x, 2.05, aim.y))
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var code := root.get_texture().get_image().save_png("%s/%s.png" % [out, id])
		print("[district] %s: %s" % [id, error_string(code)])
		if code != OK:
			quit(1)
			return
		view.free()
	quit()
