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
	print("== summary test")
	var day := _day()
	test_ledger_matches_wallet(day)
	test_screen(day)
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

	var card := MetroCard.new()
	var bought := card.buy()
	var topped := card.top_up(20.0)
	var ride := card.charge(10, 0)
	var two_leg := Payout.quote(45.0, 2207.0, tuk, 176.0, 300.0, 1.0, 0.0, 550.0)

	shift.record_delivery(clean, 1400.0, rep.delivered("ain_shams", 1.0, true))
	shift.record_delivery(two_leg, 550.0, rep.delivered("matariya", 1.0, true))
	shift.record_delivery(damaged, 1400.0, rep.delivered("matariya", 0.7, true))
	shift.record_card(float(bought["charged"]) + float(topped["charged"]))
	shift.record_card_ride(float(ride["fare"]))
	shift.record_repair(300.0)

	var summary := shift.summary(420.0)
	# What the wallet did: three payouts in, the card and the repair out, the rent at the end.
	var wallet := float(clean["net"]) + float(two_leg["net"]) + float(damaged["net"]) \
		- float(bought["charged"]) - float(topped["charged"]) - 300.0 - Payout.garage_rent()
	return {
		"shift": shift, "summary": summary, "wallet": wallet, "rep": rep,
		"clean": clean, "two_leg": two_leg, "damaged": damaged,
		"card": card, "ride": ride, "bought": bought, "topped": topped,
	}


func test_ledger_matches_wallet(day: Dictionary) -> void:
	var summary: Dictionary = day["summary"]
	var wallet := float(day["wallet"])
	print("      the day: earned %.2f, spent %.2f, kept %.2f, wallet moved %.2f" % [
		float(summary["earned"]), float(summary["spent"]), float(summary["net"]), wallet])
	check(absf(float(summary["net"]) - wallet) < 0.02, "the summary's net is the change in the wallet (%.2f against %.2f)" % [float(summary["net"]), wallet])
	check(absf(float(summary["spent"]) - (float(summary["earned"]) - float(summary["net"]))) < 0.02, "earned less spent is the net")
	check(int(summary["deliveries"]) == 3, "three deliveries are counted (%d)" % int(summary["deliveries"]))
	check(absf(float(summary["card"]) - 40.0) < 0.005, "the card and its top-up are 40 EGP of cash out (%.0f)" % float(summary["card"]))
	check(absf(float(summary["fares_on_card"]) - float(day["ride"]["fare"])) < 0.005, "the ride the card paid for is remembered as a fare (%.0f)" % float(summary["fares_on_card"]))
	# The case this test exists for: the card money leaves the wallet at the window, not at the
	# gate. A summary that counted the fares again, or that missed the card, would disagree with
	# the wallet by exactly that much, so both mistakes are caught here.
	var missed_card := float(summary["net"]) + float(summary["card"])
	check(absf(missed_card - wallet) > 1.0, "a summary that left the card out would disagree with the wallet (%.2f against %.2f)" % [missed_card, wallet])
	var charged_twice := float(summary["net"]) - float(summary["fares_on_card"])
	check(absf(charged_twice - wallet) > 1.0, "and so would one that charged the fares twice (%.2f against %.2f)" % [charged_twice, wallet])
	check(absf(float(day["two_leg"]["fare"])) < 0.005, "the two-leg payout carries no fare, because the card took it at the gate")
	check(String(summary["ended_at"]) == "07:00", "the day ended at the hour it started (%s)" % String(summary["ended_at"]))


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
	check(String(node.row_text("ended")) == String(summary["ended_at"]), "the hour it ended at (%s)" % node.row_text("ended"))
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
	check(node.lines().size() == 8, "every row has a line (%d)" % node.lines().size())

	node.close()
	check(closed["value"], "the button closes the screen")
	check(not node.visible, "and it is off screen")

	# The one call a caller needs when the wiring lands.
	var again := DaySummary.open(root, summary, rep.progress())
	check(again != null and again.visible, "the scene can be opened in one call")
	check(again.row_text("deliveries") == "3", "and shows the same day")
	again.queue_free()
	node.queue_free()


func _money_of(text: String) -> float:
	var cleaned := String(text).replace("EGP", "").strip_edges()
	return float(cleaned)
