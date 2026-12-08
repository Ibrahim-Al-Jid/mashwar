extends SceneTree
## The metro card: what it costs, what a top-up may be, what a ride takes off it, and that the
## fare it charges is the one fare table in the game.
##   godot --headless --path . --script res://tests/metro_card_test.gd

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
	print("== metro card test")
	test_rules()
	test_buying()
	test_top_up_rules()
	test_riding()
	test_one_fare_table()
	test_save_round_trip()
	print("== metro card test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func test_rules() -> void:
	check(absf(MetroCard.price() - 20.0) < 0.005, "a card costs 20 EGP (%.0f)" % MetroCard.price())
	check(absf(MetroCard.low_balance() - 10.0) < 0.005, "a card below 10 EGP is low (%.0f)" % MetroCard.low_balance())
	var card := MetroCard.new()
	check(not card.owned and card.balance == 0.0, "a new game starts with no card and nothing on it")


func test_buying() -> void:
	var card := MetroCard.new()
	var bought := card.buy()
	check(bool(bought["ok"]), "the card can be bought")
	check(absf(float(bought["charged"]) - 20.0) < 0.005, "and it takes 20 EGP out of the wallet (%.0f)" % float(bought["charged"]))
	check(card.owned and card.balance == 0.0, "it starts empty: the price is the plastic, not credit")
	var again := card.buy()
	check(not bool(again["ok"]), "a second card is refused")
	check(absf(float(again["charged"])) < 0.005, "and a refused card costs nothing")
	check(String(again["reason"]).length() > 0, "with a reason the window can show (%s)" % String(again["reason"]))


func test_top_up_rules() -> void:
	var none := MetroCard.new()
	check(not bool(none.top_up(20.0)["ok"]), "there is nothing to top up before the card exists")

	var card := MetroCard.new()
	card.buy()
	check(not bool(card.top_up(5.0)["ok"]), "a top-up below the 10 EGP minimum is refused")
	check(not bool(card.top_up(12.0)["ok"]), "a top-up off the 5 EGP step is refused")
	check(card.balance == 0.0, "and a refused top-up leaves the balance alone")
	var ten := card.top_up(10.0)
	check(bool(ten["ok"]) and absf(float(ten["charged"]) - 10.0) < 0.005, "ten pounds goes on (%.0f)" % float(ten["charged"]))
	check(absf(card.balance - 10.0) < 0.005, "and the balance is ten (%.2f)" % card.balance)
	check(not card.is_low(), "ten pounds is not low")
	var too_much := card.top_up(200.0)
	check(not bool(too_much["ok"]), "a top-up that would go over the 200 EGP ceiling is refused")
	check(String(too_much["reason"]).length() > 0, "with a reason (%s)" % String(too_much["reason"]))


func test_riding() -> void:
	var card := MetroCard.new()
	check(not bool(card.charge(2)["ok"]), "a ride without a card is refused")
	card.buy()
	check(not bool(card.charge(2)["ok"]), "and an empty card cannot ride either")
	check(String(card.charge(2)["reason"]).length() > 0, "the gate says why (%s)" % String(card.charge(2)["reason"]))
	card.top_up(10.0)
	var short := card.charge(2)
	check(bool(short["ok"]), "a two stop ride goes through")
	check(absf(float(short["fare"]) - 5.0) < 0.005, "for the first band's 5 EGP (%.0f)" % float(short["fare"]))
	check(absf(card.balance - 5.0) < 0.005, "leaving five on the card (%.2f)" % card.balance)
	check(card.is_low(), "which is a low balance")
	check(card.rides == 1 and absf(card.spent - 5.0) < 0.005, "the ride is counted and its fare remembered")
	var long := card.charge(10)
	check(not bool(long["ok"]), "a nine pound ride is refused with five on the card")
	check(absf(card.balance - 5.0) < 0.005, "and a refused ride takes nothing")
	check(int(card.rides) == 1, "or counts as a ride")
	card.top_up(20.0)
	var paid := card.charge(10, 1)
	check(bool(paid["ok"]), "after a top-up the long ride goes through")
	check(absf(float(paid["fare"]) - 11.0) < 0.005, "nine for the band and two for the change of line (%.0f)" % float(paid["fare"]))
	check(absf(card.balance - 14.0) < 0.005, "the balance follows (%.2f)" % card.balance)


## The card must not carry its own fare table: every band it charges is the fare MetroFares
## quotes, so a planner and a gate cannot disagree about the price of a ride.
func test_one_fare_table() -> void:
	var card := MetroCard.new()
	card.buy()
	card.top_up(200.0)
	var same := true
	for jumps in range(1, 35):
		if absf(card.fare_for(jumps) - MetroFares.fare(jumps)) > 0.0001:
			same = false
	check(same, "the card charges MetroFares' own fare for every ride length")
	var journey := MetroFares.journey(12, 1, 12, 3.5, 66.0, 35, 25.0)
	var expected := float(journey["fare"])
	var taken := card.charge_journey(journey)
	check(bool(taken["ok"]) and absf(float(taken["fare"]) - expected) < 0.005,
		"a ride priced by the journey planner is charged at that price (%.0f)" % float(taken["fare"]))


func test_save_round_trip() -> void:
	var card := MetroCard.new()
	card.buy()
	card.top_up(20.0)
	card.charge(6)
	var written := card.to_dict()
	var read_back := MetroCard.new()
	read_back.from_dict(written)
	check(read_back.owned and absf(read_back.balance - card.balance) < 0.005, "the card survives being written down and read back (%.2f)" % read_back.balance)
	check(int(read_back.rides) == 1 and absf(read_back.spent - 7.0) < 0.005, "with its rides and what it has spent")
