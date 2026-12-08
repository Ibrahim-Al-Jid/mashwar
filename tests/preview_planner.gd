extends SceneTree
## Renders the journey planner once to a PNG so it can be looked at rather than assumed.
##	 MASHWAR_PREVIEW=/tmp/planner.png xvfb-run -a godot --path . --script res://tests/preview_planner.gd
## Not part of the suite: it writes a file and needs a display.

const GEO_PATH := "res://data/metro/stations-geo.json"
const SERVICE_PATH := "res://data/time/metro_service.json"

var _frames := 0
var _node: JourneyPlanner


func _initialize() -> void:
	var tuk := VehicleSpec.load_one("tuk_tuk")
	var geo: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GEO_PATH))
	var service: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SERVICE_PATH))
	var line1: Dictionary = (service.get("lines", {}) as Dictionary).get("line1", {})
	var stations: Array = ((geo.get("lines", {}) as Dictionary).get("line1", {}) as Dictionary).get("stations", [])
	var from := _station(stations, "Ain Shams")
	var to := _station(stations, "Al-Shohadaa")
	var hops := int(to["index"]) - int(from["index"])
	var world_m := (float(to["km_from_start"]) - float(from["km_from_start"])) * 1000.0 * WorldLayout.SCALE
	var job := {
		"base_fee": Payout.cargo_fee("gas_cylinder"),
		"distance_m": world_m,
		"time_limit_s": clampf(world_m / 6.0 + 40.0, 90.0, 300.0),
	}
	var drive := {"distance_m": world_m * float(MetroFares.metro().get("road_distance_factor", 1.25)), "pace_mps": 6.0}
	var leg := {
		"drive_to_station_m": 300.0, "drive_from_station_m": 250.0, "hops": hops, "interchanges": 0,
		"headway_min": float(line1.get("peak_headway_min", 3.5)),
		"run_min": float(line1.get("run_min", 66.0)),
		"station_count": stations.size(),
		"dwell_s": float(line1.get("dwell_s", 25.0)),
	}
	var comparison := MetroFares.compare_two_leg(job, tuk, drive, leg)
	var route := {
		"pickup": "Ain Shams", "drop": "Heliopolis", "line": "Line 1",
		"station_in": "Ain Shams", "station_out": "Al-Shohadaa",
		"stations": comparison["stations"], "interchanges": comparison["interchanges"],
	}
	root.size = Vector2i(1280, 720)
	var packed: PackedScene = load("res://scripts/ui/journey_planner.tscn")
	_node = packed.instantiate()
	root.add_child(_node)
	_node.show_plan(comparison, route)


func _station(stations: Array, name: String) -> Dictionary:
	for index in stations.size():
		var row: Dictionary = stations[index]
		if String(row.get("name", "")) == name:
			var copy := row.duplicate()
			copy["index"] = index
			return copy
	return {}


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 5:
		var image := root.get_texture().get_image()
		var path := OS.get_environment("MASHWAR_PREVIEW")
		if path.is_empty():
			path = "user://planner_preview.png"
		var error := image.save_png(path)
		print("saved %dx%d, error %d" % [image.get_width(), image.get_height(), error])
		quit(0)
	return false
