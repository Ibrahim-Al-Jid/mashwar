extends SceneTree
## The frame the player actually gets: a hero vehicle standing on a real district's widest street,
## seen from the chase camera at its own driving distance. 6.3.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/drive_shot.gd \
##       -- /tmp/drive.png res://assets/models/vehicles/hero/tuk_tuk.glb [district]
##
## Nothing here invents a camera. ChaseCamera's own DISTANCE, HEIGHT and LOOK_HEIGHT place the eye,
## so what the frame shows is what a player sees, at the distance the game keeps, on a street with
## the prop library standing in it. The vehicle is placed where the road is, facing along it.

const SETTLE_FRAMES := 40


## The vehicle's row in data/vehicle_specs.json, by the model's file name, which is its id.
func _vehicle_spec(id: String) -> Dictionary:
	var file := FileAccess.open("res://data/vehicle_specs.json", FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not (parsed is Dictionary) or not (parsed as Dictionary).has(id):
		return {}
	return (parsed as Dictionary)[id]


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/drive.png"
	var model_path: String = args[1] if args.size() > 1 else "res://assets/models/vehicles/hero/tuk_tuk.glb"
	var id: String = args[2] if args.size() > 2 else "ain_shams"

	var spec := DistrictSpec.load_id(id)
	var city := CityGenerator.generate(spec, 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var streamer: ChunkManager = view.streamer
	var size: Vector2 = city["size"]
	var here := Vector2(size.x * 0.5, size.y * 0.5)

	# The widest street near the middle of the district, and the direction it runs: the same street
	# the street-level shots use, so two frames of the same district are the same street.
	var graph: CityGraph = city["graph"]
	var best_width := 0.0
	var best_mid := here
	var best_dir := Vector2(0, 1)
	var centre := Vector2(size.x * 0.5, size.y * 0.5)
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
	here = best_mid
	var along := Vector3(best_dir.x, 0.0, best_dir.y)
	for frame in SETTLE_FRAMES:
		streamer.update_for(here)

	var model: PackedScene = load(model_path)
	var vehicle: Node3D = model.instantiate()
	vehicle.name = "Hero"
	vehicle.position = Vector3(here.x, 0.0, here.y)
	# The models are built facing -Z, so the yaw that points that axis along the street is this.
	vehicle.rotation.y = atan2(-along.x, -along.z)
	root.add_child(vehicle)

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

	# The boom is the vehicle's own, from data/vehicle_specs.json, mirroring the ChaseCamera patch
	# that reads camera_distance_m and camera_height_m. Until that patch lands the camera would pull
	# itself back to the built-in 7.2 m, so its own follow is switched off after the first placement.
	var spec_data := _vehicle_spec(model_path.get_file().get_basename())
	var boom_distance := float(spec_data.get("camera_distance_m", ChaseCamera.DISTANCE))
	var boom_height := float(spec_data.get("camera_height_m", ChaseCamera.HEIGHT))
	var boom_fov := float(spec_data.get("camera_fov_deg", 68.0))

	var camera := ChaseCamera.new()
	camera.fov = boom_fov
	root.add_child(camera)
	await process_frame
	camera.follow(vehicle)
	camera.set_physics_process(false)
	camera.global_position = vehicle.global_position + vehicle.global_transform.basis.z * boom_distance + Vector3(0, boom_height, 0)
	camera.look_at(vehicle.global_position + Vector3(0, ChaseCamera.LOOK_HEIGHT, 0), Vector3.UP)
	camera.current = true

	for frame in 12:
		await process_frame
	var image := root.get_texture().get_image()
	image.save_png(out)
	print("[drive] %s on a %.1f m street -> %s (%dx%d), camera %.1f m back %.1f m up fov %.0f from the spec" % [
		model_path.get_file(), best_width, out, image.get_width(), image.get_height(),
		boom_distance, boom_height, boom_fov])
	quit(0)
