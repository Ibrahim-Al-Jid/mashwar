extends SceneTree
## Standing at the furniture and pressing it: the board opens at a machine, a press on a destination
## sells the ticket, the gate opens on it, and a press at the gate with no ticket refuses with the
## sentence the passenger reads there.
##   godot --headless --path . --script res://tests/station_access_test.gd

const DISTRICT := "ain_shams"
const SEED := 555000111
const FROM := "Ain Shams"
const Access = preload("res://scripts/metro/station_access.gd")

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== station access test")
	var city := CityGenerator.generate(DistrictSpec.load_id(DISTRICT), SEED)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	check(view.ticket_offices.has(FROM), "the city carries an office at %s" % FROM)
	var access = Access.new()
	access.setup(view.station_reports, view.ticket_offices)
	check(access.stations.size() > 0, "and the access layer knows %d stations" % access.stations.size())
	var machine := Vector3.ZERO
	var gate := Vector3.ZERO
	var nowhere := Vector3(1.0e6, 0.0, 1.0e6)
	for station_value in access.stations:
		if String((station_value as Dictionary)["name"]) == FROM:
			machine = (station_value as Dictionary)["machine"]
			gate = (station_value as Dictionary)["gate"]
	check(machine != Vector3.ZERO, "the machine has a place in the world to stand at")
	check(access.nearest(nowhere).is_empty(), "standing nowhere near the station finds nothing to press")
	var near_machine := access.nearest(machine + Vector3(0.4, 0.0, 0.0))
	check(String(near_machine.get("kind", "")) == "machine", "standing at the machine finds the machine")
	check(String(near_machine.get("station", "")) == FROM, "at %s" % FROM)

	var opened := access.press(machine + Vector3(0.4, 0.0, 0.0))
	check(String(opened["action"]) == "board", "the first press opens the board")
	check((opened["board"] as Array).size() > 0, "and the board lists %d destinations" % (opened["board"] as Array).size())
	check(String(opened["sentence"]) != "", "with a sentence: %s" % String(opened["sentence"]))
	var moved := access.press(machine + Vector3(0.4, 0.0, 0.0))
	check(String(moved["action"]) == "choose", "the next press steps down the board")
	check(int(moved["chosen"]) == 1, "to the second destination")
	var line := String(moved["sentence"])
	check(line.contains("2") and line.contains(str((opened["board"] as Array).size())),
		"and reads it out with its place on the list: %s" % line)
	var stepped := 0
	for i in 40:
		var again := access.press(machine + Vector3(0.4, 0.0, 0.0))
		if String(again["action"]) == "choose":
			stepped += 1
	check(stepped == 40, "the board keeps stepping through all %d destinations" % (opened["board"] as Array).size())
	check(access.chosen == 41 % (opened["board"] as Array).size(), "and wraps round the end of the list")
	var sold := access.sell(machine + Vector3(0.4, 0.0, 0.0))
	check(String(sold["action"]) == "sold", "a hold on the same control sells the destination under the cursor")
	check(access.ticket != null and access.ticket.held(), "the passenger is holding a ticket")
	check(String(sold["sentence"]) != "", "with a sentence: %s" % String(sold["sentence"]))

	var through := access.press(gate + Vector3(0.5, 0.0, 0.0))
	check(String(through["action"]) == "enter", "the gate opens on the ticket in hand")
	check(String(through["sentence"]) != "", "with a sentence: %s" % String(through["sentence"]))
	var out := access.press(gate + Vector3(0.5, 0.0, 0.0))
	check(String(out["action"]) == "exit", "and takes it again at the end of the journey")

	var bare = Access.new()
	bare.setup(view.station_reports, view.ticket_offices)
	var refused := bare.press(gate + Vector3(0.5, 0.0, 0.0))
	check(String(refused["action"]) == "refused", "a passenger with no ticket is refused at the gate")
	check(String(refused["sentence"]) == MetroTicket.no_ticket(), "with the sentence the gate shows")
	print("== station access test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
