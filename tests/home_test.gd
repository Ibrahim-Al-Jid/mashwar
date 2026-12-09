extends SceneTree
## The home and the night's rest (PLAN 5.8): the address the rent is charged for, the rest
## sequence in the order the plan fixes, the vehicle left at the kerb, and the save section.
##   godot --headless --path . --script res://tests/home_test.gd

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
	Locale.shared().set_language("en")
	print("== home test")
	test_a_rest_too_soon_is_refused()
	test_the_night_ends_the_day()
	test_the_fold_is_the_summary()
	test_a_second_rest_folds_nothing()
	test_the_rent_is_the_summary_line()
	test_no_address_no_rest()
	test_the_vehicle_stays_at_the_kerb()
	test_a_rest_before_the_wake_hour_keeps_the_day()
	test_a_roll_past_midnight_ends_the_day()
	test_the_save_round_trip()
	test_a_v1_save_has_no_home()
	print("== home test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _home() -> Home:
	var home := Home.new()
	home.move_in("ain_shams", 42, Vector2(120.0, -80.0))
	return home


## A day with a delivery in it, a wallet that has been paid for it, and the shift started at the
## hour a new game starts.
func _played_day() -> Dictionary:
	var tuk := VehicleSpec.load_one("tuk_tuk")
	var state := GameState.new()
	state.money = 150.0
	var shift := Shift.new()
	shift.start(Shift.WAKE_MINUTES, 0)
	var quote := Payout.quote(45.0, 900.0, tuk, 60.0, 300.0)
	state.add_delivery(quote)
	shift.record_delivery(quote, 900.0)
	return {
		"state": state,
		"shift": shift,
		"quote": quote,
		"lifetime": Lifetime.new(),
		"home": _home(),
	}


## The order the plan names: the clock to the wake hour, the day ends, the day is folded, and the
## ledger starts again empty.
## A door reached too soon is refused, says why in the player's words, and changes nothing: the
## guard used to catch only the clock standing at the hour the shift started, so a player who
## loaded at 09:00 and walked to his door at 09:05 ended a day he never played and paid a day's
## rent for it.
func test_a_rest_too_soon_is_refused() -> void:
	var day := _played_day()
	var state: GameState = day["state"]
	var shift: Shift = day["shift"]
	var lifetime: Lifetime = day["lifetime"]
	var home: Home = day["home"]
	shift.start(540.0, 0)
	var money_before := state.money
	var earned_before := shift.earned
	var days_before := lifetime.days
	var soon := home.rest(state, shift, lifetime, 545.0, 0)
	check(not bool(soon["ended"]), "a rest five minutes into the shift does not end the day")
	check(String(soon.get("reason", "")) == "too_early", "and says it was too early (%s)" % String(soon.get("reason", "")))
	check(String(soon.get("message", "")).contains("4 hours"), "in the player's words, naming the four hours: %s" % String(soon.get("message", "")))
	check(absf(state.money - money_before) < 0.005, "the rent is not charged for a day that was not played (%.2f)" % state.money)
	check(absf(shift.earned - earned_before) < 0.005, "the ledger still holds the day (%.2f)" % shift.earned)
	check(shift.day == 0 and int(lifetime.days) == days_before, "and nothing was folded")
	check(absf(Shift.minimum_rest_hours() - 4.0) < 0.005, "the threshold is four hours, read from the data (%.1f)" % Shift.minimum_rest_hours())
	var later := home.rest(state, shift, lifetime, 780.0, 0)
	check(bool(later["ended"]), "a rest at 13:00, four hours in, ends the day")


func test_the_night_ends_the_day() -> void:
	var day := _played_day()
	var state: GameState = day["state"]
	var shift: Shift = day["shift"]
	var lifetime: Lifetime = day["lifetime"]
	var home: Home = day["home"]
	var before := state.money
	var night := home.rest(state, shift, lifetime, 1380.0, 0)
	check(bool(night["ended"]), "a rest at 23:00 ends the day")
	check(bool(night["folded"]), "and folds it into the lifetime totals")
	check(lifetime.days == 1, "the lifetime holds one day (%d)" % lifetime.days)
	check(int(night["day"]) == 0, "the day that ended is day 0 (%d)" % int(night["day"]))
	check(absf(float(night["wake_minutes"]) - 420.0) < 0.005, "he wakes at 07:00 (%s)" % Shift.clock_text(float(night["wake_minutes"])))
	check(int(night["wake_day"]) == 1, "on the next day (%d)" % int(night["wake_day"]))
	check(shift.day == 1, "and the shift is the day he woke into (%d)" % shift.day)
	check(absf(shift.started_minutes - 420.0) < 0.005, "started at 07:00 (%s)" % Shift.clock_text(shift.started_minutes))
	check(shift.deliveries == 0, "with a ledger of its own, empty (%d deliveries)" % shift.deliveries)
	check(absf(shift.earned) < 0.005, "and nothing earned in it yet (%.2f)" % shift.earned)
	check(absf((before - state.money) - float(night["rent"])) < 0.005, "the wallet moved by the rent and nothing else (%.2f -> %.2f)" % [before, state.money])


## The fold takes the day's own summary: the same lines, the hour it ended at, and the day it
## was. Nothing here recomputes a number the summary already carried.
func test_the_fold_is_the_summary() -> void:
	var day := _played_day()
	var state: GameState = day["state"]
	var shift: Shift = day["shift"]
	var lifetime: Lifetime = day["lifetime"]
	var quote: Dictionary = day["quote"]
	var night: Dictionary = (day["home"] as Home).rest(state, shift, lifetime, 1380.0, 0)
	var summary: Dictionary = night["summary"]
	check(String(summary["ended_at"]) == "00:00", "the day ended at midnight, whatever hour he woke at (%s)" % String(summary["ended_at"]))
	check(String(summary["started_at"]) == "07:00", "and started at 07:00 (%s)" % String(summary["started_at"]))
	check(absf(float(summary["earned"]) - (float(quote["gross"]) + float(quote["bonus"]))) < 0.005, "earned is the delivery's own payout (%.2f)" % float(summary["earned"]))
	check(absf(lifetime.earned - float(summary["earned"])) < 0.005, "the lifetime earned is the day's earned (%.2f)" % lifetime.earned)
	check(absf(lifetime.spent - float(summary["spent"])) < 0.005, "the lifetime spent is the day's spent (%.2f)" % lifetime.spent)
	check(absf(lifetime.rent - float(summary["rent"])) < 0.005, "and the lifetime rent is the day's rent (%.2f)" % lifetime.rent)
	check(absf(lifetime.best_day_net - float(summary["net"])) < 0.005, "the best day is the one he just had (%.2f)" % lifetime.best_day_net)
	check(lifetime.best_day_deliveries == 1, "with the one delivery in it (%d)" % lifetime.best_day_deliveries)
	check(absf(lifetime.distance_m - 900.0) < 0.005, "and the distance he drove (%.0f m)" % lifetime.distance_m)


## A door that fires twice cannot fold one day twice: the second rest finds him standing at the
## hour he woke at with nothing played since, and there is no day behind him.
func test_a_second_rest_folds_nothing() -> void:
	var day := _played_day()
	var state: GameState = day["state"]
	var shift: Shift = day["shift"]
	var lifetime: Lifetime = day["lifetime"]
	var home: Home = day["home"]
	var first := home.rest(state, shift, lifetime, 1380.0, 0)
	var after_first := state.money
	var second := home.rest(state, shift, lifetime, 420.0, 1)
	check(bool(first["ended"]), "the first rest ends the day")
	check(not bool(second["ended"]), "the second rest at the same door ends no day")
	check(not bool(second["folded"]), "and folds nothing")
	check(lifetime.days == 1, "so the lifetime still holds one day (%d)" % lifetime.days)
	check(absf(lifetime.earned - float(first["summary"]["earned"])) < 0.005, "with the one day's earnings (%.2f)" % lifetime.earned)
	check(absf(state.money - after_first) < 0.005, "and the second rest charged nothing (%.2f -> %.2f)" % [after_first, state.money])
	check(shift.day == 1, "he is still on the day he woke into (%d)" % shift.day)


## The rent is charged for the address, once for the day that ended, and it is the same number
## the summary carries: what came in less what went out is the change in the wallet.
func test_the_rent_is_the_summary_line() -> void:
	var day := _played_day()
	var state: GameState = day["state"]
	var shift: Shift = day["shift"]
	var lifetime: Lifetime = day["lifetime"]
	var home: Home = day["home"]
	var quote: Dictionary = day["quote"]
	var start_money := 150.0
	var night := home.rest(state, shift, lifetime, 1380.0, 0)
	var summary: Dictionary = night["summary"]
	var rent := float(summary["rent"])
	check(absf(rent - Payout.garage_rent()) < 0.005, "the day's rent is the tariff's 15 a day (%.2f)" % rent)
	check(absf(home.rent_for_the_day() - rent) < 0.005, "which is what the address charges for (%.2f)" % home.rent_for_the_day())
	var spent_lines := float(summary["fuel"]) + float(summary["fares"]) + float(summary["damage"]) + float(summary["repairs"]) + float(summary["purchases"]) + float(summary["tickets"]) + float(summary["rent"])
	check(absf(float(summary["spent"]) - spent_lines) < 0.005, "the summary's sinks add up to spent (%.2f)" % float(summary["spent"]))
	var expected := Payout.money(start_money + float(quote["net"]) - rent)
	check(absf(state.money - expected) < 0.005, "the wallet is what he earned less the rent (%.2f)" % state.money)
	check(absf(float(summary["net"]) - (float(summary["earned"]) - float(summary["spent"]))) < 0.005, "and the day kept earned less spent (%.2f)" % float(summary["net"]))


## A player with no address has nowhere to sleep: the rest is refused and costs nothing, and the
## wallet and the lifetime are untouched.
func test_no_address_no_rest() -> void:
	var day := _played_day()
	var state: GameState = day["state"]
	var shift: Shift = day["shift"]
	var lifetime: Lifetime = day["lifetime"]
	var home := Home.new()
	var before := state.money
	var night := home.rest(state, shift, lifetime, 1380.0, 0)
	check(not bool(night["ended"]), "a rest with no address ends no day")
	check(String(night.get("reason", "")) == "no_address", "and says why (%s)" % String(night.get("reason", "")))
	check(lifetime.days == 0, "nothing was folded (%d days)" % lifetime.days)
	check(absf(state.money - before) < 0.005, "and nothing was charged (%.2f)" % state.money)
	check(shift.day == 0, "the shift carries on (%d)" % shift.day)
	check(absf(home.rent_for_the_day()) < 0.005, "an address he does not have charges no rent")


## The vehicle is at the same kerb when the next day starts: the night does not move it.
func test_the_vehicle_stays_at_the_kerb() -> void:
	var day := _played_day()
	var state: GameState = day["state"]
	var shift: Shift = day["shift"]
	var lifetime: Lifetime = day["lifetime"]
	var home: Home = day["home"]
	home.park("tuk_tuk", Vector2(118.5, -76.25), 1.5708)
	check(home.has_parked_vehicle(), "the vehicle is parked at the kerb")
	check(String(home.parked_vehicle_id()) == "tuk_tuk", "and it is the tuk-tuk (%s)" % home.parked_vehicle_id())
	home.rest(state, shift, lifetime, 1380.0, 0)
	check(home.has_parked_vehicle(), "after the night it is still parked")
	check(home.parked_position().distance_to(Vector2(118.5, -76.25)) < 0.005, "at the same spot (%s)" % str(home.parked_position()))
	check(absf(home.parked_heading() - 1.5708) < 0.0005, "pointing the same way (%.4f)" % home.parked_heading())
	check(String(home.parked_vehicle_id()) == "tuk_tuk", "and it is still the tuk-tuk (%s)" % home.parked_vehicle_id())


## A rest before the wake hour is a nap in the day he is already living: the clock moves to 07:00
## and nothing is folded, because the day number never moved.
func test_a_rest_before_the_wake_hour_keeps_the_day() -> void:
	var day := _played_day()
	var state: GameState = day["state"]
	var shift: Shift = day["shift"]
	var lifetime: Lifetime = day["lifetime"]
	var home: Home = day["home"]
	shift.start(60.0, 0)
	var night := home.rest(state, shift, lifetime, 180.0, 0)
	check(not bool(night["ended"]), "a rest at 03:00 ends no day")
	check(int(night["wake_day"]) == 0, "he wakes on the same day (%d)" % int(night["wake_day"]))
	check(absf(float(night["wake_minutes"]) - 420.0) < 0.005, "at 07:00 (%s)" % Shift.clock_text(float(night["wake_minutes"])))
	check(lifetime.days == 0, "nothing was folded (%d days)" % lifetime.days)
	check(shift.day == 0, "and the shift is the one he was on (%d)" % shift.day)


## The clock can roll past midnight before he gets home. The day still ends at midnight, which is
## why the summary is taken with no argument rather than from the hour the clock shows.
func test_a_roll_past_midnight_ends_the_day() -> void:
	var day := _played_day()
	var state: GameState = day["state"]
	var shift: Shift = day["shift"]
	var lifetime: Lifetime = day["lifetime"]
	var home: Home = day["home"]
	var night := home.rest(state, shift, lifetime, 30.0, 1)
	check(bool(night["ended"]), "a rest at 00:30 on the next day ends the day that rolled")
	check(int(night["day"]) == 0, "the day that ended is still day 0 (%d)" % int(night["day"]))
	check(String(night["summary"]["ended_at"]) == "00:00", "ended at midnight (%s)" % String(night["summary"]["ended_at"]))
	check(int(night["wake_day"]) == 1, "he wakes on day 1 (%d)" % int(night["wake_day"]))
	check(lifetime.days == 1, "and one day is in the lifetime (%d)" % lifetime.days)


## The section on disk: the address, the rent tie and the vehicle at the kerb come back as the
## same record that went in.
func test_the_save_round_trip() -> void:
	var day := _played_day()
	var state: GameState = day["state"]
	var shift: Shift = day["shift"]
	var lifetime: Lifetime = day["lifetime"]
	var home: Home = day["home"]
	home.park("tuk_tuk", Vector2(118.5, -76.25), 1.5708)
	var payload := SaveV2.payload({"state": state.to_dict()}, MetroTicket.new(), shift, Reputation.new(), lifetime, home)
	check(payload.has(SaveV2.KEY_HOME), "the payload carries a home section")
	var back := SaveV2.read(JSON.parse_string(JSON.stringify(payload)))
	var read_home: Home = back[SaveV2.KEY_HOME]
	check(read_home.owned, "the address is owned after the round trip")
	check(read_home.district == "ain_shams", "in the district it was in (%s)" % read_home.district)
	check(read_home.node_id == 42, "on the world's home node it was on (%d)" % read_home.node_id)
	check(read_home.door_position().distance_to(Vector2(120.0, -80.0)) < 0.005, "with the door where it was (%s)" % str(read_home.door_position()))
	check(absf(read_home.rent_per_day - Payout.garage_rent()) < 0.005, "and the rent it charges for (%.2f)" % read_home.rent_per_day)
	check(read_home.has_parked_vehicle(), "the vehicle is still parked after the round trip")
	check(read_home.parked_position().distance_to(Vector2(118.5, -76.25)) < 0.005, "at the same spot (%s)" % str(read_home.parked_position()))
	check(absf(read_home.parked_heading() - 1.5708) < 0.0005, "pointing the same way (%.4f)" % read_home.parked_heading())
	check(String(read_home.parked_vehicle_id()) == "tuk_tuk", "and it is still the tuk-tuk (%s)" % read_home.parked_vehicle_id())
	var read_lifetime: Lifetime = back[SaveV2.KEY_LIFETIME]
	check(read_lifetime.days == 0, "a day that was never rested through is not in the lifetime (%d)" % read_lifetime.days)


## A version 1 save has no home in it, and it loads with none rather than with an address that
## was never paid for. The payload always writes the section, so a reader never guesses.
func test_a_v1_save_has_no_home() -> void:
	var back := SaveV2.read({"version": 1, "state": {"money": 250.0}})
	var home: Home = back[SaveV2.KEY_HOME]
	check(not home.owned, "a v1 save loads with no address")
	check(not home.has_address(), "and nothing to rest at")
	check(not home.has_parked_vehicle(), "and no vehicle recorded at a kerb")
	check(absf(home.rent_for_the_day()) < 0.005, "so it charges no rent (%.2f)" % home.rent_for_the_day())
	var written := SaveV2.payload({"state": {}}, MetroTicket.new(), Shift.new(), Reputation.new())
	check(written.has(SaveV2.KEY_HOME), "a payload with no home handed to it still writes the section")
	var empty := SaveV2.read(written)
	check(not (empty[SaveV2.KEY_HOME] as Home).owned, "and it reads back as no address")
