extends SceneTree
## Runs one job from offer to payment, and checks the payout arithmetic by hand.
##   godot --headless --path . --script res://tests/job_test.gd

const SEED := 1234567

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== job test")
	var spec := DistrictSpec.load_file("res://data/districts/ain_shams.json")
	var city := CityGenerator.generate(spec, SEED)
	var vehicle := VehicleSpec.load_one("tuk_tuk")
	var jobs := JobSystem.new()
	jobs.setup(city, SEED)
	jobs.set_vehicle(VehicleSpec.load_one("tuk_tuk"))

	var job := jobs.offer()
	check(job != null, "a job is offered at the start")
	check(jobs.state == JobSystem.State.OFFERED, "the job starts as offered")
	check(job.distance_m >= JobSystem.MIN_DISTANCE_M and job.distance_m <= JobSystem.MAX_DISTANCE_M,
		"the job distance is inside the band (%.0f m)" % job.distance_m)
	check(jobs.accept(), "the job can be accepted")
	check(jobs.state == JobSystem.State.ACCEPTED, "the job moves to accepted")

	jobs.tick(5.0)
	var far_away := Vector2(-5000, -5000)
	check(not jobs.load_cargo(far_away), "cargo cannot be loaded away from the pickup")
	check(jobs.load_cargo(jobs.pickup_position()), "cargo loads at the pickup")
	check(jobs.state == JobSystem.State.LOADED, "the job moves to loaded")
	check(jobs.deliver(jobs.pickup_position(), vehicle).is_empty(), "delivery fails at the pickup")

	var quote := jobs.deliver(jobs.drop_position(), vehicle)
	check(not quote.is_empty(), "delivery succeeds at the drop")
	var per_km := Payout.rate("per_km_egp", 6.0) * Payout.multiplier_for(vehicle)
	var expected_gross: float = job.base_fee + per_km * (job.distance_m / 1000.0)
	check(absf(float(quote["gross"]) - expected_gross) < 0.01,
		"gross pay is base fee plus %.2f EGP per km (%.1f vs %.1f)" % [per_km, float(quote["gross"]), expected_gross])
	check(float(quote["bonus"]) > 0.0, "a fast delivery earns the time bonus")
	check(float(quote["net"]) > 0.0, "the delivery pays (%.0f EGP)" % float(quote["net"]))

	var state := GameState.new()
	var before := state.money
	state.add_delivery(quote)
	check(absf(state.money - (before + float(quote["net"]))) < 0.01, "the money lands in the game state")
	check(state.deliveries == 1, "the delivery is counted")

	# The clock: a job left too long expires and a new one can be offered.
	var late := JobSystem.new()
	late.setup(city, SEED)
	late.set_vehicle(VehicleSpec.load_one("tuk_tuk"))
	var slow_job := late.offer()
	late.accept()
	late.tick(slow_job.time_limit_s * 1.7)
	check(late.state == JobSystem.State.NONE, "an overrun job expires")
	check(late.offer() != null, "a new job is offered after an expiry")

	# A second offer must not replace a job the player is already carrying.
	jobs.offer()
	jobs.accept()
	var carried: Job = jobs.current
	check(jobs.offer() == null, "no second job is offered while one is accepted")
	check(jobs.current == carried, "the accepted job is still the one in hand")
	jobs.load_cargo(jobs.pickup_position())
	check(jobs.state == JobSystem.State.LOADED, "the job loads")
	check(jobs.offer() == null, "no second job is offered while one is loaded")
	check(jobs.current == carried, "the loaded job is still the one in hand")

	# Every offer has to be one the vehicle in hand can actually take. A motorcycle has a
	# single slot, and an offer it cannot accept used to sit there refusing every press of E.
	var checked := 0
	var too_big := 0
	var too_narrow := 0
	for vid in ["motorcycle", "tuk_tuk", "microbus"]:
		var spec_data := VehicleSpec.load_one(vid)
		var sys := JobSystem.new()
		sys.setup(city, SEED)
		sys.set_vehicle(spec_data)
		var capacity := int(spec_data.get("cargo_slots", 1))
		var width := float(spec_data.get("min_street_width_m", 0.0))
		for i in 25:
			var offered := sys.offer()
			if offered == null:
				break
			checked += 1
			if int(offered.cargo.get("slots", 1)) > capacity:
				too_big += 1
			var points := sys.graph.path(offered.pickup, offered.drop)
			if sys.graph.path_min_width(points) < width:
				too_narrow += 1
			sys.accept()
			sys.tick(offered.time_limit_s * 2.0)
	check(checked >= 30, "offers were generated for all three vehicles (%d)" % checked)
	check(too_big == 0, "no offer needs more cargo slots than the vehicle has (%d too big)" % too_big)
	check(too_narrow == 0, "no offer routes through a street too narrow for the vehicle (%d too narrow)" % too_narrow)

	print("== job test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
