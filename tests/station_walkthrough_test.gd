extends SceneTree
## The whole passenger path, as one walk: street, window or machine, gate, stair, platform, train,
## next station. The fare comes from the published bands, the gate reads the ticket, the stair is
## the station's own drawn stair, and the ride is the timetable's own set.
##   godot --headless --path . --script res://tests/station_walkthrough_test.gd

const DISTRICT := "ain_shams"
const SEED := 555000111
const LINE := "line1"
const FROM := "Ain Shams"

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== station walkthrough test")
	var city := CityGenerator.generate(DistrictSpec.load_id(DISTRICT), SEED)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var report := {}
	for r in view.station_reports:
		if String((r as Dictionary).get("name", "")) == FROM:
			report = r
	check(not report.is_empty(), "the street has the station the walk starts at (%s)" % FROM)
	if report.is_empty():
		print("== station walkthrough test: %d failures" % _failures)
		quit(1)
		return
	check(int(report.get("machines", 0)) > 0, "the hall carries a bank of %d ticket machines" % int(report.get("machines", 0)))
	check(int(report.get("gates", 0)) > 0, "the hall carries a gate line of %d gates" % int(report.get("gates", 0)))
	check(int(report.get("steps", 0)) > 0, "the stair between the hall and the platform is drawn (%d steps)" % int(report.get("steps", 0)))
	var platforms: Array = report.get("platforms", [])
	check(not platforms.is_empty(), "the platform the stair leads to is there")
	if not platforms.is_empty():
		var platform: Vector3 = platforms[0]
		check(platform.y > 0.5, "the platform stands above the street at %.2f m, so the stair has a rise" % platform.y)

	var ticket := MetroTicket.new()
	var six := MetroFares.fare(6)
	check(absf(six - 10.0) < 0.01, "six stations cost the 10 EGP band (%.0f)" % six)
	var bought := ticket.buy(6)
	check(bool(bought["ok"]), "the window sells a ticket for six stations")
	check(absf(float(bought["charged"]) - 10.0) < 0.01, "and charges 10 EGP for it")
	check(ticket.held(), "the passenger holds the ticket after buying it")

	var empty := MetroTicket.new()
	var refused := empty.enter(FROM)
	check(not bool(refused["ok"]), "the gate refuses a passenger with no ticket")
	check(String(refused["reason"]) != "", "and says why: %s" % String(refused["reason"]))
	var through := ticket.enter(FROM)
	check(bool(through["ok"]), "the gate opens for the ticket")
	var again := ticket.enter(FROM)
	check(not bool(again["ok"]), "and a ticket already in use does not open it twice")

	var tt := Timetable.new()
	check(tt.load_file(), "the timetable loads")
	var service := TrainService.new()
	check(service.setup(tt), "the fleet loads")
	var route := {}
	for r in service.routes:
		if String((r as Dictionary).get("line", "")) == LINE:
			route = r
	check(not route.is_empty(), "Line 1 has a route with sets on it")
	if not route.is_empty():
		var stops: Array = route["stations"]
		var index := -1
		for i in stops.size():
			if String((stops[i] as Dictionary)["name"]) == FROM:
				index = i
		check(index >= 0 and index + 1 < stops.size(), "%s is a stop on the route with a station after it" % FROM)
		if index >= 0 and index + 1 < stops.size():
			var here: float = float((stops[index] as Dictionary)["m"])
			var next: float = float((stops[index + 1] as Dictionary)["m"])
			var ride_s := (next - here) / maxf(float(route["speed"]), 0.01)
			check(ride_s > 0.0, "the run to the next station takes %.0f game seconds" % ride_s)
			var dwell := float(route["dwell_s"])
			if route.has("dwell_by_stop"):
				var by_stop: Array = route["dwell_by_stop"]
				if index + 1 < by_stop.size():
					dwell = float(by_stop[index + 1])
			check(dwell >= 20.0 and dwell <= 45.0, "the platform it stops at holds the set %.1f s, inside the measured range" % dwell)
			var wait := tt.next_departure_in(LINE, 8.0 * 60.0)
			check(wait >= 0.0 and wait <= tt.headway_minutes(LINE, 8.0 * 60.0) + 0.01,
				"a set leaves inside the peak headway (%.1f minutes to wait)" % wait)

	var done := ticket.exit(6)
	check(bool(done["ok"]) and bool(done["journey_done"]), "the exit gate takes the ticket at six stations")
	var over := MetroTicket.new()
	over.buy(6)
	over.enter(FROM)
	var beyond := over.exit(11)
	check(not bool(beyond["ok"]), "and refuses a passenger who rode past the cover")
	check(int(beyond["excess"]) == 5, "naming the %d stations of excess" % int(beyond["excess"]))
	print("== station walkthrough test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
