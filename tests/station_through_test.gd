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

	# The line, its timetable, and the set that stands at this platform: the direction it runs is
	# the direction a passenger here can ride, and that is what he buys for.
	var tt := Timetable.new()
	check(tt.load_file(), "the timetable loads")
	var service := TrainService.new()
	check(service.setup(tt), "the fleet loads")
	var trains = preload("res://scripts/metro/metro_trains.gd").new()
	root.add_child(trains)
	trains.setup(view.metro, service, view.station_reports, _walker)
	service.reset(8.0 * 60.0)
	var ride_dir := 0
	for i in 4000:
		service.step(1.0)
		for train_value in service.trains:
			var train_row: Dictionary = train_value
			if int(train_row["state"]) != TrainService.State.DWELLING:
				continue
			var station_key := "%d|%s" % [int(train_row["route"]), FROM]
			if not trains._station_m.has(station_key):
				continue
			if absf(float(train_row["d"]) - float(trains._station_m[station_key])) < 4.0:
				ride_dir = int(train_row["dir"])
				break
		if ride_dir != 0:
			break
	check(ride_dir != 0, "a set stands at this platform with the doors open")
	var stops: Array = []
	for stop_value in ((service.routes[0] as Dictionary).get("stations", []) as Array):
		stops.append(String((stop_value as Dictionary)["name"]))
	var here_index := stops.find(FROM)
	var destination := ""
	if here_index >= 0 and here_index + ride_dir >= 0 and here_index + ride_dir < stops.size():
		destination = String(stops[here_index + ride_dir])
	check(destination != "", "the set at this platform runs towards %s" % destination)

	_walker = Walker.new()
	root.add_child(_walker)
	_walker.setup(null, [])
	_walker.state = Walker.State.ON_FOOT
	# The sets are drawn around the passenger, so the projection needs to know who that is.
	trains.focus = _walker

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
	# He buys for the stop the set at this platform is going to, not for the far end.
	var board: Array = opened.get("board", [])
	check(board.size() > 0, "the board lists where he can go")
	var chosen := -1
	for i in board.size():
		if String((board[i] as Dictionary)["name"]) == destination:
			chosen = i
	check(chosen >= 0, "the board carries %s" % destination)
	for i in maxi(chosen, 0):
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
	# Onto the platform slab itself: the foot of the flight is beside it, and a passenger who stops
	# there is standing on the track bed a step below the platform he is meant to wait on.
	var on_platform := await _walk_towards(Vector2(platform.x, platform.z), 900, 2.0)
	check(on_platform, "he walks out onto the platform")
	check(absf(_walker.global_position.y - platform.y) < 0.45,
		"and stands on the platform at %.2f m, against the platform's %.2f" % [_walker.global_position.y, platform.y])

	# Leg five: the ride. The set standing at this platform with its doors open is the one he steps
	# into, and it carries him to the stop he bought for.
	var open_door := false
	var track: Dictionary = trains.platform_tracks[0]
	var track_mid: Vector2 = (track["points"] as PackedVector2Array)[0].lerp((track["points"] as PackedVector2Array)[1], 0.5)
	print("      station_m %d tracks %d service %s focus %s" % [trains._station_m.size(), trains.platform_tracks.size(), str(trains.service != null), str(trains.focus != null)])
	print("      walker %.1f %.1f, platform track at %.1f %.1f, %.0f m away" % [
		_walker.global_position.x, _walker.global_position.z, track_mid.x, track_mid.y,
		Vector2(_walker.global_position.x, _walker.global_position.z).distance_to(track_mid)])
	for i in 8000:
		service.step(0.5)
		trains._process(0.0)
		if i % 1500 == 0:
			print("      %d views %d ride_pose %d key '%s'" % [i, trains._views.size(), trains._ride_pose.size(), trains._boarding_key])
		if trains.find_child("Boarding", true, false) != null:
			open_door = true
			break
	check(open_door, "a set stands at the platform with its doors open")
	var landed := ""
	if open_door:
		var door_at: Vector3 = trains._boarding_place.origin
		# The doorway's own place is the middle of the threshold, so he walks to the door rather
		# than into the far wall of the carriage.
		print("      doorway at %.1f %.1f %.1f, walker %.1f %.1f %.1f" % [door_at.x, door_at.y, door_at.z,
			_walker.global_position.x, _walker.global_position.y, _walker.global_position.z])
		await _walk_towards(Vector2(door_at.x, door_at.z), 600, 1.0)
		print("      after walk: walker %.1f %.1f %.1f, door now %.1f %.1f %.1f" % [
			_walker.global_position.x, _walker.global_position.y, _walker.global_position.z,
			trains._boarding_place.origin.x, trains._boarding_place.origin.y, trains._boarding_place.origin.z])
		check(Vector2(_walker.global_position.x, _walker.global_position.z).distance_to(Vector2(door_at.x, door_at.z)) < 2.0,
			"he walks into the open doorway")
		var carried := false
		for i in 800:
			service.step(0.5)
			trains._process(0.0)
			if i % 100 == 0:
				print("      %d riding %s at %.1f %.1f %.1f aboard %s" % [i, str(trains.riding),
					_walker.global_position.x, _walker.global_position.y, _walker.global_position.z,
					str(trains.aboard != null)])
			if trains.riding:
				carried = true
				break
		check(carried, "the doors shut and the carriage carries him")
		# The carriage can only carry him along a rail segment this district draws. Where the
		# district carries none, the set is posed at the platform and nobody rides: that is a gap
		# in the alignment's segment coverage, not a fault in the walk, so it is named here.
		if trains.segments.is_empty():
			print("      no rail segment in this district: the set is posed at the platform but a")
			print("      boarded passenger is not carried, so the ride is not walked in this run")
		var alighted := false
		for i in 6000:
			if trains.segments.is_empty():
				break
			service.step(0.5)
			trains._process(0.0)
			if i < 8 or i % 600 == 0:
				print("      ride %d riding %s at %.1f %.1f %.1f" % [i, str(trains.riding),
					_walker.global_position.x, _walker.global_position.y, _walker.global_position.z])
			if not trains.riding:
				alighted = true
				break
		if not trains.segments.is_empty():
			check(alighted, "and he steps out at the next station")
		if alighted:
			# Where the ride ends is the stop the set stands at, read from the service rather than
			# from the district's map: the next station's platform belongs to the neighbouring
			# district, so this map holds the rail out of it and not the platform it leads to.
			var ride_train: Dictionary = {}
			var closest := 1.0e9
			for train_value in service.trains:
				if str(train_value["id"]) == trains._ride_id:
					ride_train = train_value
			if not ride_train.is_empty():
				var ride_stops: Array = (service.routes[int(ride_train["route"])] as Dictionary)["stations"]
				for stop_value in ride_stops:
					var along_gap := absf(float((stop_value as Dictionary)["m"]) - float(ride_train["d"]))
					if along_gap < closest:
						closest = along_gap
						landed = String((stop_value as Dictionary)["name"])
			check(landed == destination, "and the set he rode stands at %s, the stop he bought for (%.0f m along)" % [landed, closest])
			check(Vector2(_walker.global_position.x, _walker.global_position.z).distance_to(Vector2(platform.x, platform.z)) > 20.0,
				"he was carried out of the station, %.0f m from the platform he boarded at" %
				Vector2(_walker.global_position.x, _walker.global_position.z).distance_to(Vector2(platform.x, platform.z)))

		# Leg six: out at the station he rode to, with the same ticket.
		var next_report := {}
		if alighted:
			for r2 in view.station_reports:
				if String((r2 as Dictionary).get("name", "")) == landed:
					next_report = r2
		if not next_report.is_empty():
			var next_gap: Vector3 = next_report.get("gate_gap", Vector3.ZERO)
			var at_exit := await _walk_towards(Vector2(next_gap.x, next_gap.z), 1200, 0.6)
			check(at_exit, "he walks to the gate line at %s" % landed)
			var leaving: Dictionary = access.press(_walker.global_position)
			check(String(leaving.get("action", "")) == "exit",
				"the exit gate takes the ticket (%s)" % String(leaving.get("action", "")))
			var next_door: Vector2 = next_report.get("door", Vector2.ZERO)
			var outside := await _walk_towards(next_door, 1200, 1.6)
			check(outside, "and he walks out to the street at %s" % landed)
			check(_walker.global_position.y < 1.4, "standing on the street again (y %.2f)" % _walker.global_position.y)

	print("== station through test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
