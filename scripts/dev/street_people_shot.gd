extends SceneTree
## The pavement as the game draws it now: the real street, the real rush, and the people
## `street_life.gd` puts on it, seen from a pedestrian's eye at a few metres.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/street_people_shot.gd \
##       -- /tmp/people.png [district] [wait]
##
## A third argument, `wait`, puts the people nearest the camera at a kerb waiting for the light,
## so the frame shows the idle clip standing among the walkers instead of a crowd all in stride.
##
## This is the frame the box pedestrian could not give: legs mid-stride, a body that turns with the
## walk, three shirts in the crowd. The counts printed beside it are the street's own, so the frame
## and the cost of it are the same measurement.

const SETTLE_FRAMES := 30
const RUSH_MINUTES := 480.0


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/people.png"
	var id: String = args[1] if args.size() > 1 else "ain_shams"
	var wait_count: int = int(args[2]) if args.size() > 2 else 0
	var back_off: float = float(args[3]) if args.size() > 3 else 4.5

	var spec := DistrictSpec.load_id(id)
	var city := CityGenerator.generate(spec, 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var graph: CityGraph = city["graph"]
	var size: Vector2 = city["size"]
	var here := Vector2(size.x * 0.5, size.y * 0.5)

	# A vehicle is only the ring centre the street spawns people around, so it stands out of frame.
	var vehicle: Vehicle = VehicleSpec.make("microbus")
	vehicle.position = Vector3(here.x, Vehicle.ROAD_Y, here.y)
	root.add_child(vehicle)
	var life := CityLife.new()
	root.add_child(life)
	if not life.setup(city, vehicle, id):
		print("[people] the city's day did not build")
		quit(1)
		return
	life.clock.set_minutes(RUSH_MINUTES)
	var street := life.street
	street.tick(0.0, life.clock.minutes)
	for i in 20:
		street.step(street.step_seconds)
		street.tick(0.0, life.clock.minutes)
	var streamer: ChunkManager = view.streamer

	# The camera goes where the people are: the busiest pavement within sight of the middle, at eye
	# height, looking along the way they walk.
	var best_at := here
	var best_heading := Vector2(0, 1)
	var best_near := -1
	for person in street.people:
		var near := 0
		for other in street.people:
			if person.pos.distance_to(other.pos) < 12.0:
				near += 1
		if near > best_near:
			best_near = near
			best_at = person.pos
			best_heading = person.heading

	# A fifth argument, `stall`, points the camera at the first stall instead of at the busiest
	# pavement: the frame is then the vendor, his cart and whoever is standing at it.
	if args.size() > 4 and String(args[4]) == "stall" and not street._vendors.is_empty():
		# Stand on the pavement beside the stall, not in the road looking across it: the camera goes
		# along the way people walk, so the frame is the cart, the vendor behind it and the customer
		# in front, with the shopfronts behind them instead of tarmac in the bottom half.
		var vendor: Dictionary = street._vendors[0]
		var vendor_pos: Vector2 = vendor["pos"]
		var vendor_heading: Vector2 = vendor["heading"]
		var along_pavement := Vector2(-vendor_heading.y, vendor_heading.x)
		best_at = vendor_pos + vendor_heading * 0.5
		best_heading = -along_pavement
		back_off = clampf(back_off, 2.6, 4.0)

	# Nearest the camera first, so the waiting bodies are the ones the frame is pointed at.
	if wait_count > 0:
		var by_distance: Array = []
		for person in street.people:
			by_distance.append([person.pos.distance_to(best_at), person])
		by_distance.sort_custom(func(a, b): return a[0] < b[0])
		for i in mini(wait_count, by_distance.size()):
			by_distance[i][1].cross_state = PedestrianAgent.Cross.WAITING
		street.tick(0.0, life.clock.minutes)

	# The chunks stream around the camera, not around the middle of the district: a frame of a
	# person standing on an unloaded block would say the wiring was wrong when it was the streamer.
	for frame in SETTLE_FRAMES:
		streamer.update_for(best_at)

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
	camera.fov = 64.0
	root.add_child(camera)
	var back := Vector3(-best_heading.x, 0.0, -best_heading.y)
	camera.global_position = Vector3(best_at.x, 1.6, best_at.y) + back * back_off
	camera.look_at(Vector3(best_at.x, 1.05, best_at.y), Vector3.UP)
	camera.current = true

	for frame in 20:
		await process_frame
	var image := root.get_texture().get_image()
	image.save_png(out)
	print("[people] %d people, %d cars, %d near the camera, street draws %d calls and %d triangles -> %s (%dx%d)" % [
		street.people_count(), street.car_count(), best_near, street.draw_calls(), street.triangles(),
		out, image.get_width(), image.get_height()])
	quit(0)
