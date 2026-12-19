extends SceneTree
## The way through a station, shot as one take with the walker's own feet: pavement, entrance,
## concourse, machine, gate, stair, platform, the open doorway, the ride, and the doors opening at
## the stop he bought the ticket for. The camera follows him; nothing is staged for it.
##
##   xvfb-run -a godot --path . --script res://scripts/dev/station_walk_take.gd -- /downloads/walk 640 360 12

const DISTRICT := "ain_shams"
const FROM := "Ain Shams"
const SEED := 555000111

var view: CityView
var report: Dictionary = {}
var walker: Walker
var access
var trains: Node3D
var service: TrainService
var camera: Camera3D
var prefix := "/downloads/walk"
var frames := 0
var every := 2
var capture := false


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	prefix = String(args[0]) if args.size() > 0 else prefix
	var width := int(args[1]) if args.size() > 1 else 640
	var height := int(args[2]) if args.size() > 2 else 360
	var fps := int(args[3]) if args.size() > 3 else 12
	root.size = Vector2i(width, height)
	every = maxi(1, int(round(60.0 / float(fps))))
	var city := CityGenerator.generate(DistrictSpec.load_id(DISTRICT), SEED)
	view = CityView.new()
	root.add_child(view)
	view.build(city)
	for r in view.station_reports:
		if String((r as Dictionary).get("name", "")) == FROM:
			report = r
	access = preload("res://scripts/metro/station_access.gd").new()
	access.setup(view.station_reports, view.ticket_offices)
	var tt := Timetable.new()
	tt.load_file()
	service = TrainService.new()
	service.setup(tt)
	trains = preload("res://scripts/metro/metro_trains.gd").new()
	root.add_child(trains)
	walker = Walker.new()
	root.add_child(walker)
	walker.setup(null, [])
	walker.state = Walker.State.ON_FOOT
	trains.setup(view.metro, service, view.station_reports, walker)
	service.reset(8.0 * 60.0)
	# The district's own light comes from the city's day, which this take does not build: the sun
	# and a sky are added here so the walk is lit the way the street is, and the station's own
	# fittings light its interior.
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46.0, -34.0, 0.0)
	sun.light_energy = 1.3
	root.add_child(sun)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_SKY
	world.environment.sky = Sky.new()
	world.environment.sky.sky_material = ProceduralSkyMaterial.new()
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.62, 0.64, 0.68)
	world.environment.ambient_light_energy = 1.0
	root.add_child(world)
	camera = Camera3D.new()
	camera.fov = 62.0
	camera.current = true
	root.add_child(camera)
	var door: Vector2 = report.get("door", Vector2.ZERO)
	var gap: Vector3 = report.get("gate_gap", Vector3.ZERO)
	var outward := (door - Vector2(gap.x, gap.z)).normalized()
	walker.global_position = Vector3(door.x + outward.x * 4.0, 0.6, door.y + outward.y * 4.0)
	walker._apply_mode()
	capture = true
	for i in 20:
		await _tick()
	# The walk in.
	await _walk(door, 420, 1.2)
	await _walk(door - outward * 1.5, 200, 1.0)
	# The machine and the ticket.
	var machine := {}
	for fitting_value in (report.get("fittings", []) as Array):
		if String((fitting_value as Dictionary).get("kind", "")) == "machine":
			machine = fitting_value
			break
	var stand: Vector2 = machine.get("stand_m", Vector2.ZERO)
	await _walk(stand, 600, 1.6)
	var opened: Dictionary = access.press(walker.global_position)
	var board: Array = opened.get("board", [])
	var destination := String((board[0] as Dictionary).get("name", "")) if board.size() > 0 else ""
	for i in 40:
		await _tick()
	access.sell(walker.global_position)
	for i in 20:
		await _tick()
	# The gate line.
	await _walk(Vector2(gap.x, gap.z), 600, 0.5)
	access.press(walker.global_position)
	await _walk(Vector2(gap.x, gap.z) - outward * 2.5, 400, 1.0)
	# The stair and the platform.
	var flight: Dictionary = report.get("flight_platform", {})
	var bottom: Vector3 = flight.get("bottom", (report.get("platforms", [Vector3.ZERO]) as Array)[0])
	var platform: Vector3 = (report.get("platforms", [Vector3.ZERO]) as Array)[0]
	var mouth: Vector3 = flight.get("mouth", bottom)
	await _walk(Vector2(mouth.x, mouth.z), 700, 1.0)
	await _walk(Vector2(bottom.x, bottom.z), 700, 1.4)
	await _walk(Vector2(platform.x, platform.z), 900, 2.0)
	# The set, the doors, the step in.
	var open_door := false
	for i in 8000:
		service.step(0.5)
		trains._process(0.0)
		if trains.find_child("Boarding", true, false) != null:
			open_door = true
			break
	if open_door:
		var door_at: Vector3 = trains._boarding_place.origin
		await _walk(Vector2(door_at.x, door_at.z), 600, 1.0)
		var carried := false
		for i in 800:
			service.step(0.5)
			trains._process(0.0)
			await _tick()
			if trains.riding:
				carried = true
				break
		if carried:
			for i in 6000:
				service.step(0.5)
				trains._process(0.0)
				await _tick()
				if not trains.riding:
					break
	print("[take] %d frames, ride %s, bought for %s" % [frames, str(open_door), destination])
	quit()


## One captured frame with the camera behind the walker's shoulder.
func _tick() -> void:
	await physics_frame
	var at := walker.global_position
	var side := Vector3(walker.facing().z, 0.0, -walker.facing().x)
	var back := -walker.facing() * 3.3 + side * 1.1 + Vector3(0.0, 2.3, 0.0)
	camera.look_at_from_position(at + back, at + Vector3(0.0, 0.9, 0.0), Vector3.UP)
	await process_frame
	if not capture or frames % every != 0:
		frames += 1
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s_%04d.png" % [prefix, frames / every])
	frames += 1


func _walk(target: Vector2, steps: int, stop_m: float) -> void:
	for i in steps:
		var here := Vector2(walker.global_position.x, walker.global_position.z)
		var to := target - here
		if to.length() <= stop_m:
			break
		walker.reference_yaw = atan2(to.x, to.y)
		walker.move_input = Vector2(0.0, -1.0)
		await _tick()
	walker.move_input = Vector2.ZERO
	for i in 4:
		await _tick()
