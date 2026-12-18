extends SceneTree
## The machines, the window and the gate line as the passenger meets them: a destination picked, the
## published fare charged, a ticket in hand, a gate that opens on it and refuses without it, and an
## exit gate that names the excess instead of taking money.
##   godot --headless --path . --script res://tests/ticket_office_test.gd

const Office = preload("res://scripts/metro/ticket_office.gd")
const LINE := "line1"
const HERE := "Ain Shams"

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== ticket office test")
	var line := MetroAlignment.line(LINE)
	var names: Array = []
	for station in (line.get("stations", []) as Array):
		names.append(String((station as Dictionary)["name"]))
	check(names.size() >= 30, "Line 1 carries its stations in order (%d)" % names.size())
	var office = Office.new()
	check(office.setup(HERE, LINE, names), "the office stands at %s on Line 1" % HERE)

	var board := office.destinations()
	check(board.size() == names.size() - 1, "the board lists every other station on the line (%d)" % board.size())
	var nearest := {}
	var farthest := {}
	for entry_value in board:
		var entry: Dictionary = entry_value
		if nearest.is_empty() or int(entry["stations"]) < int(nearest["stations"]):
			nearest = entry
		if farthest.is_empty() or int(entry["stations"]) > int(farthest["stations"]):
			farthest = entry
	check(int(nearest["stations"]) == 1, "the next station is one stop away (%s)" % String(nearest["name"]))
	check(absf(float(nearest["fare"]) - 10.0) < 0.01, "one stop costs the 10 EGP band")
	check(absf(float(farthest["fare"]) - 20.0) < 0.01,
		"the far end costs the 20 EGP band (%d stations, %.0f EGP)" % [int(farthest["stations"]), float(farthest["fare"])])
	var bands := {}
	for entry_value in board:
		bands[float((entry_value as Dictionary)["fare"])] = true
	check(bands.size() >= 3, "the board spans the published bands (%d of them)" % bands.size())

	var machine_ticket := MetroTicket.new()
	var bought := office.buy_at_machine(machine_ticket, String(farthest["name"]))
	check(bool(bought["ok"]), "the machine sells a ticket to %s" % String(farthest["name"]))
	check(absf(float(bought["charged"]) - float(farthest["fare"])) < 0.01, "and charges exactly the board price")
	var again := office.buy_at_machine(machine_ticket, String(nearest["name"]))
	check(not bool(again["ok"]), "a second ticket is refused while one is in hand")
	var nonsense := office.buy_at_machine(MetroTicket.new(), "Nowhere At All")
	check(not bool(nonsense["ok"]), "and a station that is not on the line is refused")

	var gate := office.gate_in(machine_ticket, int(farthest["stations"]))
	check(bool(gate["open"]), "the entry gate opens on the ticket")
	var empty_gate := office.gate_in(MetroTicket.new())
	check(not bool(empty_gate["open"]), "and refuses a passenger with no ticket")
	check(String(empty_gate["reason"]) != "", "with a sentence: %s" % String(empty_gate["reason"]))

	var short_ticket := MetroTicket.new()
	office.buy_at_machine(short_ticket, String(nearest["name"]))
	var short_gate := office.gate_in(short_ticket, int(farthest["stations"]))
	check(not bool(short_gate["open"]), "a ticket for one stop does not open the gate for the far end")

	var shut = Office.new()
	shut.setup(HERE, LINE, names, false)
	var closed := shut.buy_at_window(MetroTicket.new(), String(nearest["name"]))
	check(not bool(closed["ok"]), "a window with no clerk sells nothing")
	var open_window := office.buy_at_window(MetroTicket.new(), String(nearest["name"]))
	check(bool(open_window["ok"]), "and a staffed window sells the same ticket as the machine")

	var rider := MetroTicket.new()
	office.buy_at_machine(rider, String(farthest["name"]))
	office.gate_in(rider, int(farthest["stations"]))
	var out := office.gate_out(rider, int(farthest["stations"]))
	check(bool(out["open"]) and bool(out["journey_done"]), "the exit gate takes the ticket at the end of the journey")
	var over := MetroTicket.new()
	office.buy_at_machine(over, String(nearest["name"]))
	office.gate_in(over, 1)
	var beyond := office.gate_out(over, 5)
	check(not bool(beyond["open"]), "a passenger who rode past the cover is held at the exit")
	check(int(beyond["excess"]) == 4, "and the gate names the %d stations of excess" % int(beyond["excess"]))
	print("== ticket office test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
