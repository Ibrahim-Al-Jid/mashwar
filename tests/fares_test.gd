extends SceneTree
## The published metro fare, the ride time built from the published timetable, and the two-leg
## comparison the phase 5 gate asks for: a job that uses the metro pays with the fare taken
## off, and still beats driving it.
##   godot --headless --path . --script res://tests/fares_test.gd

const GEO_PATH := "res://data/metro/stations-geo.json"
const SERVICE_PATH := "res://data/time/metro_service.json"

var _checks := 0
var _failures := 0


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== fares test")
	test_bands()
	test_no_surcharge_for_a_change()
	test_ride_time()
	test_journey()
	test_two_leg()
	test_short_job_stays_on_the_road()
	print("== fares test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## The published tariff: 10 EGP up to 9 stations, 12 up to 16, 15 up to 23, 20 up to 39, with the
## prices, the boundaries and the source in data/economy.json.
func test_bands() -> void:
	check(MetroFares.fare(0) == 0.0, "no ride costs nothing")
	check(MetroFares.fare(1) == 10.0, "one station is the first published price (%.0f)" % MetroFares.fare(1))
	check(MetroFares.fare(9) == 10.0, "nine stations is still 10 (%.0f)" % MetroFares.fare(9))
	check(MetroFares.fare(10) == 12.0, "the tenth station steps up to 12 (%.0f)" % MetroFares.fare(10))
	check(MetroFares.fare(16) == 12.0, "sixteen is still 12 (%.0f)" % MetroFares.fare(16))
	check(MetroFares.fare(17) == 15.0, "the seventeenth steps up to 15 (%.0f)" % MetroFares.fare(17))
	check(MetroFares.fare(23) == 15.0, "twenty three is still 15 (%.0f)" % MetroFares.fare(23))
	check(MetroFares.fare(24) == 20.0, "the twenty fourth steps up to 20 (%.0f)" % MetroFares.fare(24))
	check(MetroFares.fare(39) == 20.0, "thirty nine, the longest published journey, is 20 (%.0f)" % MetroFares.fare(39))
	check(MetroFares.fare(40) == 20.0, "and longer than the network is still the top price, not a fifth one (%.0f)" % MetroFares.fare(40))
	var last := 0.0
	var monotonic := true
	for stations in range(1, 40):
		var price := MetroFares.fare(stations)
		if price < last:
			monotonic = false
		last = price
	check(monotonic, "a longer ride never costs less than a shorter one")
	var bands := MetroFares.bands()
	check(bands.size() == 4, "the data carries the four published bands (%d)" % bands.size())
	var prices: Array[float] = []
	var bounds: Array[int] = []
	for entry in bands:
		var row: Dictionary = entry
		prices.append(float(row.get("fare_egp", 0.0)))
		bounds.append(int(row.get("stations_max", 0)))
	check(str(prices) == "[10.0, 12.0, 15.0, 20.0]", "at 10, 12, 15 and 20 EGP (%s)" % str(prices))
	check(str(bounds) == "[9, 16, 23, 39]", "for 9, 16, 23 and 39 stations (%s)" % str(bounds))
	var source := MetroFares.section("_metro_source")
	check(not source.is_empty(), "and the tariff carries the source it was checked against")
	check(String(source.get("effective_from", "")) == "2026-03-27", "in force from the date the ministry gave (%s)" % String(source.get("effective_from", "")))
	check(String(source.get("checked", "")).length() > 0, "checked on a stated date (%s)" % String(source.get("checked", "")))
	check((source.get("sources", []) as Array).size() >= 2, "with more than one source (%d)" % (source.get("sources", []) as Array).size())


## A change of line costs nothing extra: the published fare is for the journey, not for the line.
## It costs time, which is the walk between platforms.
func test_no_surcharge_for_a_change() -> void:
	var direct := MetroFares.journey(6, 0, 6, 3.5, 66.0, 35, 25.0)
	var changed := MetroFares.journey(6, 2, 6, 3.5, 66.0, 35, 25.0)
	check(absf(float(direct["fare"]) - 10.0) < 0.005, "six stations is the first band (%.0f)" % float(direct["fare"]))
	check(absf(float(changed["fare"]) - float(direct["fare"])) < 0.005, "and two changes of line add nothing to the price (%.2f against %.2f)" % [float(changed["fare"]), float(direct["fare"])])
	check(float(changed["walk_game_min"]) > float(direct["walk_game_min"]), "they add the walk between platforms instead (%.1f against %.1f game minutes)" % [float(changed["walk_game_min"]), float(direct["walk_game_min"])])


## The ride time comes from the line's own published figures: Line 1 runs end to end in 66
## minutes over 35 stations, and every stop takes 25 seconds.
func test_ride_time() -> void:
	var one_hop := MetroFares.ride_game_minutes(1, 66.0, 35, 25.0)
	var expected := 66.0 / 34.0 + 25.0 / 60.0
	check(absf(one_hop - expected) < 0.001, "one stop on Line 1 is the run over its gaps plus the dwell (%.2f game minutes)" % one_hop)
	var ten := MetroFares.ride_game_minutes(10, 66.0, 35, 25.0)
	check(absf(ten - expected * 10.0) < 0.001, "ten stops is ten of those (%.2f game minutes)" % ten)
	check(MetroFares.ride_game_minutes(0, 66.0, 35, 25.0) == 0.0, "no hops is no time")
	check(absf(MetroFares.wait_game_minutes(3.5) - 1.75) < 0.001, "the average wait is half the Line 1 peak headway (%.2f game minutes)" % MetroFares.wait_game_minutes(3.5))
	check(absf(MetroFares.access_game_minutes(0) - 3.0) < 0.001, "walking in and out is a minute and a half each end (%.1f game minutes)" % MetroFares.access_game_minutes(0))
	check(absf(MetroFares.access_game_minutes(1) - 4.0) < 0.001, "an interchange adds the platform walk (%.1f game minutes)" % MetroFares.access_game_minutes(1))
	# One game minute is two and a half real seconds (D-024), so a ride is measured on the same
	# clock the job's limit is measured on.
	check(absf(MetroFares.game_minutes_to_real_seconds(1.0) - 2.5) < 0.001, "a game minute is two and a half real seconds (%.2f)" % MetroFares.game_minutes_to_real_seconds(1.0))


func test_journey() -> void:
	var ride := MetroFares.journey(10, 0, 10, 3.5, 66.0, 35, 25.0)
	check(absf(float(ride["fare"]) - 12.0) < 0.005, "ten stations costs the second published price (%.0f)" % float(ride["fare"]))
	check(absf(float(ride["parking"]) - 3.0) < 0.005, "parking at the station is charged too (%.0f)" % float(ride["parking"]))
	var total := float(ride["ride_game_min"]) + float(ride["wait_game_min"]) + float(ride["walk_game_min"])
	check(absf(float(ride["total_game_min"]) - total) < 0.001, "the journey is the ride, the wait and the walking (%.2f game minutes)" % float(ride["total_game_min"]))
	check(absf(float(ride["total_real_s"]) - total * 2.5) < 0.01, "and that is the real seconds it costs the player (%.1f s)" % float(ride["total_real_s"]))


## The gate, on the real network: a delivery from Ain Shams to Al-Shohadaa, ten stops down
## Line 1, 11.035 real kilometres, which is 2.2 km of world.
func test_two_leg() -> void:
	var tuk := VehicleSpec.load_one("tuk_tuk")
	var geo: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GEO_PATH))
	var service: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SERVICE_PATH))
	var line1: Dictionary = (service.get("lines", {}) as Dictionary).get("line1", {})
	var stations: Array = ((geo.get("lines", {}) as Dictionary).get("line1", {}) as Dictionary).get("stations", [])
	var from := _station(stations, "Ain Shams")
	var to := _station(stations, "Al-Shohadaa")
	check(not from.is_empty() and not to.is_empty(), "both ends of the ride are on Line 1")
	var hops := int(to["index"]) - int(from["index"])
	var real_km := float(to["km_from_start"]) - float(from["km_from_start"])
	var world_m := real_km * 1000.0 * WorldLayout.SCALE
	check(hops == 10, "Ain Shams to Al-Shohadaa is ten stops (%d)" % hops)
	check(absf(world_m - 2207.0) < 5.0, "which is %.0f m of world at one game metre per five real metres" % world_m)

	var job := {
		"base_fee": Payout.cargo_fee("gas_cylinder"),
		"distance_m": world_m,
		# The same rule scripts/jobs/job_system.gd writes: distance at 6 m/s plus forty
		# seconds of slack, kept inside 90 to 300 seconds.
		"time_limit_s": clampf(world_m / 6.0 + 40.0, 90.0, 300.0),
	}
	var drive := {"distance_m": world_m * float(MetroFares.metro().get("road_distance_factor", 1.25)), "pace_mps": 6.0}
	var leg := {
		"drive_to_station_m": 300.0,
		"drive_from_station_m": 250.0,
		"stations": hops,
		"interchanges": 0,
		"hops": hops,
		"headway_min": float(line1.get("peak_headway_min", 3.5)),
		"run_min": float(line1.get("run_min", 66.0)),
		"station_count": int((geo.get("lines", {}) as Dictionary).get("line1", {}).get("stations", []).size()),
		"dwell_s": float(line1.get("dwell_s", 25.0)),
	}
	var cmp := MetroFares.compare_two_leg(job, tuk, drive, leg)
	var by_metro: Dictionary = cmp["metro"]
	var by_road: Dictionary = cmp["drive"]
	print("      two legs, %.0f m: metro %.0f s and %.2f EGP net (fare %.0f), road %.0f s and %.2f EGP net" % [
		world_m, float(by_metro["elapsed_s"]), float(by_metro["net"]), float(cmp["fare"]),
		float(by_road["elapsed_s"]), float(by_road["net"])])
	print("      per hour: metro %.0f, road %.0f" % [float(by_metro["net_per_hour"]), float(by_road["net_per_hour"])])

	check(float(by_metro["net"]) > 0.0, "the two-leg job still pays after the fare (%.2f EGP)" % float(by_metro["net"]))
	check(float(by_metro["elapsed_s"]) < float(by_road["elapsed_s"]), "the metro is faster than driving it (%.0f s against %.0f s)" % [float(by_metro["elapsed_s"]), float(by_road["elapsed_s"])])
	check(float(by_metro["net_per_hour"]) > float(by_road["net_per_hour"]), "and pays better per hour (%.0f against %.0f)" % [float(by_metro["net_per_hour"]), float(by_road["net_per_hour"])])
	check(bool(by_metro["on_time"]), "a clean metro run is inside the limit")
	check(not bool(by_road["on_time"]), "driving the same job is not: the road does not fit the clock")

	# The fare is charged once. The player buys the ticket at the window, so the payout's quote
	# carries no fare and the route's net is the payout less the ticket and the parking. A quote
	# that took it off the pay as well would charge the player twice for one ride.
	var quote: Dictionary = by_metro["quote"]
	check(float(quote["fare"]) == 0.0, "the payout does not take the fare a second time (%.2f)" % float(quote["fare"]))
	var expected := float(quote["gross"]) + float(quote["bonus"]) - float(quote["damage"]) - float(quote["fuel"]) \
		- float(cmp["fare"]) - float(cmp["parking"])
	check(absf(float(by_metro["net"]) - expected) < 0.01, "the net is the payout less the fare and the parking (%.2f against %.2f)" % [float(by_metro["net"]), expected])
	var ticket := MetroTicket.new()
	var bought := ticket.buy(hops)
	check(bool(bought["ok"]), "a ticket for the ten stations of the ride is sold")
	check(absf(float(bought["charged"]) - float(cmp["fare"])) < 0.005,
		"and it costs exactly the fare the comparison charged (%.2f against %.2f)" % [float(bought["charged"]), float(cmp["fare"])])
	var gate := ticket.ride(hops)
	check(bool(gate["ok"]), "the gate takes it")
	check(absf(float(gate["paid"]) - float(cmp["fare"])) < 0.005,
		"and the ride itself takes nothing at the gate, because the window took the money (%.2f)" % float(gate["paid"]))
	check(float(quote["fuel"]) < float(by_road["fuel"]), "and the vehicle burns fuel on the legs it drives, not on the ride (%.2f against %.2f)" % [float(quote["fuel"]), float(by_road["fuel"])])
	# The exploit this guards: the job's distance includes the ride, so a payout that paid the
	# per-kilometre rate for the whole job paid driving money for a train journey. The rate is
	# now on the driven legs, and the two-leg route has to earn less for this job than driving it.
	check(absf(float(quote["driven_km"]) - 0.55) < 0.0005, "the quote pays for the 0.55 km the player drove (%.3f)" % float(quote["driven_km"]))
	check(absf(float(quote["ridden_km"]) - 1.657) < 0.01, "and keeps the 1.66 km of ride apart (%.3f)" % float(quote["ridden_km"]))
	check(float(by_metro["net"]) < float(by_road["net"]), "so the two-leg route earns less for the job than driving it (%.2f against %.2f)" % [float(by_metro["net"]), float(by_road["net"])])
	var ratio := float(by_metro["net_per_hour"]) / maxf(float(by_road["net_per_hour"]), 0.01)
	check(ratio < 2.5, "and per hour it is worth %.2f times driving it, inside the 2.5 that would make it the only route" % ratio)


## The other half of the rule: a short job is not worth a fare. If the metro beat driving on
## every job the comparison would not be a decision.
func test_short_job_stays_on_the_road() -> void:
	var tuk := VehicleSpec.load_one("tuk_tuk")
	var job := {"base_fee": 45.0, "distance_m": 600.0, "time_limit_s": clampf(600.0 / 6.0 + 40.0, 90.0, 300.0)}
	var drive := {"distance_m": 600.0, "pace_mps": 6.0}
	var leg := {
		"drive_to_station_m": 300.0, "drive_from_station_m": 250.0,
		"stations": 2, "interchanges": 0, "hops": 2,
		"headway_min": 3.5, "run_min": 66.0, "station_count": 35, "dwell_s": 25.0,
	}
	var cmp := MetroFares.compare_two_leg(job, tuk, drive, leg)
	check(float(cmp["metro"]["net"]) < float(cmp["drive"]["net"]), "a short job pays better driven than ridden (%.2f against %.2f)" % [float(cmp["metro"]["net"]), float(cmp["drive"]["net"])])
	check(float(cmp["metro"]["net_per_hour"]) < float(cmp["drive"]["net_per_hour"]), "and better per hour too (%.0f against %.0f)" % [float(cmp["metro"]["net_per_hour"]), float(cmp["drive"]["net_per_hour"])])


func _station(stations: Array, name: String) -> Dictionary:
	for index in stations.size():
		var row: Dictionary = stations[index]
		if String(row.get("name", "")) == name:
			var copy := row.duplicate()
			copy["index"] = index + 1
			return copy
	return {}
