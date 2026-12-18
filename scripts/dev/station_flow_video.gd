extends SceneTree
## The whole passenger flow in one continuous take: the street, the station door, the hall, the gate
## line, the stair down, the platform, the set arriving, the doors, boarding, the ride, and off at
## the next station.
##
##   xvfb-run -a godot --path . --script res://scripts/dev/station_flow_video.gd -- stills
##   xvfb-run -a godot --path . --script res://scripts/dev/station_flow_video.gd -- video 640 360 12 [first last]

const DISTRICT := "downtown"
const STATION := "Sadat"
const SEED := 555000111
const Visual = preload("res://scripts/metro/metro_train_visual.gd")
const Trains = preload("res://scripts/metro/metro_trains.gd")

var view: CityView
var report: Dictionary = {}
var camera: Camera3D
var marker: Node3D
var trains: Node3D
var service: TrainService
var route_index := -1
var station_m := 0.0
var next_m := 0.0
var next_name := ""
var lip := Vector2.ZERO
var toward := Vector2.ZERO
var along_axis := Vector2.ZERO
var platform := Vector3.ZERO
var keys: Array = []
var keys_after: Array = []

# The take, in seconds.
const T_ARRIVE := 27.0
const T_STOP := 33.0
const T_DOORS := 34.0
const T_STEP := 37.0
const T_SEATED := 40.0
const T_DEPART := 46.0
const T_NEXT := 58.0
const T_OFF := 61.0
const END_T := 66.0
## Where the take cuts. The ride itself is left out of the recording: the doors shut on him at the
## platform he boarded at, and the take picks him up again as the doors open at the next station.
## The take cuts from the ride to the next station while the set is still in the tunnel: once it
## is running, the carriage he is in is a dark box with nothing outside the windows.
const CUT_T := 52.0
## Where the take cuts from the head of the well to the platform below it.
const CUT_STAIR := 20.0


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var mode := String(args[0]) if args.size() > 0 else "stills"
	var width := int(args[1]) if args.size() > 1 else 640
	var height := int(args[2]) if args.size() > 2 else 360
	var fps := int(args[3]) if args.size() > 3 else 12
	root.size = Vector2i(width, height)
	var city := CityGenerator.generate(DistrictSpec.load_id(DISTRICT), SEED)
	view = CityView.new()
	root.add_child(view)
	view.build(city)
	if not _pick_station():
		print("[flow] no station %s here" % STATION)
		quit(1)
		return
	if OS.has_environment("MASHWAR_FLOW_DEBUG"):
		print("[flow] station %s lip %s platform %s along %s toward %s" % [STATION, str(lip.round()), str(platform.round()), str(along_axis), str(toward)])
		print("[flow] door " + str((report.get("door", Vector2.ZERO) as Vector2).round()) + " gate gap " + str((report.get("gate_gap", Vector3.ZERO) as Vector3).round()) + " flight " + str(report.get("flight_platform", {}).get("mouth", Vector3.ZERO).round()) + " open " + str(report.get("well_open_m", -1.0)) + " steps " + str(report.get("steps", 0)))
		var tr: Dictionary = report["platform_tracks"][0]
		print("[flow] track %s points %s station_m %.1f y %.2f" % [str(tr["name"]), str(tr["points"]), float(tr["station_m"]), float(tr["y"])])
	marker = Node3D.new()
	root.add_child(marker)
	view.streamer.target = marker
	view.lighting_focus = Vector2(platform.x, platform.z)
	view.has_lighting_focus = true
	for i in 30:
		view.streamer.update_for(Vector2(platform.x, platform.z))
	_lights()
	_build_service()
	_pick_next()
	camera = Camera3D.new()
	root.add_child(camera)
	camera.fov = 74.0
	camera.far = 480.0
	camera.near = 0.08
	camera.current = true
	keys = _keys()
	if mode == "stills":
		for t in [2.0, 8.0, 12.0, 16.0, 18.0, 20.0, 22.0, 25.0, 40.0, 48.0, 52.0, 56.0, T_STOP + 1.0, T_DOORS + 1.5, T_STEP + 2.0, 44.0, T_NEXT + 2.0, T_OFF + 3.0]:
			await _frame(float(t))
			await RenderingServer.frame_post_draw
			if OS.has_environment("MASHWAR_FLOW_DEBUG"):
				print("[flow] camera at %s looking %s at %.0f s" % [str(camera.global_position.round()),
					str((-camera.global_transform.basis.z).round()), t])
			var path := "/downloads/flow-%02d.png" % int(t)
			root.get_texture().get_image().save_png(path)
			print("[flow] %s at %.0f s" % [path, t])
		quit(0)
		return
	var frames := int(END_T * float(fps))
	var first := int(args[4]) if args.size() > 4 else 0
	var last := int(args[5]) if args.size() > 5 else frames
	DirAccess.make_dir_recursive_absolute("/downloads/flowframes")
	for index in range(first, last):
		await _frame(float(index) / float(fps))
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/downloads/flowframes/frame_%04d.png" % index)
		if index % 60 == 0:
			print("[flow] frame %d of %d" % [index, frames])
	quit(0)


var next_platform := Vector3.ZERO
var next_lip := Vector2.ZERO
var next_toward := Vector2.ZERO
var next_along := Vector2.ZERO


## The station the ride arrives at: its platform, its lip and the way onto its train.
func _pick_next() -> void:
	for r in view.station_reports:
		var rep: Dictionary = r
		if String(rep.get("name", "")) != next_name:
			continue
		var platforms: Array = rep.get("platforms", [])
		var tracks: Array = rep.get("platform_tracks", [])
		if platforms.is_empty() or tracks.is_empty():
			continue
		next_platform = platforms[0]
		next_lip = (tracks[0] as Dictionary)["lip"]
		next_toward = (tracks[0] as Dictionary)["toward_track"]
		var rail: PackedVector2Array = (tracks[0] as Dictionary)["points"]
		next_along = (rail[1] - rail[0]).normalized()
		return


func _drive_next(t: float) -> void:
	var train: Dictionary = service.trains[0]
	train["state"] = TrainService.State.DWELLING
	train["d"] = next_m
	train["timer"] = maxf(END_T - t, 1.0)


func _pick_station() -> bool:
	for r in view.station_reports:
		var rep: Dictionary = r
		if String(rep.get("name", "")) != STATION:
			continue
		report = rep
		var platforms: Array = rep.get("platforms", [])
		if platforms.is_empty():
			return false
		platform = platforms[0]
		var tracks: Array = rep.get("platform_tracks", [])
		if tracks.is_empty():
			return false
		lip = (tracks[0] as Dictionary)["lip"]
		toward = (tracks[0] as Dictionary)["toward_track"]
		var rail: PackedVector2Array = (tracks[0] as Dictionary)["points"]
		along_axis = (rail[1] - rail[0]).normalized()
		return true
	return false


func _lights() -> void:
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_SKY
	world.environment.sky = Sky.new()
	world.environment.sky.sky_material = ProceduralSkyMaterial.new()
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	world.environment.ambient_light_energy = 1.0
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46.0, -34.0, 0.0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	root.add_child(sun)


func _build_service() -> void:
	var tt := Timetable.new()
	tt.load_file("res://data/time/metro_service.json")
	service = TrainService.new()
	service.setup(tt)
	for i in service.routes.size():
		var stops: Array = (service.routes[i] as Dictionary)["stations"]
		for j in stops.size():
			if route_index < 0 and String((stops[j] as Dictionary)["name"]) == STATION:
				route_index = i
				station_m = float((stops[j] as Dictionary)["m"])
				for k in range(j + 1, stops.size()):
					var ahead: Dictionary = stops[k]
					for r in view.station_reports:
						if String((r as Dictionary).get("name", "")) == String(ahead["name"]):
							next_m = float(ahead["m"])
							next_name = String(ahead["name"])
							break
					if next_m > 0.0:
						break
	service.trains = [{"id": "flow", "route": route_index, "state": TrainService.State.RUNNING,
		"dir": 1, "d": station_m - 400.0, "timer": 0.0}]
	trains = Trains.new()
	root.add_child(trains)
	trains.setup(view.metro, service, view.station_reports, marker)


## What the set is doing at this moment of the take.
func _drive(t: float) -> void:
	var train: Dictionary = service.trains[0]
	if t < T_ARRIVE:
		train["state"] = TrainService.State.RUNNING
		train["d"] = station_m - lerpf(400.0, 140.0, clampf(t / T_ARRIVE, 0.0, 1.0))
	elif t < T_STOP:
		# The last stretch into the platform at a metro's speed.
		train["state"] = TrainService.State.RUNNING
		train["d"] = station_m - lerpf(140.0, 0.0, clampf((t - T_ARRIVE) / (T_STOP - T_ARRIVE), 0.0, 1.0))
	elif t < T_DEPART:
		train["state"] = TrainService.State.DWELLING
		train["d"] = station_m
		train["timer"] = maxf(T_DEPART - t, 0.0) + 1.0
	elif t < T_NEXT:
		train["state"] = TrainService.State.RUNNING
		train["d"] = station_m + (next_m - station_m) * clampf((t - T_DEPART) / (T_NEXT - T_DEPART), 0.0, 1.0)
	else:
		train["state"] = TrainService.State.DWELLING
		train["d"] = next_m
		train["timer"] = maxf(END_T - t, 0.5)


## The camera for one moment: on the platform it follows the walk, and during the ride it is fixed
## inside the carriage, so the world moves past the passenger instead of the passenger moving.
func _frame(t: float) -> void:
	_drive(t)
	if t >= T_SEATED and t < CUT_T:
		# The ride: the camera travels inside the carriage with him, so the tunnel and the next
		# station come past the window instead of the passenger moving through a still world.
		_drive(t)
		trains._process(0.0)
		var car := _car_node()
		if OS.has_environment("MASHWAR_FLOW_DEBUG"):
			print("[flow] ride at %.0f s car %s" % [t, "none" if car == null else str(car.global_position.round())])
			for vid in trains._views.keys():
				var vw = trains._views[vid]
				print("[flow]   set %s cars %d at %s" % [str(vid), vw.car_count, str(vw.ride_car.global_position.round()) if vw.ride_car != null else "?"])
			print("[flow]   riding %s ride_id %s" % [str(trains.riding), str(trains._ride_id)])
			print("[flow]   platform car frame %s" % str(_platform_car_frame().origin.round()))
			var vv = trains._views.get(str(service.trains[0]["id"]))
			if vv != null:
				for nm in ["Cabs", "Interior", "SlidingDoors"]:
					var node = vv.get_node_or_null(nm)
					if node != null:
						print("[flow]   %s visible %s aabb %s" % [nm, node.visible, str(node.multimesh.custom_aabb)])
				print("[flow]   view xf %s interior mesh %s" % [str(vv.global_transform.origin.round()), str(vv._interior.mesh != null)])
				print("[flow]   cab0 %s ride_car %s interior0 %s" % [str(vv._cab_bodies.get_instance_transform(0).origin.round()),
					str(vv.ride_car.transform.origin.round()), str(vv._interior.get_instance_transform(0).origin.round())])
		if car != null:
			var xf := car.global_transform
			# The car's origin sits on the rails and its floor is 0.85 m up, so his eye is 1.55 m
			# above the origin. He rides in the carriage he walked into, in the aisle, and walks
			# forward down it as the train runs so the take arrives at the doors with him.
			var ride := clampf((t - T_SEATED) / maxf(CUT_T - T_SEATED, 1.0), 0.0, 1.0)
			# Off the near wall and across the car, so the window band runs away down the carriage and
			# the gangway at the end is what the eye is carried to.
			# The ride stays inside the carriage he is in: looking past its end wall shows the next
			# car, which has no interior built, and that reads as a black hole at the end of the car.
			var eye := xf * Vector3(0.0, 2.30, lerpf(4.0, -3.0, ride))
			var look := xf * Vector3(0.0, 2.04, lerpf(-12.0, -11.0, ride))
			if OS.has_environment("MASHWAR_RIDE_ABOVE"):
				eye = xf * Vector3(0.0, 2.0, 26.0)
				look = xf * Vector3(0.0, 1.5, 0.0)
			if OS.has_environment("MASHWAR_RIDE_SIDE"):
				eye = xf * Vector3(16.0, 5.0, 0.0)
				look = xf * Vector3(0.0, 2.0, 0.0)
			camera.look_at_from_position(eye, look, Vector3.UP)
			view.streamer.update_for(Vector2(eye.x, eye.z))
			marker.position = Vector3(eye.x, 0.0, eye.z)
			await process_frame
			return
	if t >= CUT_T:
		# The arrival at the next station, with the doors open and him stepping out.
		marker.position = Vector3(next_platform.x, next_platform.y, next_platform.z)
		_drive_next(t)
		trains._process(0.0)
		var k := clampf((t - CUT_T) / maxf(END_T - CUT_T, 1.0), 0.0, 1.0)
		# Stand on the platform, at the passenger's own lateral position so the camera is never
		# outside the station wall or under the train: he has just stepped off and is standing on it.
		var pp := marker.position
		var at := Vector2(pp.x, pp.z) + next_along * (3.5 + 2.0 * k)
		var look := Vector2(pp.x, pp.z) + next_along * 0.5
		camera.look_at_from_position(Vector3(at.x, next_platform.y + 1.65, at.y),
			Vector3(look.x, next_platform.y + 1.1, look.y), Vector3.UP)
		view.streamer.update_for(at)
		marker.position = Vector3(at.x, 0.0, at.y)
		await process_frame
		return
	var key := _sample(keys_after if t >= CUT_STAIR else keys, t)
	_place(key)
	trains._process(0.0)
	await process_frame


## The carriage the passenger rides in: a real node the set publishes in its lead car.
func _car_node() -> Node3D:
	var id := str(service.trains[0]["id"])
	var view = trains._views.get(id)
	if view != null and view.ride_car != null:
		return view.ride_car
	return null


func _platform_car_frame() -> Transform3D:
	if OS.has_environment("MASHWAR_FLOW_DEBUG"):
		var tk: Dictionary = report["platform_tracks"][0]
		var pts: PackedVector2Array = tk["points"]
		print("[flow] platform track %s -> %s station_m %.1f y %.2f" % [str(pts[0].round()), str(pts[1].round()),
			float(tk["station_m"]), float(tk["y"])])
	for child in trains.get_children():
		if child.has_method("car_frame") and child.get("car_count") != null:
			var points: PackedVector2Array = (report["platform_tracks"][0] as Dictionary)["points"]
			return (child as Node3D).call("car_frame", points, float((report["platform_tracks"][0] as Dictionary)["station_m"]),
				1, 0.0, platform.y - 0.85, 0)
	return Transform3D.IDENTITY


func _keys() -> Array:
	var centre: Vector2 = report["centre"]
	var door: Vector2 = report["door"]
	var face := float(report["face_yaw"])
	var out := Vector2(sin(face), cos(face))
	var along := Vector2(-out.y, out.x)
	var pl := Vector2(platform.x, platform.z)
	var flight: Dictionary = report.get("flight_platform", {})
	var mouth: Vector3 = flight.get("mouth", Vector3(centre.x, 0.65, centre.y))
	var bottom: Vector3 = flight.get("bottom", Vector3(pl.x, platform.y, pl.y))
	var keys: Array = []
	keys.append({"t": 0.0, "pos": Vector3(door.x + out.x * 22.0 + along.x * 14.0, 1.7,
		door.y + out.y * 22.0 + along.y * 14.0), "look": Vector3(door.x + out.x * 4.0, 2.6, door.y + out.y * 4.0)})
	keys.append({"t": 5.0, "pos": Vector3(door.x + out.x * 10.0 + along.x * 4.0, 1.7,
		door.y + out.y * 10.0 + along.y * 4.0), "look": Vector3(door.x, 2.4, door.y)})
	# Through the door and across the concourse, at eye height and looking where he is going: the
	# gate line is something he walks through, not something the camera looks down on.
	var gap: Vector3 = report.get("gate_gap", Vector3(centre.x, 0.65, centre.y))
	var eye_y := gap.y + 1.35
	keys.append({"t": 8.0, "pos": Vector3(door.x + out.x * 1.2, eye_y, door.y + out.y * 1.2),
		"look": Vector3(centre.x - out.x * 4.0, eye_y - 0.1, centre.y - out.y * 4.0)})
	keys.append({"t": 10.0, "pos": Vector3(door.x - out.x * 3.0, eye_y, door.y - out.y * 3.0),
		"look": Vector3(gap.x, eye_y - 0.15, gap.z)})
	keys.append({"t": 13.0, "pos": Vector3(gap.x + out.x * 2.6, eye_y, gap.z + out.y * 2.6),
		"look": Vector3(gap.x - out.x * 6.0, eye_y - 0.15, gap.z - out.y * 6.0)})
	keys.append({"t": 14.0, "pos": Vector3(gap.x - out.x * 2.4, eye_y, gap.z - out.y * 2.4),
		"look": Vector3(mouth.x, mouth.y + 1.2, mouth.z)})
	# The head of the well: the camera stands at the mouth of the flight and looks down it. The shaft
	# is only as wide as the stair, so it is not a place to ride a camera through; the steps going
	# down and the platform beyond them are what carries the beat.
	var stair_eye := 1.35
	var stair_head: Vector3 = Vector3(mouth.x, mouth.y + stair_eye, mouth.z)
	keys.append({"t": 16.0, "pos": stair_head,
		"look": Vector3(bottom.x, bottom.y + 0.9, bottom.z)})
	keys.append({"t": CUT_STAIR - 0.5, "pos": stair_head + Vector3(0.0, -0.06, 0.0),
		"look": Vector3(bottom.x, bottom.y + 0.85, bottom.z)})
	# Along the platform to the doorway, and holding there while the set comes in.
	keys.append({"t": 26.0, "pos": Vector3(lip.x - toward.x * 2.6 + along_axis.x * 9.0, platform.y + 1.65,
		lip.y - toward.y * 2.6 + along_axis.y * 9.0), "look": Vector3(lip.x + along_axis.x * 60.0,
		platform.y + 1.4, lip.y + along_axis.y * 60.0)})
	keys.append({"t": T_STOP, "pos": Vector3(lip.x - toward.x * 5.0 + along_axis.x * 10.0, platform.y + 1.7,
		lip.y - toward.y * 5.0 + along_axis.y * 10.0), "look": Vector3(lip.x - toward.x * 1.0 + along_axis.x * 22.0,
		platform.y + 1.5, lip.y - toward.y * 1.0 + along_axis.y * 22.0)})
	keys.append({"t": T_STEP, "pos": Vector3(lip.x - toward.x * 3.2 + along_axis.x * 6.0, platform.y + 1.7,
		lip.y - toward.y * 3.2 + along_axis.y * 6.0), "look": Vector3(lip.x + toward.x * 0.4 + along_axis.x * 10.0,
		platform.y + 1.4, lip.y + toward.y * 0.4 + along_axis.y * 10.0)})
	var before: Array = []
	var after: Array = []
	for k in keys:
		if float(k["t"]) >= CUT_STAIR:
			after.append(k)
		else:
			before.append(k)
	keys_after = after
	return before


func _sample(keys: Array, t: float) -> Dictionary:
	for i in range(1, keys.size()):
		var a: Dictionary = keys[i - 1]
		var b: Dictionary = keys[i]
		if t <= float(b["t"]):
			var k := clampf((t - float(a["t"])) / maxf(float(b["t"]) - float(a["t"]), 0.001), 0.0, 1.0)
			var eased := k * k * (3.0 - 2.0 * k)
			return {"pos": (a["pos"] as Vector3).lerp(b["pos"], eased), "look": (a["look"] as Vector3).lerp(b["look"], eased)}
	return keys[keys.size() - 1]


func _place(key: Dictionary) -> void:
	var pos: Vector3 = key["pos"]
	var look: Vector3 = key["look"]
	if pos.distance_to(look) < 0.2:
		look = pos + Vector3(0.0, 0.0, -1.0)
	camera.look_at_from_position(pos, look, Vector3.UP)
	view.streamer.update_for(Vector2(pos.x, pos.z))
	marker.position = Vector3(pos.x, 0.0, pos.z)
