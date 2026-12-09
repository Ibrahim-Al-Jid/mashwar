class_name DistrictSpec
extends RefCounted
## A district is a data file, not hand-placed geometry. This reads one and checks it.

const DISTRICT_DIR := "res://data/districts"
const STATIONS_PATH := "res://data/metro/station_positions.json"
const REQUIRED := ["id", "name", "size_m", "block_size_m", "street_width_m", "building_height_m",
	"lot_depth_m", "density", "palette", "props", "stations"]

static func load_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("DistrictSpec: no such file %s" % path)
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("DistrictSpec: cannot open %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("DistrictSpec: %s is not a JSON object" % path)
		return {}
	var spec: Dictionary = parsed
	var missing: Array = []
	for key in REQUIRED:
		if not spec.has(key):
			missing.append(key)
	if not missing.is_empty():
		push_error("DistrictSpec: %s is missing %s" % [path, ", ".join(missing)])
		return {}
	return spec


static func size(spec: Dictionary) -> Vector2:
	var pair: Array = spec["size_m"]
	return Vector2(float(pair[0]), float(pair[1]))


static func range_of(spec: Dictionary, key: String) -> Vector2:
	var pair: Array = spec.get(key, [0, 0])
	return Vector2(float(pair[0]), float(pair[1]))


## Every district the game ships, in the order the lines reach them. The list is the district
## directory, not a literal: a written-out list goes stale the moment a district is added, and
## then the layout builds a city without it while every test that reads the files still passes.
static func all_ids() -> Array:
	var found: Array = []
	for file_name in DirAccess.get_files_at(DISTRICT_DIR):
		if str(file_name).get_extension().to_lower() == "json":
			found.append(str(file_name).get_basename())
	var ranked: Array = []
	for id in line_order():
		if found.has(id) and not ranked.has(id):
			ranked.append(id)
	var rest: Array = []
	for id in found:
		if not ranked.has(id):
			rest.append(id)
	rest.sort()
	return ranked + rest


## The districts in the order the metro reaches them, Line 1 then 2 then 3, so a layout built
## from this list places them in the order a player unlocks them rather than alphabetically.
static func line_order() -> Array:
	var out: Array = []
	var file := FileAccess.open(STATIONS_PATH, FileAccess.READ)
	if file == null:
		return out
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return out
	var lines: Dictionary = (parsed as Dictionary).get("lines", {})
	var keys := lines.keys()
	keys.sort()
	for key in keys:
		var stations: Array = (lines[key] as Dictionary).get("stations", [])
		var ordered := stations.duplicate()
		ordered.sort_custom(func(a: Variant, b: Variant) -> bool:
			return int((a as Dictionary).get("index", 0)) < int((b as Dictionary).get("index", 0)))
		for entry in ordered:
			var district: Variant = (entry as Dictionary).get("district", null)
			if typeof(district) == TYPE_STRING and not out.has(String(district)):
				out.append(String(district))
	return out


static func load_id(id: String) -> Dictionary:
	return load_file("res://data/districts/%s.json" % id)


static func stations(spec: Dictionary) -> Array:
	return spec.get("stations", [])


## A district has to look like itself and not like its neighbour: palette, block size,
## street width and density together are what a player reads from a screenshot.
static func look_signature(spec: Dictionary) -> String:
	return "%s|%s|%s|%.2f" % [str(spec.get("palette", [])), str(spec.get("block_size_m", [])),
		str(spec.get("street_width_m", [])), float(spec.get("density", 0.0))]
