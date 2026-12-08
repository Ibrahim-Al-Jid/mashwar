class_name StreetSection
extends RefCounted
## The cross-section of a street, from one table.
##
## A street's total width is what the road graph carries. This splits it, in the order you
## would cross it: carriageway in the middle, then a bicycle lane, then parking bays at the
## kerb, then the sidewalk, then the building frontage. Nothing here is a number scattered in
## code, and the carriageway width that comes out of it is the width the microbus refuses and
## the sidewalk is laid from.

const DATA_PATH := "res://data/streets/classes.json"

static var _table: Dictionary = {}


static func table() -> Dictionary:
	if _table.is_empty():
		var file := FileAccess.open(DATA_PATH, FileAccess.READ)
		if file == null:
			push_error("streets: cannot open %s" % DATA_PATH)
			return {}
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		if parsed is Dictionary:
			_table = parsed
	return _table


static func reload() -> void:
	_table = {}


static func classes() -> Array:
	return table().get("classes", [])


static func class_for(total_width: float) -> Dictionary:
	var best: Dictionary = {}
	for entry in classes():
		if total_width >= float(entry["min_total_m"]):
			if best.is_empty() or float(entry["min_total_m"]) > float(best["min_total_m"]):
				best = entry
	return best


## The parts of a street of this total width, in metres.
static func of(total_width: float) -> Dictionary:
	var entry := class_for(total_width)
	if entry.is_empty():
		return {"id": "unknown", "total": total_width, "carriageway": total_width,
			"sidewalk": 0.0, "parking": 0.0, "bike": 0.0, "kerb_height": 0.0,
			"centre_line": false, "bay_length": 0.0}
	var sidewalk := float(entry["sidewalk_m"])
	var parking := float(entry["parking_m"])
	var bike := float(entry["bike_m"])
	var sides := sidewalk + parking + bike
	var carriageway := maxf(total_width - sides * 2.0, 0.0)
	return {
		"id": String(entry["id"]),
		"total": total_width,
		"carriageway": carriageway,
		"sidewalk": sidewalk,
		"parking": parking,
		"bike": bike,
		"kerb_height": float(table().get("kerb_height_m", 0.15)),
		"centre_line": bool(entry.get("centre_line", false)),
		"bay_length": float(table().get("bay_length_m", 6.0)),
	}


## Width the sidewalk starts at, measured from the street's centreline.
static func sidewalk_offset(total_width: float) -> float:
	var parts := of(total_width)
	return float(parts["carriageway"]) * 0.5 + float(parts["bike"]) + float(parts["parking"])


## How many parking bays fit along a stretch of this street.
static func bays_on(total_width: float, length_m: float) -> int:
	var parts := of(total_width)
	if float(parts["parking"]) <= 0.0 or float(parts["bay_length"]) <= 0.0:
		return 0
	return int(floor(length_m / float(parts["bay_length"])))
