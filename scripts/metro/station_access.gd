class_name StationAccess
extends RefCounted
## The player's side of the station: what stands within reach of where they are standing, and what
## pressing it does. The hall's machines, window and gate line are furniture drawn by
## StationBuilder; this is the thing that turns a press near one of them into a sale, a gate that
## opens, or a sentence saying why it did not.

const REACH_M := 2.6

## One entry per station in the city: {name, machine: Vector3, window: Vector3, gate: Vector3,
## office: TicketOffice, fittings: Array}. The three points are the station's own report as it
## always carried them; the fittings are the published list, one entry per gate and per machine, so
## a passenger standing at the fourth machine presses the fourth machine.
var stations: Array = []

var ticket: MetroTicket = null
## What the player is doing right now: "" when nothing is open, "board" once a machine or the window
## has been pressed, and "ticket" once a ticket has been sold.
var mode := ""
var at_station := ""
var at_kind := ""
var board: Array = []
var chosen := 0
var sentence := ""


func setup(reports: Array, offices: Dictionary) -> void:
	stations.clear()
	for report_value in reports:
		var report: Dictionary = report_value
		var name := String(report.get("name", ""))
		if not offices.has(name):
			continue
		var office = offices[name]
		var fittings: Array = []
		for fitting_value in (report.get("fittings", []) as Array):
			var fitting: Dictionary = fitting_value
			var at: Vector2 = fitting.get("position", Vector2.ZERO)
			var stand: Vector2 = fitting.get("stand_m", Vector2.ZERO)
			if stand == Vector2.ZERO:
				stand = at
			fittings.append({
				"id": String(fitting.get("id", "")), "kind": String(fitting.get("kind", "")),
				"at": Vector3(stand.x, float(fitting.get("y", 0.0)), stand.y),
				"station": name, "office": office,
			})
		var window: Vector3 = report.get("window_pos", Vector3.ZERO)
		if window != Vector3.ZERO:
			fittings.append({"id": "%s.window" % name.to_lower().replace(" ", "_"), "kind": "window",
				"at": window, "station": name, "office": office})
		stations.append({
			"name": name,
			"machine": report.get("machine_pos", Vector3.ZERO),
			"window": window,
			"gate": report.get("gate_pos", Vector3.ZERO),
			"office": office,
			"fittings": fittings,
		})


## Which station furniture the player is within reach of, or an empty dictionary when they are not
## standing at any of it.
func nearest(where: Vector3) -> Dictionary:
	var best := {}
	var best_distance := REACH_M
	for station_value in stations:
		var station: Dictionary = station_value
		var fittings: Array = station.get("fittings", [])
		# A station built before the fittings were published still has its three points, and a
		# station with no machine in the hall still has its window.
		if fittings.is_empty():
			for kind in ["machine", "window", "gate"]:
				best = _nearer(best, best_distance, kind, station, station[kind], where,
					"%s.%s" % [String(station["name"]), kind])
				best_distance = float(best.get("distance", best_distance))
			continue
		for fitting_value in fittings:
			var fitting: Dictionary = fitting_value
			best = _nearer(best, best_distance, String(fitting["kind"]), station, fitting["at"], where,
				String(fitting["id"]))
			best_distance = float(best.get("distance", best_distance))
	if not best.is_empty():
		best.erase("distance")
	return best


func _nearer(best: Dictionary, best_distance: float, kind: String, station: Dictionary,
		at: Vector3, where: Vector3, id: String) -> Dictionary:
	var distance := Vector2(at.x - where.x, at.z - where.z).length()
	if distance > best_distance or absf(at.y - where.y) >= 2.4:
		return best
	return {"kind": kind, "station": String(station["name"]), "office": station["office"],
		"distance": distance, "id": id}


## A press of the interact control at whatever the player is standing at. One control does the whole
## job, because that is what a phone has: the first press opens the board, every press after it steps
## down the list with the destination under the cursor read out, and a hold of the same control buys
## the destination the cursor is on. At the gate line a press reads the ticket in hand.
func press(where: Vector3, control: String = "primary") -> Dictionary:
	var near := nearest(where)
	if near.is_empty():
		mode = ""
		return {"action": "nothing", "sentence": "", "ticket": ticket}
	var station_name := String(near["station"])
	var kind := String(near["kind"])
	var office = near["office"]
	if ticket == null:
		ticket = MetroTicket.new()
	if kind == "gate":
		return _press_gate(office, station_name, control)
	if mode != "board" or at_station != station_name or at_kind != kind:
		mode = "board"
		at_station = station_name
		at_kind = kind
		board = office.destinations()
		chosen = 0
		sentence = Locale.shared().tf("ticket.board.open", [station_name]) + " " + _board_line()
		return {"action": "board", "sentence": sentence, "ticket": ticket, "board": board, "chosen": chosen}
	if board.is_empty():
		sentence = Locale.shared().t("ticket.reason.not_journey")
		return {"action": "refused", "sentence": sentence, "ticket": ticket}
	chosen = posmod(chosen + 1, board.size())
	sentence = _board_line()
	return {"action": "choose", "sentence": sentence, "ticket": ticket, "board": board, "chosen": chosen}


## The hold on the same control: buy the destination the cursor is on. A hold is what the game uses
## for anything that costs money or time, so a press can be looked at without buying.
func sell(where: Vector3) -> Dictionary:
	var near := nearest(where)
	if near.is_empty() or String(near["kind"]) == "gate":
		return {"action": "nothing", "sentence": "", "ticket": ticket}
	if mode != "board" or board.is_empty():
		return {"action": "nothing", "sentence": "", "ticket": ticket}
	var office = near["office"]
	var entry: Dictionary = board[chosen]
	var sold: Dictionary = office.buy_at_machine(ticket, String(entry["name"])) \
		if String(near["kind"]) == "machine" else office.buy_at_window(ticket, String(entry["name"]))
	mode = "ticket" if bool(sold["ok"]) else "board"
	sentence = Locale.shared().tf("ticket.sold", [String(entry["name"]), int(round(float(sold["charged"])))]) \
		if bool(sold["ok"]) else String(sold["reason"])
	return {"action": "sold" if bool(sold["ok"]) else "refused", "sentence": sentence,
		"ticket": ticket, "charged": float(sold["charged"])}


## The gate line: a ticket that covers the journey opens it, and the sentence on a refusal is the one
## the passenger reads standing there.
func _press_gate(office, station_name: String, _control: String) -> Dictionary:
	if ticket == null or not ticket.held():
		sentence = MetroTicket.no_ticket()
		return {"action": "refused", "sentence": sentence, "ticket": ticket}
	if ticket.entered:
		var out: Dictionary = office.gate_out(ticket, ticket.entry_stations)
		sentence = Locale.shared().t("ticket.gate.done") if bool(out["open"]) else String(out["reason"])
		return {"action": "exit" if bool(out["open"]) else "refused", "sentence": sentence, "ticket": ticket}
	var through: Dictionary = office.gate_in(ticket)
	sentence = Locale.shared().t("ticket.gate.open") if bool(through["open"]) else String(through["reason"])
	return {"action": "enter" if bool(through["open"]) else "refused", "sentence": sentence, "ticket": ticket}


func _board_line() -> String:
	if board.is_empty():
		return ""
	var entry: Dictionary = board[chosen]
	return Locale.shared().tf("ticket.board.line", [String(entry["name"]),
		int(round(float(entry["fare"]))), chosen + 1, board.size()])
