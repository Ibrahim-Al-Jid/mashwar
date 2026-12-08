class_name VehicleSpec
extends RefCounted
## Vehicle numbers live in data/vehicle_specs.json so handling is data, not code.

const PATH := "res://data/vehicle_specs.json"

static func load_all() -> Dictionary:
	if not FileAccess.file_exists(PATH):
		push_error("VehicleSpec: missing %s" % PATH)
		return {}
	var file := FileAccess.open(PATH, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("VehicleSpec: %s is not a JSON object" % PATH)
		return {}
	return parsed


static func load_one(id: String) -> Dictionary:
	var all := load_all()
	if not all.has(id):
		push_error("VehicleSpec: no vehicle called %s" % id)
		return {}
	return all[id]


static func top_speed_mps(spec: Dictionary) -> float:
	return float(spec.get("top_speed_kmh", 50.0)) / 3.6


static func acceleration_mps2(spec: Dictionary) -> float:
	var seconds := maxf(float(spec.get("accel_0_40_s", 6.0)), 0.5)
	return (40.0 / 3.6) / seconds
