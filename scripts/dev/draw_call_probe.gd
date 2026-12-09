extends SceneTree
## What the player's vehicle costs the frame: the real district, the real chase camera, the vehicle
## `VehicleSpec.make()` builds, and the draw calls the renderer reports for the frame it is in.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/draw_call_probe.gd \
##       -- [tuk_tuk|microbus|motorcycle] [district]
##
## Run it on a tree with the hero models wired and on one without, same scene and same camera, and
## the difference is what the models cost. The vehicle's own mesh count and triangles are printed
## beside the frame's totals so the two can be checked against each other.

const SETTLE_FRAMES := 40


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var vehicle_id: String = args[0] if args.size() > 0 else "tuk_tuk"
	var id: String = args[1] if args.size() > 1 else "ain_shams"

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
	# Averaged over ten frames: one frame can catch the renderer mid-sort and read low.
	var calls := 0
	var objects := 0
	var primitives := 0
	for frame in 10:
		await process_frame
		calls += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		objects += int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
		primitives += int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	calls /= 10
	objects /= 10
	primitives /= 10

	var meshes := 0
	var triangles := 0
	var stack: Array[Node] = [vehicle]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			meshes += 1
			var mesh: Mesh = (node as MeshInstance3D).mesh
			for s in mesh.get_surface_count():
				var arrays: Array = mesh.surface_get_arrays(s)
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				triangles += int(verts.size() / 3.0)
		for child in node.get_children():
			stack.append(child)

	var model := vehicle.get_node_or_null("Model")
	print("[draws] %s (%s) on a %.1f m street, camera %.1f m back %.1f m up fov %.0f: frame %d draw calls, %d objects, %d triangles; the vehicle itself %d meshes, %d triangles" % [
		vehicle_id, "hero model" if model != null else "placeholder boxes", best_width,
		boom_distance, boom_height, boom_fov, calls, objects, primitives, meshes, triangles])
	quit(0)
