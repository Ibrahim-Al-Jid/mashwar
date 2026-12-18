class_name StationAccess
extends RefCounted
## The player's side of the station: what stands within reach of where they are standing, and what
## pressing it does. The hall's machines, window and gate line are furniture drawn by
## StationBuilder; this is the thing that turns a press near one of them into a sale, a gate that
## opens, or a sentence saying why it did not.

const REACH_M := 2.6

## One entry per station in the city: {name, machine: Vector3, window: Vector3, gate: Vector3,
## office: TicketOffice}.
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
		stations.append({
			"name": name,
			"machine": report.get("machine_pos", Vector3.ZERO),
			"window": report.get("window_pos", Vector3.ZERO),
			"gate": report.get("gate_pos", Vector3.ZERO),
			"office": offices[name],
		})


## Which station furniture the player is within reach of, or an empty dictionary when they are not
## standing at any of it.
func nearest(where: Vector3) -> Dictionary:
	var best := {}
	var best_distance := REACH_M
	for station_value in stations:
		var station: Dictionary = station_value
		for kind in ["machine", "window", "gate"]:
			var at: Vector3 = station[kind]
			var distance := Vector2(at.x - where.x, at.z - where.z).length()
			if distance <= best_distance and absf(at.y - where.y) < 2.4:
				best_distance = distance
				best = {"kind": kind, "station": String(station["name"]), "office": station["office"]}
	return best


## A press of the interact control at whatever the player is standing at. The first press at a
## machine or a window opens the board; presses after that move the selection and sell; a press at
## the gate line reads the ticket in hand and opens or refuses it.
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
	# A machine or the window: open the board, step through it, then sell the destination chosen.
	if mode != "board" or at_station != station_name or at_kind != kind:
		mode = "board"
		at_station = station_name
		at_kind = kind
		board = office.destinations()
		chosen = 0
		sentence = Locale.shared().tf("ticket.board.open", [station_name])
		return {"action": "board", "sentence": sentence, "ticket": ticket, "board": board, "chosen": chosen}
	if board.is_empty():
		sentence = Locale.shared().t("ticket.reason.not_journey")
		return {"action": "refused", "sentence": sentence, "ticket": ticket}
	if control == "secondary":
		chosen = posmod(chosen + 1, board.size())
		sentence = _board_line()
		return {"action": "choose", "sentence": sentence, "ticket": ticket, "board": board, "chosen": chosen}
	var entry: Dictionary = board[chosen]
	var sold: Dictionary = office.buy_at_machine(ticket, String(entry["name"])) if kind == "machine" \
		else office.buy_at_window(ticket, String(entry["name"]))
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
