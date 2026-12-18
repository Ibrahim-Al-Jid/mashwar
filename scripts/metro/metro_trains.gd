extends Node3D
## Projects timetable sets onto the visible local segments. If a district does not carry a
## complete segment, it has no visible set yet; it does not invent a carriage on a random road.
const Visual = preload("res://scripts/metro/metro_train_visual.gd")
const MAX_VISIBLE := 6
var service: TrainService
var segments: Array = []
var _views := {}


func setup(alignment: MetroAlignment, timetable_service: TrainService) -> void:
	service = timetable_service
	if alignment == null or service == null:
		return
	# Every stretch of every line carries its sets, the tunnels included: a set running underground
	# is out of sight from the street, which is what a tunnel is, but it is on the line and it comes
	# out of the tunnel at the far end of it. Skipping the underground here left the tunnelled core
	# of all three lines with no train in it at all.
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
					"from":stops[i - 1]["m"], "to":stops[i]["m"], "y":wheel_y(segment["depth"])})


func _process(_delta: float) -> void:
	if service == null or segments.is_empty():
		return
	var shown := {}
	for rail in segments:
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


static func wheel_y(depth: String) -> float:
	return (MetroAlignment.DECK_HEIGHT_M if depth == MetroAlignment.DEPTH_ELEVATED else 0.14) + 0.34
