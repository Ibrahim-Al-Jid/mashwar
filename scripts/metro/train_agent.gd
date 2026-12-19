class_name TrainAgent
extends RefCounted
## One set given a driver. The train service moves the sets and keeps the timetable; this is
## what happens at a platform: the formation the set carries, the doors, the people who get off
## and the people who get on, and the rule that keeps it off the set ahead.
##
## It boards from the station crowd rather than from a number of its own, so the people on a
## platform are the people the train takes, and a crowd that has not built up yet leaves seats
## empty. Every boarding passenger is given a destination stop from the stops still ahead, so a
## set unloads where its passengers are going and not on a fixed share.

const LOAD_SECONDS_PER_PERSON := 0.45
const MAX_DOOR_SECONDS := 60.0
const SAFE_GAP_M := 150.0
const STOP_TOLERANCE_M := 1.5
const PICK_MODULUS := 997

var service: TrainService
var train_id := ""
var route_index := -1
var cars := 0
var capacity := 0
var passengers := 0
var boarded := 0
var alighted := 0
var stops_served := 0
var aboard: Dictionary = {}      # stop index -> how many aboard are riding to it
var last_stop_index := -1
var gap_ahead_m := -1.0
var holding := false

var _pick := 0


func setup(service_data: TrainService, id: String) -> bool:
	service = service_data
	train_id = id
	var train := _train()
	if train.is_empty():
		return false
	route_index = int(train["route"])
	var route: Dictionary = service.routes[route_index]
	var line := String(route["line"])
	var fleet_line: Dictionary = service.fleet.get("lines", {}).get(line, {})
	cars = int(fleet_line.get("cars", route.get("cars", 0)))
	capacity = cars * int(fleet_line.get("capacity_per_car", 0))
	return capacity > 0


## One frame of the set's life: serve a platform if it is standing at one, then look at the gap
## to the set ahead.
func step(_delta_s: float, _at_minutes: float, crowd: StationCrowd) -> void:
	var train := _train()
	if train.is_empty():
		return
	var route: Dictionary = service.routes[route_index]
	var index := _stop_at(route, float(train["d"]))
	if index >= 0 and index != last_stop_index and int(train["state"]) == TrainService.State.DWELLING:
		_serve(train, route, index, crowd)
	_check_gap(train)


## The platform the set is standing at, or -1 when it is between stops.
func _stop_at(route: Dictionary, d: float) -> int:
	var stops: Array = route["stations"]
	for i in stops.size():
		if absf(float(stops[i]["m"]) - d) <= STOP_TOLERANCE_M:
			return i
	return -1


func _serve(train: Dictionary, route: Dictionary, index: int, crowd: StationCrowd) -> void:
	var stops: Array = route["stations"]
	var stop_name := String(stops[index]["name"])
	var out := int(aboard.get(index, 0))

	if out > 0:
		aboard.erase(index)
		passengers = maxi(passengers - out, 0)
		alighted += out
	var room := capacity - passengers
	var waiting := crowd.platform_count(stop_name) if crowd != null else 0
	var took := mini(room, waiting)
	var ride_s := 0.0
	if took > 0:
		# The stops still to come, which are the ones further along the way the set is travelling:
		# a set running the other way reaches the stops with a lower distance next, not a higher
		# one. Handing out destinations in array order gave every passenger a stop the set had
		# already passed, so nobody ever got off.
		var dir := float(train["dir"])
		var here_m := float(stops[index]["m"])
		var ahead: Array = []
		for i in stops.size():
			if i == index:
				continue
			if (float(stops[i]["m"]) - here_m) * dir > 0.0:
				ahead.append(i)
		for i in took:
			var dest := index
			if not ahead.is_empty():
				dest = int(ahead[(_pick + i) % ahead.size()])
			aboard[dest] = int(aboard.get(dest, 0)) + 1
			var metres := absf(float(stops[dest]["m"]) - float(stops[index]["m"]))
			ride_s += metres / maxf(float(route["speed"]), 0.01)
		_pick = (_pick + took) % PICK_MODULUS
		ride_s /= float(took)
		if crowd != null:
			crowd.board(stop_name, took, ride_s)
		passengers += took
		boarded += took
	# The doors stay open while the people are getting on and off, and no longer than that.
	var door_s: float = float(route["dwell_s"]) + LOAD_SECONDS_PER_PERSON * float(took + out)
	service.hold(train_id, minf(door_s, MAX_DOOR_SECONDS))
	last_stop_index = index
	stops_served += 1


## The set ahead on this track, or an empty dictionary when this one is the leader.
func _check_gap(train: Dictionary) -> void:
	var leader := _leader(train)
	if leader.is_empty():
		gap_ahead_m = -1.0
		holding = false
		service.clear_limit(train_id)
		return
	var dir := int(train["dir"])
	var gap := (float(leader["d"]) - float(train["d"])) * float(dir)
	gap_ahead_m = gap
	if gap < SAFE_GAP_M:
		# Stand where it is: a set that closes on the one ahead waits, and every set behind it
		# waits too, so a platform that takes longer to empty delays the whole queue.
		holding = true
		service.set_limit(train_id, float(train["d"]))
	else:
		holding = false
		service.clear_limit(train_id)


func _leader(train: Dictionary) -> Dictionary:
	var dir := int(train["dir"])
	var d := float(train["d"])
	var best := {}
	var best_gap := INF
	for other in service.trains:
		if String(other["id"]) == String(train["id"]):
			continue
		if int(other["route"]) != int(train["route"]) or int(other["dir"]) != dir:
			continue
		var gap := (float(other["d"]) - d) * float(dir)
		if gap <= 0.0 or gap >= best_gap:
			continue
		best_gap = gap
		best = other
	return best


func _train() -> Dictionary:
	for train in service.trains:
		if String(train["id"]) == train_id:
			return train
	return {}


func snapshot() -> Dictionary:
	return {
		"id": train_id,
		"cars": cars,
		"capacity": capacity,
		"passengers": passengers,
		"boarded": boarded,
		"alighted": alighted,
		"stops_served": stops_served,
		"gap_ahead_m": gap_ahead_m,
		"holding": holding,
	}
