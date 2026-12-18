extends Node3D
## Projects timetable sets onto the visible local segments. If a district does not carry a
## complete segment, it has no visible set yet; it does not invent a carriage on a random road.
const Visual = preload("res://scripts/metro/metro_train_visual.gd")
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
			_views[id].pose(rail["points"], t * float(rail["length"]), dir, Visual.TRACK_LANE_M * dir, float(rail["y"]), open)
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
		_views[id].pose(points, along, int(train["dir"]), 0.0, float(best["y"]), open)
		shown[id] = true
	for id in _views.keys():
		if not shown.has(id):
			_views[id].queue_free()
			_views.erase(id)
	return true


static func wheel_y(depth: String) -> float:
	return (MetroAlignment.DECK_HEIGHT_M if depth == MetroAlignment.DEPTH_ELEVATED else 0.14) + 0.34
