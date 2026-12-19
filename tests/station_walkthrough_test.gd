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
	# The fittings reach the game as a published list, the way doors do: an id, a kind and a place
	# to stand. Nothing downstream is allowed to find a gate by looking for a gate-shaped box.
	var fittings: Array = report.get("fittings", [])
	var ids := {}
	var gate_ids := 0
	var machine_ids := 0
	var placed := 0
	for fitting_value in fittings:
		var fitting: Dictionary = fitting_value
		var fitting_id := String(fitting.get("id", ""))
		if fitting_id == "" or ids.has(fitting_id):
			continue
		ids[fitting_id] = true
		var at: Vector2 = fitting.get("position", Vector2(INF, INF))
		if at.is_finite() and at.distance_to(Vector2(INF, INF)) > 1.0:
			placed += 1
		match String(fitting.get("kind", "")):
			"gate":
				gate_ids += 1
			"machine":
				machine_ids += 1
	check(fittings.size() == ids.size() and ids.size() > 0,
		"every gate and machine is published once, by id (%d)" % ids.size())
	check(placed == ids.size(), "every published fitting carries a place to walk to (%d of %d)" % [placed, ids.size()])
	check(gate_ids == int(report.get("gates", 0)), "the gate list matches the gate line (%d)" % gate_ids)
	check(machine_ids == int(report.get("machines", 0)), "the machine list matches the bank (%d)" % machine_ids)
	# The hall floor, the stair treads and the platform slabs carry colliders, because a passenger
	# who cannot stand on them cannot walk the stair at all.
	var walkable := 0
	for child in view.find_children("*", "CollisionShape3D", true, false):
		walkable += 1
	check(walkable > 0, "the station's floor and stair carry %d colliders to walk on" % walkable)
	var platforms: Array = report.get("platforms", [])
	check(not platforms.is_empty(), "the platform the stair leads to is there")
	if not platforms.is_empty():
		var platform: Vector3 = platforms[0]
		check(platform.y > 0.5, "the platform stands above the street at %.2f m, so the stair has a rise" % platform.y)

	# The office at this station: the board a passenger reads, the machine they buy from, and the
	# gate that reads what the machine sold.
	var office = preload("res://scripts/metro/ticket_office.gd").new()
	var names: Array = []
	for station_row in (MetroAlignment.line(LINE).get("stations", []) as Array):
		names.append(String((station_row as Dictionary)["name"]))
	check(office.setup(FROM, LINE, names), "the station has a ticket office with a board")
	var board: Array = office.destinations()
	check(board.size() == names.size() - 1, "the board lists the %d stations a passenger can reach" % board.size())

	# The world's own office for this station, which is what the machines and gates in the hall are
	# wired to: not a second office built by the test.
	check(view.ticket_offices.has(FROM), "the built city carries a ticket office at %s" % FROM)
	var world_office = view.ticket_offices.get(FROM, null)
	if world_office != null:
		var world_board: Array = world_office.destinations()
		check(world_board.size() > 0, "and its board lists %d destinations" % world_board.size())

	var ticket := MetroTicket.new()
	var six := MetroFares.fare(6)
	check(absf(six - 10.0) < 0.01, "six stations cost the 10 EGP band (%.0f)" % six)
	var six_stop := ""
	for entry_value in board:
		if int((entry_value as Dictionary)["stations"]) == 6:
			six_stop = String((entry_value as Dictionary)["name"])
	check(six_stop != "", "the board carries a destination six stops away (%s)" % six_stop)
	var bought := office.buy_at_machine(ticket, six_stop)
	check(bool(bought["ok"]), "the machine sells a ticket to %s" % six_stop)
	check(absf(float(bought["charged"]) - 10.0) < 0.01, "and charges the 10 EGP band for it")
	check(ticket.held(), "the passenger holds the ticket after buying it")

	var empty := MetroTicket.new()
	var refused := empty.enter(FROM)
	check(not bool(refused["ok"]), "the gate refuses a passenger with no ticket")
	check(String(refused["reason"]) != "", "and says why: %s" % String(refused["reason"]))
	var through := office.gate_in(ticket)
	check(bool(through["open"]), "the gate opens for the ticket")
	var again := office.gate_in(ticket)
	check(not bool(again["open"]), "and a ticket already in use does not open it twice")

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

	var done := office.gate_out(ticket, 6)
	check(bool(done["open"]) and bool(done["journey_done"]), "the exit gate takes the ticket at six stations")
	var over := MetroTicket.new()
	over.buy(6)
	over.enter(FROM)
	var beyond := over.exit(11)
	check(not bool(beyond["ok"]), "and refuses a passenger who rode past the cover")
	check(int(beyond["excess"]) == 5, "naming the %d stations of excess" % int(beyond["excess"]))
	print("== station walkthrough test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
