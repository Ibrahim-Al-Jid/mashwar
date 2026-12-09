extends SceneTree
## A dressing prop standing on a real district's pavement, seen from the chase camera's own
## distance and height. 3.8.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/prop_shot.gd \
##       -- /tmp/prop.png res://assets/models/props/donkey_cart_01.glb [district] [kind]
##
## The camera is not invented: ChaseCamera's DISTANCE and HEIGHT place the eye and its LOOK_HEIGHT
## is what it looks at, so the frame is what a player sees walking past. The prop is put on the
## pavement of the widest street near the middle of the district, at the same offset the dressing
## rule uses, so the shot and the placement cannot disagree about where a piece stands.

const SETTLE_FRAMES := 40
const Dressing := preload("res://scripts/world/street_dressing.gd")


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/prop.png"
	var model_path: String = args[1] if args.size() > 1 else "res://assets/models/props/donkey_cart_01.glb"
	var id: String = args[2] if args.size() > 2 else "ain_shams"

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
	var across := Vector3(-best_dir.y, 0.0, best_dir.x)
	var parts := StreetSection.of(best_width)
	var kerb := StreetSection.sidewalk_offset(best_width)
	var offset := kerb + float(parts["sidewalk"]) * Dressing.SIDEWALK_FRACTION
	var at := Vector3(best_mid.x, 0.0, best_mid.y) + across * offset

	# An empty model path shoots the street as the world built it, which is what a facade's own
	# dressing needs: the awnings are placed by the buildings, not by this script.
	if not model_path.is_empty():
		var model: PackedScene = load(model_path)
		var prop: Node3D = model.instantiate()
		prop.position = at
		# Side-on to the street: the side of a cart, a bench or a sign is where its shape reads, and
		# a piece seen end-on is a box on legs whatever is modelled into it.
		prop.rotation.y = atan2(-along.x, -along.z)
		root.add_child(prop)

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
	# The chase camera's own boom, looking at the prop from where a player driving past would see it.
	# A player walking past on the carriageway side, at the chase camera's own height: the piece is
	# 4.5 m off and 3 m to the side, which is the distance at which dressing has to read.
	camera.global_position = at - along * 4.5 - across * 3.0 + Vector3(0.0, 1.9, 0.0)
	camera.look_at(at + Vector3(0.0, 0.7, 0.0), Vector3.UP)
	camera.current = true

	for frame in 12:
		await process_frame
	var image := root.get_texture().get_image()
	image.save_png(out)
	print("[prop] %s on a %.1f m street in %s -> %s (%dx%d), camera %.1f m back %.1f m up" % [
		model_path.get_file(), best_width, id, out, image.get_width(), image.get_height(),
		ChaseCamera.DISTANCE, ChaseCamera.HEIGHT])
	quit(0)
