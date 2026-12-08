extends SceneTree
## Save version 2: the wallet, the metro ticket, the reputation and the day's ledger survive being
## written and read, and a save from before tickets existed loads with no ticket in hand.
##	 godot --headless --path . --script res://tests/save_v2_test.gd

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
	print("== save v2 test")
	var day := _mid_day()
	test_payload_shape(day)
	test_json_round_trip(day)
	test_through_the_writer(day)
	test_version_1()
	test_through_the_old_writer()
	test_empty_save()
	print("== save v2 test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## A save taken in the middle of a shift: money in the wallet, one ticket ridden on and another
## in hand, two districts of reputation, and a day with a delivery, a repair, a fare and an
## expired job in it.
func _mid_day() -> Dictionary:
	var tuk := VehicleSpec.load_one("tuk_tuk")
	var state := GameState.new()
	state.money = 412.35
	state.deliveries = 6
	state.reputation = 5
	state.city_seed = 424242
	state.district = "ain_shams"
	state.vehicle_id = "tuk_tuk"

	var rep := Reputation.new()
	var ticket := MetroTicket.new()
	var bought := ticket.buy(10)
	var ride := ticket.ride(10)
	var held := ticket.buy(6)

	var shift := Shift.new()
	shift.start(420.0, 2)
	shift.record_delivery(Payout.quote(45.0, 900.0, tuk, 60.0, 300.0), 1400.0, rep.delivered("ain_shams", 1.0, true))
	shift.record_delivery(Payout.quote(45.0, 2207.0, tuk, 176.0, 300.0, 1.0, 0.0, 550.0), 550.0, rep.delivered("matariya", 1.0, true))
	shift.record_ticket(float(bought["charged"]) + float(held["charged"]))
	shift.record_ticket_ride(float(ride["fare"]))
	shift.record_repair(300.0)
	shift.record_expiry(rep.delivered("matariya", 0.0, false))
	shift.record_refuel(4.2)
	shift.record_crash()

	var base := {
		"state": state.to_dict(),
		"day_clock": {"minutes": 780.0, "day": 2, "mode": "game"},
		"clock": 42.5,
		"job": {"id": 11, "pickup": 3, "drop": 9},
		"job_state": 1,
		"vehicle": {"pos": [1.0, 0.0, 2.0], "rot_y": 0.5},
	}
	var yesterday := Shift.new()
	yesterday.start(420.0, 1)
	yesterday.record_delivery(Payout.quote(45.0, 900.0, tuk, 60.0, 300.0), 1400.0, rep.delivered("ain_shams", 1.0, true))
	var life := Lifetime.new()
	life.fold(yesterday.day_end_summary())
	return {"base": base, "state": state, "ticket": ticket, "shift": shift, "rep": rep, "life": life}


func test_payload_shape(day: Dictionary) -> void:
	var payload := SaveV2.payload(day["base"], day["ticket"], day["shift"], day["rep"], day["life"])
	check(int(payload["version"]) == 2, "the payload carries version 2 (%d)" % int(payload["version"]))
	check(payload.has("ticket") and payload.has("shift") and payload.has("reputation"), "with a section each for the ticket, the day and the reputation")
	check(payload.has("job_state") and payload.has("vehicle"), "and it keeps the sections it was handed")
	check(int(payload["state"]["deliveries"]) == 6, "including the state, unchanged (%d)" % int(payload["state"]["deliveries"]))
	# The payload must not be the caller's own dictionary: a save that edited the live state
	# would be a save that changed the game while writing it.
	payload["state"]["money"] = 0.0
	check(absf(float(day["base"]["state"]["money"]) - 412.35) < 0.005, "writing the payload does not touch the state it was built from")


func test_json_round_trip(day: Dictionary) -> void:
	var payload := SaveV2.payload(day["base"], day["ticket"], day["shift"], day["rep"], day["life"])
	var text := JSON.stringify(payload)
	var parsed: Variant = JSON.parse_string(text)
	check(typeof(parsed) == TYPE_DICTIONARY, "the payload survives a JSON round trip")
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var back := SaveV2.read(parsed)
	check(not bool(back["migrated"]), "a version 2 save is read as it stands, not migrated")

	# The wallet.
	var money := float(back["state"]["money"])
	check(absf(money - 412.35) < 0.005, "the wallet comes back to the pound (%.2f)" % money)
	check(int(back["state"]["deliveries"]) == 6, "and the counters with it (%d deliveries)" % int(back["state"]["deliveries"]))
	check(String(back["state"]["district"]) == "ain_shams", "and the district (%s)" % String(back["state"]["district"]))

	# The ticket: the journey it is held for, what it cost, and the money already spent on them.
	var ticket: MetroTicket = back["ticket"]
	var was: MetroTicket = day["ticket"]
	check(ticket.held(), "the ticket in hand is still in hand")
	check(ticket.stations == was.stations and ticket.stations == 6, "for the journey it was bought for (%d stations)" % ticket.stations)
	check(absf(ticket.paid - was.paid) < 0.005, "at the price it was bought for (%.2f against %.2f)" % [ticket.paid, was.paid])
	check(absf(ticket.spent - was.spent) < 0.005, "and the money already spent on tickets is remembered (%.2f against %.2f)" % [ticket.spent, was.spent])
	check(ticket.bought == was.bought and ticket.bought == 2, "with both tickets counted (%d)" % ticket.bought)

	# The day's ledger, field by field, because a summary that lost one line would disagree with
	# the wallet without any single check noticing.
	var shift: Shift = back["shift"]
	var before: Shift = day["shift"]
	check(_same_ledger(before.to_dict(), shift.to_dict()), "the day's ledger comes back field for field")
	check(shift.deliveries == 2, "two deliveries (%d)" % shift.deliveries)
	check(absf(shift.distance_m - 1950.0) < 0.005, "1950 m driven (%.1f)" % shift.distance_m)
	check(absf(shift.tickets - 22.0) < 0.005, "22 EGP handed over at the window for two tickets (%.2f)" % shift.tickets)
	check(absf(shift.fares_on_ticket - 12.0) < 0.005, "and the ride one of them covered is a fare on the ledger (%.2f)" % shift.fares_on_ticket)
	check(shift.day == 2 and absf(shift.started_minutes - 420.0) < 0.005, "the day it belongs to and the hour it started (%d, %s)" % [shift.day, Shift.clock_text(shift.started_minutes)])
	check(shift.jobs_expired == 1 and shift.crashes == 1, "an expired job and a crash are still counted (%d, %d)" % [shift.jobs_expired, shift.crashes])
	check(int(shift.reputation_by_district.get("matariya", 0)) == int(before.reputation_by_district.get("matariya", 0)), "and the reputation it moved, per district")

	# The ledger and the wallet still agree after the trip, which is the rule the whole lane
	# rests on: what the summary says is what the money did.
	var summary := shift.summary(0.0)
	var original := before.summary(0.0)
	check(absf(float(summary["net"]) - float(original["net"])) < 0.005, "the loaded day's net is the saved day's net (%.2f against %.2f)" % [float(summary["net"]), float(original["net"])])
	check(absf(float(summary["earned"]) - float(original["earned"])) < 0.005, "and its takings (%.2f against %.2f)" % [float(summary["earned"]), float(original["earned"])])
	check(absf(float(summary["per_hour"]) - float(original["per_hour"])) < 0.005, "and its hourly rate (%.2f against %.2f)" % [float(summary["per_hour"]), float(original["per_hour"])])
	check(String(summary["started_at"]) == "07:00", "and it started at 07:00 (%s)" % String(summary["started_at"]))

	# The reputation ledger.
	var place: Home = back["home"]
	check(not place.has_address(), "a version 1 save loads with no address in it")
	check(absf(place.rent_for_the_day()) < 0.005, "so it is charged no rent it never agreed to (%.2f)" % place.rent_for_the_day())
	var levels: UpgradeLevels = back["upgrades"]
	check(levels.level_of("tuk_tuk", "engine") == 0, "and nothing bought in a garage that did not exist yet (%d)" % levels.level_of("tuk_tuk", "engine"))
	check(is_equal_approx(float((back["vehicle"] as Dictionary)["pos"][1]), 0.0), "the vehicle section comes through untouched")

	var rep: Reputation = back["reputation"]
	check(int(rep.by_district.get("ain_shams", 0)) == int(day["rep"].by_district.get("ain_shams", 0)), "the reputation per district comes back (ain_shams %d)" % int(rep.by_district.get("ain_shams", 0)))
	check(int(rep.by_district.get("matariya", 0)) == int(day["rep"].by_district.get("matariya", 0)), "and the district that went up and came back down (matariya %d)" % int(rep.by_district.get("matariya", 0)))

	# The lifetime ledger: the sum of the days the game has finished.
	var life: Lifetime = back["lifetime"]
	var was_life: Lifetime = day["life"]
	check(life.days == was_life.days and life.days == 1, "the lifetime ledger comes back with its days (%d)" % life.days)
	check(absf(life.earned - was_life.earned) < 0.005, "and its takings (%.2f against %.2f)" % [life.earned, was_life.earned])
	check(absf(life.kept() - was_life.kept()) < 0.005, "and what it kept (%.2f)" % life.kept())


## The same payload through the real writer: the atomic write, the backup, the read back. This is
## the path the game will use, so the test uses it rather than its own file handling.
func test_through_the_writer(day: Dictionary) -> void:
	var payload := SaveV2.payload(day["base"], day["ticket"], day["shift"], day["rep"], day["life"])
	check(SaveSystem.save_game(payload), "the writer takes a version 2 payload")
	var loaded := SaveSystem.load_game()
	check(not loaded.is_empty(), "and the file reads back")
	var back := SaveV2.read(loaded)
	var ticket: MetroTicket = back["ticket"]
	var shift: Shift = back["shift"]
	# The writer stamps its own version over whatever it is given. Reading keys off the sections,
	# so the wallet, the ticket and the ledger survive either way, and bumping the writer's number
	# is a label rather than a migration.
	print("		 the writer stamped version %d over the payload" % int(loaded.get("version", 0)))
	check(absf(float(back["state"]["money"]) - 412.35) < 0.005, "the wallet survives the writer (%.2f)" % float(back["state"]["money"]))
	check(ticket.held() and ticket.stations == day["ticket"].stations, "the ticket survives the writer (%d stations covered)" % ticket.stations)
	check(_same_ledger(day["shift"].to_dict(), shift.to_dict()), "and the ledger survives the writer field for field")
	check(float(loaded.get("clock", 0.0)) == 42.5, "and the job clock, which is not this lane's, is untouched (%.1f)" % float(loaded.get("clock", 0.0)))
	SaveSystem.clear()


## A save from before tickets and the day existed. It has to load as a game somebody can play:
## no crash, no ticket in hand, no invented day, and the wallet exactly where it was.
func test_version_1() -> void:
	var old := {
		"version": 1,
		"state": {"money": 250.5, "reputation": 4, "deliveries": 9, "distance_driven_m": 12000.0, "city_seed": 777, "district": "ain_shams", "vehicle_id": "tuk_tuk"},
		"day_clock": {"minutes": 900.0, "day": 3, "mode": "game"},
		"clock": 12.5,
		"job": {},
		"job_state": 0,
		"vehicle": {"pos": [0.0, 0.0, 0.0], "rot_y": 0.0},
	}
	var back := SaveV2.read(old)
	check(bool(back["migrated"]), "a version 1 save is read as a migration")
	check(int(back["read_as"]) == 2, "and read as version 2 (%d)" % int(back["read_as"]))
	check(absf(float(back["state"]["money"]) - 250.5) < 0.005, "the wallet comes across (%.2f)" % float(back["state"]["money"]))

	var ticket: MetroTicket = back["ticket"]
	check(not ticket.held(), "and no ticket is in hand")
	check(absf(ticket.spent) < 0.005 and ticket.bought == 0, "with nothing spent on tickets and none bought")
	check(not ticket.can_ride(2), "so a ride is refused until one is bought")
	var bought := ticket.buy(2)
	check(bool(bought["ok"]), "and buying one works")
	check(absf(float(bought["charged"]) - 10.0) < 0.005, "for the published fare, 10 EGP, not for nothing (%.2f)" % float(bought["charged"]))

	var shift: Shift = back["shift"]
	check(shift.day == 3, "the day starts on the day the save was taken (%d)" % shift.day)
	check(absf(shift.started_minutes - 900.0) < 0.005, "at the hour the player left off (%s)" % Shift.clock_text(shift.started_minutes))
	check(shift.deliveries == 0 and absf(shift.earned) < 0.005 and absf(shift.tickets) < 0.005, "with an empty ledger, not an invented day")
	check(not shift.has_ended(3), "and it has not ended yet")
	check(shift.has_ended(4), "but the next clock day ends it")

	var life: Lifetime = back["lifetime"]
	check(life.days == 0 and absf(life.earned) < 0.005, "a version 1 save reads as a game with no finished day in it (%d days)" % life.days)

	var place: Home = back["home"]
	check(not place.has_address(), "a version 1 save loads with no address in it")
	check(absf(place.rent_for_the_day()) < 0.005, "so it is charged no rent it never agreed to (%.2f)" % place.rent_for_the_day())
	var levels: UpgradeLevels = back["upgrades"]
	check(levels.level_of("tuk_tuk", "engine") == 0, "and nothing bought in a garage that did not exist yet (%d)" % levels.level_of("tuk_tuk", "engine"))
	check(is_equal_approx(float((back["vehicle"] as Dictionary)["pos"][1]), 0.0), "the vehicle section comes through untouched")

	var rep: Reputation = back["reputation"]
	check(int(rep.by_district.get("ain_shams", 0)) == 4, "the version 1 reputation lands in the district the player is in (%d)" % int(rep.by_district.get("ain_shams", 0)))
	check(int(rep.by_district.get("matariya", 0)) == 0, "and nowhere else (%d)" % int(rep.by_district.get("matariya", 0)))


## The other direction, and the one a player takes when the game updates: a save written by this
## code is handed to the writer and the reader the game already had, and what comes back must still
## carry the wallet, the day, the vehicle, the address and the upgrades. A save that silently
## resets a day is the worst bug this game can ship.
func test_through_the_old_writer() -> void:
	var state := GameState.new()
	state.money = 5000.0
	state.deliveries = 3
	state.district = "ain_shams"
	state.vehicle_id = "tuk_tuk"
	state.city_seed = 90210

	var home := Home.new()
	home.move_in("ain_shams", 42, Vector2(3.5, -7.25))
	home.park("tuk_tuk", Vector2(1.0, 2.0), 0.5)

	var upgrades := UpgradeLevels.new()
	var bought := upgrades.buy(state, "tuk_tuk", "engine")
	check(bool(bought.get("ok", false)), "an engine tune is bought before the save (%s)" % str(bought.get("reason", "")))

	var ticket := MetroTicket.new()
	var shift := Shift.new()
	shift.start(600.0, 4)
	var base := {
		"state": state.to_dict(),
		"day_clock": {"minutes": 640.0, "day": 4, "mode": "game"},
		"clock": 11.5,
		"job": {"id": 7},
		"job_state": 1,
		"vehicle": {"pos": [4.5, 0.0, -2.5], "rot_y": 1.25},
	}
	var payload := SaveV2.payload(base, ticket, shift, Reputation.new(), Lifetime.new(), home, upgrades)

	SaveSystem.clear()
	check(SaveSystem.save_game(payload), "the game's own writer takes the save")
	var loaded := SaveSystem.load_game()
	check(int(loaded.get("version", 0)) == 2, "and reads it back as version 2 (%d)" % int(loaded.get("version", 0)))
	check(loaded.has("ticket") and loaded.has("shift") and loaded.has("home") and loaded.has("upgrades"), "with every section this lane writes still in the file")
	var vehicle: Dictionary = loaded["vehicle"]
	check(is_equal_approx(float((vehicle["pos"] as Array)[2]), -2.5) and is_equal_approx(float(vehicle["rot_y"]), 1.25), "the vehicle is where it was left")

	var back := SaveV2.read(loaded)
	check(absf(float(back["state"]["money"]) - 3800.0) < 0.005, "the wallet comes back as it was (%.2f)" % float(back["state"]["money"]))
	var day: Shift = back["shift"]
	check(day.day == 4 and absf(day.started_minutes - 600.0) < 0.005, "the day comes back as it was saved (day %d from %s)" % [day.day, Shift.clock_text(day.started_minutes)])
	var place: Home = back["home"]
	check(place.has_address() and String(place.address()["district"]) == "ain_shams", "the address comes back (%s)" % str(place.address()))
	check(place.has_parked_vehicle() and place.parked_vehicle_id() == "tuk_tuk", "with the vehicle parked at it")
	var levels: UpgradeLevels = back["upgrades"]
	check(levels.level_of("tuk_tuk", "engine") == 1, "and the engine tune is still bought (%d)" % levels.level_of("tuk_tuk", "engine"))
	SaveSystem.clear()


## A save with nothing in it at all must still read: a file cut short is a file the player keeps.
func test_empty_save() -> void:
	var back := SaveV2.read({})
	check(bool(back["migrated"]), "an empty save reads as a migration")
	var ticket: MetroTicket = back["ticket"]
	check(not ticket.held(), "with no ticket")
	var shift: Shift = back["shift"]
	check(absf(shift.started_minutes - 420.0) < 0.005, "and a day that starts at the hour a new game does (%s)" % Shift.clock_text(shift.started_minutes))
	check(not SaveV2.is_current({}), "an empty save is not current")
	check(SaveV2.is_current(SaveV2.payload({}, ticket, shift, Reputation.new())), "and a payload this lane writes is")


## Two ledgers are the same when every number matches to the cent and every district matches.
func _same_ledger(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for key in a.keys():
		if not b.has(key):
			return false
		var left: Variant = a[key]
		var right: Variant = b[key]
		if typeof(left) == TYPE_DICTIONARY:
			if typeof(right) != TYPE_DICTIONARY or not _same_ledger(left, right):
				return false
		elif typeof(left) == TYPE_FLOAT or typeof(left) == TYPE_INT:
			if absf(float(left) - float(right)) > 0.005:
				print("		 %s: %.4f against %.4f" % [key, float(left), float(right)])
				return false
		elif str(left) != str(right):
			return false
	return true
