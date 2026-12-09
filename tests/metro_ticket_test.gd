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
	Locale.shared().set_language("en")
	print("== metro ticket test")
	test_prices()
	test_every_station_count()
	test_buy_and_ride()
	test_refusals()
	test_one_ticket_at_a_time()
	test_money_spent()
	test_round_trip()
	test_entry_gate()
	test_exit_inside_the_cover()
	test_exit_beyond_the_cover()
	test_abandoned_journey()
	test_two_gate_round_trip()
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
	var gate := ticket.enter("Ain Shams", 4)
	var leave := ticket.exit(4)
	check(String(none["reason"]) == String(gate["reason"]) and String(gate["reason"]) == String(leave["reason"]), "a ride, an entry and an exit with no ticket all say the same thing (%s)" % String(gate["reason"]))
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


## The entry gate: no ticket, a ticket that does not cover the journey, and one that does. It
## takes no money and hands the ticket back, marked with the station and the cover.
func test_entry_gate() -> void:
	var empty := MetroTicket.new()
	var refused := empty.enter("Al-Shohadaa", 5)
	check(not bool(refused["ok"]), "the entry gate does not open without a ticket")
	check(String(refused["reason"]) == "You need a ticket to get through. Buy one at the window.", "and says where one is bought (%s)" % String(refused["reason"]))
	check(not empty.entered, "and nothing was marked entered")

	var short := MetroTicket.new()
	short.buy(5)
	var beyond := short.enter("Al-Shohadaa", 9)
	check(not bool(beyond["ok"]), "the entry gate refuses a journey the ticket does not cover")
	check(String(beyond["reason"]) == "This ticket covers 5 stations and that journey is 9.", "and names the cover and the journey (%s)" % String(beyond["reason"]))
	check(not short.entered, "with nothing marked entered")
	check(absf(short.paid - 10.0) < 0.005, "and the money it paid still on it (%.2f)" % short.paid)

	var inside := short.enter("Al-Shohadaa", 5)
	check(bool(inside["ok"]), "the entry gate opens for a journey the ticket covers")
	check(short.entered, "and marks the ticket entered")
	check(short.entry_station == "Al-Shohadaa", "with the station he went in at (%s)" % short.entry_station)
	check(short.entry_stations == 5, "and the cover he went in with (%d)" % short.entry_stations)
	check(short.held(), "the ticket is still in his hand on the platform")
	check(absf(float(inside["paid"]) - 10.0) < 0.005, "and nothing was charged at the gate (%.2f)" % float(inside["paid"]))
	check(not bool(short.enter("Al-Shohadaa", 5)["ok"]), "a ticket already in use cannot enter again")


## The exit gate inside the cover: the journey is done and the gate keeps the ticket.
func test_exit_inside_the_cover() -> void:
	var ticket := MetroTicket.new()
	ticket.buy(10)
	ticket.enter("Ain Shams", 10)
	var done := ticket.exit(10)
	check(bool(done["ok"]), "the exit gate opens for a journey inside the cover")
	check(bool(done["journey_done"]), "and the journey is done")
	check(not ticket.held(), "the gate kept the ticket")
	check(not ticket.entered, "and the entry is closed with it")
	check(absf(float(done["paid"]) - 12.0) < 0.005, "the ride cost the 12 already paid at the window (%.2f)" % float(done["paid"]))
	check(absf(ticket.spent - 12.0) < 0.005, "with nothing added at the gate (%.2f)" % ticket.spent)

	var shorter := MetroTicket.new()
	shorter.buy(17)
	shorter.enter("Ain Shams", 17)
	check(bool(shorter.exit(10)["ok"]), "a ticket for a longer journey covers a shorter one")
	check(not shorter.held(), "and is kept at the exit")


## The exit gate beyond the cover: refused, the excess named, and the money still at the window.
func test_exit_beyond_the_cover() -> void:
	var ticket := MetroTicket.new()
	ticket.buy(10)
	ticket.enter("Ain Shams", 10)
	var refused := ticket.exit(14)
	check(not bool(refused["ok"]), "the exit gate refuses a journey past the cover")
	check(not bool(refused["journey_done"]), "and the journey is not done")
	check(int(refused["excess"]) == 4, "it names the four stations over (%d)" % int(refused["excess"]))
	check(String(refused["reason"]) == "You rode 14 stations and this ticket covers 10. The 4 extra has to be bought at the window.", "and says the excess is bought at the window (%s)" % String(refused["reason"]))
	check(absf(float(refused["excess_fare"]) - 12.0) < 0.005, "with the window's price for the journey he rode, 14 stations at 12 (%.2f)" % float(refused["excess_fare"]))
	check(ticket.held(), "the ticket is still in his hand")
	check(ticket.entered, "and still entered, so the gate can be tried again")
	check(absf(ticket.spent - 12.0) < 0.005, "and the gate took no money (%.2f)" % ticket.spent)

	var fresh := MetroTicket.new()
	fresh.buy(10)
	check(not bool(fresh.exit(10)["ok"]), "the exit gate refuses a ticket that never went in")
	check(fresh.held(), "and keeps it in his hand")


## A journey walked away from is forfeited: the ticket and the money are gone, and the window
## sells him another.
func test_abandoned_journey() -> void:
	var ticket := MetroTicket.new()
	ticket.buy(17)
	ticket.enter("Ain Shams", 17)
	var lost := ticket.abandon()
	check(bool(lost["forfeited"]), "a journey walked away from is forfeited")
	check(absf(float(lost["paid"]) - 15.0) < 0.005, "and the money he paid for it with it (%.2f)" % float(lost["paid"]))
	check(not ticket.held(), "the ticket is spent where it was")
	check(not ticket.entered, "and the entry with it")
	check(absf(ticket.spent - 15.0) < 0.005, "the money at the window is still counted as spent (%.2f)" % ticket.spent)
	check(not bool(ticket.abandon()["forfeited"]), "and there is nothing left to forfeit")
	check(bool(ticket.buy(5)["ok"]), "the window sells him another")


## A ticket entered at a gate comes back entered from the save, with the station and the cover.
func test_two_gate_round_trip() -> void:
	var ticket := MetroTicket.new()
	ticket.buy(10)
	ticket.enter("Ain Shams", 10)
	var back := MetroTicket.new()
	back.from_dict(JSON.parse_string(JSON.stringify(ticket.to_dict())))
	check(back.entered, "a ticket entered at a gate comes back entered")
	check(back.entry_station == "Ain Shams", "from the station he went in at (%s)" % back.entry_station)
	check(back.entry_stations == 10, "with the cover he went in with (%d)" % back.entry_stations)
	check(bool(back.exit(10)["ok"]), "and the exit gate closes the journey after the save")
