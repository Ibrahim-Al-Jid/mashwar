extends SceneTree
## The journey planner: it shows the two-leg route from the comparison that priced it, and works
## nothing out itself.
##	 godot --headless --path . --script res://tests/journey_planner_test.gd

const SCENE_PATH := "res://scripts/ui/journey_planner.tscn"
const GEO_PATH := "res://data/metro/stations-geo.json"
const SERVICE_PATH := "res://data/time/metro_service.json"

var _checks := 0
var _failures := 0


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok	 %s" % message)
	else:
		_failures += 1
		print("FAIL	 %s" % message)


func _initialize() -> void:
	# The game opens in Arabic; this file checks the English words, so it asks for them.
	Locale.shared().set_language("en")
	print("== journey planner test")
	test_real_ride()
	test_verdict_flips()
	test_it_prints_the_comparison()
	print("== journey planner test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## The real route: Ain Shams to Al-Shohadaa, ten stations down Line 1, 2,207 m of world.
func test_real_ride() -> void:
	var built := _ain_shams()
	var comparison: Dictionary = built["comparison"]
	var route: Dictionary = built["route"]
	var packed: PackedScene = load(SCENE_PATH)
	check(packed != null, "the planner scene loads")
	if packed == null:
		return
	var node: JourneyPlanner = packed.instantiate()
	root.add_child(node)
	var closed := {"value": false}
	node.closed.connect(func() -> void: closed["value"] = true)
	node.show_plan(comparison, route)
	check(node.visible, "the planner is on screen")
	check(node.header().find("Ain Shams") >= 0 and node.header().find("Al-Shohadaa") >= 0, "the header names the two stations (%s)" % node.header())
	check(node.row_text("route") == "10 stations travelled, no change", "the route row names the stations travelled (%s)" % node.row_text("route"))
	check(node.row_text("drive_to") == "300 m", "the drive to the station is on the screen (%s)" % node.row_text("drive_to"))
	check(node.row_text("drive_from") == "250 m", "and the drive from it (%s)" % node.row_text("drive_from"))
	check(absf(_money_of(node.row_text("drive_to")) - 300.0) < 0.005, "in the metres the comparison was given")

	var metro: Dictionary = comparison["metro"]
	var drive: Dictionary = comparison["drive"]
	check(node.row_text("ticket") == _money(float(comparison["fare"])), "the ticket row is the fare the comparison charged (%s)" % node.row_text("ticket"))
	check(absf(_money_of(node.row_text("ticket")) - MetroFares.fare(10)) < 0.005, "which is the published price for ten stations (%.2f)" % MetroFares.fare(10))
	check(absf(_money_of(node.row_text("ticket")) - MetroTicket.price_for(10)) < 0.005, "and the price a ticket for that journey costs")
	check(node.row_text("ride") == "%.1f game min" % float(comparison["ride_game_min"]), "the ride row is the journey's own ride time (%s)" % node.row_text("ride"))
	check(node.row_text("wait") == "%.1f game min" % float(comparison["wait_game_min"]), "the wait row is its own wait (%s)" % node.row_text("wait"))
	check(node.row_text("walk") == "%.1f game min" % float(comparison["walk_game_min"]), "the walk row is its own walking (%s)" % node.row_text("walk"))
	check(node.row_text("ridden_time") == "%d s" % int(round(float(metro["elapsed_s"]))), "the ridden time is the comparison's (%s)" % node.row_text("ridden_time"))
	check(node.row_text("driven_time") == "%d s" % int(round(float(drive["elapsed_s"]))), "and the driven time (%s)" % node.row_text("driven_time"))
	check(absf(_money_of(node.row_text("ridden_net")) - float(metro["net"])) < 0.011, "the ridden pay is the comparison's net (%s)" % node.row_text("ridden_net"))
	check(absf(_money_of(node.row_text("driven_net")) - float(drive["net"])) < 0.011, "and the driven pay (%s)" % node.row_text("driven_net"))
	check(node.row_text("ridden_rate") == "%d an hour" % int(round(float(metro["net_per_hour"]))), "the ridden rate is the comparison's (%s)" % node.row_text("ridden_rate"))
	check(node.row_text("driven_rate") == "%d an hour" % int(round(float(drive["net_per_hour"]))), "and the driven rate (%s)" % node.row_text("driven_rate"))
	check(node.row_text("verdict").begins_with("the metro"), "on the real ride the verdict is the metro (%s)" % node.row_text("verdict"))
	check(node.lines().size() == JourneyPlanner.ROW_ORDER.size(), "every row has a line (%d)" % node.lines().size())
	var blank: Array[String] = []
	for line in node.lines():
		if String(line).strip_edges().ends_with(" "):
			blank.append(String(line))
	check(blank.is_empty(), "and none of them is empty%s" % ("" if blank.is_empty() else " (%s)" % ", ".join(blank)))
	node.close()
	check(closed["value"] and not node.visible, "the button closes it")
	var again := JourneyPlanner.open(root, comparison, route)
	check(again != null and again.visible, "and it opens in one call")
	check(again.row_text("ticket") == node.row_text("ticket"), "showing the same plan")
	again.queue_free()
	node.queue_free()


## A short job is the other way round, and the verdict has to say so. The screen reads the two
## rates the comparison handed it and nothing else.
func test_verdict_flips() -> void:
	var packed: PackedScene = load(SCENE_PATH)
	if packed == null:
		check(false, "the planner scene loads for the short job")
		return
	var comparison := {
		"fare": 10.0, "ride_game_min": 5.0, "wait_game_min": 1.8, "walk_game_min": 3.0,
		"stations": 2, "interchanges": 0,
		"metro": {"elapsed_s": 48.0, "net": 40.75, "net_per_hour": 989.0},
		"drive": {"elapsed_s": 113.0, "net": 48.71, "net_per_hour": 1545.0},
	}
	var node: JourneyPlanner = packed.instantiate()
	root.add_child(node)
	node.show_plan(comparison, {"pickup": "A", "drop": "B", "line": "Line 1", "station_in": "X", "station_out": "Y"})
	check(node.row_text("verdict").begins_with("driving"), "a short job is worth driving and the verdict says so (%s)" % node.row_text("verdict"))
	check(node.row_text("verdict").find("556") >= 0, "with the gap between the rates in it (%s)" % node.row_text("verdict"))
	check(node.row_text("route") == "2 stations travelled, no change", "the route row names the stations travelled (%s)" % node.row_text("route"))
	node.queue_free()


## The screen must print the numbers it was handed, not numbers of its own. A comparison built by
## hand comes out on screen exactly as written, down to the wording of every row.
func test_it_prints_the_comparison() -> void:
	var packed: PackedScene = load(SCENE_PATH)
	if packed == null:
		check(false, "the planner scene loads for the hand built plan")
		return
	var comparison := {
		"fare": 15.0, "ride_game_min": 31.25, "wait_game_min": 2.5, "walk_game_min": 4.0,
		"stations": 20, "interchanges": 1,
		"drive_to_station_m": 412.0, "drive_from_station_m": 388.0,
		"metro": {"elapsed_s": 271.0, "net": 71.4, "net_per_hour": 948.0},
		"drive": {"elapsed_s": 512.0, "net": 62.1, "net_per_hour": 437.0},
	}
	var node: JourneyPlanner = packed.instantiate()
	root.add_child(node)
	node.show_plan(comparison, {"line": "Line 3", "station_in": "Ataba", "station_out": "Adly Mansour"})
	check(node.row_text("ticket") == "EGP 15.00", "the ticket prints as money (%s)" % node.row_text("ticket"))
	check(node.row_text("ride") == "31.2 game min" or node.row_text("ride") == "31.3 game min", "the ride prints to a tenth of a game minute (%s)" % node.row_text("ride"))
	check(node.row_text("wait") == "2.5 game min", "the wait prints as given (%s)" % node.row_text("wait"))
	check(node.row_text("walk") == "4.0 game min", "the walk prints as given (%s)" % node.row_text("walk"))
	check(node.row_text("ridden_time") == "271 s", "the ridden time prints in seconds (%s)" % node.row_text("ridden_time"))
	check(node.row_text("driven_time") == "512 s", "and the driven time (%s)" % node.row_text("driven_time"))
	check(node.row_text("ridden_net") == "EGP 71.40", "the ridden pay (%s)" % node.row_text("ridden_net"))
	check(node.row_text("driven_net") == "EGP 62.10", "and the driven pay (%s)" % node.row_text("driven_net"))
	check(node.row_text("ridden_rate") == "948 an hour", "the ridden rate (%s)" % node.row_text("ridden_rate"))
	check(node.row_text("driven_rate") == "437 an hour", "and the driven rate (%s)" % node.row_text("driven_rate"))
	check(node.row_text("verdict") == "the metro, 511 an hour better", "and the verdict is the gap between them (%s)" % node.row_text("verdict"))
	check(node.row_text("route") == "20 stations travelled, 1 change", "the route row says how many changes (%s)" % node.row_text("route"))
	check(node.row_text("drive_to") == "412 m" and node.row_text("drive_from") == "388 m", "and both drive legs print as given (%s, %s)" % [node.row_text("drive_to"), node.row_text("drive_from")])
	check(node.header() == "Ataba to Adly Mansour, via Line 3", "the header reads the route (%s)" % node.header())
	node.queue_free()


## The real route, priced and timed by the fares module from the published timetable.
func _ain_shams() -> Dictionary:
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
		"drive_to_station_m": 300.0,
		"drive_from_station_m": 250.0,
		"hops": hops,
		"interchanges": 0,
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
	print("		 the plan: ticket %.2f, ridden %.0f s and %.2f net, driven %.0f s and %.2f net" % [
		float(comparison["fare"]), float(comparison["metro"]["elapsed_s"]), float(comparison["metro"]["net"]),
		float(comparison["drive"]["elapsed_s"]), float(comparison["drive"]["net"])])
	return {"comparison": comparison, "route": route}


func _station(stations: Array, name: String) -> Dictionary:
	for index in stations.size():
		var row: Dictionary = stations[index]
		if String(row.get("name", "")) == name:
			var copy := row.duplicate()
			copy["index"] = index
			return copy
	return {}


func _money(value: float) -> String:
	var whole := int(floor(absf(value)))
	var cents := int(round((absf(value) - float(whole)) * 100.0))
	if cents >= 100:
		whole += 1
		cents -= 100
	return "EGP %s%d.%02d" % ["-" if value < 0.0 else "", whole, cents]


func _money_of(text: String) -> float:
	return float(String(text).replace("EGP", "").strip_edges())
