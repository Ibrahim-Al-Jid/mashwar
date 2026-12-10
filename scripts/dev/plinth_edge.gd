extends SceneTree
## The frame 3.11 is measured on, and the numbers that come off it: the plinth's top edge along a
## pavement wall, seen at eye height, rendered at scale and traced column by column.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 2560x1440 \
##       --script res://scripts/dev/plinth_edge.gd -- /tmp/plinth.png [district] [along|square]
##
## `along` stands the camera on the pavement beside the wall looking along the band; `square` puts
## it out in the street looking at the band face on. Both print the same trace: for every column,
## the row where the top edge of the band sits, and how far the tone jumps from one column to the
## next at that row. A staircase shows up as a column whose edge row is one or two rows off its
## neighbour with a tone step beside it; a clean line shows the same edge row across the run.

const SETTLE_FRAMES := 30


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/plinth.png"
	var id: String = args[1] if args.size() > 1 else "ain_shams"
	var mode: String = args[2] if args.size() > 2 else "along"

	var spec := DistrictSpec.load_id(id)
	var city := CityGenerator.generate(spec, 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var graph: CityGraph = city["graph"]
	var size: Vector2 = city["size"]
	var centre := Vector2(size.x * 0.5, size.y * 0.5)

	# The widest street near the middle: the one whose wall a player walks past most often.
	var best_edge: Dictionary = {}
	var best_width := 0.0
	for edge in graph.edges:
		var a: Vector2 = graph.nodes[int(edge["a"])]["pos"]
		var b: Vector2 = graph.nodes[int(edge["b"])]["pos"]
		var mid := (a + b) * 0.5
		var width := float(edge["width"])
		if mid.distance_to(centre) > 260.0 or width < 7.0:
			continue
		if width > best_width:
			best_width = width
			best_edge = edge
	if best_edge.is_empty():
		print("[plinth] no street wide enough near the middle")
		quit(1)
		return
	var a: Vector2 = graph.nodes[int(best_edge["a"])]["pos"]
	var b: Vector2 = graph.nodes[int(best_edge["b"])]["pos"]
	var along := (b - a).normalized()
	var normal := Vector2(-along.y, along.x)
	var mid := (a + b) * 0.5
	var half := best_width * 0.5
	# The road is `half` either side of the centre line; the pavement starts at the kerb and the
	# wall is a couple of metres past it. The camera goes on the pavement, not in the road.
	# The side of the street whose wall the sun reaches: a band in shadow has no hairline to measure,
	# and the sun in this frame comes from the -x side, so the pavement is taken on -normal.
	var side := -1.0
	var kerb := mid + normal * side * (half + 1.4)

	for frame in SETTLE_FRAMES:
		view.streamer.update_for(kerb)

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
	camera.fov = 60.0
	root.add_child(camera)
	if mode == "square":
		# Out in the road looking at the band face on, the widest corridor that fits a camera.
		var face := kerb - normal * side * 6.0
		camera.global_position = Vector3(face.x, 1.7, face.y)
		camera.look_at(Vector3(kerb.x, 1.1, kerb.y), Vector3.UP)
	else:
		# On the pavement beside the wall, looking along the band: the view the box names. The aim
		# point leans into the wall so the band runs down the frame instead of out of it.
		var at := kerb + normal * side * 0.5
		var aim := at + along * 9.0 + normal * side * 0.9
		camera.global_position = Vector3(at.x, 1.7, at.y)
		camera.look_at(Vector3(aim.x, 1.15, aim.y), Vector3.UP)
	camera.current = true

	for frame in 20:
		await process_frame
	var image := root.get_texture().get_image()
	image.save_png(out)
	print("[plinth] %s, %s view, %dx%d -> %s" % [id, mode, image.get_width(), image.get_height(), out])
	_trace(image)


## The top edge of the band, column by column: the row of strongest vertical tone change inside the
## band's search window, and the tone either side of it.
func _trace(image: Image) -> void:
	var w := image.get_width()
	var h := image.get_height()
	# The band sits low in a pavement frame, and its signature is a bright wall above a near-black
	# hairline below: hairline_tint is 0.08 of the wall's own colour, so the drop is large and the
	# tone under it is dark. A window, a shadow or a car fails one of the two.
	var top := int(h * 0.45)
	var bottom := int(h * 0.95)
	var edge_row := PackedInt32Array()
	var edge_col := PackedInt32Array()
	var steps := PackedFloat32Array()
	var previous_row := -1
	var previous_tone := -1.0
	for x in range(int(w * 0.20), int(w * 0.80)):
		var best_drop := 0.0
		var best_row := -1
		var tone_above := 0.0
		var tone_below := 0.0
		for y in range(top, bottom - 1):
			var here := _luma(image.get_pixel(x, y))
			var below := _luma(image.get_pixel(x, y + 1))
			var drop := here - below
			# Bright above, near-black below, and the lowest such edge in the window: the hairline.
			if drop > 0.12 and below < 0.30 and y > best_row:
				best_drop = drop
				best_row = y
				tone_above = here
				tone_below = below
		if best_row < 0:
			continue
		if previous_row >= 0:
			edge_row.append(best_row - previous_row)
			edge_col.append(x)
			steps.append(absf(tone_above - previous_tone))
		previous_row = best_row
		previous_tone = tone_below
	if edge_row.is_empty():
		print("[plinth] no edge found in the window")
		return
	var flat := 0
	var worst_step := 0.0
	for i in edge_row.size():
		if edge_row[i] == 0:
			flat += 1
		worst_step = maxf(worst_step, steps[i])
	var steps_8 := worst_step * 255.0
	print("[plinth] %d columns traced, %d keep the same edge row as their neighbour, worst tone step between neighbours %.1f of 255" % [
		edge_row.size(), flat, steps_8])


func _luma(colour: Color) -> float:
	return colour.r * 0.2126 + colour.g * 0.7152 + colour.b * 0.0722
