extends SceneTree
## The baked walk poses in the real street: a crowd drawn from eight MultiMeshes, which is what
## replacing the box pedestrian would look like and what it would cost.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/character_pose_shot.gd \
##       -- /tmp/poses.png [district]
##
## Eight poses, 24 people, so each pose carries three of them at three phases of the walk: the crowd
## walks because its members are at different points of the cycle, which is all a street of
## pedestrians needs to read as moving.

const POSES := 8
const SHIRTS := 3
const SETTLE_FRAMES := 40


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/poses.png"
	var id: String = args[1] if args.size() > 1 else "ain_shams"
	# How many people to put in the street. The rush is 200, so the same scene at 24 and at 200
	# measures what the crowd itself costs rather than what the street it stands in costs.
	var people: int = int(args[2]) if args.size() > 2 else 24
	# "tint" paints each instance a different colour, which answers the question the wiring turns on:
	# whether a MultiMesh instance colour multiplies the colours baked into the mesh, or replaces them.
	var tint: bool = args.size() > 3 and args[3] == "tint"

	var spec := DistrictSpec.load_id(id)
	var city := CityGenerator.generate(spec, 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var streamer: ChunkManager = view.streamer
	var size: Vector2 = city["size"]
	var centre := Vector2(size.x * 0.5, size.y * 0.5)
	var graph: CityGraph = city["graph"]
	var best_width := 0.0
	var best_mid := centre
	var best_dir := Vector2(0, 1)
	for edge in graph.edges:
		var width := float(edge["width"])
		if width < best_width:
			continue
		var a: Vector2 = graph.node_pos(int(edge["a"]))
		var b: Vector2 = graph.node_pos(int(edge["b"]))
		var mid := (a + b) * 0.5
		if mid.distance_to(centre) > maxf(size.x, size.y) * 0.45:
			continue
		best_width = width
		best_mid = mid
		best_dir = (b - a).normalized()
	for frame in SETTLE_FRAMES:
		streamer.update_for(best_mid)

	var along := Vector3(best_dir.x, 0.0, best_dir.y)
	var across := Vector3(-along.z, 0.0, along.x)
	var pavement: Vector3 = Vector3(best_mid.x, 0.0, best_mid.y) + across * (best_width * 0.5 + 1.0)
	var facing := atan2(-along.x, -along.z)
	var basis := Basis(Vector3.UP, facing)

	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.9
	var draw_calls := 0
	for slot_mesh in POSES * SHIRTS:
		var shirt: int = slot_mesh / POSES
		var p: int = slot_mesh % POSES
		var mesh: Mesh = load("res://assets/models/characters/walk_pose_%d_%02d.res" % [shirt, p])
		if mesh == null:
			print("[poses] pose %d missing" % p)
			quit(1)
			return
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = mesh
		var per_pose: int = int(ceil(float(people) / float(POSES * SHIRTS)))
		multimesh.instance_count = per_pose
		multimesh.use_colors = tint
		for i in per_pose:
			var slot := p * per_pose + i
			if slot >= people:
				multimesh.set_instance_transform(i, Transform3D(Basis(), Vector3(0, -50.0, 0)))
				continue
			var row := slot % 6
			var line := slot / 6
			var at: Vector3 = pavement + along * (float(row) - 2.5) * 1.15 + across * float(line) * 1.05
			multimesh.set_instance_transform(i, Transform3D(basis, at))
			if tint:
				multimesh.set_instance_color(i, [Color(1, 1, 1), Color(1.0, 0.35, 0.3), Color(0.4, 1.0, 0.4)][i % 3])
		var instance := MultiMeshInstance3D.new()
		instance.name = "WalkShirt%dPose%02d" % [shirt, p]
		instance.multimesh = multimesh
		instance.material_override = material
		root.add_child(instance)
		draw_calls += 1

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
	camera.fov = 62.0
	root.add_child(camera)
	camera.global_position = pavement + along * 5.0 + Vector3(0.0, 1.7, 0.0) + across * 2.2
	camera.look_at(pavement + Vector3(0.0, 0.95, 0.0), Vector3.UP)
	camera.current = true

	for frame in 30:
		await process_frame
	var image := root.get_texture().get_image()
	image.save_png(out)
	print("[poses] %d people in %d crowd draw calls -> %s (%dx%d); the frame draws %d calls and %d triangles" % [
		people, draw_calls, out, image.get_width(), image.get_height(),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))])
	quit(0)
