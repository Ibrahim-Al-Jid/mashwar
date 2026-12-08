extends SceneTree
## The metro ticket: priced by the published tariff, bought for a journey, spent at the gate, and
## refused when there is none or when it does not reach.
##	 godot --headless --path . --script res://tests/metro_ticket_test.gd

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
	print("== metro ticket test")
	test_prices()
	test_every_station_count()
	test_buy_and_ride()
	test_refusals()
	test_one_ticket_at_a_time()
	test_money_spent()
	test_round_trip()
	print("== metro ticket test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func test_prices() -> void:
	check(MetroTicket.price_for(0) == 0.0, "no journey is no ticket and no price")
	check(MetroTicket.price_for(1) == 10.0, "one station is the first published price (%.0f)" % MetroTicket.price_for(1))
	check(MetroTicket.price_for(9) == 10.0, "nine stations is still 10 (%.0f)" % MetroTicket.price_for(9))
	check(MetroTicket.price_for(10) == 12.0, "ten stations is 12 (%.0f)" % MetroTicket.price_for(10))
	check(MetroTicket.price_for(17) == 15.0, "seventeen is 15 (%.0f)" % MetroTicket.price_for(17))
	check(MetroTicket.price_for(24) == 20.0, "twenty four is 20 (%.0f)" % MetroTicket.price_for(24))
	check(MetroTicket.price_for(34) == 20.0, "and the far end of a line is the top price (%.0f)" % MetroTicket.price_for(34))


## The ticket and the fare table are one number, for every station count the city can produce.
## A player who reads the price off the map and a gate that charges him have to agree.
func test_every_station_count() -> void:
	var disagree: Array[String] = []
	for stations in range(1, 35):
		if absf(MetroTicket.price_for(stations) - MetroFares.fare(stations)) > 0.005:
			disagree.append("%d: %.0f against %.0f" % [stations, MetroTicket.price_for(stations), MetroFares.fare(stations)])
	check(disagree.is_empty(), "the ticket price and the fare table agree for every station count 1 to 34%s" % ("" if disagree.is_empty() else " (%s)" % ", ".join(disagree)))
	# And the published boundaries are where the price changes, not somewhere near them.
	var steps: Array[String] = []
	for stations in range(1, 35):
		var here := MetroTicket.price_for(stations)
		var before := MetroTicket.price_for(stations - 1) if stations > 1 else here
		if here != before:
			steps.append("%d:%s" % [stations, str(int(here))])
	check(", ".join(steps) == "10:12, 17:15, 24:20", "the price steps at the 10th, 17th and 24th station (%s)" % ", ".join(steps))


func test_buy_and_ride() -> void:
	var ticket := MetroTicket.new()
	check(not ticket.held(), "a new game has no ticket")
	var bought := ticket.buy(10)
	check(bool(bought["ok"]), "a ticket for ten stations is sold")
	check(absf(float(bought["charged"]) - 12.0) < 0.005, "for the published fare, 12 EGP (%.2f)" % float(bought["charged"]))
	check(ticket.held() and ticket.stations == 10, "and it is in hand for ten stations (%d)" % ticket.stations)
	check(absf(ticket.paid - 12.0) < 0.005, "with what it cost remembered (%.2f)" % ticket.paid)
	check(ticket.can_ride(10) and ticket.can_ride(6), "it covers the ride it was bought for and a shorter one")
	check(not ticket.can_ride(11), "and not a longer one")
	var gate := ticket.ride(10)
	check(bool(gate["ok"]), "the gate takes it")
	check(absf(float(gate["paid"]) - 12.0) < 0.005, "and the ride costs nothing more at the gate, because the window took the money (%.2f)" % float(gate["paid"]))
	check(not ticket.held(), "the ticket is spent")
	check(not ticket.ride(10)["ok"], "so the same ticket does not open the gate twice")


func test_refusals() -> void:
	var ticket := MetroTicket.new()
	var none := ticket.ride(4)
	check(not bool(none["ok"]), "a ride with no ticket is refused")
	check(String(none["reason"]).find("ticket") >= 0, "and the reason says what is missing (%s)" % String(none["reason"]))
	check(not bool(ticket.buy(0)["ok"]), "a ticket for no journey is not sold")
	check(ticket.buy(5)["ok"], "a ticket for five stations is sold")
	var too_far := ticket.ride(9)
	check(not bool(too_far["ok"]), "a nine station ride on a five station ticket is refused")
	check(String(too_far["reason"]).find("5") >= 0, "and the reason names what the ticket covers (%s)" % String(too_far["reason"]))
	check(ticket.held(), "the ticket is still in hand after a refusal")
	check(ticket.ride(3)["ok"], "and it still covers the ride it was bought for")


func test_one_ticket_at_a_time() -> void:
	var ticket := MetroTicket.new()
	check(ticket.buy(4)["ok"], "the first ticket is sold")
	var second := ticket.buy(20)
	check(not bool(second["ok"]), "a second ticket is refused while one is in hand")
	check(ticket.stations == 4 and ticket.bought == 1, "and neither the ticket nor the count changed (%d, %d)" % [ticket.stations, ticket.bought])


func test_money_spent() -> void:
	var ticket := MetroTicket.new()
	ticket.buy(2)
	ticket.ride(2)
	ticket.buy(20)
	ticket.ride(20)
	check(ticket.bought == 2, "two tickets bought (%d)" % ticket.bought)
	check(absf(ticket.spent - 25.0) < 0.005, "for 10 and 15 EGP, 25 in all (%.2f)" % ticket.spent)
	check(absf(ticket.paid) < 0.005, "and nothing paid for a ticket not in hand (%.2f)" % ticket.paid)


func test_round_trip() -> void:
	var ticket := MetroTicket.new()
	ticket.buy(17)
	var text := JSON.stringify(ticket.to_dict())
	var parsed: Variant = JSON.parse_string(text)
	check(typeof(parsed) == TYPE_DICTIONARY, "a ticket goes into a save as JSON")
	var back := MetroTicket.new()
	back.from_dict(parsed)
	check(back.stations == 17, "and comes back covering the same journey (%d)" % back.stations)
	check(absf(back.paid - 15.0) < 0.005, "at the price it was bought for (%.2f)" % back.paid)
	check(back.bought == 1 and absf(back.spent - 15.0) < 0.005, "with the ticket counted and the money remembered (%d, %.2f)" % [back.bought, back.spent])
	check(back.ride(17)["ok"], "and it still opens the gate after the trip through the save")
