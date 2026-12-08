class_name DistrictSpec
extends RefCounted
## A district is a data file, not hand-placed geometry. This reads one and checks it.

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


## Every district file the game ships, in unlock order.
static func all_ids() -> Array:
	return ["ain_shams", "matariya", "el_marg", "shubra", "downtown", "heliopolis", "nasr_city"]


static func load_id(id: String) -> Dictionary:
	return load_file("res://data/districts/%s.json" % id)


static func stations(spec: Dictionary) -> Array:
	return spec.get("stations", [])


## A district has to look like itself and not like its neighbour: palette, block size,
## street width and density together are what a player reads from a screenshot.
static func look_signature(spec: Dictionary) -> String:
	return "%s|%s|%s|%.2f" % [str(spec.get("palette", [])), str(spec.get("block_size_m", [])),
		str(spec.get("street_width_m", [])), float(spec.get("density", 0.0))]
