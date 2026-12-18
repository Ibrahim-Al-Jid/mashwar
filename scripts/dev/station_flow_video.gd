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
	marker = Node3D.new()
	root.add_child(marker)
	view.streamer.target = marker
	view.lighting_focus = Vector2(platform.x, platform.z)
	view.has_lighting_focus = true
	for i in 30:
		view.streamer.update_for(Vector2(platform.x, platform.z))
	_lights()
	_build_service()
	camera = Camera3D.new()
	root.add_child(camera)
	camera.fov = 74.0
	camera.far = 480.0
	camera.near = 0.08
	camera.current = true
	keys = _keys()
	if mode == "stills":
		for t in [2.0, 8.0, 12.0, 20.0, 25.0, T_STOP + 1.0, T_DOORS + 1.5, T_STEP + 2.0, 44.0, T_NEXT + 2.0, T_OFF + 3.0]:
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
	if t >= T_SEATED and t < T_OFF:
		# Inside the carriage: the camera sits in the set and looks down the car.
		marker.position = Vector3(platform.x, platform.y, platform.z)
		trains._process(0.0)
		# The take rides in the carriage the trains node actually drew. A second computation of the
		# same frame is a thing that can drift from it, and did.
		# Straight from the set that is in the scene, posed this frame: a stored copy can lag a frame
		# behind and the camera then stands where the carriage was, not where it is.
		var frame := Transform3D.IDENTITY
		for child in trains.get_children():
			if child.has_method("car_frame") and child.get("car_count") != null:
				var points: PackedVector2Array = (report["platform_tracks"][0] as Dictionary)["points"]
				frame = (child as Node3D).call("car_frame", points,
					float((report["platform_tracks"][0] as Dictionary)["station_m"]), 1, 0.0, platform.y - 0.85, 0)
				break
		if OS.has_environment("MASHWAR_FLOW_DEBUG"):
			print("[flow] ride frame at %.0f s: %s" % [t, str(frame.origin.round())])
			print("[flow] camera will stand at %s" % str((frame * Vector3(0.55, 1.55, 1.2)).round()))
			for child in trains.get_children():
				if child.has_method("car_frame"):
					print("[flow] set %s global %s" % [child.name, str((child as Node3D).global_transform.origin.round())])
					for part in child.get_children():
						var mm2 := part as MultiMeshInstance3D
						if mm2 != null:
							print("[flow] %s global %s" % [mm2.name, str(mm2.global_transform.origin.round())])
			var space := camera.get_world_3d().direct_space_state
			for dir_local in [Vector3(0.0, 1.45, -6.0), Vector3(0.0, 1.45, 6.0)]:
				var from: Vector3 = frame * Vector3(0.55, 1.55, 1.2)
				var to: Vector3 = frame * dir_local
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + (to - from).normalized() * 8.0))
				print("[flow] ray %s: %s" % [str(dir_local), "nothing" if hit.is_empty() else str(hit["collider"])])
			for child in trains.get_children():
				for part in child.get_children():
					var mm := part as MultiMeshInstance3D
					if mm != null and mm.name in ["Cabs", "Interior"]:
						print("[flow] %s instance0 at %s visible %s surfaces %d" % [mm.name,
							str(mm.multimesh.get_instance_transform(0).origin.round()), str(mm.visible),
							mm.multimesh.mesh.get_surface_count() if mm.multimesh.mesh != null else -1])
		if OS.has_environment("MASHWAR_FLOW_OUTSIDE"):
			camera.look_at_from_position(frame * Vector3(0.0, 2.0, -16.0), frame * Vector3(0.0, 1.5, 0.0), Vector3.UP)
		else:
			var look_local := Vector3(0.0, 1.45, -6.0)
			if OS.has_environment("MASHWAR_FLOW_BACK"):
				look_local = Vector3(0.0, 1.45, 6.0)
			camera.look_at_from_position(frame * Vector3(0.55, 1.55, 1.2), frame * look_local, Vector3.UP)
		view.streamer.update_for(Vector2(camera.global_position.x, camera.global_position.z))
		marker.position = Vector3(camera.global_position.x, 0.0, camera.global_position.z)
		await process_frame
		return
	var key := _sample(keys, t)
	_place(key)
	trains._process(0.0)
	await process_frame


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
	keys.append({"t": 8.0, "pos": Vector3(door.x + out.x * 2.4, 1.8, door.y + out.y * 2.4),
		"look": Vector3(centre.x, 2.0, centre.y)})
	keys.append({"t": 10.0, "pos": Vector3(door.x - out.x * 1.5 - along.x * 2.0, 2.2,
		door.y - out.y * 1.5 - along.y * 2.0), "look": Vector3(centre.x - out.x * 1.5 + along.x * 6.0,
		1.7, centre.y - out.y * 1.5 + along.y * 6.0)})
	keys.append({"t": 13.0, "pos": Vector3(door.x - out.x * 4.0 - along.x * 1.0, 2.1,
		door.y - out.y * 4.0 - along.y * 1.0), "look": Vector3(centre.x - out.x * 2.0 + along.x * 8.0,
		1.5, centre.y - out.y * 2.0 + along.y * 8.0)})
	# Down the flight: the mouth of the well, then the foot of it.
	keys.append({"t": 16.0, "pos": Vector3(mouth.x, mouth.y + 1.6, mouth.z),
		"look": Vector3(bottom.x, bottom.y + 1.2, bottom.z)})
	keys.append({"t": 21.0, "pos": Vector3(mouth.x + (bottom.x - mouth.x) * 0.5, mouth.y + (bottom.y - mouth.y) * 0.5 + 1.6,
		mouth.z + (bottom.z - mouth.z) * 0.5), "look": Vector3(bottom.x, bottom.y + 1.2, bottom.z)})
	keys.append({"t": 24.0, "pos": Vector3(bottom.x, bottom.y + 1.6, bottom.z),
		"look": Vector3(pl.x + along.x * 18.0, platform.y + 1.5, pl.y + along.y * 18.0)})
	# Along the platform to the doorway, and holding there while the set comes in.
	keys.append({"t": 26.0, "pos": Vector3(lip.x - toward.x * 2.6 + along_axis.x * 3.0, platform.y + 1.65,
		lip.y - toward.y * 2.6 + along_axis.y * 3.0), "look": Vector3(lip.x + along_axis.x * 60.0,
		platform.y + 1.4, lip.y + along_axis.y * 60.0)})
	keys.append({"t": T_STOP, "pos": Vector3(lip.x - toward.x * 2.4 + along_axis.x * 4.0, platform.y + 1.6,
		lip.y - toward.y * 2.4 + along_axis.y * 4.0), "look": Vector3(lip.x + toward.x * 1.0 + along_axis.x * 6.0,
		platform.y + 1.3, lip.y + toward.y * 1.0 + along_axis.y * 6.0)})
	keys.append({"t": T_STEP, "pos": Vector3(lip.x - toward.x * 1.6 + along_axis.x * 4.0, platform.y + 1.6,
		lip.y - toward.y * 1.6 + along_axis.y * 4.0), "look": Vector3(lip.x + toward.x * 2.0 + along_axis.x * 4.0,
		platform.y + 1.4, lip.y + toward.y * 2.0 + along_axis.y * 4.0)})
	return keys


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
