class_name WorldLayout
extends RefCounted
## One world, built from where the stations really are.
##
## Every station on the three lines has a published latitude and longitude. They are
## projected once, at a single scale, into the game's ground plane: one game metre for every
## five real metres. Nothing is evenly spaced and nothing is invented, so the gap between two
## stations keeps its real proportion to the rest of the line, and the districts sit where
## their own stations are.

const SCALE := 0.2  # one game metre per five real metres
const M_PER_DEG_LAT := 110574.0
const M_PER_DEG_LON := 111320.0
const DISTRICT_MARGIN_M := 90.0
const MIN_DISTRICT_M := 260.0

var origin_lat := 0.0
var origin_lon := 0.0
var stations: Array = []   # {name, lines: Array, lat, lon, pos: Vector2}
var districts: Array = []  # {id, name, centre: Vector2, size: Vector2, stations: Array}
var bounds := Rect2()

static var _shared: WorldLayout = null


static func shared() -> WorldLayout:
	if _shared == null:
		_shared = build()
	return _shared


static func reload() -> void:
	_shared = null


## Real degrees to game metres, equirectangular around the middle of the network. At this
## latitude the error of a flat projection over 45 km is a few metres, well under one chunk.
func project(lat: float, lon: float) -> Vector2:
	var x := (lon - origin_lon) * M_PER_DEG_LON * cos(deg_to_rad(origin_lat)) * SCALE
	var z := -(lat - origin_lat) * M_PER_DEG_LAT * SCALE
	return Vector2(x, z)


static func build() -> WorldLayout:
	var layout := WorldLayout.new()
	var geo: Dictionary = _geo()
	var sum_lat := 0.0
	var sum_lon := 0.0
	var count := 0
	for line_id in geo:
		for s in geo[line_id]["stations"]:
			sum_lat += float(s["lat"])
			sum_lon += float(s["lon"])
			count += 1
	if count == 0:
		push_error("world: no station coordinates")
		return layout
	layout.origin_lat = sum_lat / float(count)
	layout.origin_lon = sum_lon / float(count)

	var by_name := {}
	for line_id in geo:
		for s in geo[line_id]["stations"]:
			var name := String(s["name"])
			if not by_name.has(name):
				var entry := {"name": name, "lines": [], "lat": float(s["lat"]),
					"lon": float(s["lon"]), "pos": layout.project(float(s["lat"]), float(s["lon"]))}
				by_name[name] = entry
				layout.stations.append(entry)
			(by_name[name]["lines"] as Array).append(line_id)

	layout._place_districts(by_name)
	var min_p := Vector2(INF, INF)
	var max_p := Vector2(-INF, -INF)
	for d in layout.districts:
		var rect := Rect2((d["centre"] as Vector2) - (d["size"] as Vector2) * 0.5, d["size"])
		min_p = Vector2(minf(min_p.x, rect.position.x), minf(min_p.y, rect.position.y))
		max_p = Vector2(maxf(max_p.x, rect.end.x), maxf(max_p.y, rect.end.y))
	layout.bounds = Rect2(min_p, max_p - min_p)
	return layout


func _place_districts(by_name: Dictionary) -> void:
	for id in DistrictSpec.all_ids():
		var spec := DistrictSpec.load_id(id)
		var names: Array = []
		for s in spec.get("stations", []):
			names.append(String(s["name"]))
		var min_p := Vector2(INF, INF)
		var max_p := Vector2(-INF, -INF)
		var inside: Array = []
		for name in names:
			if not by_name.has(name):
				continue
			var pos: Vector2 = by_name[name]["pos"]
			inside.append(name)
			min_p = Vector2(minf(min_p.x, pos.x), minf(min_p.y, pos.y))
			max_p = Vector2(maxf(max_p.x, pos.x), maxf(max_p.y, pos.y))
		if inside.is_empty():
			continue
		var centre := (min_p + max_p) * 0.5
		var size := Vector2(maxf(max_p.x - min_p.x + DISTRICT_MARGIN_M * 2.0, MIN_DISTRICT_M),
			maxf(max_p.y - min_p.y + DISTRICT_MARGIN_M * 2.0, MIN_DISTRICT_M))
		districts.append({"id": id, "name": String(spec["name"]), "centre": centre,
			"size": size, "stations": inside})
	_clip_patches()


## Two districts must not build the same ground twice. Each patch keeps the size its stations
## ask for, cut back to the distance to the nearest other district centre.
func _clip_patches() -> void:
	for d in districts:
		var limit := INF
		for other in districts:
			if String(other["id"]) == String(d["id"]):
				continue
			limit = minf(limit, (d["centre"] as Vector2).distance_to(other["centre"]))
		var size: Vector2 = d["size"]
		if limit != INF:
			size = Vector2(minf(size.x, limit), minf(size.y, limit))
		d["patch"] = Vector2(maxf(size.x, MIN_DISTRICT_M * 0.5), maxf(size.y, MIN_DISTRICT_M * 0.5))


func station_named(name: String) -> Dictionary:
	for s in stations:
		if String(s["name"]) == name:
			return s
	return {}


func district(id: String) -> Dictionary:
	for d in districts:
		if String(d["id"]) == id:
			return d
	return {}


## Which district a world position belongs to: the district with the nearest station. Districts
## fan out around the centre of the network, so their neighbourhoods meet rather than sitting in
## separate boxes, and a position between two of them belongs to the closer one.
func district_of(pos: Vector2) -> String:
	var best := ""
	var best_distance := INF
	for d in districts:
		for name in d["stations"]:
			var station := station_named(String(name))
			if station.is_empty():
				continue
			var distance: float = (station["pos"] as Vector2).distance_squared_to(pos)
			if distance < best_distance:
				best_distance = distance
				best = String(d["id"])
	return best


## How long a line is in the game's metres, measured through its stations. A line with legs
## (Line 3 has two western ones) is measured along each leg, plus the run from each leg's end
## into the trunk, which is where they join.
func line_length(line_id: String) -> float:
	var data: Dictionary = MetroAlignment.line(line_id)
	var order: Array = []
	var trunk_start := Vector2.INF
	for s in data.get("stations", []):
		var station := station_named(String(s["name"]))
		if station.is_empty():
			continue
		var leg := String(s.get("leg", "trunk"))
		order.append({"pos": station["pos"], "leg": leg})
		if leg == "trunk" and trunk_start == Vector2.INF:
			trunk_start = station["pos"]
	var total := 0.0
	var last_of_leg := {}
	for i in range(1, order.size()):
		if String(order[i]["leg"]) == String(order[i - 1]["leg"]):
			total += (order[i - 1]["pos"] as Vector2).distance_to(order[i]["pos"])
		last_of_leg[String(order[i - 1]["leg"])] = order[i - 1]["pos"]
	if not order.is_empty():
		last_of_leg[String(order[order.size() - 1]["leg"])] = order[order.size() - 1]["pos"]
	for leg in last_of_leg:
		if leg != "trunk" and trunk_start != Vector2.INF:
			total += (last_of_leg[leg] as Vector2).distance_to(trunk_start)
	return total


static func _geo() -> Dictionary:
	var file := FileAccess.open("res://data/metro/stations-geo.json", FileAccess.READ)
	if file == null:
		push_error("world: cannot open data/metro/stations-geo.json")
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		return parsed.get("lines", {})
	return {}
