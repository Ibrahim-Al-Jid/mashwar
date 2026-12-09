extends SceneTree
## An awning on a real frontage, seen from the road it faces. 3.8.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/awning_shot.gd \
##       -- /tmp/awning.png [district]
##
## prop_shot photographs a piece standing on a pavement; an awning does not stand, it hangs on a
## wall, and what is worth looking at is whether it reads as that shop's awning from the street. So
## this takes an awning the world actually placed, finds the street edge it faces, and puts the eye
## across that street at a person's height, looking at the awning.

const SETTLE_FRAMES := 40


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/awning.png"
	var id: String = args[1] if args.size() > 1 else "ain_shams"
	# How far back along the street to stand, in metres. The default is the width of the road the
	# awning faces, which frames one shopfront; a longer stand shows a run of them.
	var back := float(args[2]) if args.size() > 2 else 0.0

	var spec := DistrictSpec.load_id(id)
	var city := CityGenerator.generate(spec, 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var streamer: ChunkManager = view.streamer
	var size: Vector2 = city["size"]
	var centre := Vector2(size.x * 0.5, size.y * 0.5)
	for frame in SETTLE_FRAMES:
		streamer.update_for(centre)
	var graph: CityGraph = city["graph"]

	# Every awning in the built world, and the one that both faces its street and sits nearest the
	# middle of the ring. An awning whose wall faces away from the road is not the one to show.
	var found := 0
	var chosen := Transform3D.IDENTITY
	var chosen_edge := {}
	var chosen_gap := INF
	var chosen_facing := 0.0
	for value in streamer.chunks.values():
		var chunk := value as Chunk
		if chunk == null:
			continue
		for child in chunk.get_children():
			var multi := child as MultiMeshInstance3D
			if multi == null or multi.multimesh == null:
				continue
			if not String(child.name).begins_with("Prop_awning_"):
				continue
			for i in multi.multimesh.instance_count:
				found += 1
				var at := multi.multimesh.get_instance_transform(i)
				var flat := Vector2(at.origin.x, at.origin.z)
				var nearest := INF
				var edge: Dictionary = {}
				var closest := Vector2.ZERO
				for candidate in graph.edges:
					var a: Vector2 = graph.node_pos(int(candidate["a"]))
					var b: Vector2 = graph.node_pos(int(candidate["b"]))
					var span := b - a
					if span.length_squared() < 0.01:
						continue
					var t := clampf((flat - a).dot(span) / span.length_squared(), 0.0, 1.0)
					var point := a + span * t
					var gap := flat.distance_to(point)
					if gap < nearest:
						nearest = gap
						edge = candidate
						closest = point
				if edge.is_empty() or nearest > 12.0 or float(edge["width"]) < 8.0:
					continue
				var outward := Vector3(at.basis.z.x, 0.0, at.basis.z.z).normalized()
				var to_street := Vector3(closest.x - flat.x, 0.0, closest.y - flat.y).normalized()
				var facing := outward.dot(to_street)
				if facing < 0.7:
					continue
				var distance := flat.distance_to(centre)
				if distance < chosen_gap:
					chosen_gap = distance
					chosen = at
					chosen_edge = edge
					chosen_facing = facing
	if chosen_edge.is_empty():
		print("[awning] no awning in %s faces a street wide enough to stand across" % id)
		quit(1)
		return

	var a: Vector2 = graph.node_pos(int(chosen_edge["a"]))
	var b: Vector2 = graph.node_pos(int(chosen_edge["b"]))
	var width := float(chosen_edge["width"])
	var span := b - a
	var along2 := span.normalized()
	var here := Vector2(chosen.origin.x, chosen.origin.z)
	var t := clampf((here - a).dot(span) / span.length_squared(), 0.0, 1.0)
	var kerb_point := a + span * t
	# Across the road from the shopfront, a little along it so the run of awnings reads in depth,
	# at the height of a person on the pavement.
	var away := (kerb_point - here).normalized()
	var stand := 4.0 if back <= 0.0 else back
	var eye := kerb_point + away * (width * 0.5 - 0.9) - along2 * stand
	var camera := Camera3D.new()
	# Narrower than the chase camera's 68: the point of this frame is the awning on that wall, and
	# a wide lens makes a 2.4 m canopy a few pixels high at any distance a person stands at.
	camera.fov = 42.0
	root.add_child(camera)
	camera.global_position = Vector3(eye.x, 1.65, eye.y)
	camera.look_at(chosen.origin + Vector3(0.0, -0.1, 0.0), Vector3.UP)
	camera.current = true

	# The sun comes over the camera's shoulder, so the frontage in the frame is lit rather than in
	# the shadow of the block opposite it.
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.look_at_from_position(Vector3(eye.x, 22.0, eye.y) - Vector3(away.x, 0.0, away.y) * 12.0,
		chosen.origin, Vector3.UP)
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
	print("[awning] %d awnings in %s; showing one %.1f m off a %.0f m street at %.2f m up, facing %.2f, eye %.1f m out -> %s (%dx%d)" % [
		found, id, here.distance_to(kerb_point), width, chosen.origin.y, chosen_facing,
		Vector3(eye.x, 0.0, eye.y).distance_to(Vector3(here.x, 0.0, here.y)), out,
		image.get_width(), image.get_height()])
	quit(0)
