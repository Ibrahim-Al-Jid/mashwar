class_name TicketOffice
extends RefCounted
## What stands between the street and the platform: the machines, the staffed window and the gate
## line. The fare is the published band table, the ticket is the one MetroTicket already models, and
## the gates are the only place a ticket is read. Nothing here invents a price.

var station := ""
var line := ""
## The line's stations in order, so a destination is a name on the list and the fare is the number
## of stations between here and there.
var stops: Array = []
var here := 0
## A window needs a clerk behind it. A station with nobody in the window still sells tickets at the
## machines, which is what a small station is like at night.
var staffed := true


func setup(station_name: String, line_id: String, ordered_stops: Array, has_clerk: bool = true) -> bool:
	station = station_name
	line = line_id
	stops = ordered_stops.duplicate()
	staffed = has_clerk
	here = stops.find(station_name)
	return here >= 0 and stops.size() > 1


## Where a passenger can go from here, and what the gate will charge for it: the stations on this
## line in both directions, each with its own fare band.
func destinations() -> Array:
	var out: Array = []
	for i in stops.size():
		if i == here:
			continue
		var hops := absi(i - here)
		out.append({
			"name": String(stops[i]),
			"stations": hops,
			"fare": MetroFares.fare(hops),
			"direction": 1 if i > here else -1,
		})
	return out


## The fare for a destination the passenger picked. A name that is not on the line is refused here
## rather than priced at zero.
func fare_to(destination: String) -> Dictionary:
	var index := stops.find(destination)
	if index < 0 or index == here:
		return {"ok": false, "fare": 0.0, "stations": 0, "reason": Locale.shared().t("ticket.reason.not_journey")}
	var hops := absi(index - here)
	return {"ok": true, "fare": MetroFares.fare(hops), "stations": hops, "reason": ""}


## A ticket from a machine: the passenger picks the destination, the machine takes the fare for the
## journey and hands back a ticket.
func buy_at_machine(ticket: MetroTicket, destination: String) -> Dictionary:
	var quote := fare_to(destination)
	if not bool(quote["ok"]):
		return {"ok": false, "charged": 0.0, "fare": 0.0, "reason": String(quote["reason"]), "ticket": ticket}
	var bought := ticket.buy(int(quote["stations"]))
	return {
		"ok": bool(bought["ok"]), "charged": float(bought["charged"]), "fare": float(quote["fare"]),
		"reason": String(bought["reason"]), "ticket": ticket, "destination": destination,
		"stations": int(quote["stations"]),
	}


## A ticket from the window, with a clerk behind it. Same fare, same ticket: the difference is that
## a window can be closed, and a closed window sells nothing.
func buy_at_window(ticket: MetroTicket, destination: String) -> Dictionary:
	if not staffed:
		return {"ok": false, "charged": 0.0, "fare": 0.0,
			"reason": Locale.shared().t("ticket.reason.no_clerk"), "ticket": ticket}
	return buy_at_machine(ticket, destination)


## The entry gate. It opens on a ticket that covers the journey and refuses one that does not, and
## the sentence it refuses with is the one the passenger reads at the gate.
func gate_in(ticket: MetroTicket, for_stations: int = -1) -> Dictionary:
	var result := ticket.enter(station, for_stations)
	return {"open": bool(result["ok"]), "reason": String(result["reason"]),
		"station": station, "paid": float(result.get("paid", 0.0))}


## The exit gate. Inside the cover the journey is done and the gate keeps the ticket; beyond it the
## gate refuses, names the excess, and takes no money.
func gate_out(ticket: MetroTicket, travelled_stations: int) -> Dictionary:
	var result := ticket.exit(travelled_stations)
	return {"open": bool(result["ok"]), "reason": String(result["reason"]),
		"excess": int(result.get("excess", 0)), "excess_fare": float(result.get("excess_fare", 0.0)),
		"journey_done": bool(result.get("journey_done", false))}
