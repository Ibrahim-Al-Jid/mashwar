class_name TrainService
extends RefCounted
## The trains the timetable needs, moving on the alignment.
##
## A set is dispatched from its terminus at a scheduled minute, runs the route at one speed,
## stands at every platform for the dwell, turns at the far terminus and waits there for the
## slot back. The number of sets per route is the cycle divided by the peak headway, so a
## departure never waits for a train and a train never waits for a departure in peak service.
##
## No geometry is built here. The depots and the platform boxes are lane A's, and a train's
## place in the world is its route distance, which the alignment turns into a position. This
## object owns the timetable, the sets and the rule that a train never passes the one ahead.

const FLEET_PATH := "res://data/metro/fleet.json"
const STATIONS_PATH := "res://data/metro/stations-geo.json"
const TRACK_WIDTH_M := 9.0
const MIN_GAP_M := 50.0
## A set is held a centimetre further back than the block itself, so that the gap it keeps is
## never a float error under the block when it is measured from the two positions.
const BLOCK_MARGIN_M := 0.01
## The roads a set can change ends in at one terminus. Two, because the published turnaround is
## three minutes and Line 2's peak headway is two and a half: one road cannot serve a set every
## two and a half minutes, and a timetable that asks it to queues the whole line at the terminus.
const TERMINAL_ROADS := 2
## A departure is not lost because its set is a few seconds short of ready: a metro holds the
## doors. Past this, the slot is gone and the run is short of a train, which the test counts.
const HOLD_GRACE_S := 20.0

enum State { IN_DEPOT, AT_TERMINUS, RUNNING, DWELLING, TURNING }

var timetable: Timetable
var fleet: Dictionary = {}
var routes: Array = []       # {id, line, stations:[{name,m}], length_m, run_s, dwell_s, turn_s, ...}
var trains: Array = []       # {id, route, dir, d, state, timer, trips, departed}
var minutes := 0.0
var departures := 0
var skipped := 0
var overtakes := 0
var min_gap := INF
var last_arrival := 0.0
var last_skip := {}

var _queues: Dictionary = {}   # "route|dir" -> {times: Array, index: int}


func setup(tt: Timetable, fleet_path: String = FLEET_PATH, stations_path: String = STATIONS_PATH) -> bool:
	timetable = tt
	if timetable == null or timetable.lines.is_empty():
		push_error("TrainService: no timetable")
		return false
	fleet = _read_json(fleet_path)
	if fleet.is_empty():
		return false
	var geo := _read_json(stations_path)
	if geo.is_empty():
		return false
	_build_routes(geo)
	if routes.is_empty():
		push_error("TrainService: no routes")
		return false
	_set_merge_shifts()
	_build_trains()
	reset(0.0)
	return true


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("TrainService: missing %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("TrainService: %s is not an object" % path)
		return {}
	return parsed


# --- routes -------------------------------------------------------------------------------

func _build_routes(geo: Dictionary) -> void:
	var published: Dictionary = geo.get("_published_totals_km", {})
	var lines_geo: Dictionary = geo.get("lines", {})
	var scale_m_per_km := float(fleet.get("scale_m_per_km", 200))
	var turn_s := float(fleet.get("turnaround_s", 25))
	var lines_data: Dictionary = fleet.get("lines", {})
	for line_id in lines_data:
		var line: Dictionary = lines_data[line_id]
		var stations: Array = lines_geo.get(line_id, {}).get("stations", [])
		if stations.is_empty():
			push_error("TrainService: no station geometry for %s" % line_id)
			continue
		# The track is the union of the routes' consecutive pairs, so a line with two western
		# branches counts the shared trunk once instead of once per branch.
		var pairs := {}
		var chains := []
		for spec in line.get("routes", []):
			var chain := _chain(stations, String(spec["from"]), String(spec["to"]))
			if chain.size() < 2:
				push_error("TrainService: %s route %s has no stations" % [line_id, spec.get("id", "?")])
				continue
			chains.append([spec, chain])
			for i in range(1, chain.size()):
				var key := "%s|%s" % [chain[i - 1]["name"], chain[i]["name"]]
				if not pairs.has(key):
					pairs[key] = _haversine_km(chain[i - 1], chain[i])
		var raw_km := 0.0
		for key in pairs:
			raw_km += float(pairs[key])
		var published_km := float(published.get(line_id, 0.0))
		if raw_km <= 0.0 or published_km <= 0.0:
			push_error("TrainService: %s has no length" % line_id)
			continue
		var scale := published_km * scale_m_per_km / raw_km
		for entry in chains:
			var spec: Dictionary = entry[0]
			var chain: Array = entry[1]
			var stops: Array = [{"name": String(chain[0]["name"]), "m": 0.0}]
			var metres := 0.0
			for i in range(1, chain.size()):
				var key := "%s|%s" % [chain[i - 1]["name"], chain[i]["name"]]
				metres += float(pairs[key]) * scale
				stops.append({"name": String(chain[i]["name"]), "m": metres})
			var run_key := String(spec.get("run_key", "run_min"))
			var row: Dictionary = timetable.lines.get(line_id, {})
			var run_s := float(row.get(run_key, row.get("run_min", 60.0))) * 60.0
			var dwell_s := timetable.dwell_seconds(line_id)
			# Each stop carries its own dwell, measured at the two surveyed stations and the line
			# average everywhere else, and the run is the published time less the sum of them.
			var dwell_by_stop: Array = timetable.dwell_per_stop(line_id, stops)
			var dwell_total := 0.0
			for i in range(1, stops.size() - 1):
				dwell_total += float(dwell_by_stop[i])
			var stops_between: int = maxi(stops.size() - 2, 0)
			var running_s: float = maxf(run_s - dwell_total, 1.0)
			var west_leg := bool(spec.get("west_leg", false))
			var merge_station := String(spec.get("merge_station", ""))
			var peak_headway_s := timetable.headway_minutes(line_id, 8.0 * 60.0, west_leg) * 60.0
			var off_headway_s := timetable.headway_minutes(line_id, 12.0 * 60.0, west_leg) * 60.0
			var cycle_s := 2.0 * run_s + 2.0 * turn_s
			routes.append({
				"id": String(spec.get("id", line_id)),
				"line": line_id,
				"name": String(line.get("name", line_id)),
				"cars": int(line.get("cars", 8)),
				"stock": line.get("stock", []),
				"west_leg": west_leg,
				"stations": stops,
				"length_m": metres,
				"run_s": run_s,
				"running_s": running_s,
				"dwell_s": dwell_s,
				"dwell_by_stop": dwell_by_stop,
				"turn_s": turn_s,
				"peak_headway_s": peak_headway_s,
				"off_headway_s": off_headway_s,
				"offset_fraction": float(spec.get("departure_offset_fraction", 0.0)),
				"merge_station": merge_station,
				"merge_shift_min": 0.0,
				"cycle_s": cycle_s,
				"speed": metres / running_s,
				"sets": int(ceil(cycle_s / maxf(peak_headway_s, 1.0))),
			})


## Two routes that share a station interleave there, not at their own termini: the second one
## leaves late enough that its arrival at the shared station is half a headway behind the
## first, whatever the length of its branch.
func _set_merge_shifts() -> void:
	var by_merge := {}
	for route in routes:
		var station := String(route.get("merge_station", ""))
		if station == "":
			continue
		var key := "%s|%s" % [route["line"], station]
		if not by_merge.has(key):
			by_merge[key] = route
			continue
		var first: Dictionary = by_merge[key]
		route["merge_shift_min"] = minutes_to_station(first, station) - minutes_to_station(route, station)


## The stations a route calls at, in order: the ones on its own leg plus the trunk. Line 3's
## two western branches are separate track that meets at Kit-Kat, so a route skips the other
## branch's stations instead of running through them.
func _chain(stations: Array, from_name: String, to_name: String) -> Array:
	var from_index := -1
	var to_index := -1
	for i in stations.size():
		if String(stations[i]["name"]) == from_name:
			from_index = i
		if String(stations[i]["name"]) == to_name:
			to_index = i
	if from_index < 0 or to_index < 0 or to_index <= from_index:
		return []
	var own_leg := String(stations[from_index].get("leg", ""))
	var out: Array = []
	for i in range(from_index, to_index + 1):
		var leg := String(stations[i].get("leg", ""))
		# Only a line with more than one leg is branched; a stray leg tag on a single-leg line
		# is not a branch and must not drop a station.
		if own_leg == "" or leg == "" or leg == own_leg:
			out.append(stations[i])
	return out


func _haversine_km(a: Dictionary, b: Dictionary) -> float:
	var radius := 6371.0088
	var lat1 := deg_to_rad(float(a["lat"]))
	var lat2 := deg_to_rad(float(b["lat"]))
	var dlat := lat2 - lat1
	var dlon := deg_to_rad(float(b["lon"]) - float(a["lon"]))
	var h := sin(dlat * 0.5) * sin(dlat * 0.5) + cos(lat1) * cos(lat2) * sin(dlon * 0.5) * sin(dlon * 0.5)
	return 2.0 * radius * asin(sqrt(clampf(h, 0.0, 1.0)))


func route_ids() -> Array:
	var out: Array = []
	for route in routes:
		out.append(String(route["id"]))
	return out


func route_by_id(id: String) -> Dictionary:
	for route in routes:
		if String(route["id"]) == id:
			return route
	return {}


func routes_for_line(line_id: String) -> Array:
	var out: Array = []
	for route in routes:
		if String(route["line"]) == line_id:
			out.append(route)
	return out


func sets_for_line(line_id: String) -> int:
	var total := 0
	for route in routes_for_line(line_id):
		total += int(route["sets"])
	return total


func trains_for_line(line_id: String) -> int:
	var total := 0
	for train in trains:
		if String(routes[int(train["route"])]["line"]) == line_id:
			total += 1
	return total


# --- trains -------------------------------------------------------------------------------

func _build_trains() -> void:
	trains.clear()
	var lines_data: Dictionary = fleet.get("lines", {})
	for line_id in lines_data:
		var line_routes := routes_for_line(String(line_id))
		var line_sets := 0
		for route in line_routes:
			line_sets += int(route["sets"])
		if line_sets <= 0:
			continue
		var spares := int(lines_data[line_id].get("spares", 0))
		var given := 0
		for i in line_routes.size():
			var route: Dictionary = line_routes[i]
			var index := routes.find(route)
			var spare_here := 0
			if i == line_routes.size() - 1:
				spare_here = spares - given
			else:
				spare_here = int(floor(float(spares) * float(route["sets"]) / float(line_sets)))
				given += spare_here
			for n in int(route["sets"]):
				trains.append(_new_train(route, index, n + 1, State.AT_TERMINUS))
			# The spares stand in the yard and come out when the service needs one: the plan
			# carries them at fifteen percent and they are the only cover for a set that is
			# late, so they are modelled rather than left as a number in a file.
			for n in spare_here:
				trains.append(_new_train(route, index, int(route["sets"]) + n + 1, State.IN_DEPOT))


func _new_train(route: Dictionary, index: int, number: int, state: int) -> Dictionary:
	return {
		"id": "%s#%02d" % [route["id"], number],
		"route": index,
		"dir": 1,
		"d": 0.0,
		"state": state,
		"road": 0,
		"timer": 0.0,
		"trips": 0,
		"departed": -1.0,
	}


## Back to a minute of the day. Every set starts at its origin, and then the day is run
## forward to that minute so a save loaded at seven in the morning finds the line where a
## morning's running put it rather than where the first minute did.
func reset(at_minutes: float) -> void:
	minutes = at_minutes
	_queues.clear()
	for index in routes.size():
		var route: Dictionary = routes[index]
		for dir in [1, -1]:
			_queues["%d|%d" % [index, dir]] = {"times": _slots(route, dir), "index": 0}
	for train in trains:
		train["dir"] = 1
		train["d"] = 0.0
		train["state"] = State.AT_TERMINUS
		train["road"] = 0
		train["timer"] = 0.0
		train["trips"] = 0
		train["departed"] = -1.0
	var earliest := INF
	for route in routes:
		earliest = minf(earliest, _first_departure(route))
	if at_minutes > earliest:
		minutes = earliest
		_run_until(at_minutes, 10.0)
		minutes = at_minutes
	departures = 0
	skipped = 0
	overtakes = 0
	min_gap = INF
	last_arrival = 0.0
	for key in _queues:
		var queue: Dictionary = _queues[key]
		var times: Array = queue["times"]
		while int(queue["index"]) < times.size() and float(times[int(queue["index"])]) < at_minutes:
			queue["index"] = int(queue["index"]) + 1


func _run_until(at_minutes: float, step_s: float) -> void:
	var guard := 0
	while minutes < at_minutes and guard < 400000:
		step(step_s)
		guard += 1


## The departure slots of one direction of a route, in minutes. A set that leaves the origin
## at a scheduled minute reaches the far terminus a run and a turn later, so the return slots
## are the same slots shifted.
func _slots(route: Dictionary, dir: int) -> Array:
	var times := _departure_times(route)
	if dir > 0:
		return times
	var shift: float = (float(route["run_s"]) + float(route["turn_s"])) / 60.0
	var shifted: Array = []
	for t in times:
		shifted.append(float(t) + shift)
	return shifted


func _route_trains(index: int) -> int:
	var count := 0
	for train in trains:
		if int(train["route"]) == index:
			count += 1
	return count


func _first_departure(route: Dictionary) -> float:
	var times := _departure_times(route)
	return float(times[0]) if not times.is_empty() else 0.0


func _departure_times(route: Dictionary) -> Array:
	var out: Array = []
	for t in timetable.departures(String(route["line"]), bool(route["west_leg"])):
		var headway := timetable.headway_minutes(String(route["line"]), float(t), bool(route["west_leg"]))
		out.append(float(t) + headway * float(route["offset_fraction"]) + float(route.get("merge_shift_min", 0.0)))
	return out


func step(delta_s: float) -> void:
	if delta_s <= 0.0:
		return
	minutes += delta_s / 60.0
	_dispatch()
	for train in trains:
		_advance(train, delta_s)
	_measure()


func _dispatch() -> void:
	for key in _queues:
		var queue: Dictionary = _queues[key]
		var times: Array = queue["times"]
		# A minute of stepping does not land on the second exactly, so a slot is due a
		# thousandth of a minute early rather than never.
		while int(queue["index"]) < times.size() and float(times[int(queue["index"])]) <= minutes + 0.0001:
			var parts := String(key).split("|")
			var route_index := int(parts[0])
			var dir := int(parts[1])
			var route: Dictionary = routes[route_index]
			var at := 0.0 if dir > 0 else float(route["length_m"])
			var train := _ready_train(route_index, dir)
			if train.is_empty():
				if (minutes - float(times[int(queue["index"])])) * 60.0 < HOLD_GRACE_S:
					break
				skipped += 1
				last_skip = {"route": String(routes[route_index]["id"]), "dir": dir, "minute": float(times[int(queue["index"])])}
				queue["index"] = int(queue["index"]) + 1
				continue
			# A set is only released when the block it would enter is clear. Dispatching into a
			# block another set already stands in is what puts two sets in the same place at the
			# start of the peak: the signal rule can only hold the one behind at the block's edge,
			# and a set that was let out inside that edge has nowhere to be held.
			if _set_ahead(route_index, dir, at, String(train["id"])) < MIN_GAP_M:
				if (minutes - float(times[int(queue["index"])])) * 60.0 < HOLD_GRACE_S:
					break
				skipped += 1
				last_skip = {"route": String(routes[route_index]["id"]), "dir": dir, "minute": float(times[int(queue["index"])])}
				queue["index"] = int(queue["index"]) + 1
				continue
			queue["index"] = int(queue["index"]) + 1
			train["state"] = State.RUNNING
			train["road"] = 0
			train["dir"] = dir
			train["departed"] = minutes
			departures += 1


func _ready_train(route_index: int, dir: int) -> Dictionary:
	var route: Dictionary = routes[route_index]
	var at := 0.0 if dir > 0 else float(route["length_m"])
	for train in trains:
		if int(train["route"]) != route_index:
			continue
		if int(train["state"]) != State.AT_TERMINUS:
			continue
		if int(train["dir"]) != dir:
			continue
		if absf(float(train["d"]) - at) <= 1.0:
			return train
	# A set whose turn has all but finished is ready: a tenth of a second of turning is not a
	# reason to lose the slot it was timetabled for.
	for train in trains:
		if int(train["route"]) != route_index:
			continue
		if int(train["state"]) != State.TURNING:
			continue
		if absf(float(train["d"]) - at) > 1.0:
			continue
		if float(train["timer"]) <= 1.0:
			train["dir"] = dir
			train["state"] = State.AT_TERMINUS
			train["timer"] = 0.0
			return train
	# The peak needs more sets than the off-peak did: bring one back out of the yard. It comes out
	# onto the running line, not into a terminal road, so a set changing ends in one does not stop
	# it; the departure is held back instead if the track it would enter is not clear.
	for train in trains:
		if int(train["route"]) != route_index:
			continue
		if int(train["state"]) != State.IN_DEPOT:
			continue
		if absf(float(train["d"]) - at) <= 1.0:
			train["state"] = State.AT_TERMINUS
			train["dir"] = dir
			return train
	return {}


func _advance(train: Dictionary, delta_s: float) -> void:
	var route: Dictionary = routes[int(train["route"])]
	var state := int(train["state"])
	if state == State.RUNNING:
		# The station ahead is read before the set moves: read afterwards, a set that stepped
		# past a platform would look for the next one and run through without stopping.
		var next_m := _next_station(route, float(train["d"]), int(train["dir"]))
		var next_d := float(train["d"]) + float(train["dir"]) * float(route["speed"]) * delta_s
		# The block ahead: a set on the same track in the same direction is what a signal
		# protects, and the one behind never closes past MIN_GAP_M on it. What is measured here is
		# the gap to the set ahead, which is a distance, so the room left is that gap less the
		# block's length, taken off this set's own position. At a terminus this is what a set
		# arriving while the one ahead changes ends does: it stands on the approach until the road
		# is clear, which is what the real line does with one turnback platform.
		var ahead := _set_ahead(int(train["route"]), int(train["dir"]), float(train["d"]),
			String(train["id"]))
		if ahead != INF and ahead < MIN_GAP_M + float(route["speed"]) * delta_s:
			next_d = float(train["d"]) + float(train["dir"]) * maxf(ahead - MIN_GAP_M - BLOCK_MARGIN_M, 0.0)
		# A driver can stop a set short of the platform and wait there; it goes on when the way
		# opens again. Nothing sets a limit unless a driver is running this set.
		if train.has("limit_m"):
			var limit := float(train["limit_m"])
			if (next_d - limit) * float(train["dir"]) > 0.0:
				next_d = limit
		train["d"] = next_d
		if next_m >= 0.0:
			var at_end_m := next_m <= 0.001 or next_m >= float(route["length_m"]) - 0.001
			if at_end_m and _roads_taken(int(train["route"]), next_m) >= TERMINAL_ROADS:
				# Both roads at this terminus are taken, so the set stands on the approach
				# instead of running into it: this is the block the terminus itself is.
				var approach := next_m - float(train["dir"]) * MIN_GAP_M
				if (next_d - approach) * float(train["dir"]) > 0.0:
					next_d = approach
				train["d"] = next_d
				return
		if next_m >= 0.0 and (float(train["d"]) - next_m) * float(train["dir"]) >= 0.0:
			train["d"] = next_m
			var at_end := next_m <= 0.001 or next_m >= float(route["length_m"]) - 0.001
			train["state"] = State.TURNING if at_end else State.DWELLING
			if at_end:
				train["road"] = _take_road(int(train["route"]), next_m)
			train["timer"] = float(route["turn_s"]) if at_end else _dwell_at(route, next_m)
			if at_end:
				train["trips"] = int(train["trips"]) + 1
				last_arrival = maxf(last_arrival, minutes)
	elif state == State.DWELLING:
		train["timer"] = float(train["timer"]) - delta_s
		if float(train["timer"]) <= 0.0:
			train["state"] = State.RUNNING
	elif state == State.TURNING:
		train["timer"] = float(train["timer"]) - delta_s
		if float(train["timer"]) <= 0.0:
			train["dir"] = -int(train["dir"])
			train["d"] = 0.0 if int(train["dir"]) > 0 else float(route["length_m"])
			train["state"] = State.AT_TERMINUS


## How many of this terminus's roads a set is standing in, changing ends or waiting for its slot.
## A set in the yard or waiting at the terminus before its first run is not in a road.
func _roads_taken(route_index: int, metres: float) -> int:
	var count := 0
	for other in trains:
		if int(other["route"]) != route_index:
			continue
		if int(other["road"]) <= 0:
			continue
		if int(other["state"]) != State.TURNING and int(other["state"]) != State.AT_TERMINUS:
			continue
		if absf(float(other["d"]) - metres) <= 2.0:
			count += 1
	return count


## The first road at this terminus no other set is standing in, or 0 when both are taken.
func _take_road(route_index: int, metres: float) -> int:
	var taken := {}
	for other in trains:
		if int(other["route"]) != route_index:
			continue
		if int(other["road"]) <= 0:
			continue
		if int(other["state"]) != State.TURNING and int(other["state"]) != State.AT_TERMINUS:
			continue
		if absf(float(other["d"]) - metres) <= 2.0:
			taken[int(other["road"])] = true
	for road in range(1, TERMINAL_ROADS + 1):
		if not taken.has(road):
			return road
	return 0


## How far ahead the nearest set on the same track and direction is, or INF when the track ahead
## is clear. A set standing at a terminus facing the other way is on the other track, not this
## one. A set in the yard or waiting at its terminus for its own slot is not on the running line
## at all, so it neither blocks a departure nor counts as a set ahead; one that has just left, or
## is dwelling, or is changing ends, is, and a set on the same spot is one ahead at zero distance.
func _set_ahead(route_index: int, dir: int, metres: float, ignore_id: String) -> float:
	var best := INF
	for other in trains:
		if String(other["id"]) == ignore_id:
			continue
		if int(other["route"]) != route_index or int(other["dir"]) != dir:
			continue
		if int(other["state"]) == State.IN_DEPOT or int(other["state"]) == State.AT_TERMINUS \
				or int(other["state"]) == State.TURNING:
			continue
		var ahead := (float(other["d"]) - metres) * float(dir)
		if ahead < 0.0:
			continue
		best = minf(best, ahead)
	return best


## Whether a set is already standing at or turning in this terminus, which holds the set behind
## short of the platform until it has gone.
func _terminus_held(route: Dictionary, metres: float, ignore_id: String) -> bool:
	for other in trains:
		var id := String(other["id"])
		if id == ignore_id:
			continue
		if int(other["route"]) != routes.find(route):
			continue
		var state := int(other["state"])
		if state != State.TURNING and state != State.AT_TERMINUS and state != State.DWELLING:
			continue
		if absf(float(other["d"]) - metres) <= 2.0:
			return true
	return false


## The dwell at the platform the set has just reached: the stop's own measured figure when the
## route carries one, the route's otherwise.
func _dwell_at(route: Dictionary, metres: float) -> float:
	var stops: Array = route.get("stations", [])
	var by_stop: Array = route.get("dwell_by_stop", [])
	for i in stops.size():
		if absf(float((stops[i] as Dictionary)["m"]) - metres) <= 0.5 and i < by_stop.size():
			return float(by_stop[i])
	return float(route.get("dwell_s", 26.5))


func _next_station(route: Dictionary, d: float, dir: int) -> float:
	var stops: Array = route["stations"]
	var best := -1.0
	for stop in stops:
		var m := float(stop["m"])
		if dir > 0 and m > d + 0.001:
			if best < 0.0 or m < best:
				best = m
		elif dir < 0 and m < d - 0.001:
			if best < 0.0 or m > best:
				best = m
	return best


## The property the sub-phase is about: on one track, in one direction, the set behind never
## closes on the set ahead and never passes it.
func _measure() -> void:
	for index in routes.size():
		var route: Dictionary = routes[index]
		for dir in [1, -1]:
			var moving: Array = []
			for train in trains:
				if int(train["route"]) != index or int(train["dir"]) != dir:
					continue
				var state := int(train["state"])
				if state != State.RUNNING and state != State.DWELLING:
					continue
				moving.append(train)
			moving.sort_custom(func(a, b): return float(a["d"]) > float(b["d"]))
			for i in range(1, moving.size()):
				var gap: float = float(moving[i - 1]["d"]) - float(moving[i]["d"])
				if gap <= 0.0:
					overtakes += 1
				min_gap = minf(min_gap, gap)


# --- what the rest of the game reads ------------------------------------------------------

## The side of the track a direction runs on, in metres from the alignment centre line.
func track_offset(dir: int) -> float:
	return TRACK_WIDTH_M * 0.5 * float(signi(dir))


func standing_sets() -> int:
	var count := 0
	for train in trains:
		if int(train["state"]) == State.AT_TERMINUS or int(train["state"]) == State.IN_DEPOT:
			count += 1
	return count


func active_sets() -> int:
	return trains.size() - standing_sets()


## Keep a set where it stands for a while: a driver holds it at a platform while its doors are
## open. Only a set already standing at a stop can be held, which is the only place doors open.
func hold(id: String, seconds: float) -> bool:
	for train in trains:
		if String(train["id"]) != id:
			continue
		if int(train["state"]) != State.DWELLING:
			return false
		train["timer"] = maxf(float(train["timer"]), seconds)
		return true
	return false


## A set will not run past this distance along its route. A driver sets it while the set ahead
## is too close and clears it when the way opens.
func set_limit(id: String, at_m: float) -> bool:
	for train in trains:
		if String(train["id"]) == id:
			train["limit_m"] = at_m
			return true
	return false


func clear_limit(id: String) -> void:
	for train in trains:
		if String(train["id"]) == id:
			train.erase("limit_m")
			return


## Where every set is, for whoever draws them: route, distance along it, direction, state.
func snapshot() -> Array:
	var out: Array = []
	for train in trains:
		var route: Dictionary = routes[int(train["route"])]
		out.append({
			"id": String(train["id"]),
			"route": String(route["id"]),
			"line": String(route["line"]),
			"cars": int(route["cars"]),
			"d": float(train["d"]),
			"dir": int(train["dir"]),
			"track_offset_m": track_offset(int(train["dir"])),
			"state": int(train["state"]),
			"trips": int(train["trips"]),
		})
	return out


## Minutes from a departure at the route's origin to arriving at a named station, dwells
## included. The test uses it to prove the two Line 3 branches interleave on the trunk.
func minutes_to_station(route: Dictionary, station_name: String) -> float:
	var stops: Array = route["stations"]
	var target := -1.0
	for stop in stops:
		if String(stop["name"]) == station_name:
			target = float(stop["m"])
			break
	if target < 0.0:
		return -1.0
	var seconds := target / maxf(float(route["speed"]), 0.01)
	for stop in stops:
		var m := float(stop["m"])
		if m > 0.001 and m < target - 0.001:
			seconds += float(route["dwell_s"])
	return seconds / 60.0


func simulate(from_minutes: float, to_minutes: float, step_s: float = 1.0) -> Dictionary:
	reset(from_minutes)
	var guard := 0
	while minutes < to_minutes and guard < 400000:
		step(step_s)
		guard += 1
	return report()


func report() -> Dictionary:
	var per_line := {}
	for route in routes:
		var line := String(route["line"])
		if not per_line.has(line):
			per_line[line] = {"routes": [], "sets": 0, "cars": 0}
		per_line[line]["routes"].append(String(route["id"]))
		per_line[line]["sets"] = int(per_line[line]["sets"]) + int(route["sets"])
		per_line[line]["cars"] = int(per_line[line]["cars"]) + int(route["sets"]) * int(route["cars"])
	return {
		"minutes": minutes,
		"departures": departures,
		"skipped": skipped,
		"overtakes": overtakes,
		"min_gap_m": min_gap if min_gap < INF else 0.0,
		"last_arrival": last_arrival,
		"sets": trains.size(),
		"per_line": per_line,
	}
