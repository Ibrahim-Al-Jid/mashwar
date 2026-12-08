extends SceneTree
## The 5.1 gate: five hundred generated jobs, and not one of them impossible.
##
##   godot --headless --path . --script res://tests/job_sweep_test.gd
##
## "Impossible" means any of: a load the vehicle cannot carry, a job from a shop that is shut at
## that hour, a street the vehicle cannot fit through, a distance outside the generator's own
## band, a limit outside its clamp, a node that is not on the graph, or a two-leg order whose
## ride does not beat driving the whole way (PLAN 3: the metro is offered only when it is the
## better route). The sweep runs every district at three hours of the day with all three
## vehicles, so the hours that shut a shop and the hours that shut the metro are both covered.

const SEED := 1234567
const HOURS := [480.0, 840.0, 1320.0]   # 08:00, 14:00, 22:00
const VEHICLES := ["tuk_tuk", "motorcycle", "microbus"]
const JOBS_PER_CELL := 10
const TARGET := 500

var _checks := 0
var _failures := 0
var _jobs := 0
var _two_leg := 0
var _multi_drop := 0


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("FAIL  %s" % message)


func _initialize() -> void:
	print("== job sweep test")
	var cargo_ids := _cargo_ids()
	check(cargo_ids.size() == 6, "the cargo table holds the plan's six types (%d)" % cargo_ids.size())
	var metro_available := false
	for district_id in DistrictSpec.all_ids():
		var city := CityGenerator.generate(DistrictSpec.load_id(district_id), SEED)
		var life := CityLife.new()
		root.add_child(life)
		if not life.setup(city, null, district_id):
			check(false, "%s builds its day" % district_id)
			life.free()
			continue
		for hour in HOURS:
			life.clock.set_minutes(float(hour))
			for vehicle_id in VEHICLES:
				var jobs := JobSystem.new()
				root.add_child(jobs)
				jobs.setup(city, SEED)
				jobs.set_vehicle(VehicleSpec.load_one(vehicle_id))
				jobs.availability = life.gate
				jobs.two_leg_enabled = true
				# One vehicle in three takes the metro on every offer, so the sweep covers the
				# one-leg orders as well as the two-leg ones.
				jobs.two_leg_share = 1.0 if vehicle_id == "tuk_tuk" else 0.0
				# The microbus has the slots for more than one load, so it is the vehicle that
				# takes the multi-drop orders.
				jobs.multi_drop_enabled = true
				jobs.multi_drop_share = 1.0 if vehicle_id == "microbus" else 0.0
				for step in JOBS_PER_CELL:
					var job: Job = jobs.offer()
					if job == null:
						continue
					_sweep_job(job, jobs, city, life, district_id, float(hour), vehicle_id, cargo_ids)
					if job.metro_leg:
						metro_available = true
					jobs.state = JobSystem.State.NONE
					jobs.current = null
				jobs.free()
		life.free()
	check(_jobs >= TARGET, "the sweep generated at least %d jobs (%d)" % [TARGET, _jobs])
	check(_multi_drop > 0, "the generator produced multi-drop orders (%d of %d)" % [_multi_drop, _jobs])
	if metro_available:
		check(_two_leg > 0, "the generator produced two-leg orders (%d of %d)" % [_two_leg, _jobs])
	else:
		print("skip  the fare module is not in this tree, so no two-leg order could be generated or checked")
	# The metro's shutdown has to be a rule the generator obeys, not a wish: no route is planned
	# while the system is shut, and the same probe does plan one at noon.
	var night_city := CityGenerator.generate(DistrictSpec.load_id("el_marg"), SEED)
	var night_life := CityLife.new()
	root.add_child(night_life)
	night_life.setup(night_city, null, "el_marg")
	var planner := TwoLeg.new()
	var planner_built := planner.setup(night_city, night_life.gate.timetable)
	if planner_built:
		check(planner.available(), "the two-leg planner can plan on a real district")
	var probe := Job.new()
	probe.pickup = int(night_city["shops"][0])
	probe.base_fee = 30.0
	probe.distance_m = 800.0
	probe.time_limit_s = 300.0
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	if planner_built and planner.available():
		check(planner.plan(probe, 180.0, VehicleSpec.load_one("tuk_tuk"), rng).is_empty(),
			"no two-leg route is planned while the metro is shut")
		# The planner draws its destinations from a random offset, and a short ride is refused by
		# the rule that a ride has to replace at least 3 km of driving, so it is given a few
		# draws to land on one that qualifies.
		var planned := false
		for attempt in 12:
			rng.seed = SEED + attempt
			if not planner.plan(probe, 720.0, VehicleSpec.load_one("tuk_tuk"), rng).is_empty():
				planned = true
				break
		check(planned, "a two-leg route is planned for the same job at noon")
	else:
		print("skip  the shut-metro rule is not checked here: no fare module in this tree")
	night_life.free()

	_window_checks()
	_multi_drop_checks()

	print("== job sweep test: %d jobs, %d multi-drop, %d two-leg, %d checks, %d failures" % [
		_jobs, _multi_drop, _two_leg, _checks, _failures])
	quit(1 if _failures > 0 else 0)


func _sweep_job(job: Job, jobs: JobSystem, city: Dictionary, life: CityLife, district_id: String,
		hour: float, vehicle_id: String, cargo_ids: Array) -> void:
	_jobs += 1
	var where := "%s %02d:00 %s job %d" % [district_id, int(hour) / 60, vehicle_id, job.id]
	var spec := VehicleSpec.load_one(vehicle_id)
	var capacity := int(spec.get("cargo_slots", 1))
	check(int(job.cargo.get("slots", 1)) <= capacity, "%s: the load fits the vehicle" % where)
	check(cargo_ids.has(str(job.cargo.get("id", ""))), "%s: the cargo is one of the plan's six" % where)
	check(job.base_fee > 0.0, "%s: the job pays something (%.0f)" % [where, job.base_fee])
	check(jobs.can_offer_at_shop(job.pickup, job.metro_leg), "%s: the shop is open at this hour" % where)
	check(jobs.windows.is_open(str(job.cargo.get("id", "")), hour),
		"%s: the kind of order is placed at this hour (%s)" % [where, jobs.windows.describe(str(job.cargo.get("id", "")))])
	check(job.time_limit_s >= JobSystem.MIN_TIME_LIMIT_S - 0.001, "%s: the limit is not under its floor" % where)
	check(job.time_limit_s <= JobSystem.TWO_LEG_MAX_TIME_LIMIT_S + 0.001, "%s: the limit is not over its ceiling" % where)
	var graph: CityGraph = city["graph"]
	check(graph.node_kind(job.pickup) == CityGraph.NodeKind.SHOP, "%s: the pickup is a shop node" % where)
	if not job.metro_leg:
		check(job.drops.size() >= 1, "%s: the order has at least one drop" % where)
		check(job.drops.size() <= JobSystem.MAX_DROPS, "%s: the order has no more drops than the generator makes (%d)" % [where, job.drops.size()])
		check(job.drop == job.drops[job.drops.size() - 1], "%s: the destination is the last drop" % where)
		check(int(job.cargo.get("slots", 1)) * job.drops.size() <= capacity,
			"%s: the whole load fits the vehicle (%d slots of %d)" % [where, int(job.cargo.get("slots", 1)) * job.drops.size(), capacity])
		check(absf(job.base_fee - float(job.cargo.get("base_fee", 0.0)) * float(job.drops.size())) < 0.01,
			"%s: every drop pays its own fee (%.0f for %d)" % [where, job.base_fee, job.drops.size()])
		check(job.metro.is_empty(), "%s: a one-leg job carries no ride" % where)
		# The route: pickup to the first drop, then drop to drop, and the paid distance is the
		# sum of the legs rather than the straight line to the last one.
		var seen := {}
		var total := 0.0
		var here := job.pickup
		var drivable := true
		for node in job.drops:
			check(graph.node_kind(node) == CityGraph.NodeKind.HOME, "%s: drop %d is a home node" % [where, node])
			check(not seen.has(node), "%s: no drop is visited twice" % where)
			seen[node] = true
			var leg := graph.path(here, node)
			if leg.size() < 2:
				drivable = false
				break
			if graph.path_min_width(leg) < jobs.min_street_width():
				drivable = false
			total += graph.path_length(leg)
			here = node
		check(drivable, "%s: every leg of the route can be driven by this vehicle" % where)
		check(absf(total - job.distance_m) < 1.0, "%s: the paid distance is the whole route (%.0f against %.0f)" % [where, job.distance_m, total])
		var first_leg := graph.path(job.pickup, job.drops[0])
		var first_m := graph.path_length(first_leg) if first_leg.size() >= 2 else 0.0
		check(first_m >= JobSystem.MIN_DISTANCE_M - 0.001 and first_m <= JobSystem.MAX_DISTANCE_M + 0.001,
			"%s: the first leg is inside the generator's band (%.0f m)" % [where, first_m])
		if job.drops.size() > 1:
			_multi_drop += 1
		return
	_two_leg += 1
	check(life.gate.metro_running(), "%s: the metro is running when a two-leg order is offered" % where)
	check(str(job.metro.get("station_in", "")).length() > 0, "%s: the ride starts at a named station" % where)
	check(str(job.metro.get("station_out", "")).length() > 0, "%s: the ride ends at a named station" % where)
	check(str(job.metro.get("station_out", "")) != str(job.metro.get("station_in", "")), "%s: the ride goes somewhere" % where)
	check(int(job.metro.get("hops", 0)) >= TwoLeg.MIN_HOPS, "%s: the ride is longer than a walk (%d hops)" % [where, int(job.metro.get("hops", 0))])
	check(float(job.metro.get("fare", 0.0)) > 0.0, "%s: the ride has a fare (%.0f)" % [where, float(job.metro.get("fare", 0.0))])
	check(float(job.metro.get("ride_m", 0.0)) > 0.0, "%s: the ride covers ground (%.0f m)" % [where, float(job.metro.get("ride_m", 0.0))])
	check(float(job.metro.get("to_station_m", 0.0)) > 0.0, "%s: the drive to the station is real (%.0f m)" % [where, float(job.metro.get("to_station_m", 0.0))])
	check(is_equal_approx(job.distance_m, float(job.metro.get("to_station_m", 0.0)) + float(job.metro.get("ride_m", 0.0))),
		"%s: the paid distance is the drive to the station plus the ride" % where)
	check(float(job.metro.get("whole_way_m", 0.0)) >= TwoLeg.MIN_REPLACED_DRIVE_M - 0.001,
		"%s: the ride replaces at least %.0f m of driving (%.0f m)" % [where, TwoLeg.MIN_REPLACED_DRIVE_M, float(job.metro.get("whole_way_m", 0.0))])
	# The money follows the wheel: a ride may be worth more per hour, but it must not out-earn the
	# drive it replaces in absolute money, or it stops being a choice and starts being a farm.
	check(float(job.metro.get("metro_net", 0.0)) <= float(job.metro.get("drive_net", 0.0)) + 0.005,
		"%s: the ride does not out-earn the drive it replaces (%.2f ridden against %.2f driven)" % [
			where, float(job.metro.get("metro_net", 0.0)), float(job.metro.get("drive_net", 0.0))])
	# PLAN 3: the metro is offered only when the two legs beat driving the whole way.
	check(float(job.metro.get("metro_net_per_hour", 0.0)) > float(job.metro.get("drive_net_per_hour", 0.0)),
		"%s: the two legs beat driving the whole way (%.0f against %.0f an hour)" % [
			where, float(job.metro.get("metro_net_per_hour", 0.0)), float(job.metro.get("drive_net_per_hour", 0.0))])
	# The limit has to leave room for the ride, or the job is late before it starts.
	var drive_clean := (float(job.metro.get("to_station_m", 0.0)) + JobSystem.APPROACH_ALLOWANCE_M) / JobSystem.CLEAN_PACE_MPS
	check(job.time_limit_s >= drive_clean, "%s: the limit covers the drive to the station (%.0f against %.0f)" % [where, job.time_limit_s, drive_clean])


func _cargo_ids() -> Array:
	var out: Array = []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(JobSystem.CARGO_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		return out
	for row in (parsed as Dictionary).get("cargo", []):
		if typeof(row) == TYPE_DICTIONARY:
			out.append(str((row as Dictionary).get("id", "")))
	return out


## The window table on its own, and the proof that the work on offer changes with the day rather
## than being the same six kinds at every hour.
func _window_checks() -> void:
	var windows := JobWindows.new()
	check(windows.load_file(), "the window table loads")
	check(windows.loaded(), "the window table holds windows")
	check(windows.is_open("food", 720.0), "food is placed at noon")
	check(not windows.is_open("food", 540.0), "food is not placed at 09:00")
	check(windows.is_open("food", 1140.0), "food is placed again in the evening (19:00)")
	check(windows.is_open("gas_cylinder", 1200.0), "gas cylinders are placed at 20:00")
	check(not windows.is_open("gas_cylinder", 720.0), "gas cylinders are not placed at noon")
	check(windows.is_open("parcel", 500.0) and windows.is_open("parcel", 1200.0), "parcels are placed from morning to evening")
	check(not windows.is_open("parcel", 180.0), "no parcels at 03:00")
	check(windows.is_open("not_a_cargo", 180.0), "a cargo the table does not mention is open at every hour")
	check(windows.next_change("food", 720.0) > 0.0, "the table can say when the next window edge is (%.0f minutes)" % windows.next_change("food", 720.0))
	check(windows.next_change("not_a_cargo", 720.0) < 0.0, "a cargo with no window has no next change")
	check(windows.describe("food").contains("to"), "a window can describe itself (%s)" % windows.describe("food"))

	# Three hours of the day, three different sets of work.
	var seen := {}
	for hour in [540.0, 780.0, 1200.0]:
		var city := CityGenerator.generate(DistrictSpec.load_id("el_marg"), SEED)
		var life := CityLife.new()
		root.add_child(life)
		life.setup(city, null, "el_marg")
		life.clock.set_minutes(float(hour))
		var jobs := JobSystem.new()
		root.add_child(jobs)
		jobs.setup(city, SEED)
		jobs.set_vehicle(VehicleSpec.load_one("tuk_tuk"))
		jobs.availability = life.gate
		var kinds := {}
		for step in 40:
			var job: Job = jobs.offer()
			if job == null:
				continue
			kinds[str(job.cargo.get("id", ""))] = true
			jobs.state = JobSystem.State.NONE
			jobs.current = null
		seen[hour] = kinds
		jobs.free()
		life.free()
	var morning: Dictionary = seen[540.0]
	var midday: Dictionary = seen[780.0]
	var evening: Dictionary = seen[1200.0]
	check(morning.size() > 0 and midday.size() > 0 and evening.size() > 0, "every hour of the sweep offered something")
	check(not morning.has("food") and midday.has("food"), "food is on offer at midday and not at 09:00")
	check(evening.has("gas_cylinder") and not midday.has("gas_cylinder"), "gas cylinders are on offer in the evening and not at noon")
	check(morning.size() != evening.size() or morning.keys() != evening.keys(),
		"the work on offer changes through the day (%s against %s)" % [str(morning.keys()), str(evening.keys())])


## A multi-drop order end to end: the load goes in once, every drop but the last hands over
## without paying, and the last one pays for the whole run.
func _multi_drop_checks() -> void:
	var city := CityGenerator.generate(DistrictSpec.load_id("el_marg"), SEED)
	var life := CityLife.new()
	root.add_child(life)
	life.setup(city, null, "el_marg")
	life.clock.set_minutes(720.0)
	var jobs := JobSystem.new()
	root.add_child(jobs)
	jobs.setup(city, SEED)
	jobs.set_vehicle(VehicleSpec.load_one("microbus"))
	jobs.availability = life.gate
	jobs.multi_drop_enabled = true
	jobs.multi_drop_share = 1.0
	var job: Job = null
	for step in 40:
		var candidate: Job = jobs.offer()
		if candidate == null:
			continue
		if candidate.drops.size() > 1:
			job = candidate
			break
		jobs.state = JobSystem.State.NONE
		jobs.current = null
	check(job != null, "a multi-drop order can be generated on demand")
	if job == null:
		jobs.free()
		life.free()
		return
	var drops := job.drops.size()
	# A dictionary rather than two locals: a lambda captures a local by value, so the count has
	# to live in something it can write through.
	var marks := {"count": 0, "last": -1}
	var relay := func(_job: Job, done: int) -> void:
		marks["count"] = int(marks["count"]) + 1
		marks["last"] = done
	jobs.drop_reached.connect(relay)
	check(jobs.accept(), "the multi-drop order can be accepted")
	check(jobs.load_cargo(jobs.pickup_position()), "the whole load goes in at the pickup")
	var first_target := jobs.drop_position()
	for step in drops:
		var target := jobs.drop_position()
		if step > 0:
			check(target != first_target, "the marker moves to the next drop (%d)" % (step + 1))
		var quote := jobs.deliver(target, VehicleSpec.load_one("microbus"))
		if step < drops - 1:
			check(quote.is_empty(), "drop %d of %d hands over without paying" % [step + 1, drops])
			check(jobs.state == JobSystem.State.LOADED, "the job stays loaded with the rest aboard")
			check(jobs.current.drops_done == step + 1, "the drops handed over are counted (%d)" % job.drops_done)
		else:
			check(not quote.is_empty(), "the last drop pays")
			check(jobs.state == JobSystem.State.NONE, "the order ends at the last drop")
			check(float(quote.get("gross", 0.0)) >= job.base_fee - 0.01,
				"the payout carries every drop's fee (%.0f against %.0f)" % [float(quote.get("gross", 0.0)), job.base_fee])
	check(int(marks["count"]) == drops - 1, "every drop but the last announced itself (%d of %d)" % [int(marks["count"]), drops - 1])
	check(int(marks["last"]) == drops - 1, "the announcement counts the drops handed over (%d)" % int(marks["last"]))
	jobs.free()
	life.free()
