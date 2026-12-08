extends SceneTree
## The clock and the job system: a shop that is shut hands over nothing, and a two-leg job does
## not exist while the metro is shut.
##   godot --headless --path . --script res://tests/job_time_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== job time test")
	var spec := DistrictSpec.load_id("ain_shams")
	var city := CityGenerator.generate(spec, 1234567)
	var life := CityLife.new()
	root.add_child(life)
	check(life.setup(city, null, "ain_shams"), "the city's day builds")
	var jobs := JobSystem.new()
	root.add_child(jobs)
	jobs.setup(city, 1234567)
	var vehicle := VehicleSpec.make("tuk_tuk")
	jobs.set_vehicle(vehicle.spec)
	jobs.availability = life.gate

	# 03:00: every shop in the table is shut, so there is nothing to collect.
	life.clock.set_minutes(180.0)
	var shop: int = city["shops"][0]
	check(not life.gate.shop_open(shop), "the first shop is shut at 03:00")
	check(jobs.offer() == null, "no job is offered at 03:00")
	check(String(life.gate.explain(shop)).length() > 0, "the gate can say why (%s)" % life.gate.explain(shop))

	# The metro is shut between 01:00 and 05:00, so a two-leg job cannot be offered.
	check(not life.gate.metro_running(), "the metro is shut at 03:00")
	check(not life.gate.can_offer(shop, true), "a metro job is refused at 03:00")
	check(not jobs.can_offer_at_shop(shop, true), "the job system refuses a metro leg at 03:00")

	# Noon: shops are open and the metro is running.
	life.clock.set_minutes(720.0)
	check(life.gate.metro_running(), "the metro is running at noon")
	check(jobs.can_offer_at_shop(shop, true), "a metro job is allowed at noon")
	var job: Job = jobs.offer()
	check(job != null, "a job is offered at noon")
	if job != null:
		var shop_type := life.shop_type_of(job.pickup)
		check(life.hours.is_open(shop_type, life.clock.minutes),
			"the offered job is collected from an open %s" % shop_type)
		check(jobs.accept(), "the job can be accepted at noon")

	# The hour can turn between the offer and the accept.
	life.clock.set_minutes(180.0)
	jobs.state = JobSystem.State.OFFERED
	check(not jobs.accept(), "a job cannot be accepted once its shop has shut")

	# Every shop type the gate assigns is one the table knows, and it is stable per node.
	var unknown := 0
	for shop_node in city["shops"]:
		var kind := life.shop_type_of(int(shop_node))
		if not life.hours.has_type(kind):
			unknown += 1
		if kind != life.shop_type_of(int(shop_node)):
			unknown += 1
	check(unknown == 0, "every shop node gets a known, stable type (%d problems)" % unknown)

	print("== job time test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
