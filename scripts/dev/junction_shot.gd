extends SceneTree
## A junction as the player sees it: the zebra on the corners, the stop bars outside them, the lane
## dashes down the arm and a bump on a calmed street. 3.8.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/junction_shot.gd \
##       -- /tmp/junction.png [district]

const SETTLE_FRAMES := 40


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/junction.png"
	var id: String = args[1] if args.size() > 1 else "ain_shams"

	var spec := DistrictSpec.load_id(id)
	var city := CityGenerator.generate(spec, 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var streamer: ChunkManager = view.streamer
	var size: Vector2 = city["size"]
	var centre := Vector2(size.x * 0.5, size.y * 0.5)
	var graph: CityGraph = city["graph"]
	# The junction with the widest arm that is also near the middle: the paint needs a carriageway
	# wide enough to read, and an 8 m back street is all pavement from above.
	var best := -1
	var best_arms := 0
	var best_distance := INF
	var widest_arm := 0.0
	for node in graph.nodes:
		var node_id := int(node["id"])
		var arms := graph.neighbours(node_id).size()
		if arms < 3:
			continue
		var widest := 0.0
		for other in graph.neighbours(node_id):
			var edge := graph.edge_between(node_id, int(other))
			if not edge.is_empty():
				widest = maxf(widest, float(edge["width"]))
		var distance := graph.node_pos(node_id).distance_to(centre)
		if widest > widest_arm or (is_equal_approx(widest, widest_arm) and distance < best_distance):
			best = node_id
			best_arms = arms
			best_distance = distance
			widest_arm = widest
	if best < 0:
		print("[junction] no junction in %s" % id)
		quit(1)
		return
	var here := graph.node_pos(best)
	for frame in SETTLE_FRAMES:
		streamer.update_for(here)

	# Stand on one arm looking at the junction, at the chase camera's height.
	var arm := Vector2.ZERO
	var widest := 0.0
	for other in graph.neighbours(best):
		var edge := graph.edge_between(best, int(other))
		if edge.is_empty():
			continue
		if float(edge["width"]) > widest:
			widest = float(edge["width"])
			arm = (graph.node_pos(int(other)) - here).normalized()
	var eye := here - arm * 26.0
	var camera := Camera3D.new()
	camera.fov = 60.0
	root.add_child(camera)
	# Above the roofline of the single-storey shops, looking down at the paint: a junction read from
	# the driver's eye is a wall of tarmac, and what this frame is for is the paint on it.
	camera.global_position = Vector3(eye.x, 13.0, eye.y)
	camera.look_at(Vector3(here.x, 0.0, here.y), Vector3.UP)
	camera.current = true

	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.look_at_from_position(Vector3(eye.x, 40.0, eye.y) - Vector3(arm.x, 0.0, arm.y) * 18.0,
		Vector3(here.x, 0.0, here.y), Vector3.UP)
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
	print("[junction] %d arms at %.0f, %.0f, widest arm %.0f m, %d crossings, %d bumps -> %s" % [
		best_arms, here.x, here.y, widest, int(view.road_counts["crossings"]),
		int(view.road_counts["speed_bumps"]), out])
	quit(0)
