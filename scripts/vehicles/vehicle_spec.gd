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


## The id is the only thing the game passes around; this turns it into the vehicle that
## feels like it. Adding a vehicle is a spec entry plus, at most, one subclass.
static func make(id: String) -> Vehicle:
	var spec_data := load_one(id)
	if spec_data.is_empty():
		return null
	var vehicle: Vehicle
	match id:
		"motorcycle":
			vehicle = Motorcycle.new()
		"microbus":
			vehicle = Microbus.new()
		"tuk_tuk":
			vehicle = Tuktuk.new()
		_:
			# A machine the table names and no class drives is a bug in the table, and driving it
			# as a tuk-tuk under another name would hide it for as long as nobody looked.
			push_error("VehicleSpec: no vehicle class drives %s" % id)
			return null
	vehicle.name = "Vehicle"
	vehicle.setup(spec_data)
	return vehicle


static func ids() -> Array:
	return load_all().keys()


static func top_speed_mps(spec: Dictionary) -> float:
	return float(spec.get("top_speed_kmh", 50.0)) / 3.6


static func acceleration_mps2(spec: Dictionary) -> float:
	var seconds := maxf(float(spec.get("accel_0_40_s", 6.0)), 0.5)
	return (40.0 / 3.6) / seconds
