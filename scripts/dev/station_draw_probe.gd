extends SceneTree
## What the frame costs at the busiest place the game has today: the street beside a station
## entrance at the morning rush, the street full of cars and people, the player's vehicle in it.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/station_draw_probe.gd \
##       -- [tuk_tuk|microbus|motorcycle] [district] [out.png]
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

	var model := vehicle.get_node_or_null("Model")
	var tag := "%s (%s) beside the station at %.0f minutes, %d cars and %d people in the street, %.1f m from the entrance" % [
		vehicle_id, "hero model" if model != null else "placeholder boxes", life.clock.minutes,
		street.car_count(), street.people_count(), best]

	var without := await _measure(12)
	print("[station-draws] %s: frame %d draw calls, %d objects, %d triangles" % [
		tag, without["calls"], without["objects"], without["primitives"]])

	# The crowd is in this scene and in no other: StationCrowdView has no call site in the game, so
	# the busiest frame the game could have cannot be seen in a session until it has one. Measuring
	# it here is the closest honest thing to that frame.
	var density := DensityCurve.new()
	var timetable := Timetable.new()
	var service := TrainService.new()
	var crowd := StationCrowd.new()
	var stations: Array = []
	for station in view.metro.stations:
		var p: Vector2 = station["pos"]
		var lines: Array = station["lines"]
		stations.append({
			"name": String(station["name"]),
			"line": String(lines[0]) if not lines.is_empty() else "",
			"street": p,
			"gate": p + Vector2(4.0, 0.0),
			"platform": p + Vector2(10.0, 0.0),
		})
	var ready: bool = density.load_file() and timetable.load_file() and service.setup(timetable)
	var views: Array = []
	if ready and crowd.setup(stations, density, service, timetable):
		for i in 60:
			crowd.step(1.0, life.clock.minutes)
		for station in stations:
			var crowd_view := StationCrowdView.new()
			if crowd_view.setup(crowd, String(station["name"])):
				root.add_child(crowd_view)
				crowd_view.refresh()
				views.append(crowd_view)
	if views.is_empty():
		print("[station-draws] the crowd did not build, so there is no crowd-included figure")
		quit(0)
	var shown := 0
	var crowd_calls := 0
	for crowd_view in views:
		shown += int(crowd_view.visible_people())
		crowd_calls += int(crowd_view.draw_calls())
	var with_crowd := await _measure(12)
	# Optional third argument: save the frame the numbers came from, so a cost figure and a picture
	# of the street it was measured in travel together.
	if args.size() > 2:
		var image := root.get_texture().get_image()
		image.save_png(args[2])
	print("[station-draws] %s, %d crowd views at %d stations drawing %d people in %d calls: frame %d draw calls, %d objects, %d triangles" % [
		tag, views.size(), stations.size(), shown, crowd_calls,
		with_crowd["calls"], with_crowd["objects"], with_crowd["primitives"]])
	quit(0)


## The renderer's own counters over ten frames, averaged: one frame can catch it mid-sort.
func _measure(settle_frames: int) -> Dictionary:
	for frame in settle_frames:
		await process_frame
	var calls := 0
	var objects := 0
	var primitives := 0
	for frame in 10:
		await process_frame
		calls += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		objects += int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
		primitives += int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	return {"calls": calls / 10, "objects": objects / 10, "primitives": primitives / 10}
