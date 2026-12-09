extends SceneTree
## What the frame costs at the busiest place the game has today: the street beside a station
## entrance at the morning rush, the street full of cars and people, the player's vehicle in it.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/station_draw_probe.gd \
##       -- [tuk_tuk|microbus|motorcycle] [district]
##
## Run it on a tree with the hero models wired and on one without: same district, same street, same
## camera, and the difference is what the models cost where the budget is tightest. The car and
## people counts are printed with the draw calls, because a rush that did not fill is a quiet street
## measured under a rush's name.
##
## The station crowd itself is not in this scene: `StationCrowdView` is built by its test and by
## nothing in the game yet. When it is wired it adds the two MultiMeshes the 4.10 record measured,
## 10 draw calls at 200 people.

const SETTLE_FRAMES := 40
## 08:00, the morning rush in data/time/density.json.
const RUSH_MINUTES := 480.0


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var vehicle_id: String = args[0] if args.size() > 0 else "microbus"
	var id: String = args[1] if args.size() > 1 else "ain_shams"

	var spec := DistrictSpec.load_id(id)
	var city := CityGenerator.generate(spec, 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)

	# The street the station stands on: the nearest edge wide enough to carry a vehicle, taken at
	# its midpoint so the frame looks along a street rather than into a block.
	var graph: CityGraph = city["graph"]
	var station_pos: Vector2 = graph.node_pos(int(city["station"]["node"]))
	var best := 1e9
	var here := station_pos
	var along := Vector2(0, 1)
	for edge in graph.edges:
		if float(edge["width"]) < 7.0:
			continue
		var a: Vector2 = graph.node_pos(int(edge["a"]))
		var b: Vector2 = graph.node_pos(int(edge["b"]))
		var mid := (a + b) * 0.5
		var d := mid.distance_to(station_pos)
		if d < best:
			best = d
			here = mid
			along = (b - a).normalized()

	var vehicle: Vehicle = VehicleSpec.make(vehicle_id)
	if vehicle == null:
		print("[station-draws] no vehicle called %s" % vehicle_id)
		quit(1)
		return
	vehicle.name = "Hero"
	vehicle.position = Vector3(here.x, Vehicle.ROAD_Y, here.y)
	vehicle.rotation.y = atan2(-along.x, -along.y)
	root.add_child(vehicle)

	var life := CityLife.new()
	root.add_child(life)
	if not life.setup(city, vehicle, id):
		print("[station-draws] the city's day did not build")
		quit(1)
		return
	life.clock.set_minutes(RUSH_MINUTES)
	var street := life.street
	street.tick(0.0, life.clock.minutes)
	for i in 10:
		street.step(street.step_seconds)
	street.tick(0.0, life.clock.minutes)

	for frame in SETTLE_FRAMES:
		await process_frame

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

	var model := vehicle.get_node_or_null("Model")
	print("[station-draws] %s (%s) beside the station at %.0f minutes, %d cars and %d people in the street, %.1f m from the entrance: frame %d draw calls, %d objects, %d triangles" % [
		vehicle_id, "hero model" if model != null else "placeholder boxes", life.clock.minutes,
		street.car_count(), street.people_count(), best, calls, objects, primitives])
	quit(0)
