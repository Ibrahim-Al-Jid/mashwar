class_name TwoLeg
extends RefCounted
## The two-leg metro order: a job written as pickup, ride, drop-off.
##
## PLAN 3 and PHASES 5.1: a two-leg job is offered only when the two legs together beat driving
## the whole way, so the metro is a real choice and not decoration. The route is built here from
## the published line data, the timetable and the world layout. The fare, the ride time and the
## comparison are the economy's (scripts/economy/fares.gd), reached through exactly one call,
## so the two lanes meet in one place and nowhere else.
##
## What a two-leg order is, in this build: collect at a shop in this district, drive to the
## district's own station, park, ride the line to a station in another district, and the last
## stretch is on foot. The walk is in the fare module's own access time (street to platform at
## each end), so nothing here invents a walking distance. The district the ride ends in is not
## built in memory, so the drive the whole way is measured on the layout: the straight distance
## between the two stations, times the road factor a real street grid adds.

const LINE_PATHS := [
	"res://data/metro/line1.json",
	"res://data/metro/line2.json",
	"res://data/metro/line3.json",
]
## The one place this lane meets the economy's fare and ride model.
const FARES_PATH := "res://scripts/economy/fares.gd"
## Measured on the generated grid: a street route between two points is this much longer than
## the straight line between them. Used only for the drive the whole way, which crosses a
## district that is not in memory and so has no graph to path on.
const ROAD_FACTOR := 1.35
## A ride of one or two stations is not worth the walk down to the platform.
const MIN_HOPS := 2
## A ride is only offered when the drive it replaces is at least this long. Two hops and a 10 EGP
## ticket against a 1.4 km drive is not a choice worth putting in front of the player, and it is
## the shape that could be farmed: short enough that the ticket is small next to the driving it
## saves, so the ride out-earns the road. Measured before the rule, that was the one case in eight
## that did (102.72 net ridden against 96.01 driven).
const MIN_REPLACED_DRIVE_M := 3000.0
## How many destinations one offer will try before giving up on the metro.
const CANDIDATES_PER_OFFER := 6

var city: Dictionary = {}
var timetable: Timetable = null

var _fares: Script = null
var _lines: Dictionary = {}          # line_id -> {stations: Array[{name, index, district}], count: int}
var _station_pos: Dictionary = {}    # station name -> Vector2 in the world layout
var _station_lines: Dictionary = {}  # station name -> Array[String] line ids
var _district_stations: Dictionary = {}  # district id -> Array[String]
var _station_in := ""


## The line tables and the fare module are loaded once, so an offer costs no file reads.
func setup(city_data: Dictionary, timetable_data: Timetable) -> bool:
	city = city_data
	timetable = timetable_data
	_lines.clear()
	_station_pos.clear()
	_station_lines.clear()
	_district_stations.clear()
	_station_in = ""
	for path in LINE_PATHS:
		if not FileAccess.file_exists(path):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(parsed) != TYPE_DICTIONARY:
			continue
		var data: Dictionary = parsed
		var id := str(data.get("id", ""))
		if id.is_empty():
			continue
		_lines[id] = {"stations": data.get("stations", []), "count": int(data.get("station_count", 0))}
		for row in data.get("stations", []):
			if typeof(row) != TYPE_DICTIONARY:
				continue
			var station: Dictionary = row
			var name := str(station.get("name", ""))
			if name.is_empty():
				continue
			if not _station_lines.has(name):
				_station_lines[name] = []
			(_station_lines[name] as Array).append(id)
	var layout := WorldLayout.shared()
	for station in layout.stations:
		_station_pos[str(station["name"])] = station["pos"]
	for district in layout.districts:
		_district_stations[str(district["id"])] = district["stations"]
	var spec: Dictionary = city.get("spec", {})
	var names: Array = _district_stations.get(str(spec.get("id", "")), [])
	if not names.is_empty():
		_station_in = str(names[0])
	if ResourceLoader.exists(FARES_PATH):
		_fares = load(FARES_PATH)
	return available()


## True when the route can be built at all: the line tables, the timetable and the fare module
## are all here. Until the fare module is in this tree the generator offers one-leg jobs only,
## which is why this is asked rather than assumed.
func available() -> bool:
	return _fares != null and timetable != null and not _lines.is_empty() \
		and not _station_in.is_empty() and city.has("station")


func station_in() -> String:
	return _station_in


## The destinations this district's line reaches, nearest hop count first.
func destinations() -> Array:
	var out: Array = []
	if _station_in.is_empty():
		return out
	var home_index := -1
	for line in _station_lines.get(_station_in, []):
		var row: Dictionary = _lines.get(str(line), {})
		for station in row.get("stations", []):
			if str(station.get("name", "")) == _station_in:
				home_index = int(station.get("index", 0))
				break
		if home_index < 0:
			continue
		for station in row.get("stations", []):
			var name := str(station.get("name", ""))
			if name.is_empty() or name == _station_in:
				continue
			var hops := absi(int(station.get("index", 0)) - home_index)
			if hops < MIN_HOPS:
				continue
			out.append({
				"name": name,
				"line": str(line),
				"hops": hops,
				"district": str(station.get("district", "")),
				"world_m": _world_distance(_station_in, name),
			})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["world_m"]) > float(b["world_m"]))
	return out


## Try to turn a one-leg job into a two-leg one. Returns an empty dictionary when no destination
## beats driving the whole way, which is the rule the plan sets: the metro is offered only when
## it is the better route.
func plan(job: Job, at_minutes: float, vehicle: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	if not available() or job == null:
		return {}
	if not timetable.is_system_running(at_minutes):
		return {}
	var station_node := int((city["station"] as Dictionary).get("node", -1))
	if station_node < 0:
		return {}
	var to_station := _drive_m(job.pickup, station_node)
	if to_station < 0.0:
		return {}
	var all := destinations()
	if all.is_empty():
		return {}
	var start := rng.randi() % all.size() if rng != null else 0
	var best := {}
	var best_net := -INF
	for step in mini(CANDIDATES_PER_OFFER, all.size()):
		var candidate: Dictionary = all[(start + step) % all.size()]
		var built := _build(job, candidate, to_station, at_minutes, vehicle)
		if built.is_empty():
			continue
		var compare: Dictionary = built["compare"]
		var metro_net := float((compare["metro"] as Dictionary).get("net_per_hour", -INF))
		var drive_net := float((compare["drive"] as Dictionary).get("net_per_hour", -INF))
		if metro_net <= drive_net:
			continue
		if metro_net > best_net:
			best_net = metro_net
			best = built
	return best


## One destination, priced both ways.
func _build(job: Job, candidate: Dictionary, to_station: float, at_minutes: float, vehicle: Dictionary) -> Dictionary:
	var line := str(candidate["line"])
	var hops := int(candidate["hops"])
	var row: Dictionary = _lines.get(line, {})
	var station_count := int(row.get("count", 0))
	var out_name := str(candidate["name"])
	var world_m := float(candidate["world_m"])
	if station_count < 2 or world_m <= 0.0:
		return {}
	var ride_m := world_m
	var whole_way_m := to_station + road_factor() * world_m
	# The drive the ride replaces has to be long enough to be worth the choice.
	if whole_way_m < MIN_REPLACED_DRIVE_M:
		return {}
	var metro_leg := {
		"drive_to_station_m": to_station,
		"drive_from_station_m": 0.0,
		"jumps": hops,
		"interchanges": 0,
		"hops": hops,
		"headway_min": timetable.headway_minutes(line, at_minutes),
		"run_min": timetable.run_minutes(line),
		"station_count": station_count,
		"dwell_s": timetable.dwell_seconds(line),
	}
	var quoted := {
		"base_fee": job.base_fee,
		"distance_m": to_station + ride_m,
		"time_limit_s": job.time_limit_s,
	}
	var drive := {"distance_m": whole_way_m, "pace_mps": 6.0}
	var compare: Dictionary = _fares.call("compare_two_leg", quoted, vehicle, drive, metro_leg)
	if typeof(compare) != TYPE_DICTIONARY or compare.is_empty():
		return {}
	return {
		"station_in": _station_in,
		"station_out": out_name,
		"line": line,
		"hops": hops,
		"world_m": world_m,
		"ride_m": ride_m,
		"to_station_m": to_station,
		"whole_way_m": whole_way_m,
		"compare": compare,
		"fare": float(compare.get("fare", 0.0)),
		"parking": float(compare.get("parking", 0.0)),
		"ride_game_min": float(compare.get("ride_game_min", 0.0)),
	}


## What the job card and the save both need to know about the ride, without the comparison.
func describe(built: Dictionary) -> Dictionary:
	var compare: Dictionary = built.get("compare", {})
	var metro_route: Dictionary = compare.get("metro", {})
	var drive_route: Dictionary = compare.get("drive", {})
	return {
		"station_in": str(built.get("station_in", "")),
		"station_out": str(built.get("station_out", "")),
		"line": str(built.get("line", "")),
		"hops": int(built.get("hops", 0)),
		"ride_game_min": float(built.get("ride_game_min", 0.0)),
		"ride_real_s": float(compare.get("ride_real_s", 0.0)),
		"fare": float(built.get("fare", 0.0)),
		"parking": float(built.get("parking", 0.0)),
		"ride_m": float(built.get("ride_m", 0.0)),
		"to_station_m": float(built.get("to_station_m", 0.0)),
		"whole_way_m": float(built.get("whole_way_m", 0.0)),
		"metro_net_per_hour": float(metro_route.get("net_per_hour", 0.0)),
		"drive_net_per_hour": float(drive_route.get("net_per_hour", 0.0)),
		"metro_net": float(metro_route.get("net", 0.0)),
		"drive_net": float(drive_route.get("net", 0.0)),
		"metro_elapsed_s": float(metro_route.get("elapsed_s", 0.0)),
		"drive_elapsed_s": float(drive_route.get("elapsed_s", 0.0)),
	}


## The road is longer than the straight line. The economy's own metro data carries the factor it
## uses for the same comparison, so that one is taken when it is there; the measured one here is
## the fallback for a tree where the fare module has not landed.
func road_factor() -> float:
	if _fares != null and _fares.has_method("metro"):
		var entry: Variant = _fares.call("metro")
		if typeof(entry) == TYPE_DICTIONARY:
			var found := float((entry as Dictionary).get("road_distance_factor", 0.0))
			if found > 0.0:
				return found
	return ROAD_FACTOR


func _world_distance(a: String, b: String) -> float:
	if not _station_pos.has(a) or not _station_pos.has(b):
		return 0.0
	return (_station_pos[a] as Vector2).distance_to(_station_pos[b])


func _drive_m(from_node: int, to_node: int) -> float:
	var graph: CityGraph = city.get("graph", null)
	if graph == null or from_node < 0 or to_node < 0:
		return -1.0
	var path := graph.path(from_node, to_node)
	if path.size() < 2:
		return -1.0
	return graph.path_length(path)
