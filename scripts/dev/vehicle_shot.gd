extends SceneTree
## The frame the player actually gets: the game's own vehicle - the class, the spec, the collision
## box and the model `vehicle.gd` builds - standing on a real district's widest street, seen from the
## chase camera at its own driving distance.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/vehicle_shot.gd \
##       -- /tmp/vehicle.png [tuk_tuk|microbus|motorcycle] [district]
##
## `drive_shot.gd` photographs a .glb on its own; this one photographs what `VehicleSpec.make()`
## returns, so a frame of it shows the model and the box together, in the frame loop, at the camera
## distance the spec asks for.

const SETTLE_FRAMES := 40


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/vehicle.png"
	var vehicle_id: String = args[1] if args.size() > 1 else "tuk_tuk"
	var id: String = args[2] if args.size() > 2 else "ain_shams"
	# Optional: the boom swung round the vehicle, so the same shot can be taken from the side or the
	# front quarter instead of straight behind. Degrees, 0 is behind.
	var boom_yaw: float = deg_to_rad(float(args[3])) if args.size() > 3 else 0.0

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

	var vehicle: Vehicle = VehicleSpec.make(vehicle_id)
	if vehicle == null:
		print("[vehicle] no vehicle called %s" % vehicle_id)
		quit(1)
		return
	vehicle.name = "Hero"
	vehicle.position = Vector3(here.x, Vehicle.ROAD_Y, here.y)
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
	var spec_data := VehicleSpec.load_one(vehicle_id)
	# Optional: the boom pulled in, for a frame of the model itself rather than the frame the player
	# drives in. Metres back and metres up, as a fifth and sixth argument.
	var boom_distance := float(args[4]) if args.size() > 4 else float(spec_data.get("camera_distance_m", ChaseCamera.DISTANCE))
	var boom_height := float(args[5]) if args.size() > 5 else float(spec_data.get("camera_height_m", ChaseCamera.HEIGHT))
	var boom_fov := float(spec_data.get("camera_fov_deg", 68.0))

	var camera := ChaseCamera.new()
	camera.fov = boom_fov
	root.add_child(camera)
	await process_frame
	camera.follow(vehicle)
	camera.set_physics_process(false)
	var boom: Vector3 = (vehicle.global_transform.basis.z * cos(boom_yaw) \
		+ vehicle.global_transform.basis.x * sin(boom_yaw)) * boom_distance
	camera.global_position = vehicle.global_position + boom + Vector3(0, boom_height, 0)
	camera.look_at(vehicle.global_position + Vector3(0, ChaseCamera.LOOK_HEIGHT, 0), Vector3.UP)
	camera.current = true

	for frame in 12:
		await process_frame
	var image := root.get_texture().get_image()
	image.save_png(out)
	var model := vehicle.get_node_or_null("Model")
	print("[vehicle] %s (%s) on a %.1f m street -> %s (%dx%d), camera %.1f m back %.1f m up fov %.0f from the spec" % [
		vehicle_id, "hero model" if model != null else "placeholder boxes", best_width, out,
		image.get_width(), image.get_height(), boom_distance, boom_height, boom_fov])
	quit(0)
