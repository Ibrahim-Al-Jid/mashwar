class_name StationCrowd
extends RefCounted
## The people at a station: the crowd swells on the pavement before a train is due, comes in
## through the gate line, waits on the platform, boards on the dwell, and leaves the same way
## at the other end.
##
## The count is not a number of its own. It is the half hour curve in data/time/density.json,
## the same curve the street reads, scaled to a station's own cap: at the rush hour the station
## is full, at midday it is two thirds of that, and before dawn it is empty because the line is
## not running. The minute before a set is due the crowd swells towards the cap, and it empties
## onto the train when the train takes it.
##
## Nothing here has a body: the crowd is drawn as two MultiMeshes and the player is the only
## thing in the station that collides with anything.

const CAP := 40
const SWELL := 1.35
const ARRIVAL_PULL_S := 60.0
const WALK_SPEED := 1.3
const GATE_SPEED := 0.7
const ARRIVE_M := 0.6

enum Phase { PAVEMENT, TO_GATE, ON_PLATFORM, BOARDED, ALIGHTED, TO_STREET, GONE }

var stations: Array = []      # {name, line, street: Vector2, gate: Vector2, platform: Vector2}
var density: DensityCurve
var service: TrainService
var timetable: Timetable
var agents: Array = []        # {id, station, phase, pos, target, waited, ride_left}
var boarded := 0
var alighted := 0
var spawned := 0
var despawned := 0

var _next_id := 1
var _time := 0.0


func setup(station_list: Array, density_data: DensityCurve, service_data: TrainService, timetable_data: Timetable) -> bool:
	stations = station_list
	density = density_data
	service = service_data
	timetable = timetable_data
	return not stations.is_empty() and density != null


## How many people are at a station: the hour's crowd, swollen by the people who came for the
## set that is due in `due` minutes.
func target_count(station: Dictionary, at_minutes: float, due: float = -1.0) -> int:
	var share := base_count(at_minutes, String(station.get("line", "")))
	if share <= 0:
		return 0
	if due >= 0.0 and due <= ARRIVAL_PULL_S / 60.0:
		var pull := 1.0 - due / (ARRIVAL_PULL_S / 60.0)
		share = int(round(float(share) * (1.0 + (SWELL - 1.0) * pull)))
	return clampi(share, 0, CAP)


## The half hour curve out of data/time/density.json, read as a fraction of its own peak and
## scaled to the station's cap. This is the number the street reads too, so the station is busy
## when the city is busy and shut when the line is shut.
func base_count(at_minutes: float, line: String = "") -> int:
	if density == null:
		return 0
	if line != "" and not _line_running(line, at_minutes):
		return 0
	var fraction: float = density.multiplier(at_minutes).y
	return clampi(int(round(float(CAP) * fraction)), 0, CAP)


func _line_running(line: String, at_minutes: float) -> bool:
	if timetable == null or line == "":
		return true
	return timetable.is_running(line, at_minutes)


## Minutes until the next set reaches this station, read off the trains the service is running
## right now. A set standing at the platform is due now; a set that has just left is not, so the
## crowd empties when the train goes and fills again for the next one. Negative when no route
## serves the station or nothing is running.
func minutes_until_arrival(station: Dictionary) -> float:
	if service == null:
		return -1.0
	var name := String(station.get("name", ""))
	var best := -1.0
	for train in service.snapshot():
		var route: Dictionary = service.route_by_id(String(train["route"]))
		if route.is_empty():
			continue
		var stop_m := -1.0
		for stop in route["stations"]:
			if String(stop["name"]) == name:
				stop_m = float(stop["m"])
				break
		if stop_m < 0.0:
			continue
		var ahead := (stop_m - float(train["d"])) * float(train["dir"])
		if ahead < 0.0:
			continue
		var minutes := ahead / maxf(float(route["speed"]) * 60.0, 0.01)
		if best < 0.0 or minutes < best:
			best = minutes
	return best


## A fresh day: no people, no counters.
func reset_life() -> void:
	agents.clear()
	boarded = 0
	alighted = 0
	spawned = 0
	despawned = 0
	_next_id = 1
	_time = 0.0


func step(delta_s: float, at_minutes: float) -> void:
	_time += delta_s
	var due := {}
	for station in stations:
		due[String(station["name"])] = minutes_until_arrival(station)
	for station in stations:
		_reconcile(station, at_minutes, float(due[String(station["name"])]))
	for agent in agents:
		_advance(agent, delta_s, float(due.get(String(agent["station"]), -1.0)), at_minutes)
	_remove_gone()


func _reconcile(station: Dictionary, at_minutes: float, due: float) -> void:
	var target := target_count(station, at_minutes, due)
	var here: Array = []
	for agent in agents:
		if String(agent["station"]) == String(station["name"]):
			here.append(agent)
	# Everyone in the station counts: on the pavement, in through the gate, waiting on the
	# platform. Only the people a set has taken are no longer the station's crowd.
	var waiting := 0
	for agent in here:
		var phase := int(agent["phase"])
		if phase == Phase.PAVEMENT or phase == Phase.TO_GATE or phase == Phase.ON_PLATFORM:
			waiting += 1
	while waiting < target:
		agents.append(_spawn(station))
		spawned += 1
		waiting += 1
	while waiting > target:
		var dropped := false
		for agent in here:
			if int(agent["phase"]) == Phase.PAVEMENT:
				agent["phase"] = Phase.GONE
				despawned += 1
				waiting -= 1
				dropped = true
				break
		if not dropped:
			break


func _spawn(station: Dictionary) -> Dictionary:
	var pavement: Vector2 = station.get("street", Vector2.ZERO)
	var offset := Vector2(cos(float(_next_id) * 2.399), sin(float(_next_id) * 2.399)) * 6.0
	var agent := {
		"id": _next_id,
		"station": String(station["name"]),
		"phase": Phase.PAVEMENT,
		"pos": pavement + offset,
		"target": pavement + offset,
		"waited": 0.0,
		"ride_left": 0.0,
		"yaw": 0.0,
		"through_gate": false,
	}
	_next_id += 1
	return agent


func _advance(agent: Dictionary, delta_s: float, due: float, at_minutes: float) -> void:
	var phase := int(agent["phase"])
	if phase == Phase.GONE:
		return
	var station := _station_named(String(agent["station"]))
	if station.is_empty():
		agent["phase"] = Phase.GONE
		return
	var speed := WALK_SPEED
	match phase:
		Phase.PAVEMENT:
			# Waiting on the pavement until a set is due, then in through the gate. When the
			# service cannot say, they go in after a few seconds rather than stand forever.
			agent["waited"] = float(agent["waited"]) + delta_s
			agent["target"] = station.get("gate", agent["pos"])
			var coming := due >= 0.0 and due <= ARRIVAL_PULL_S / 60.0
			if coming or due < 0.0 and float(agent["waited"]) > 5.0:
				agent["phase"] = Phase.TO_GATE
			return
		Phase.TO_GATE:
			agent["target"] = station.get("gate", agent["pos"])
			speed = GATE_SPEED
			if _at_target(agent):
				agent["through_gate"] = true
				agent["phase"] = Phase.ON_PLATFORM
				agent["target"] = station.get("platform", agent["pos"])
		Phase.ON_PLATFORM:
			agent["target"] = station.get("platform", agent["pos"])
			if _at_target(agent):
				agent["waited"] = float(agent["waited"]) + delta_s
			# When the line stops for the night the platform empties out the same gate it came in.
			if not _line_running(String(station.get("line", "")), at_minutes):
				agent["phase"] = Phase.ALIGHTED
		Phase.BOARDED:
			agent["ride_left"] = float(agent["ride_left"]) - delta_s
			if float(agent["ride_left"]) <= 0.0:
				agent["phase"] = Phase.ALIGHTED
				agent["target"] = station.get("gate", agent["pos"])
		Phase.ALIGHTED:
			agent["target"] = station.get("gate", agent["pos"])
			speed = GATE_SPEED
			if _at_target(agent):
				agent["phase"] = Phase.TO_STREET
				agent["target"] = station.get("street", agent["pos"])
		Phase.TO_STREET:
			agent["target"] = station.get("street", agent["pos"])
			if _at_target(agent):
				agent["phase"] = Phase.GONE
				despawned += 1
				return
	var to_target: Vector2 = agent["target"] - agent["pos"]
	if to_target.length() > 0.001:
		agent["yaw"] = atan2(to_target.x, to_target.y)
		agent["pos"] = agent["pos"] + to_target.normalized() * minf(speed * delta_s, to_target.length())


func _at_target(agent: Dictionary) -> bool:
	return (agent["target"] - agent["pos"]).length() <= ARRIVE_M


func _station_named(name: String) -> Dictionary:
	for station in stations:
		if String(station["name"]) == name:
			return station
	return {}


## A set standing at the platform takes on everyone waiting for it.
func board(station_name: String, capacity: int, ride_seconds: float) -> int:
	var took := 0
	for agent in agents:
		if took >= capacity:
			break
		if String(agent["station"]) != station_name:
			continue
		if int(agent["phase"]) != Phase.ON_PLATFORM:
			continue
		if not bool(agent["through_gate"]):
			continue
		agent["phase"] = Phase.BOARDED
		agent["ride_left"] = ride_seconds
		took += 1
		boarded += 1
	return took


## Everyone at the station who has not been taken by a set yet.
func station_count(station_name: String) -> int:
	var count := 0
	for agent in agents:
		var phase := int(agent["phase"])
		if String(agent["station"]) != station_name:
			continue
		if phase == Phase.PAVEMENT or phase == Phase.TO_GATE or phase == Phase.ON_PLATFORM:
			count += 1
	return count


func platform_count(station_name: String) -> int:
	var count := 0
	for agent in agents:
		if String(agent["station"]) == station_name and int(agent["phase"]) == Phase.ON_PLATFORM:
			count += 1
	return count


func riding_count() -> int:
	var count := 0
	for agent in agents:
		if int(agent["phase"]) == Phase.BOARDED:
			count += 1
	return count


func _remove_gone() -> void:
	var kept: Array = []
	for agent in agents:
		if int(agent["phase"]) != Phase.GONE:
			kept.append(agent)
	agents = kept


## Two layers and no bodies: the station crowd is two MultiMeshes, and the player's own body is
## the only thing in a station that collides.
func draw_calls() -> int:
	return 2


func bodies() -> int:
	return 0


func snapshot() -> Array:
	var out: Array = []
	for agent in agents:
		var pos: Vector2 = agent["pos"]
		out.append({
			"id": int(agent["id"]),
			"station": String(agent["station"]),
			"phase": int(agent["phase"]),
			"x": pos.x,
			"z": pos.y,
			"yaw": float(agent.get("yaw", 0.0)),
		})
	return out
