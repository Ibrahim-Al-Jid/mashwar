class_name MetroTicket
extends RefCounted
## One metro ticket: bought for a journey at the window, spent at the gate.
##
## The published tariff (data/economy.json, metro.ticket_bands) prices a journey by the number of
## stations it covers, so that is what the game sells: a ticket for a journey. It covers up to
## the stations it was bought for, it is spent when the player rides, and it is not reusable.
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
		return {"ok": false, "charged": 0.0, "fare": 0.0, "reason": "That is not a journey."}
	if held():
		return {
			"ok": false, "charged": 0.0, "fare": fare,
			"reason": "You already have a ticket for %d stations." % stations,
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


## The gate. A ticket that reaches is taken, and the ride costs nothing more because it is
## already paid for. No ticket, or one that does not reach, and the gate does not open.
func ride(for_stations: int) -> Dictionary:
	var fare := price_for(for_stations)
	if not held():
		return {
			"ok": false, "fare": fare, "paid": 0.0,
			"reason": "You need a ticket for %d stations." % maxi(for_stations, 0),
		}
	if not can_ride(for_stations):
		return {
			"ok": false, "fare": fare, "paid": paid,
			"reason": "The ticket covers %d stations and this ride is %d." % [stations, maxi(for_stations, 0)],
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
	return {"stations": stations, "paid": paid, "bought": bought, "spent": spent}


func from_dict(data: Dictionary) -> void:
	stations = maxi(int(data.get("stations", stations)), 0)
	paid = Payout.money(float(data.get("paid", paid)))
	bought = maxi(int(data.get("bought", bought)), 0)
	spent = Payout.money(float(data.get("spent", spent)))
