class_name MetroAlignment
extends RefCounted
## Where the three real lines sit on a district, in line order.
##
## The line files hold the facts: the order of the stations, which district each one is
## in, and whether its stretch of track runs underground, at grade or on a viaduct. This
## class turns those facts into geometry: each station is snapped onto a street, joined to
## the road graph as an entrance and a platform, and consecutive stations are joined by a
## track that follows the streets between them rather than cutting through blocks.

const DEPTH_UNDERGROUND := "underground"
const DEPTH_AT_GRADE := "at_grade"
const DEPTH_ELEVATED := "elevated"
## The more built structure wins a segment between two stations: a viaduct and a tunnel
## both beat open track, which is what makes the Shubra viaduct and the tunnelled core
## visible as themselves rather than as a transition.
const DEPTH_RANK := {"at_grade": 0, "elevated": 1, "underground": 2}

const LINE_IDS := ["line1", "line2", "line3"]
const TRACK_WIDTH_M := 9.0
const DECK_HEIGHT_M := 9.0
const SNAP_LIMIT_M := 140.0

var district_id := ""
var size := Vector2.ZERO
var stations: Array = []   # {name, pos, depth, lines: Array[String], entrance, platform}
var segments: Array = []   # {line, from, to, depth, length, points: PackedVector2Array, straight}
var lines: Array = []      # {id, name, colour, stations: Array[String], length}

const STATION_DIR := "res://data/metro/stations"

static var _cache := {}
static var _arabic := {}
static var _station_files := {}


## A station's Arabic name, read from the station's own file. The names are the real ones the
## network uses, so signage reads the station and nothing generates a name.
static func arabic_name(station_name: String) -> String:
	_load_station_files()
	return str((_station_files.get(station_name, {}) as Dictionary).get("name_ar", ""))


## Every Arabic station name in the roster, so signage can be sized to the tallest form the
## font draws rather than to a Latin cap height.
static func arabic_names() -> Array:
	_load_station_files()
	var names: Array = []
	for station_name in _station_files:
		var arabic := str((_station_files[station_name] as Dictionary).get("name_ar", ""))
		if not arabic.is_empty():
			names.append(arabic)
	return names


## The longest Arabic station name in the roster. Signage is sized from it, so a sign that fits the
## shortest name cannot clip the longest one.
static func longest_arabic_name() -> String:
	_load_station_files()
	var longest := ""
	for station_name in _station_files:
		var arabic := str((_station_files[station_name] as Dictionary).get("name_ar", ""))
		if arabic.length() > longest.length():
			longest = arabic
	return longest


## The station files are the roster: one file per station, derived from the line data and the geo
## data and checked against both by tests/station_files_test.gd. Read once.
static func _load_station_files() -> void:
	if not _station_files.is_empty():
		return
	var dir := DirAccess.open(STATION_DIR)
	if dir == null:
		push_error("metro: cannot open %s" % STATION_DIR)
		return
	for file_name in dir.get_files():
		if not file_name.ends_with(".json"):
			continue
		var file := FileAccess.open("%s/%s" % [STATION_DIR, file_name], FileAccess.READ)
		if file == null:
			continue
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		file.close()
		if parsed is Dictionary and (parsed as Dictionary).has("name"):
			_station_files[str((parsed as Dictionary).get("name", ""))] = parsed


## One line's stations, in line order, read from the station files.
static func _stations_for(line_id: String) -> Array:
	_load_station_files()
	var out: Array = []
	for station_name in _station_files:
		var station: Dictionary = _station_files[station_name]
		for entry in station.get("lines", []):
			var on_line: Dictionary = entry
			if str(on_line.get("id", "")) != line_id:
				continue
			out.append({
				"name": str(station["name"]),
				"index": int(on_line.get("index", 0)),
				"district": str(on_line.get("district", "")),
				"depth": str(on_line.get("depth", DEPTH_AT_GRADE)),
				"at": on_line.get("at", [0.5, 0.5]),
			})
	out.sort_custom(func(a, b): return int(a["index"]) < int(b["index"]))
	return out


static func reload() -> void:
	_cache.clear()
	_station_files.clear()
	_arabic.clear()


## One line: its name, its colour and its termini from the line file, and its stations from the
## station files. The line file no longer decides who stands on the line, so the roster has one
## place to change.
static func line(line_id: String) -> Dictionary:
	if _cache.is_empty():
		for id in LINE_IDS:
			var path := "res://data/metro/%s.json" % id
			var file := FileAccess.open(path, FileAccess.READ)
			if file == null:
				push_error("metro: cannot open %s" % path)
				continue
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			if parsed is Dictionary:
				_cache[id] = parsed
	var entry: Dictionary = _cache.get(line_id, {})
	if entry.is_empty():
		return {}
	var out := entry.duplicate(true)
	out["stations"] = _stations_for(line_id)
	return out


static func all_lines() -> Array:
	var out: Array = []
	for id in LINE_IDS:
		var entry := line(id)
		if not entry.is_empty():
			out.append(entry)
	return out


## Every station on the three lines, in line order, whether or not its district is built.
static func every_station() -> Array:
	var out: Array = []
	for entry in all_lines():
		for s in entry.get("stations", []):
			out.append({"name": str(s["name"]), "line": str(entry["id"]),
				"index": int(s["index"]), "district": str(s.get("district", "")),
				"depth": str(s.get("depth", DEPTH_AT_GRADE))})
	return out


func build(city: Dictionary) -> void:
	stations.clear()
	segments.clear()
	lines.clear()
	var graph: CityGraph = city["graph"]
	district_id = str(graph.district_id)
	size = city["size"]

	# The stations of each line that stand in this district, in line order.
	var per_line: Array = []
	for entry in all_lines():
		var here: Array = []
		for s in entry.get("stations", []):
			if str(s.get("district", "")) == district_id:
				here.append(s)
		if not here.is_empty():
			per_line.append({"data": entry, "stations": here})

	for group in per_line:
		var entry: Dictionary = group["data"]
		var names: Array = []
		for s in group["stations"]:
			var name := str(s["name"])
			var pos := _snap_to_road(graph, Vector2(
				float(s["at"][0]) * size.x, float(s["at"][1]) * size.y))
			var station := _station_named(name)
			if station.is_empty():
				station = _add_station(graph, name, pos, str(s.get("depth", DEPTH_AT_GRADE)))
				stations.append(station)
			if not station["lines"].has(str(entry["id"])):
				station["lines"].append(str(entry["id"]))
				station["depth_by_line"][str(entry["id"])] = str(s.get("depth", DEPTH_AT_GRADE))
				# A second line at a station gets its own platform, joined to the first by a
				# footpath inside the building: an interchange is one place, not two stations
				# that happen to be near each other.
				if (station["lines"] as Array).size() > 1:
					_add_platform(graph, station)
			names.append(name)

		var total := 0.0
		for i in range(1, names.size()):
			var a: Dictionary = _station_named(str(names[i - 1]))
			var b: Dictionary = _station_named(str(names[i]))
			var route := _route(graph, a, b)
			total += route["length"]
			segments.append({
				"line": str(entry["id"]),
				"from": str(a["name"]), "to": str(b["name"]),
				"depth": _deeper(str(a["depth_by_line"][entry["id"]]), str(b["depth_by_line"][entry["id"]])),
				"length": route["length"], "points": route["points"],
				"straight": route["straight"],
			})
		lines.append({"id": str(entry["id"]), "name": str(entry["name"]),
			"colour": str(entry["colour"]), "stations": names, "length": total})
	_build_slices(per_line, graph)


## Rail for a district the line only passes once through. A segment built from two stations of the
## same district cannot exist where the district carries one station, and a platform with no rail
## is a set that stands at it and never leaves. The line is a published polyline of real stations,
## so the piece this district draws is the line's own path clipped to the district: in from the
## boundary towards the station, and out again towards the next one.
func _build_slices(per_line: Array, graph: CityGraph) -> void:
	var layout := WorldLayout.shared()
	if layout.districts.is_empty() or stations.is_empty():
		return
	var here: Dictionary = {}
	for d in layout.districts:
		if String(d["id"]) == district_id:
			here = d
	if here.is_empty():
		return
	# One translation for the district, from its own stations: the rail has to pass through the
	# platform the station builder draws, and that platform is placed from the district's own
	# authored position, not from the projected one.
	var offset := Vector2.ZERO
	var counted := 0
	for entry in stations:
		var world := layout.station_named(String(entry["name"]))
		if world.is_empty():
			continue
		offset += (entry["pos"] as Vector2) - (world["pos"] as Vector2)
		counted += 1
	if counted == 0:
		return
	offset /= float(counted)
	var rect := Rect2((here["centre"] as Vector2) - (here["size"] as Vector2) * 0.5, here["size"])
	for group in per_line:
		var entry: Dictionary = group["data"]
		var line_id := str(entry["id"])
		var names: Array = []
		var depths: Array = []
		for s in group["stations"]:
			names.append(String(s["name"]))
			depths.append(str(s.get("depth", DEPTH_AT_GRADE)))
		if names.size() != 1:
			continue
		var path: Array = []
		for s in (entry.get("stations", []) as Array):
			var world := layout.station_named(String((s as Dictionary)["name"]))
			if not world.is_empty():
				path.append({"name": String((s as Dictionary)["name"]), "pos": world["pos"]})
		var at := -1
		for i in path.size():
			if String((path[i] as Dictionary)["name"]) == String(names[0]):
				at = i
		if at < 0:
			continue
		for step in [-1, 1]:
			var other: int = at + int(step)
			if other < 0 or other >= path.size():
				continue
			var a: Vector2 = path[at]["pos"] + offset
			var b: Vector2 = path[other]["pos"] + offset
			var clipped := _clip_segment(a, b, Rect2(rect.position + offset, rect.size))
			if clipped.is_empty():
				continue
			# The end of the slice at the boundary, and the station it runs to.
			var far: Vector2 = clipped[1] if step > 0 else clipped[0]
			var here_pos: Vector2 = (clipped[0] if step > 0 else clipped[1])
			if here_pos.distance_to(far) < 1.0:
				continue
			# A rail follows the streets, like the segments between two stations of one district:
			# a straight run from the boundary to the station draws a track through the blocks
			# between them. Where the graph gives no path the segment is flagged, and the metro
			# test fails on it rather than shipping a line through a building.
			var points := PackedVector2Array([here_pos])
			var straight := false
			var from_j := graph.nearest_node(here_pos, [CityGraph.NodeKind.JUNCTION])
			var to_j := graph.nearest_node(far, [CityGraph.NodeKind.JUNCTION])
			if from_j >= 0 and to_j >= 0 and from_j != to_j:
				var ids := graph.path(from_j, to_j)
				if ids.size() >= 2:
					for id in ids:
						points.append(graph.node_pos(id))
				else:
					straight = true
			else:
				straight = true
			points.append(far)
			var length := 0.0
			for i in range(1, points.size()):
				length += points[i - 1].distance_to(points[i])
			segments.append({
				"line": line_id,
				"from": String(names[0]) if step > 0 else String(path[other]["name"]),
				"to": String(path[other]["name"]) if step > 0 else String(names[0]),
				"depth": String(depths[0]),
				"length": length,
				"points": points, "straight": straight,
			})


## Where a straight run between two stations crosses the district's own rectangle. The piece
## inside is what this district draws; the piece outside belongs to its neighbour.
static func _clip_segment(a: Vector2, b: Vector2, rect: Rect2) -> Array:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	for axis in 2:
		var p: float = d.x if axis == 0 else d.y
		var a_axis: float = a.x if axis == 0 else a.y
		var lo: float = rect.position.x if axis == 0 else rect.position.y
		var hi: float = rect.end.x if axis == 0 else rect.end.y
		if absf(p) < 0.0001:
			if a_axis < lo or a_axis > hi:
				return []
			continue
		var u0 := (lo - a_axis) / p
		var u1 := (hi - a_axis) / p
		if u0 > u1:
			var swap := u0
			u0 = u1
			u1 = swap
		t0 = maxf(t0, u0)
		t1 = minf(t1, u1)
		if t0 > t1:
			return []
	return [a + d * t0, a + d * t1]


func station_named(name: String) -> Dictionary:
	return _station_named(name)


func line_named(line_id: String) -> Dictionary:
	for entry in lines:
		if str(entry["id"]) == line_id:
			return entry
	return {}


func interchange_count() -> int:
	var count := 0
	for s in stations:
		if (s["lines"] as Array).size() > 1:
			count += 1
	return count


func _station_named(name: String) -> Dictionary:
	for s in stations:
		if str(s["name"]) == name:
			return s
	return {}


func _add_station(graph: CityGraph, name: String, pos: Vector2, depth: String) -> Dictionary:
	var entrance := graph.add_node(CityGraph.NodeKind.STATION_ENTRANCE, pos, {"name": name})
	var platform_pos := pos + Vector2(0, 8.0)
	var platform := graph.add_node(CityGraph.NodeKind.PLATFORM, platform_pos, {"name": name})
	graph.add_edge(entrance, platform, CityGraph.EdgeKind.FOOTPATH, 4.0)
	var junction := graph.nearest_node(pos, [CityGraph.NodeKind.JUNCTION])
	if junction >= 0:
		graph.add_edge(entrance, junction, CityGraph.EdgeKind.FOOTPATH, 3.0)
	return {"name": name, "name_ar": arabic_name(name), "pos": pos, "depth": depth, "lines": [],
		"entrance": entrance, "platform": platform, "platforms": [platform], "depth_by_line": {}}


func _add_platform(graph: CityGraph, station: Dictionary) -> void:
	var platforms: Array = station["platforms"]
	var offset := Vector2(0, 8.0) * (float(platforms.size()) + 1.0)
	var node := graph.add_node(CityGraph.NodeKind.PLATFORM, (station["pos"] as Vector2) + offset,
		{"name": station["name"]})
	graph.add_edge(int(platforms[platforms.size() - 1]), node, CityGraph.EdgeKind.FOOTPATH, 5.0)
	platforms.append(node)


func _route(graph: CityGraph, a: Dictionary, b: Dictionary) -> Dictionary:
	var points := PackedVector2Array([a["pos"]])
	var straight := false
	var from_j := graph.nearest_node(a["pos"], [CityGraph.NodeKind.JUNCTION])
	var to_j := graph.nearest_node(b["pos"], [CityGraph.NodeKind.JUNCTION])
	if from_j >= 0 and to_j >= 0 and from_j != to_j:
		var ids := graph.path(from_j, to_j)
		if ids.size() >= 2:
			for id in ids:
				points.append(graph.node_pos(id))
		else:
			straight = true
	else:
		straight = true
	points.append(b["pos"])
	var length := 0.0
	for i in range(1, points.size()):
		length += points[i - 1].distance_to(points[i])
	return {"points": points, "length": length, "straight": straight}


## A station stands on a street, not in the middle of a block: pull the authored position
## onto the nearest road centreline.
func _snap_to_road(graph: CityGraph, p: Vector2) -> Vector2:
	var best := p
	var best_distance := SNAP_LIMIT_M
	for edge in graph.edges:
		if int(edge["kind"]) != CityGraph.EdgeKind.ROAD:
			continue
		var a: Vector2 = graph.node_pos(int(edge["a"]))
		var b: Vector2 = graph.node_pos(int(edge["b"]))
		var closest := Geometry2D.get_closest_point_to_segment(p, a, b)
		var distance := p.distance_to(closest)
		if distance < best_distance:
			best_distance = distance
			best = closest
	return best


## How far a point sits from the nearest road centreline, for the tests and for anything
## that wants to know whether a station really landed on a street.
static func distance_to_road(graph: CityGraph, p: Vector2) -> float:
	var best := INF
	for edge in graph.edges:
		if int(edge["kind"]) != CityGraph.EdgeKind.ROAD:
			continue
		var a: Vector2 = graph.node_pos(int(edge["a"]))
		var b: Vector2 = graph.node_pos(int(edge["b"]))
		var closest := Geometry2D.get_closest_point_to_segment(p, a, b)
		best = minf(best, p.distance_to(closest))
	return best


func _deeper(a: String, b: String) -> String:
	return a if int(DEPTH_RANK.get(a, 1)) >= int(DEPTH_RANK.get(b, 1)) else b
