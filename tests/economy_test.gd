extends SceneTree
## The payout formula, the prices around it, and the scripted hour the phase 5 gate asks for.
##   godot --headless --path . --script res://tests/economy_test.gd
##
## The arithmetic is checked against numbers worked out by hand from PLAN 8, and the hour is
## driven through the real job generator on the real Ain Shams graph, so the distances and the
## time limits are the ones the game would hand a player rather than an average.

const SEED := 1234567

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
	print("== economy test")
	var tuk := VehicleSpec.load_one("tuk_tuk")
	var bike := VehicleSpec.load_one("motorcycle")
	var bus := VehicleSpec.load_one("microbus")
	test_formula_by_hand(tuk)
	test_multipliers(tuk, bike, bus)
	test_bonus_edges(tuk)
	test_damage(tuk)
	test_fuel(tuk, bus)
	test_repair_curve(tuk)
	test_sinks(tuk)
	test_scripted_hour(tuk, bike, bus)
	# A section Payout reads and data/economy.json does not carry falls back silently, which would
	# change every price that depends on it without a single test failing. Every section it reads
	# has to be there.
	for name in ["payout", "cargo_base_fee_egp", "repair", "tow", "earnings_band_egp_per_hour"]:
		check(not Payout.section(name).is_empty(), "data/economy.json carries the %s section Payout reads" % name)
	print("== economy test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## base 45, one kilometre, tuk-tuk: 45 + 6 * 1 * 1.15 = 51.90 gross.
func test_formula_by_hand(tuk: Dictionary) -> void:
	var quote := Payout.quote(45.0, 1000.0, tuk, 60.0, 300.0)
	check(absf(float(quote["gross"]) - 51.9) < 0.005, "gross is the fee plus 6 EGP a km at the tuk-tuk multiplier (%.2f)" % float(quote["gross"]))
	# 60 s of a 300 s limit is 20 percent, inside the 60 percent line, so a quarter on top.
	check(absf(float(quote["bonus"]) - 12.98) < 0.02, "a fast delivery earns a quarter of the gross (%.2f)" % float(quote["bonus"]))
	# 1 km at 5.5 l/100 km is 0.055 l, at 13 EGP a litre.
	check(absf(float(quote["fuel"]) - 0.72) < 0.01, "fuel is the litres the distance burns (%.2f)" % float(quote["fuel"]))
	var expected := float(quote["gross"]) + float(quote["bonus"]) - float(quote["fuel"])
	check(absf(float(quote["net"]) - expected) < 0.005, "net is gross plus bonus less fuel (%.2f vs %.2f)" % [float(quote["net"]), expected])
	# The distance scales the per km part only: 2 km doubles the 6.90 and leaves the fee.
	var far := Payout.quote(45.0, 2000.0, tuk, 60.0, 300.0)
	check(absf(float(far["gross"]) - (45.0 + 13.8)) < 0.01, "the fee does not move with distance (%.2f)" % float(far["gross"]))


func test_multipliers(tuk: Dictionary, bike: Dictionary, bus: Dictionary) -> void:
	check(absf(Payout.multiplier_for(bike) - 1.0) < 0.0001, "the motorcycle pays the plan's 1.0 multiplier (%.2f)" % Payout.multiplier_for(bike))
	check(absf(Payout.multiplier_for(tuk) - 1.15) < 0.0001, "the tuk-tuk pays the plan's 1.15 multiplier (%.2f)" % Payout.multiplier_for(tuk))
	check(absf(Payout.multiplier_for(bus) - 1.35) < 0.0001, "the microbus pays the plan's 1.35 multiplier (%.2f)" % Payout.multiplier_for(bus))
	check(Payout.multiplier_for(bus) > Payout.multiplier_for(tuk) and Payout.multiplier_for(tuk) > Payout.multiplier_for(bike),
		"the bigger the vehicle, the more a kilometre is worth")
	# The plan's numbers are the ones the balance pass is measured against, so a spec that
	# still carries the phase 2 multiplier must not win, whatever it says.
	var stale := tuk.duplicate()
	stale["vehicle_multiplier"] = 9.9
	check(absf(Payout.multiplier_for(stale) - 1.15) < 0.0001,
		"the plan's multiplier wins over the one the spec carries (%.2f)" % Payout.multiplier_for(stale))


func test_bonus_edges(tuk: Dictionary) -> void:
	var gross := Payout.gross(50.0, 1000.0, tuk)
	# The line is read from the data rather than written here, so re-deriving it moves this check
	# with it instead of leaving a stale 60 percent behind.
	var line := Payout.rate("time_bonus_threshold", 0.9) * 300.0
	check(Payout.time_bonus(gross, line, 300.0) > 0.0, "exactly %.0f percent of the limit still earns the bonus" % (line / 3.0))
	check(Payout.time_bonus(gross, line + 0.5, 300.0) == 0.0, "a second over %.0f percent earns nothing" % (line / 3.0))
	check(Payout.time_bonus(gross, 10.0, 0.0) == 0.0, "a job with no time limit earns no bonus")
	check(absf(Payout.time_bonus(gross, 10.0, 300.0) - Payout.money(gross * 0.25)) < 0.005, "the bonus is a quarter of the gross")


func test_damage(tuk: Dictionary) -> void:
	var quote := Payout.quote(50.0, 1000.0, tuk, 60.0, 300.0, 0.5)
	check(absf(float(quote["damage"]) - float(quote["gross"]) * 0.5) < 0.005, "half the load lost takes half the gross (%.2f)" % float(quote["damage"]))
	# Late enough that no bonus is in the quote: the run is ruined and out of time.
	var ruined := Payout.quote(50.0, 1000.0, tuk, 290.0, 300.0, 0.0)
	check(absf(float(ruined["damage"]) - float(ruined["gross"])) < 0.005, "a load ruined takes the whole gross")
	check(float(ruined["net"]) < 0.0, "a ruined load leaves the player out of pocket on the run (%.2f)" % float(ruined["net"]))


func test_fuel(tuk: Dictionary, bus: Dictionary) -> void:
	var tuk_five := Payout.fuel_cost(5000.0, tuk)
	check(absf(tuk_five - (0.275 * 13.0)) < 0.01, "5 km in the tuk-tuk is 0.275 l at 13 EGP (%.2f)" % tuk_five)
	var bus_five := Payout.fuel_cost(5000.0, bus)
	check(absf(bus_five - (0.6 * 13.0)) < 0.01, "5 km in the microbus is 0.6 l at 13 EGP (%.2f)" % bus_five)
	check(bus_five > tuk_five * 2.0, "the microbus burns more than twice what the tuk-tuk does")
	# A two-leg job only burns fuel on the legs it drives.
	var two_leg := Payout.quote(45.0, 3000.0, tuk, 100.0, 600.0, 1.0, 9.0, 600.0)
	check(absf(float(two_leg["fuel"]) - Payout.fuel_cost(600.0, tuk)) < 0.005, "a two-leg job is charged fuel for the driven legs only (%.2f)" % float(two_leg["fuel"]))
	# And it is only paid for the legs it drives. Three kilometres of job, six hundred metres
	# driven: the per-kilometre rate pays the six hundred, not the three kilometres.
	check(absf(float(two_leg["driven_km"]) - 0.6) < 0.0005, "the driven distance is the 0.6 km of road (%.3f)" % float(two_leg["driven_km"]))
	check(absf(float(two_leg["ridden_km"]) - 2.4) < 0.0005, "and the 2.4 km that went by train is kept apart (%.3f)" % float(two_leg["ridden_km"]))
	check(absf(float(two_leg["gross"]) - (45.0 + 6.0 * 0.6 * Payout.multiplier_for(tuk))) < 0.01, "so the gross is the fee and the driven kilometres only (%.2f)" % float(two_leg["gross"]))
	var driven_same := Payout.quote(45.0, 3000.0, tuk, 100.0, 600.0)
	check(float(driven_same["gross"]) > float(two_leg["gross"]), "the same job driven pays more distance money than ridden (%.2f against %.2f)" % [float(driven_same["gross"]), float(two_leg["gross"])])
	check(absf(float(driven_same["ridden_km"])) < 0.0005, "and a driven job has no ridden kilometres at all (%.3f)" % float(driven_same["ridden_km"]))


func test_repair_curve(tuk: Dictionary) -> void:
	check(Payout.repair_cost(1.0, tuk) == 0.0, "an untouched body costs nothing")
	check(absf(Payout.repair_cost(0.5, tuk) - 3000.0) < 0.01, "half a body is half a rebuild above the line (%.0f)" % Payout.repair_cost(0.5, tuk))
	var at_line := Payout.repair_cost(0.4, tuk)
	check(absf(at_line - 6000.0 * 0.6) < 0.01, "at the 40 percent line the bill is still the straight one (%.0f)" % at_line)
	var just_below := Payout.repair_cost(0.39, tuk)
	var below := Payout.repair_cost(0.2, tuk)
	check(just_below > 6000.0 * 0.61 and below > 6000.0 * 0.8,
		"below 40 percent the bill is more than the panel that is missing (%.0f against %.0f, %.0f against %.0f)" % [just_below, 6000.0 * 0.61, below, 6000.0 * 0.8])
	var wrecked := Payout.repair_cost(0.0, tuk)
	check(absf(wrecked - 8100.0) < 0.01, "a wrecked tuk-tuk is 1.35 rebuilds (%.0f)" % wrecked)
	var previous := -1.0
	var monotonic := true
	for step in 21:
		var health := float(step) / 20.0
		var cost := Payout.repair_cost(health, tuk)
		if previous >= 0.0 and cost > previous:
			monotonic = false
		previous = cost
	check(monotonic, "a healthier body never costs more to put right")
	# Wear: a clean hour on each vehicle, which is what the band has to cover.
	check(absf(Payout.wear_repair_cost(1.0, tuk) - 180.0) < 0.01, "a clean hour wears 3 percent of the tuk-tuk's body (%.0f)" % Payout.wear_repair_cost(1.0, tuk))


func test_sinks(tuk: Dictionary) -> void:
	check(absf(Payout.tank_cost(tuk) - 104.0) < 0.01, "a tuk-tuk tank is 8 litres at 13 EGP (%.0f)" % Payout.tank_cost(tuk))
	check(absf(Payout.garage_rent() - 15.0) < 0.01, "the garage rent is the plan's 15 EGP a day (%.0f)" % Payout.garage_rent())
	var tow := Payout.tow()
	check(absf(float(tow["fee"]) - 30.0) < 0.01 and absf(float(tow["game_minutes"]) - 15.0) < 0.01,
		"a tow is 30 EGP and a quarter of an hour (%.0f EGP, %.0f game minutes)" % [float(tow["fee"]), float(tow["game_minutes"])])
	var costs := EarningsSim.running_costs(tuk)
	check(float(costs["total"]) < Payout.band()["low"], "the hour's own sinks fit inside the bottom of the band (%.0f against %.0f)" % [float(costs["total"]), Payout.band()["low"]])


## The gate: one scripted hour of clean driving, through the real job generator on the real
## graph, has to land inside the earnings band and pay for a tank and the wear it caused.
func test_scripted_hour(tuk: Dictionary, bike: Dictionary, bus: Dictionary) -> void:
	var city := CityGenerator.generate(DistrictSpec.load_id("ain_shams"), SEED)
	var graph: CityGraph = city["graph"]
	var jobs := JobSystem.new()
	jobs.setup(city, SEED)
	jobs.set_vehicle(tuk)
	var plan := _scripted_jobs(jobs, graph)
	check(plan.size() >= 10, "the scripted hour has jobs to drive (%d)" % plan.size())

	var hour := EarningsSim.run(plan, tuk)
	print("      scripted hour, tuk-tuk: %d deliveries in %.0f s, %.2f km, %d with the bonus" % [
		int(hour["deliveries"]), float(hour["seconds"]), float(hour["distance_m"]) / 1000.0, int(hour["bonuses"])])
	print("      gross %.2f, bonus %.2f, fuel %.2f, wear %.2f, rent %.2f, kept %.2f, per hour %.2f (band %.0f to %.0f)" % [
		float(hour["gross"]), float(hour["bonus"]), float(hour["fuel"]), float(hour["wear"]),
		float(hour["rent"]), float(hour["kept"]), float(hour["kept_per_hour"]),
		float(Payout.band()["low"]), float(Payout.band()["high"])])
	check(bool(hour["in_band"]), "an hour of clean driving lands inside the earnings band (%.0f EGP per hour)" % float(hour["kept_per_hour"]))
	var costs := EarningsSim.running_costs(tuk)
	check(float(hour["kept"]) > float(costs["total"]), "the hour pays for a tank, its own wear and the rent (%.0f kept against %.0f of costs)" % [float(hour["kept"]), float(costs["total"])])
	check(int(hour["deliveries"]) >= 8, "the hour holds a real number of deliveries (%d)" % int(hour["deliveries"]))
	check(float(hour["seconds"]) <= 3600.0, "the hour does not run past its own clock (%.0f s)" % float(hour["seconds"]))

	# The band is a target, not a description of whatever the formula happens to produce: the
	# same hour with the same numbers twice must give the same money, or the balance pass is
	# measuring noise.
	var again := EarningsSim.run(plan, tuk)
	check(absf(float(again["kept_per_hour"]) - float(hour["kept_per_hour"])) < 0.005, "the same hour pays the same money twice")

	# The other two vehicles, for the record: the band is set on the tuk-tuk because it is the
	# vehicle a player starts in, and these two are printed so a later balance pass can see them.
	for spec in [bike, bus]:
		var other := EarningsSim.run(plan, spec)
		print("      same hour, %s: %d deliveries, kept %.0f, per hour %.0f" % [
			String(spec.get("name", "")), int(other["deliveries"]), float(other["kept"]), float(other["kept_per_hour"])])


## The job list an hour would actually produce: the real generator's offers, in order, with the
## real drive from the last drop to the next pickup measured on the graph.
func _scripted_jobs(jobs: JobSystem, graph: CityGraph) -> Array:
	var out: Array = []
	var here: int = -1
	var guard := 0
	while out.size() < 60 and guard < 400:
		guard += 1
		var job: Job = jobs.offer()
		if job == null:
			break
		var leg_in := 0.0
		if here >= 0:
			var path := graph.path(here, job.pickup)
			if path.size() < 2:
				continue
			leg_in = graph.path_length(path)
		out.append({
			"distance_m": job.distance_m,
			"pickup_leg_m": leg_in,
			"time_limit_s": job.time_limit_s,
			"base_fee": job.base_fee,
		})
		# Clear the offer so the generator will make the next one: accept it, load it and
		# hand it over, exactly as a player would, and ignore the quote.
		jobs.accept()
		jobs.load_cargo(jobs.pickup_position())
		jobs.deliver(jobs.drop_position(), VehicleSpec.load_one("tuk_tuk"))
		here = job.drop
	return out
