extends Node3D
## Projects timetable sets onto the visible local segments. If a district does not carry a
## complete segment, it has no visible set yet; it does not invent a carriage on a random road.
const Visual = preload("res://scripts/metro/metro_train_visual.gd")
const Stock = preload("res://scripts/metro/metro_stock.gd")
const MAX_VISIBLE := 6
var service: TrainService
var segments: Array = []
## Station name to the height of its platform floor, so a set underground is drawn in the room it
## belongs to instead of on the street above it.
var platform_heights: Dictionary = {}
## Where the player is. A district holds more sets than it can draw, and the one that matters is
## the set standing at the platform the player is on.
var focus: Node3D = null
## The rails beside every platform, from the station's own report: the set a passenger watches
## arrive comes out of the tunnel and stops at the lip he is standing on.
var platform_tracks: Array = []
var _station_m: Dictionary = {}
## Which carriage of the set the passenger boards, and therefore the one he rides in. Set where the
## doorway is built, so the car drawn around him and the car he walked into are the same car.
var _ride_car_index := 0
## The open doorway at the platform, as something a passenger can walk through. It exists only
## while the doors are open; when they close, anyone standing inside it is aboard.
var _boarding: StaticBody3D = null
var _boarding_key := ""
var aboard: Node3D = null
## The ride. A passenger inside a moving set is pinned to the carriage he stepped into, so the world
## moves past him and the carriage is always the one drawn around him.
var riding := false
var _ride_id := ""
var _ride_local := Vector3.ZERO
var _ride_pose: Dictionary = {}
## Where the carriage he is riding in stood on the last frame. His feet belong on its floor.
var ride_frame := Transform3D.IDENTITY
## The frame of the leading carriage of each set drawn on the last frame, for anything that has to
## sit inside a carriage (the camera, in a recorded take).
var last_frames := {}
var _boarding_volume := BoxShape3D.new()
var _boarding_place := Transform3D.IDENTITY
const DOOR_WALK_M := 1.5
const CAR_HALF_W_M := 1.435
const CAR_FLOOR_DEPTH_M := 2.6
var _views := {}
const NEAR_PLATFORM_M := 140.0


func setup(alignment: MetroAlignment, timetable_service: TrainService, reports: Array = [],
		focus_node: Node3D = null) -> void:
	service = timetable_service
	focus = focus_node
	for report_value in reports:
		var report: Dictionary = report_value
		var platforms: Array = report.get("platforms", [])
		if platforms.is_empty():
			continue
		platform_heights[String(report.get("name", ""))] = (platforms[0] as Vector3).y
		for track_value in (report.get("platform_tracks", []) as Array):
			platform_tracks.append(track_value)
	if alignment == null or service == null:
		return
	# Every stretch of every line carries its sets, the tunnels included: a set running underground
	# is out of sight from the street, which is what a tunnel is, but it is on the line and it comes
	# out of the tunnel at the far end of it. Skipping the underground here left the tunnelled core
	# of all three lines with no train in it at all.
	for route_index in service.routes.size():
		var route_row: Dictionary = service.routes[route_index]
		for stop_value in (route_row["stations"] as Array):
			var stop: Dictionary = stop_value
			_station_m["%d|%s" % [route_index, String(stop["name"])]] = float(stop["m"])
	for segment in alignment.segments:
		var points: PackedVector2Array = Visual.display_path(segment["points"])
		for route_index in service.routes.size():
			var route: Dictionary = service.routes[route_index]
			if route["line"] != segment["line"]:
				continue
			var stops: Array = route["stations"]
			for i in range(1, stops.size()):
				if stops[i - 1]["name"] != segment["from"] or stops[i]["name"] != segment["to"]:
					continue
				segments.append({"route":route_index, "points":points, "length":Visual.path_length(points),
					"from":stops[i - 1]["m"], "to":stops[i]["m"],
					"y":deck_y(segment["depth"], str(stops[i]["name"]), str(stops[i - 1]["name"]))})


func _process(_delta: float) -> void:
	if service == null:
		return
	if _carry():
		return
	if _pose_at_platform():
		return
	if segments.is_empty():
		return
	var shown := {}
	for rail in _ordered():
		for train in service.trains:
			var id := str(train["id"])
			var state := int(train["state"])
			var d := float(train["d"])
			if shown.has(id) or shown.size() >= MAX_VISIBLE or int(train["route"]) != int(rail["route"]):
				continue
			if state not in [TrainService.State.RUNNING, TrainService.State.DWELLING]:
				continue
			if d < float(rail["from"]) - 0.01 or d > float(rail["to"]) + 0.01:
				continue
			if not _views.has(id):
				var route: Dictionary = service.routes[rail["route"]]
				var fleet: Array = route["stock"]
				if fleet.is_empty():
					continue
				var view := Visual.new()
				view.name = "Set_%s" % id
				add_child(view)
				view.setup(str(fleet[posmod(int(id.hash()), fleet.size())]), int(route["cars"]))
				_views[id] = view
			var dir := int(train["dir"])
			var t := clampf(inverse_lerp(float(rail["from"]), float(rail["to"]), d), 0.0, 1.0)
			var open := 0.0
			if state == TrainService.State.DWELLING:
				var dwell := float(service.routes[rail["route"]]["dwell_s"])
				var remain := float(train["timer"])
				open = clampf(minf(dwell - remain, remain) / 0.85, 0.0, 1.0)
			if OS.has_environment("MASHWAR_POSE_DEBUG"):
				print("[pose] segment %s along %.1f dir %d state %d views %d children %d" % [id,
					t * float(rail["length"]), dir, state, _views.size(), _views[id].get_child_count()])
			_views[id].pose(rail["points"], t * float(rail["length"]), dir, Visual.TRACK_LANE_M * dir, float(rail["y"]), open)
			last_frames[id] = _views[id].car_frame(rail["points"], t * float(rail["length"]), dir,
				Visual.TRACK_LANE_M * dir, float(rail["y"]), 0)
			shown[id] = true
	for id in _views.keys():
		if not shown.has(id):
			_views[id].queue_free()
			_views.erase(id)


## The height the wheels stand on. Underground that is the platform the passenger steps off, not
## the street: a set drawn at street level above a tunnel is a train driving down the road.
func deck_y(depth: String, to_station: String, from_station: String) -> float:
	if depth == MetroAlignment.DEPTH_UNDERGROUND:
		for name in [to_station, from_station]:
			if platform_heights.has(name):
				return float(platform_heights[name]) + CAR_FLOOR_M
		return TUNNEL_FALLBACK_Y + CAR_FLOOR_M
	return wheel_y(depth)


## The carriage body's origin sits on the rails and its floor is this far above them, so the set
## standing at a platform is drawn with its door sills level with the platform floor.
const CAR_FLOOR_M := -0.85
const TUNNEL_FALLBACK_Y := -4.05


## The sets nearest the player are the ones drawn when there are more on the line than the cap
## allows. Without this the cap is spent on whichever segments were listed first, which is how a
## platform ends up with no train at it while a set runs in a tunnel across the district.
func _ordered() -> Array:
	if focus == null or segments.size() <= MAX_VISIBLE:
		return segments
	var here := Vector2(focus.global_position.x, focus.global_position.z)
	var ordered: Array = segments.duplicate()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _gap(a, here) < _gap(b, here))
	return ordered


func _gap(rail: Dictionary, at: Vector2) -> float:
	var points: PackedVector2Array = rail["points"]
	var best := INF
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		var run := a.distance_to(b)
		if run < 0.01:
			continue
		var t := clampf((at - a).dot(b - a) / (run * run), 0.0, 1.0)
		best = minf(best, at.distance_to(a + (b - a) * t))
	return best


## Carrying a passenger. The set is drawn along the line it is running on, and the passenger is
## placed at his own place inside the carriage every frame, so he rides rather than falls behind.
func _carry() -> bool:
	if not riding:
		return false
	if aboard == null or not is_instance_valid(aboard):
		riding = false
		return false
	var train: Dictionary = {}
	for row in service.trains:
		if str(row["id"]) == _ride_id:
			train = row
	if train.is_empty():
		riding = false
		return false
	var route_index := int(train["route"])
	var view := _views.get(_ride_id) as Node3D
	if view == null:
		riding = false
		return false
	var rail: Dictionary = {}
	for segment in segments:
		if int(segment["route"]) != route_index:
			continue
		if float(train["d"]) >= float(segment["from"]) - 0.01 and float(train["d"]) <= float(segment["to"]) + 0.01:
			rail = segment
			break
	if rail.is_empty():
		riding = false
		return false
	var dir := int(train["dir"])
	var t := clampf(inverse_lerp(float(rail["from"]), float(rail["to"]), float(train["d"])), 0.0, 1.0)
	var along := t * float(rail["length"])
	var points: PackedVector2Array = rail["points"]
	var open := 0.0
	if int(train["state"]) == TrainService.State.DWELLING:
		var dwell := float(service.routes[route_index]["dwell_s"])
		var remain := float(train["timer"])
		open = clampf(minf(dwell - remain, remain) / 0.85, 0.0, 1.0)
	view.pose(points, along, dir, Visual.TRACK_LANE_M * float(dir), float(rail["y"]), open)
	var frame: Transform3D = view.car_frame(points, along, dir, Visual.TRACK_LANE_M * float(dir),
		float(rail["y"]), 0)
	ride_frame = frame
	aboard.global_position = frame * _ride_local
	if aboard is CharacterBody3D:
		(aboard as CharacterBody3D).velocity = Vector3.ZERO
	if int(train["state"]) == TrainService.State.DWELLING and open > 0.6:
		# The next station, with its doors open: the ride is over and he steps out here. The platform
		# path takes this same frame, so the doorway is built before he can take a step.
		riding = false
		_ride_pose = {}
		return false
	return true


## The set standing at the platform the player is on. This is the one a passenger judges the metro
## by, so it is placed on the station's own rails at the station's own height rather than on the
## line drawn for the street above it.
func _pose_at_platform() -> bool:
	if focus == null or platform_tracks.is_empty():
		return false
	var here := Vector2(focus.global_position.x, focus.global_position.z)
	var best: Dictionary = {}
	var best_gap := INF
	for track_value in platform_tracks:
		var track: Dictionary = track_value
		var points: PackedVector2Array = track["points"]
		if points.size() < 2:
			continue
		var gap := here.distance_to(points[0].lerp(points[1], 0.5))
		if gap < best_gap:
			best_gap = gap
			best = track
	if best.is_empty() or best_gap > NEAR_PLATFORM_M:
		return false
	var station := String(best["name"])
	var points: PackedVector2Array = best["points"]
	var length := Visual.path_length(points)
	var station_at := float(best.get("station_m", length * 0.5))
	var shown := {}
	for train in service.trains:
		var id := str(train["id"])
		var state := int(train["state"])
		if state not in [TrainService.State.RUNNING, TrainService.State.DWELLING]:
			continue
		var route_index := int(train["route"])
		var key := "%d|%s" % [route_index, station]
		if not _station_m.has(key):
			continue
		var along := station_at + (float(train["d"]) - float(_station_m[key]))
		if along < -60.0 or along > length + 60.0:
			continue
		if not _views.has(id):
			var route: Dictionary = service.routes[route_index]
			var fleet: Array = route["stock"]
			if fleet.is_empty():
				continue
			var view := Visual.new()
			view.name = "Set_%s" % id
			add_child(view)
			view.setup(str(fleet[posmod(int(id.hash()), fleet.size())]), int(route["cars"]))
			_views[id] = view
		var open := 0.0
		if state == TrainService.State.DWELLING:
			var dwell := float(service.routes[route_index]["dwell_s"])
			var remain := float(train["timer"])
			open = clampf(minf(dwell - remain, remain) / 0.85, 0.0, 1.0)
		# The rails are drawn where the carriage stands, which is a floor's thickness below the
		# platform surface, so a passenger steps across rather than up.
		if OS.has_environment("MASHWAR_POSE_DEBUG"):
			print("[pose] platform %s along %.1f dir %d state %d views %d children %d" % [id, along,
				int(train["dir"]), state, _views.size(), _views[id].get_child_count()])
		var spot := _boarding_spot(best, along, int(train["dir"]), id)
		_ride_car_index = int(spot.get("car", 0))
		_views[id].pose(points, along, int(train["dir"]), 0.0, float(best["y"]) + CAR_FLOOR_M, open,
			_ride_car_index)
		last_frames[id] = _views[id].car_frame(points, along, int(train["dir"]), 0.0,
			float(best["y"]) + CAR_FLOOR_M, 0)
		shown[id] = true
		if state == TrainService.State.DWELLING and open > 0.6:
			_open_doorway(best, points, along, int(train["dir"]), id, route_index)
		elif _boarding_key.begins_with("%s|" % id):
			# Only the set whose doorway is open can shut it. A second set running past the same
			# platform used to close the doorway the set standing at it had just opened, and the
			# passenger had nothing to step through.
			_close_doorway()
	for id in _views.keys():
		if not shown.has(id):
			_views[id].queue_free()
			_views.erase(id)
	if shown.is_empty():
		_close_doorway()
	return true


## The door a passenger boards at and the carriage it opens into. One computation, read both by the
## doorway he walks through and by the camera that rides with him, so the car he steps into and the
## car drawn around him are never two different cars.
func _boarding_spot(track: Dictionary, along: float, dir: int, id: String) -> Dictionary:
	var view := _views.get(id) as Node3D
	if view == null:
		return {}
	var stock := String(view.get("stock_name"))
	if not Stock.PROFILES.has(stock):
		return {}
	var spec: Dictionary = Stock.PROFILES[stock]
	var cars := int(view.get("car_count"))
	var pitch: float = float(spec["size"].z) + 0.24
	var doors := int(spec["doors"])
	var door_local := float(spec["size"].z) * 0.32
	var best := {"car": 0, "door": 0, "along": along, "gap": INF}
	for i in cars:
		var car_along := along + (float(cars - 1) * 0.5 - float(i)) * pitch * float(dir)
		var flip := -1.0 if i == cars - 1 else 1.0
		for d in doors:
			var offset := lerpf(-door_local, door_local, float(d) / float(maxi(doors - 1, 1)))
			var at := car_along - offset * float(dir) * flip
			var gap := absf(at - float(track.get("station_m", at)))
			if gap < float(best["gap"]):
				best = {"car": i, "door": i * doors + d, "along": at, "gap": gap}
	return best


## Where the passenger steps in: the nearest door of the set, on the platform side. The threshold
## is a floor over the gap between the lip and the car, with a jamb either side and the car's far
## wall behind it, so walking through a door is walking into a carriage rather than through a
## painted panel.
func _open_doorway(track: Dictionary, points: PackedVector2Array, along: float, dir: int,
		id: String, route_index: int) -> void:
	var view := _views.get(id) as Node3D
	if view == null:
		return
	var stock := String(view.get("stock_name"))
	if not Stock.PROFILES.has(stock):
		return
	var spot := _boarding_spot(track, along, dir, id)
	if spot.is_empty():
		return
	var best_along := float(spot["along"])
	var best_door := int(spot["door"])
	var best_car := int(spot["car"])
	var key := "%s|%d|%.2f" % [id, best_door, best_along]
	if key == _boarding_key and _boarding != null:
		return
	var lip: Vector2 = track.get("lip", points[0])
	var toward: Vector2 = track.get("toward_track", Vector2(0, 1))
	var axis := (points[1] - points[0]).normalized()
	var y := float(track["y"])
	# The doorway runs from the lip inward: over the gap, then across the car's floor to its far wall.
	var depth := CAR_FLOOR_DEPTH_M
	var centre_line := lip + toward * (depth * 0.5 + 0.15)
	_close_doorway()
	var body := StaticBody3D.new()
	body.name = "Boarding"
	body.collision_layer = 1
	body.collision_mask = 1
	var basis := Basis(Vector3(axis.x, 0.0, axis.y), Vector3.UP, Vector3(toward.x, 0.0, toward.y))
	_add_box(body, Vector3(DOOR_WALK_M, 0.2, depth), Vector3(centre_line.x, y - 0.1, centre_line.y), basis)
	for side in [-1.0, 1.0]:
		var jamb: Vector2 = lip + toward * ((depth + 0.4) * 0.5) + axis * side * (DOOR_WALK_M * 0.5 + 0.06)
		_add_box(body, Vector3(0.12, 2.2, depth + 0.4), Vector3(jamb.x, y + 1.0, jamb.y), basis)
	var back: Vector2 = lip + toward * (depth + 0.3)
	_add_box(body, Vector3(DOOR_WALK_M + 0.3, 2.2, 0.12), Vector3(back.x, y + 1.0, back.y), basis)
	# What counts as standing inside the car: the room above the floor, not the floor itself.
	_ride_car_index = best_car
	_ride_pose = {"points": points, "along": along, "dir": dir, "y": y + CAR_FLOOR_M, "id": id,
		"track": track, "car": best_car}
	_boarding_volume.size = Vector3(DOOR_WALK_M, 2.0, depth)
	_boarding_place = Transform3D(basis, Vector3(centre_line.x, y + 1.0, centre_line.y))
	add_child(body)
	_boarding = body
	_boarding_key = key


func _add_box(body: StaticBody3D, size: Vector3, at: Vector3, basis: Basis) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.transform = Transform3D(basis, at)
	body.add_child(shape)


## The doors have shut. Anyone standing in the doorway is carried, not left behind on the platform.
func _close_doorway() -> void:
	if _boarding == null:
		return
	var space := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _boarding_volume
	query.transform = _boarding_place
	query.collision_mask = 1
	query.exclude = [_boarding.get_rid()]
	for hit in space.intersect_shape(query, 8):
		var collider: Variant = hit.get("collider")
		if collider is CharacterBody3D:
			aboard = collider as Node3D
	# Out of the tree first: a node freed at the end of the frame still owns its name, and the next
	# doorway would be renamed out of reach.
	if _boarding.get_parent() != null:
		_boarding.get_parent().remove_child(_boarding)
	_boarding.queue_free()
	_boarding = null
	_boarding_key = ""
	if aboard != null and not riding and not _ride_pose.is_empty():
		# He is inside and the doors are shutting: from here the carriage carries him.
		var view := _views.get(String(_ride_pose["id"])) as Node3D
		if view != null:
			var frame: Transform3D = view.car_frame(_ride_pose["points"], float(_ride_pose["along"]),
				int(_ride_pose["dir"]), 0.0, float(_ride_pose["y"]), 0)
			_ride_local = frame.affine_inverse() * aboard.global_position
			_ride_id = String(_ride_pose["id"])
			riding = true


static func wheel_y(depth: String) -> float:
	return (MetroAlignment.DECK_HEIGHT_M if depth == MetroAlignment.DEPTH_ELEVATED else 0.14) + 0.34
