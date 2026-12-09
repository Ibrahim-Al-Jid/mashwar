extends SceneTree
## Reputation in both directions, the district gates in the metro's own order, the shift and
## its end of day summary, and what money buys for the vehicle.
##   godot --headless --path . --script res://tests/progression_test.gd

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
	print("== progression test")
	test_rules()
	test_reputation_rises()
	test_reputation_falls()
	test_floor_and_cap()
	test_gates()
	test_shift()
	test_upgrades()
	print("== progression test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func test_rules() -> void:
	check(int(Reputation.rules().get("clean_delivery", 0)) == 1, "a clean delivery is worth one point")
	check(int(Reputation.rules().get("wrecked_delivery", 0)) == -2, "a wreck costs two")
	check(int(Reputation.rules().get("expired_job", 0)) == -1, "an abandoned job costs one")
	check(Reputation.cap() == 100, "reputation tops out at 100")


func test_reputation_rises() -> void:
	var rep := Reputation.new()
	var clean := rep.delivered("ain_shams", 1.0, true)
	check(int(clean["delta"]) == 1, "a clean delivery raises the district by one")
	check(rep.get_rep("ain_shams") == 1, "and the ledger has it")
	check(rep.total() == 1, "the total counts it")
	var damaged := rep.delivered("ain_shams", 0.6, true)
	check(int(damaged["delta"]) == 0, "a damaged load moves nothing")
	var late := rep.delivered("ain_shams", 1.0, false)
	check(int(late["delta"]) == 0, "a load that arrived late and whole moves nothing either")
	check(rep.get_rep("ain_shams") == 1, "the district is where it was")
	var other := rep.delivered("matariya", 1.0, true)
	check(int(other["delta"]) == 1 and rep.get_rep("matariya") == 1, "a delivery in another district moves that one")
	check(rep.total() == 2, "the total follows both districts")


func test_reputation_falls() -> void:
	var rep := Reputation.new()
	rep.set_rep("ain_shams", 5)
	var wreck := rep.delivered("ain_shams", 0.2, true)
	check(int(wreck["delta"]) == -2 and String(wreck["reason"]) == "wrecked", "a wrecked load costs two points (%d)" % int(wreck["delta"]))
	check(rep.get_rep("ain_shams") == 3, "and the district is two down")
	var expired := rep.expired("matariya")
	check(int(expired["delta"]) == 0, "an expiry cannot take a district below zero (%d)" % int(expired["delta"]))
	rep.set_rep("matariya", 4)
	var lost := rep.expired("matariya")
	check(int(lost["delta"]) == -1 and rep.get_rep("matariya") == 3, "an abandoned job costs the district it was collected in")


func test_floor_and_cap() -> void:
	var rep := Reputation.new()
	for i in 4:
		rep.expired("shubra")
	check(rep.get_rep("shubra") == 0, "reputation never goes below zero")
	rep.set_rep("ain_shams", 99)
	rep.delivered("ain_shams", 1.0, true)
	rep.delivered("ain_shams", 1.0, true)
	check(rep.get_rep("ain_shams") == 100, "and never above 100 (%d)" % rep.get_rep("ain_shams"))


func test_gates() -> void:
	var order := Reputation.unlock_order()
	# The ladder is the authored anchors with the districts the line reaches between them, so the
	# anchors have to keep their own order and every district a station stands in has to be in it.
	var anchors: Array = Reputation.progression().get("unlock_order", [])
	var in_order := true
	var last := -1
	for id in anchors:
		var at := order.find(String(id))
		if at < 0 or at < last:
			in_order = false
		last = at
	check(in_order, "the authored anchors keep their own order in the ladder (%d of %d placed)" % [anchors.size(), order.size()])
	var sequence := Reputation.station_sequence()
	var missing: Array = []
	for id in sequence:
		if not order.has(String(id)):
			missing.append(id)
	check(missing.is_empty(), "and every district a station stands in is on it (%d districts, %d missing)" % [sequence.size(), missing.size()])
	var expected := {"ain_shams": 0, "matariya": 20, "el_marg": 30, "shubra": 50, "downtown": 70, "heliopolis": 85, "nasr_city": 100}
	var thresholds_ok := true
	for district in expected.keys():
		if Reputation.threshold(String(district)) != int(expected[district]):
			thresholds_ok = false
	check(thresholds_ok, "the gates are D-013's 20, 30, 50, 70, 85 and 100")

	var rep := Reputation.new()
	check(rep.is_unlocked("ain_shams"), "Ain Shams is open from the start")
	check(not rep.is_unlocked("matariya"), "Matariya is shut at nothing")
	check(String(rep.next_locked()) == "matariya", "and it is what the player is working towards")
	for i in 19:
		rep.delivered("ain_shams", 1.0, true)
	check(not rep.is_unlocked("matariya"), "19 clean deliveries is not enough")
	var progress := rep.progress()
	check(int(progress["remaining"]) == 1 and absf(float(progress["share"]) - 0.95) < 0.01,
		"the progress bar says one point to go (%.2f)" % float(progress["share"]))
	rep.delivered("ain_shams", 1.0, true)
	check(rep.is_unlocked("matariya"), "the twentieth clean delivery opens Matariya")
	check(String(rep.next_locked()) == "el_marg", "and the next gate is El Marg")
	check(rep.unlocked().size() == 2, "two districts are open (%d)" % rep.unlocked().size())

	# The gate counts the total, so spreading the work out opens the city as well as staying
	# in one neighbourhood does.
	var spread := Reputation.new()
	for district in ["ain_shams", "matariya", "el_marg"]:
		spread.set_rep(String(district), 10)
	check(spread.is_unlocked("matariya") and spread.is_unlocked("el_marg"), "thirty points across three districts opens the first two gates")

	# Everything open is the end of the ladder, and the summary has nothing left to point at.
	var done := Reputation.new()
	done.set_rep("nasr_city", 100)
	check(String(done.next_locked()) == "", "at a hundred the whole city is open")
	check(int(done.progress()["remaining"]) == 0, "and nothing is left to work towards")

	# A save round trip keeps the ledger.
	var written := spread.to_dict()
	var read_back := Reputation.new()
	read_back.from_dict(written)
	check(read_back.total() == spread.total() and read_back.is_unlocked("el_marg"), "reputation survives being written down and read back")


func test_shift() -> void:
	var tuk := VehicleSpec.load_one("tuk_tuk")
	var shift := Shift.new()
	shift.start(420.0, 0)
	check(not shift.has_ended(0), "the shift is open on the day it started")
	check(shift.has_ended(1), "and it ends when the clock rolls the day over")

	var rep := Reputation.new()
	# Matariya has standing to lose, so the expiry has something to take.
	rep.set_rep("matariya", 5)
	var clean := Payout.quote(50.0, 1000.0, tuk, 60.0, 300.0)
	var damaged := Payout.quote(50.0, 1000.0, tuk, 60.0, 300.0, 0.5)
	var rep_clean := rep.delivered("ain_shams", 1.0, true)
	var rep_damaged := rep.delivered("matariya", 0.5, true)
	var rep_expired := rep.expired("matariya")

	shift.record_delivery(clean, 1400.0, rep_clean)
	shift.record_delivery(damaged, 1400.0, rep_damaged)
	shift.record_expiry(rep_expired)
	shift.record_repair(300.0)
	shift.record_purchase(1200.0)
	shift.record_refuel(6.0)

	var summary := shift.summary(420.0)
	var earned := float(clean["gross"]) + float(clean["bonus"]) + float(damaged["gross"]) + float(damaged["bonus"])
	var spent := float(clean["fuel"]) + float(damaged["fuel"]) + float(damaged["damage"]) + 300.0 + 1200.0 + Payout.garage_rent()
	check(absf(float(summary["earned"]) - earned) < 0.02, "earned is what the customers paid (%.2f)" % float(summary["earned"]))
	check(absf(float(summary["spent"]) - spent) < 0.02, "spent is the fuel, the damage, the repair, the purchase and the rent (%.2f)" % float(summary["spent"]))
	check(absf(float(summary["net"]) - (earned - spent)) < 0.02, "net is earned less spent (%.2f)" % float(summary["net"]))
	# The summary has to agree with the wallet to the pound, or a player watches the numbers
	# disagree with their money.
	var wallet := float(clean["net"]) + float(damaged["net"]) - 300.0 - 1200.0 - Payout.garage_rent()
	check(absf(float(summary["net"]) - wallet) < 0.02, "and it is the change in the wallet (%.2f against %.2f)" % [float(summary["net"]), wallet])
	check(int(summary["deliveries"]) == 2, "two deliveries are counted")
	check(absf(float(summary["distance_km"]) - 2.8) < 0.01, "and the distance driven with them (%.2f km)" % float(summary["distance_km"]))
	check(int(summary["reputation_change"]) == 0, "the reputation change is the sum of both directions (%d)" % int(summary["reputation_change"]))
	check(int(summary["reputation_by_district"]["ain_shams"]) == 1 and int(summary["reputation_by_district"]["matariya"]) == -1,
		"and it is kept per district")
	check(String(summary["ended_at"]) == "07:00" and String(summary["started_at"]) == "07:00", "a whole day runs from 07:00 to 07:00")
	check(absf(float(summary["real_hours"]) - 1.0) < 0.001, "which is one real hour (%.2f)" % float(summary["real_hours"]))
	check(absf(float(summary["per_hour"]) - float(summary["net"])) < 0.02, "so the hourly rate for a full day is the day's net (%.2f)" % float(summary["per_hour"]))
	check(absf(float(summary["litres"]) - 6.0) < 0.001, "the fill is remembered (%.1f l)" % float(summary["litres"]))
	check(absf(float(summary["spent"]) - spent) < 0.02, "a fill is not charged a second time at the pump")
	check(Shift.clock_text(1439.5) == "23:59", "the clock reads as a clock (%s)" % Shift.clock_text(1439.5))


func test_upgrades() -> void:
	var tuk := VehicleSpec.load_one("tuk_tuk")
	var bike := VehicleSpec.load_one("motorcycle")
	check(Upgrades.ids() == ["engine", "rack", "suspension", "tyres"], "the four upgrades the plan names are in the data (%s)" % str(Upgrades.ids()))

	var tuned := Upgrades.apply(tuk, {"engine": 3})
	check(absf(float(tuned["accel_0_40_s"]) - 6.0 * 0.78) < 0.001, "an engine tune at level 3 gets to 40 in %.2f s instead of 6.00" % float(tuned["accel_0_40_s"]))
	check(absf(float(tuned["top_speed_kmh"]) - 55.0 * 1.12) < 0.001, "and raises the top speed to %.1f km/h" % float(tuned["top_speed_kmh"]))
	check(absf(float(tuk["accel_0_40_s"]) - 6.0) < 0.001, "the vehicle's own spec is not changed by upgrading it")

	var gripped := Upgrades.apply(tuk, {"tyres": 3})
	var before := pow(40.0 / 3.6, 2.0) / (2.0 * float(tuk["braking_mps2"]))
	var after := pow(40.0 / 3.6, 2.0) / (2.0 * float(gripped["braking_mps2"]))
	check(after < before * 0.85, "level 3 tyres cut the braking distance from 40 km/h by more than 15 percent (%.2f m to %.2f m)" % [before, after])

	var racked_bike := Upgrades.apply(bike, {"rack": 3})
	check(int(racked_bike["cargo_slots"]) == 2, "a motorcycle with a full rack still carries two slots, not four (%d)" % int(racked_bike["cargo_slots"]))
	var racked_tuk := Upgrades.apply(tuk, {"rack": 2})
	check(int(racked_tuk["cargo_slots"]) == 4, "the tuk-tuk's rack tops out at four (%d)" % int(racked_tuk["cargo_slots"]))

	check(absf(Upgrades.total_price({"engine": 2}) - 4200.0) < 0.01, "two engine levels cost 1,200 and 3,000 (%.0f)" % Upgrades.total_price({"engine": 2}))
	check(absf(Upgrades.next_price("engine", 3) + 1.0) < 0.01, "there is no price past the last level")
	check(Upgrades.next_price("engine", 0) > 0.0, "and the first level has one (%.0f)" % Upgrades.next_price("engine", 0))
	var everything := {"engine": 3, "tyres": 3, "rack": 3, "suspension": 3}
	var cost := Upgrades.total_price(everything)
	print("      a fully upgraded tuk-tuk costs %.0f EGP, which is %.1f clean hours at the band's target" % [cost, cost / float(Payout.band()["target"])])
	check(cost > Payout.band()["target"] * 10.0, "the whole upgrade ladder is a long term goal, not a shopping trip (%.0f EGP)" % cost)

	# A district the progression table does not name is not the same thing as the first district,
	# even though both read a threshold of zero: one is open from the start and the other has no row
	# yet, and a caller that cannot tell them apart cannot say which districts are unauthored.
	check(Reputation.listed("ain_shams"), "the table names ain_shams")
	check(not Reputation.listed("hadayek_el_zeitoun"), "and does not name a station district that has no row yet")
	check(Reputation.threshold("ain_shams") == 0, "ain_shams opens at nothing: it is the first shift")
	check(not Reputation.gated("hadayek_el_zeitoun"), "a district with no authored row and no station has no gate")
	check(Reputation.threshold("hadayek_el_zeitoun") == Reputation.last_threshold(), "so it is held at the highest authored gate (%d) rather than let in" % Reputation.last_threshold())
	# The ladder: the seven authored districts keep their numbers and their order, the line's
	# districts fill in around them, and it never runs backwards.
	var order := Reputation.unlock_order()
	var authored: Array = Reputation.progression()["unlock_order"]
	var kept := 0
	var falling := 0
	var previous := -1
	var ladder_open := true
	for i in order.size():
		var id := String(order[i])
		var gate := Reputation.threshold(id)
		if authored.has(id):
			kept += 1
			check(gate == int(Reputation.progression()["unlock_threshold"][id]), "%s keeps its authored gate %d" % [id, gate])
		if gate < previous:
			falling += 1
		previous = gate
		ladder_open = ladder_open and gate >= 0
	check(kept == authored.size(), "every authored district is in the order (%d of %d)" % [kept, authored.size()])
	check(falling == 0, "and the ladder never runs backwards (%d drops)" % falling)
	check(order.size() >= authored.size(), "the order is the authored ladder plus whatever the lines have built (%d districts)" % order.size())
	var station_count := Reputation.station_sequence().size()
	check(station_count > 0 and order.size() >= station_count, "and every station district has a place in it (%d station districts)" % station_count)
	var rep := Reputation.new()
	check(not rep.is_unlocked("nowhere_at_all"), "a district nobody has authored and no line reaches is locked")
	check("nowhere_at_all" in rep.unlisted_districts, "and named in unlisted_districts (%s)" % str(rep.unlisted_districts))
	check(rep.is_unlocked("ain_shams"), "while the opening district is open from the first minute")
