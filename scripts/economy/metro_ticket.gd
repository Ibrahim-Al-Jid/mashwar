class_name MetroTicket
extends RefCounted
## One metro ticket: bought for a journey at the window, used at two gates.
##
## The published tariff (data/economy.json, metro.ticket_bands) prices a journey by the number of
## stations it covers, so that is what the game sells: a ticket for a journey. It covers up to
## the stations it was bought for, it is spent when the player rides, and it is not reusable.
##
## A station has two gates and the ticket is used at both. The entry gate checks the ticket covers
## the journey and marks it entered with the station he went in at and the cover he went in with,
## and hands the ticket back. The exit gate closes the journey: inside the cover it keeps the
## ticket and the journey is done, beyond it it refuses and names the excess, which is bought at
## the window. ride() stays the single-turnstile path for a caller that has one gate and no
## journey to close.
##
## The money leaves the wallet at the window and nowhere else. The gate takes no money, which is
## what keeps the day's summary equal to the change in the wallet, and it is why the payout quote
## for a two-leg job carries no fare line: the ticket already paid it.
##
## Like every other call in this lane, nothing here touches the wallet itself. buy() returns the
## cash movement and the caller applies it, so the payout screen, the day's ledger and the save
## all see one arithmetic.

## The journey the ticket covers, in stations. Zero means no ticket in hand.
var stations := 0
## What the ticket in hand cost, for the ledger and the screen. Zero when there is none.
var paid := 0.0
## Where the ticket is in its journey. At the entry gate it is marked entered with the station it
## went in at and the cover it went in with; the exit gate closes the journey and clears both.
var entered := false
var entry_station := ""
var entry_stations := 0
## Tickets bought this game.
var bought := 0
## Money spent on tickets: what left the wallet at a window.
var spent := 0.0


## What a ticket for that many stations costs, from the one tariff there is.
static func price_for(stations_wanted: int) -> float:
	return MetroFares.fare(stations_wanted)


func held() -> bool:
	return stations > 0


## Buying a ticket for a journey. The money leaves the wallet here, once, and a player holding a
## ticket has to spend it before buying another: one ticket, one ride.
func buy(for_stations: int) -> Dictionary:
	var fare := price_for(for_stations)
	if for_stations <= 0 or fare <= 0.0:
		return {"ok": false, "charged": 0.0, "fare": 0.0, "reason": Locale.shared().t("ticket.reason.not_journey")}
	if held():
		return {
			"ok": false, "charged": 0.0, "fare": fare,
			"reason": Locale.shared().tf("ticket.reason.already_have", [stations]),
		}
	stations = for_stations
	paid = fare
	spent = Payout.money(spent + fare)
	bought += 1
	return {"ok": true, "charged": fare, "fare": fare, "reason": ""}


## Whether the ticket in hand covers this journey. A ticket for a longer trip covers a shorter
## one: the player paid the higher price and the gate does not give money back.
func can_ride(for_stations: int) -> bool:
	if not held() or for_stations <= 0:
		return false
	return for_stations <= stations


## One situation, one sentence: the player has no ticket. The window is where a ticket is bought,
## so the refusal that names the window is the one he reads, at the entry gate, at the exit gate
## and from a ride that is asked for without one.
## The refusal the gates share, kept in the table so all three say the same thing.
static func no_ticket() -> String:
	return Locale.shared().t("ticket.reason.no_ticket")


## The entry gate. It takes no money: the ticket was paid for at the window. `for_stations` is the
## journey he is starting, so a ticket for a shorter one is refused here rather than at the exit.
## A negative value means the caller has only the ticket and is not checking the journey.
func enter(station: String, for_stations: int = -1) -> Dictionary:
	var cover := stations
	if not held():
		return {
			"ok": false, "reason": no_ticket(),
			"station": station, "stations": 0, "paid": 0.0,
		}
	if entered:
		return {
			"ok": false, "reason": Locale.shared().tf("ticket.reason.in_use", [Locale.shared().station(entry_station)]),
			"station": station, "stations": cover, "paid": paid,
		}
	if for_stations > 0 and not can_ride(for_stations):
		return {
			"ok": false,
			"reason": Locale.shared().tf("ticket.reason.covers", [cover, for_stations]),
			"station": station, "stations": cover, "paid": paid,
		}
	entered = true
	entry_station = station
	entry_stations = cover
	return {"ok": true, "reason": "", "station": station, "stations": cover, "paid": paid}


## The exit gate. Inside the cover the journey is done and the gate keeps the ticket; beyond it
## the gate refuses, names the excess and what the window charges for the journey he rode, and
## leaves the ticket in his hand. It never takes money: the wallet has one door, at the window.
func exit(travelled_stations: int) -> Dictionary:
	var travelled := maxi(travelled_stations, 0)
	if not held():
		return {
			"ok": false, "journey_done": false, "travelled": travelled, "covered": 0,
			"paid": 0.0, "excess": 0, "excess_fare": 0.0,
			"reason": no_ticket(),
		}
	if not entered:
		return {
			"ok": false, "journey_done": false, "travelled": travelled, "covered": stations,
			"paid": paid, "excess": 0, "excess_fare": 0.0,
			"reason": Locale.shared().t("ticket.reason.no_gate"),
		}
	if travelled <= entry_stations:
		var covered := paid
		stations = 0
		paid = 0.0
		entered = false
		entry_station = ""
		entry_stations = 0
		return {
			"ok": true, "journey_done": true, "travelled": travelled, "covered": covered,
			"paid": covered, "excess": 0, "excess_fare": 0.0, "reason": "",
		}
	var excess := travelled - entry_stations
	return {
		"ok": false, "journey_done": false, "travelled": travelled, "covered": entry_stations,
		"paid": paid, "excess": excess, "excess_fare": price_for(travelled),
		"reason": Locale.shared().tf("ticket.reason.excess", [travelled, entry_stations, excess]),
	}


## A journey the player walks away from is forfeited: the ticket is spent where it is, entered or
## not, and the money he paid for it with it. The window sells him another.
func abandon() -> Dictionary:
	if not held():
		return {"ok": false, "forfeited": false, "paid": 0.0, "reason": Locale.shared().t("ticket.reason.nothing")}
	var lost := paid
	stations = 0
	paid = 0.0
	entered = false
	entry_station = ""
	entry_stations = 0
	return {"ok": true, "forfeited": true, "paid": lost, "reason": ""}


## The gate. A ticket that reaches is taken, and the ride costs nothing more because it is
## already paid for. No ticket, or one that does not reach, and the gate does not open.
func ride(for_stations: int) -> Dictionary:
	var fare := price_for(for_stations)
	if not held():
		return {
			"ok": false, "fare": fare, "paid": 0.0,
			"reason": no_ticket(),
		}
	if not can_ride(for_stations):
		return {
			"ok": false, "fare": fare, "paid": paid,
			"reason": Locale.shared().tf("ticket.reason.covers", [stations, maxi(for_stations, 0)]),
		}
	var covered := paid
	stations = 0
	paid = 0.0
	return {"ok": true, "fare": fare, "paid": covered, "reason": ""}


## The same gate, priced from a journey the planner has already worked out, so a screen that
## showed the ticket price and a gate that takes it cannot disagree.
func ride_journey(journey: Dictionary) -> Dictionary:
	return ride(int(journey.get("stations", 0)))


func to_dict() -> Dictionary:
	return {
		"stations": stations,
		"paid": paid,
		"bought": bought,
		"spent": spent,
		"entered": entered,
		"entry_station": entry_station,
		"entry_stations": entry_stations,
	}


func from_dict(data: Dictionary) -> void:
	stations = maxi(int(data.get("stations", stations)), 0)
	paid = Payout.money(float(data.get("paid", paid)))
	bought = maxi(int(data.get("bought", bought)), 0)
	spent = Payout.money(float(data.get("spent", spent)))
	entered = bool(data.get("entered", entered))
	entry_station = String(data.get("entry_station", entry_station))
	entry_stations = maxi(int(data.get("entry_stations", entry_stations)), 0)
