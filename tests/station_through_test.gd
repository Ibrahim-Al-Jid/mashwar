extends SceneTree
## The way through a station, walked: in from the street, a ticket bought at a machine, a gate that
## opens on it, the stair down, the platform, and the same way back out. Every leg is the walker's
## own feet on the station's own colliders, so a leg that stops working fails here rather than
## turning up in a frame.
##   godot --headless --path . --script res://tests/station_through_test.gd

const DISTRICT := "ain_shams"
const SEED := 555000111
const FROM := "Ain Shams"

var _failures := 0
var _walker: Walker


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


## Walk towards a point on the floor until the body is there, or until the budget runs out. The
## body is the test's: no shortcut places it at the destination.
func _walk_towards(target: Vector2, frames: int, stop_m: float = 1.4) -> bool:
	var reached := false
	for i in frames:
		var here := Vector2(_walker.global_position.x, _walker.global_position.z)
		var to := target - here
		if to.length() <= stop_m:
			reached = true
			break
		_walker.reference_yaw = atan2(to.x, to.y)
		_walker.move_input = Vector2(0.0, -1.0)
		await physics_frame
	_walker.move_input = Vector2.ZERO
	for i in 3:
		await physics_frame
	if not reached:
		print("      stopped at %.2f %.2f %.2f, %.1f m short of %.1f %.1f, floor %s" % [
			_walker.global_position.x, _walker.global_position.y, _walker.global_position.z,
			Vector2(_walker.global_position.x, _walker.global_position.z).distance_to(target),
			target.x, target.y, str(_walker.is_on_floor())])
	return reached


func _initialize() -> void:
	print("== station through test")
	var city := CityGenerator.generate(DistrictSpec.load_id(DISTRICT), SEED)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var report := {}
	for r in view.station_reports:
		if String((r as Dictionary).get("name", "")) == FROM:
			report = r
	check(not report.is_empty(), "the city carries %s" % FROM)
	if report.is_empty():
		print("== station through test: %d failures" % _failures)
		quit(1)
		return

	var access = preload("res://scripts/metro/station_access.gd").new()
	access.setup(view.station_reports, view.ticket_offices)

	_walker = Walker.new()
	root.add_child(_walker)
	_walker.setup(null, [])
	_walker.state = Walker.State.ON_FOOT

	var door: Vector2 = report.get("door", Vector2.ZERO)
	var gap: Vector3 = report.get("gate_gap", Vector3.ZERO)
	var outward := (door - Vector2(gap.x, gap.z)).normalized()
	# He starts on the pavement outside the entrance, facing it.
	_walker.global_position = Vector3(door.x + outward.x * 4.0, 0.6, door.y + outward.y * 4.0)
	_walker._apply_mode()
	for i in 6:
		await physics_frame
	var started := _walker.global_position
	check(started.y < 1.6, "he starts on the street outside the entrance (y %.2f)" % started.y)

	# Leg one: in through the door.
	# In means inside: standing at the door on the pavement is not through it.
	var concourse_y: float = float((report.get("gate_gap", Vector3.ZERO) as Vector3).y)
	var entered := await _walk_towards(door, 420, 1.2)
	for i in 120:
		if _walker.global_position.y > concourse_y - 0.15:
			break
		_walker.move_input = Vector2(0.0, -1.0)
		await physics_frame
	_walker.move_input = Vector2.ZERO
	for i in 3:
		await physics_frame
	check(entered and _walker.global_position.y > concourse_y - 0.15,
		"he walks in through the street entrance and stands on the concourse (y %.2f)" % _walker.global_position.y)

	# Leg two: a ticket from a machine. The machine is the published fitting, not a guess.
	var machine := {}
	for fitting_value in (report.get("fittings", []) as Array):
		if String((fitting_value as Dictionary).get("kind", "")) == "machine":
			machine = fitting_value
			break
	check(not machine.is_empty(), "the station publishes a ticket machine to buy from")
	var stand: Vector2 = machine.get("stand_m", Vector2.ZERO)
	var at_machine := await _walk_towards(stand, 600, 1.6)
	check(at_machine, "he walks to the machine he buys from")
	var opened: Dictionary = access.press(_walker.global_position)
	check(String(opened.get("action", "")) == "board", "the machine opens its board (%s)" % String(opened.get("action", "")))
	# Six stops is the band the fares test knows; step the board to the sixth destination.
	var board: Array = opened.get("board", [])
	var chosen := 0
	for i in board.size():
		if int((board[i] as Dictionary)["stations"]) == 6:
			chosen = i
	for i in chosen:
		access.press(_walker.global_position)
	var sold: Dictionary = access.sell(_walker.global_position)
	check(String(sold.get("action", "")) == "sold", "and sells a ticket (%s)" % String(sold.get("sentence", "")))
	check(access.ticket != null and access.ticket.held(), "he is holding it")

	# Leg three: the gate line. The ticket opens it, and the gap is the way past it.
	# The gap is 0.6 m of open floor between two gates, so he walks onto its centre rather than
	# somewhere within reach of it: a body half a metre off the gap is a body behind a gate.
	var at_gap := await _walk_towards(Vector2(gap.x, gap.z), 600, 0.5)
	check(at_gap, "he walks to the gate line")
	var through: Dictionary = access.press(_walker.global_position)
	check(String(through.get("action", "")) == "enter", "the gate opens on the ticket in his hand (%s)" % String(through.get("action", "")))
	var past := await _walk_towards(Vector2(gap.x, gap.z) - outward * 2.5, 400, 1.0)
	check(past, "and he walks through the gap in the line")
	check(Vector2(_walker.global_position.x, _walker.global_position.z).distance_to(Vector2(gap.x, gap.z)) > 1.0,
		"standing past the gates, not against them")

	# Leg four: down to the platform, on the station's own stair.
	var flight: Dictionary = report.get("flight_platform", {})
	var bottom: Vector3 = flight.get("bottom", (report.get("platforms", [Vector3.ZERO]) as Array)[0])
	var platform: Vector3 = (report.get("platforms", [Vector3.ZERO]) as Array)[0]
	# Down the station's own flight: to its mouth first, because the well is cut where the stair is
	# and a straight line from the gate line runs into the well's edge.
	var mouth: Vector3 = flight.get("mouth", bottom)
	var at_mouth := await _walk_towards(Vector2(mouth.x, mouth.z), 700, 1.0)
	check(at_mouth, "he walks to the head of the stair")
	var at_platform := await _walk_towards(Vector2(bottom.x, bottom.z), 700, 1.4)
	check(at_platform, "he walks to the foot of the stair")
	check(absf(_walker.global_position.y - platform.y) < 0.6,
		"and stands on the platform at %.2f m, against the platform's %.2f" % [_walker.global_position.y, platform.y])

	# Leg five: back out the way he came, with the same ticket.
	var back_to_mouth := await _walk_towards(Vector2(mouth.x, mouth.z), 900, 1.2)
	check(back_to_mouth, "he walks back to the head of the stair")
	# The way back is the way in, reversed: he stands in front of the gap before he walks at it,
	# because a line of gates is a wall everywhere but its gap.
	var at_gap_again := await _walk_towards(Vector2(gap.x, gap.z) - outward * 1.2, 900, 0.7)
	check(at_gap_again, "he walks to the gap in the line from the hall side")
	var back_to_gap := await _walk_towards(Vector2(gap.x, gap.z), 400, 0.5)
	check(back_to_gap, "he walks back up to the gate line")
	var leaving: Dictionary = access.press(_walker.global_position)
	check(String(leaving.get("action", "")) == "exit", "the exit gate takes the ticket (%s)" % String(leaving.get("action", "")))
	var outside := await _walk_towards(Vector2(door.x + outward.x * 2.5, door.y + outward.y * 2.5), 900, 2.0)
	check(outside, "and he walks out through the street entrance")
	check(_walker.global_position.y < 1.2, "standing on the street again (y %.2f)" % _walker.global_position.y)

	print("== station through test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
