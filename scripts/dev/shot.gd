extends SceneTree
## Render one frame of a district at street level and save it as a PNG, so the dressing can be
## looked at rather than assumed.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/shot.gd \
##       -- ain_shams /downloads/ain_shams.png 0.5 0.5
## The arguments are: district id, output path, and the point in the district as fractions of its
## size. The camera stands in the street looking at the nearest shopfront it can find.

const SETTLE_FRAMES := 40
const CAMERA_HEIGHT := 2.2
const STANDOFF := 17.0


func _initialize() -> void:
	# The tree is not running yet while _initialize is first entered, so nodes added before the
	# first frame are outside it and have no world transform. One frame first.
	await process_frame
	var args := OS.get_cmdline_user_args()
	var id := String(args[0]) if args.size() > 0 else "ain_shams"
	var out := String(args[1]) if args.size() > 1 else "/tmp/shot.png"
	var fx := float(args[2]) if args.size() > 2 else 0.5
	var fy := float(args[3]) if args.size() > 3 else 0.5
	var standoff := float(args[4]) if args.size() > 4 else STANDOFF

	var spec := DistrictSpec.load_id(id)
	var city := CityGenerator.generate(spec, 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var streamer: ChunkManager = view.streamer
	var size: Vector2 = city["size"]
	var here := Vector2(size.x * fx, size.y * fy)
	for frame in SETTLE_FRAMES:
		streamer.update_for(here)

	var eye := Vector3(here.x, CAMERA_HEIGHT, here.y)
	var target := eye + Vector3(0, 0, -6)
	var best := INF
	for value in streamer.chunks.values():
		var chunk := value as Chunk
		if chunk == null or chunk.level != Chunk.LEVEL_FULL:
			continue
		for entry_value in chunk.signs():
			var entry: Dictionary = entry_value
			var anchor: Transform3D = entry["anchor"]
			var point: Vector3 = chunk.transform * anchor.origin
			var distance := Vector2(point.x - here.x, point.z - here.y).length()
			if distance < best:
				best = distance
				target = point
	# The game scene carries its own light and sky; this script has to bring its own or the
	# geometry renders black and the shot proves nothing.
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
	camera.fov = 70.0
	root.add_child(camera)
	var back := Vector3(target.x - here.x, 0.0, target.z - here.y)
	back = back.normalized() if back.length() > 0.01 else Vector3(0, 0, 1)
	camera.global_position = Vector3(target.x, CAMERA_HEIGHT, target.z) - back * standoff
	camera.look_at(Vector3(target.x, 3.0, target.z), Vector3.UP)
	camera.current = true
	view.signs.update_from(camera.global_position, streamer.chunks)

	for frame in 8:
		await process_frame
	var image := root.get_texture().get_image()
	image.save_png(out)
	print("[shot] %s -> %s (%dx%d), %d names showing, nearest frontage %.1f m" % [id, out, image.get_width(), image.get_height(), view.signs.visible_count, best])
	quit(0)
