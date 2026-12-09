extends SceneTree
## The end of day summary: the arithmetic has to agree with the wallet, including a day that
## buys and tops up a metro card, and the screen has to show exactly what the ledger says.
##   godot --headless --path . --script res://tests/summary_test.gd

const SCENE_PATH := "res://scripts/progression/day_summary.tscn"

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
	# The game opens in Arabic; this file checks the English words, so it asks for them.
	Locale.shared().set_language("en")
	print("== summary test")
	var day := _day()
	test_ledger_matches_wallet(day)
	test_screen(day)
	test_full_day()
	test_after_the_clock_moved()
	print("== summary test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## A day with everything in it that moves money: a clean delivery, a two-leg delivery the card
## paid for, a damaged one, a repair, the card itself and a top-up, and the rent.
func _day() -> Dictionary:
	var tuk := VehicleSpec.load_one("tuk_tuk")
	var shift := Shift.new()
	shift.start(420.0, 0)
	var rep := Reputation.new()

	var clean := Payout.quote(45.0, 900.0, tuk, 60.0, 300.0)
	var damaged := Payout.quote(45.0, 900.0, tuk, 60.0, 300.0, 0.7)

	var ticket := MetroTicket.new()
	var bought := ticket.buy(10)
	var ride := ticket.ride(10)
	var two_leg := Payout.quote(45.0, 2207.0, tuk, 176.0, 300.0, 1.0, 0.0, 550.0)

	shift.record_delivery(clean, 1400.0, rep.delivered("ain_shams", 1.0, true))
	shift.record_delivery(two_leg, 550.0, rep.delivered("matariya", 1.0, true))
	shift.record_delivery(damaged, 1400.0, rep.delivered("matariya", 0.7, true))
	shift.record_ticket(float(bought["charged"]))
	shift.record_ticket_ride(float(ride["fare"]))
	shift.record_repair(300.0)

	# The clock rolls the day at midnight, so the first shift of a new game runs 07:00 to 00:00.
	var summary := shift.summary(0.0)
	# What the wallet did: three payouts in, the card and the repair out, the rent at the end.
	var wallet := float(clean["net"]) + float(two_leg["net"]) + float(damaged["net"]) \
		- float(bought["charged"]) - 300.0 - Payout.garage_rent()
	return {
		"shift": shift, "summary": summary, "wallet": wallet, "rep": rep,
		"clean": clean, "two_leg": two_leg, "damaged": damaged,
		"ticket": ticket, "ride": ride, "bought": bought,
	}


func test_ledger_matches_wallet(day: Dictionary) -> void:
	var summary: Dictionary = day["summary"]
	var wallet := float(day["wallet"])
	print("      the day: earned %.2f, spent %.2f, kept %.2f, wallet moved %.2f" % [
		float(summary["earned"]), float(summary["spent"]), float(summary["net"]), wallet])
	check(absf(float(summary["net"]) - wallet) < 0.02, "the summary's net is the change in the wallet (%.2f against %.2f)" % [float(summary["net"]), wallet])
	check(absf(float(summary["spent"]) - (float(summary["earned"]) - float(summary["net"]))) < 0.02, "earned less spent is the net")
	check(int(summary["deliveries"]) == 3, "three deliveries are counted (%d)" % int(summary["deliveries"]))
	check(absf(float(summary["tickets"]) - 12.0) < 0.005, "the ticket is 12 EGP of cash out (%.0f)" % float(summary["tickets"]))
	check(absf(float(summary["fares_on_ticket"]) - float(day["ride"]["fare"])) < 0.005, "the ride the ticket covered is remembered as a fare (%.0f)" % float(summary["fares_on_ticket"]))
	# The case this test exists for: the ticket money leaves the wallet at the window, not at the
	# gate. A summary that counted the fare again, or that missed the ticket, would disagree with
	# the wallet by exactly that much, so both mistakes are caught here.
	var missed_ticket := float(summary["net"]) + float(summary["tickets"])
	check(absf(missed_ticket - wallet) > 1.0, "a summary that left the ticket out would disagree with the wallet (%.2f against %.2f)" % [missed_ticket, wallet])
	var charged_twice := float(summary["net"]) - float(summary["fares_on_ticket"])
	check(absf(charged_twice - wallet) > 1.0, "and so would one that charged the fare twice (%.2f against %.2f)" % [charged_twice, wallet])
	check(absf(float(day["two_leg"]["fare"])) < 0.005, "the two-leg payout carries no fare, because the card took it at the gate")
	check(String(summary["ended_at"]) == "00:00", "the day ends when the clock rolls it, at midnight (%s)" % String(summary["ended_at"]))
	check(absf(float(summary["game_hours"]) - 17.0) < 0.001, "a first shift from 07:00 is 17 game hours, not 24 (%.2f)" % float(summary["game_hours"]))
	check(absf(float(summary["real_hours"]) - 17.0 / 24.0) < 0.0005, "which is 17 hours of the 24 in a game day, so %.4f real hours" % float(summary["real_hours"]))
	check(absf(float(summary["per_hour"]) - float(summary["net"]) / (17.0 / 24.0)) < 0.01, "and the hourly rate is the net over those real hours (%.2f)" % float(summary["per_hour"]))


func test_screen(day: Dictionary) -> void:
	var summary: Dictionary = day["summary"]
	var rep: Reputation = day["rep"]
	var packed: PackedScene = load(SCENE_PATH)
	check(packed != null, "the summary scene loads")
	if packed == null:
		return
	var node: DaySummary = packed.instantiate()
	root.add_child(node)
	var closed := {"value": false}
	node.closed.connect(func() -> void: closed["value"] = true)
	node.show_summary(summary, rep.progress())
	check(node.visible, "the summary is on screen")

	check(node.row_text("deliveries") == "3", "it shows the deliveries (%s)" % node.row_text("deliveries"))
	check(String(node.row_text("distance")).ends_with("km"), "the distance reads in kilometres (%s)" % node.row_text("distance"))
	check(node.header() == "Shift 1, 07:00 to 00:00, 17 game hours", "the header says the shift, the hours it ran and how long it was (%s)" % node.header())
	check(String(node.row_text("earned")).begins_with("EGP "), "earned is money (%s)" % node.row_text("earned"))
	check(String(node.row_text("spent")).begins_with("EGP "), "spent is money (%s)" % node.row_text("spent"))
	check(String(node.row_text("kept")).begins_with("EGP "), "kept is money (%s)" % node.row_text("kept"))
	check(String(node.row_text("reputation")).find("+2") == 0, "the reputation change leads the line (%s)" % node.row_text("reputation"))
	check(String(node.row_text("next")).length() > 0, "and the next district is named (%s)" % node.row_text("next"))

	# The three money lines are what a player adds up, so they have to add up.
	var earned := _money_of(node.row_text("earned"))
	var spent := _money_of(node.row_text("spent"))
	var kept := _money_of(node.row_text("kept"))
	check(absf((earned - spent) - kept) < 0.011, "the money on screen adds up (%.2f less %.2f is %.2f)" % [earned, spent, kept])
	check(absf(kept - float(summary["net"])) < 0.011, "and the kept line is the ledger's net (%.2f against %.2f)" % [kept, float(summary["net"])])
	check(node.lines().size() == 7, "every row has a line (%d)" % node.lines().size())

	node.close()
	check(closed["value"], "the button closes the screen")
	check(not node.visible, "and it is off screen")

	# The one call a caller needs when the wiring lands.
	var again := DaySummary.open(root, summary, rep.progress())
	check(again != null and again.visible, "the scene can be opened in one call")
	check(again.row_text("deliveries") == "3", "and shows the same day")
	again.queue_free()
	node.queue_free()


## A shift after the first one runs the whole clock, 07:00 to 07:00, and the header has to say
## 24 game hours rather than leave a reader to wonder whether the end time is a bug.
func test_full_day() -> void:
	var tuk := VehicleSpec.load_one("tuk_tuk")
	var shift := Shift.new()
	shift.start(420.0, 1)
	shift.record_delivery(Payout.quote(45.0, 900.0, tuk, 60.0, 300.0), 1400.0)
	var summary := shift.summary(420.0)
	check(absf(float(summary["game_hours"]) - 24.0) < 0.001, "a whole clock day is 24 game hours (%.2f)" % float(summary["game_hours"]))
	check(absf(float(summary["real_hours"]) - 1.0) < 0.001, "which is one real hour (%.3f)" % float(summary["real_hours"]))
	check(absf(float(summary["per_hour"]) - float(summary["net"])) < 0.01, "so the rate is the day's net (%.2f against %.2f)" % [float(summary["per_hour"]), float(summary["net"])])
	var packed: PackedScene = load(SCENE_PATH)
	if packed == null:
		check(false, "the summary scene loads for the full day case")
		return
	var node: DaySummary = packed.instantiate()
	root.add_child(node)
	node.show_summary(summary, {})
	check(node.header() == "Shift 2, 07:00 to 07:00, 24 game hours", "a full day reads as 24 game hours (%s)" % node.header())
	check(String(node.row_text("next")) == "Not known for this shift.", "a missing progress dictionary does not claim the city is open (%s)" % node.row_text("next"))
	node.show_summary(summary, {"next": "", "threshold": 0, "value": 0, "remaining": 0, "share": 1.0})
	check(String(node.row_text("next")) == "The whole city is open.", "and a ledger with nothing left to unlock says so (%s)" % node.row_text("next"))
	node.queue_free()


## Resting at home is what ends a shift: the rest call moves the clock on to the wake hour and
## only then hands the day to the screen. So the summary cannot take its end hour from the clock,
## and reading it twice must not charge the rent twice.
func test_after_the_clock_moved() -> void:
	var tuk := VehicleSpec.load_one("tuk_tuk")
	var shift := Shift.new()
	shift.start(420.0, 0)
	shift.record_delivery(Payout.quote(45.0, 900.0, tuk, 60.0, 300.0), 1400.0)
	# The clock now reads 09:00 the next day, which is 26 hours after the shift started. The day
	# that ended is the 17 hours from 07:00 to midnight.
	var summary := shift.day_end_summary()
	check(String(summary["ended_at"]) == "00:00", "a day read after the clock moved still ended at midnight (%s)" % String(summary["ended_at"]))
	check(absf(float(summary["game_hours"]) - 17.0) < 0.001, "and it is the 17 hours it ran, not the 26 to the wake hour (%.2f)" % float(summary["game_hours"]))
	var again := shift.day_end_summary()
	check(absf(float(again["net"]) - float(summary["net"])) < 0.005, "reading the summary twice is the same summary (%.2f)" % float(again["net"]))
	check(absf(float(again["rent"]) - Payout.garage_rent()) < 0.005, "with the day's rent charged once, not twice (%.2f)" % float(again["rent"]))


func _money_of(text: String) -> float:
	var cleaned := String(text).replace("EGP", "").strip_edges()
	return float(cleaned)
