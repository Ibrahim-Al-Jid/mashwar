extends SceneTree
## The city's sound: a bed per district that comes up when the district changes, a crowd and traffic
## that follow the hour, the shopfront you are near only while it is open, the five calls once a day
## each, a pass-by from where a vehicle is, and the setting that turns all of it off.
## The calls have no recording yet, so they are counted and silent - that is checked, not hidden.
##   godot --headless --path . --script res://tests/ambience_test.gd

var _checks := 0
var _failures := 0
var _ran := false
var _ambience: Ambience
var _life: FakeLife
var _target: Node3D


class FakeClock:
	var minutes := 480.0
	var day := 0


class FakeHours:
	func is_open(shop_type: String, at_minutes: float, _all_night: bool = false) -> bool:
		match shop_type:
			"bakery":
				return at_minutes >= 300.0 and at_minutes < 1260.0
			"cafe":
				return at_minutes >= 420.0 or at_minutes < 120.0
			_:
				return false


class FakeLife:
	var clock := FakeClock.new()
	var hours := FakeHours.new()
	var graph: Dictionary = {"nodes": []}
	var types: Dictionary = {}

	func shop_type_of(node_id: int) -> String:
		return String(types.get(node_id, "shopfront"))


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== ambience test")
	AudioDirector.ensure()
	_life = FakeLife.new()
	_target = Node3D.new()
	root.add_child(_target)
	_ambience = Ambience.new()
	root.add_child(_ambience)
	_ambience.load_table()
	var downtown: Dictionary = WorldLayout.shared().district("downtown")
	var centre: Vector2 = downtown["centre"]
	_target.position = Vector3(centre.x, 0.0, centre.y)
	# A cafe five metres away, and a bakery forty metres away, both on the graph.
	_life.graph["nodes"] = [
		{"id": 0, "kind": 0, "pos": centre + Vector2(5.0, 0.0)},
		{"id": 1, "kind": 0, "pos": centre + Vector2(0.0, 40.0)},
	]
	_life.types = {0: "cafe", 1: "bakery"}


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run()
	return false


func _settle(seconds: float) -> void:
	var step := 0.25
	var steps := int(seconds / step)
	for i in steps:
		_ambience._process(step)


func _run() -> void:
	check(_ambience.table.get("districts", {}).size() == 7, "the table carries seven districts")
	check(_ambience.table.get("hours", []).size() == 24, "and an hour for each of the twenty-four")
	check(_ambience.calls.size() == 5, "the five calls are read from data/time/calls.json")

	# Nothing to listen from, nothing heard.
	check(not _ambience.is_bed_playing(), "a city with no life and no target is silent")

	_ambience.setup(_life, _target)
	for name in ["Bed", "Crowd", "Traffic", "Shopfront"]:
		var player := _ambience.get_node_or_null(name) as AudioStreamPlayer
		check(player != null and player.bus == AudioDirector.AMBIENCE, "%s plays on the %s bus" % [name, AudioDirector.AMBIENCE if player != null else "missing"])
	check(_ambience._passes.size() == 3, "three voices for traffic that passes")
	check(_ambience.get_node_or_null("Call") is AudioStreamPlayer3D, "the call is positional, from the mosque")

	# The district bed comes up, and it is the district the vehicle is standing in.
	_life.clock.minutes = 720.0
	_settle(6.0)
	check(_ambience.current_district() == "downtown", "the bed follows the district: %s" % _ambience.current_district())
	check(_ambience.is_bed_playing(), "and the bed is playing")
	var downtown_db := float(_ambience.table["districts"]["downtown"]["bed_db"])
	check(absf(_ambience.bed_db() - downtown_db) < 0.5, "at %.1f dB, its own row's level %.1f" % [_ambience.bed_db(), downtown_db])

	# The hour: quiet at three in the morning, loud at six in the evening.
	_life.clock.minutes = 180.0
	_settle(3.0)
	var quiet := _ambience.crowd_db()
	_life.clock.minutes = 1080.0
	_settle(3.0)
	var loud := _ambience.crowd_db()
	check(loud > quiet + 6.0, "six in the evening is louder than three in the morning: %.1f dB against %.1f" % [loud, quiet])

	# The shopfront: heard only while it is open. The cafe is open at ten and shut at five.
	_life.clock.minutes = 600.0
	_ambience._scanned_at = Vector2(INF, INF)
	_settle(1.0)
	check(_ambience.shopfront_type() == "cafe", "at ten in the morning the nearest open shop is a %s" % _ambience.shopfront_type())
	_life.clock.minutes = 300.0
	_ambience._scanned_at = Vector2(INF, INF)
	_settle(1.0)
	check(_ambience.shopfront_type() == "bakery", "at five it is the bakery, which opens at five: %s" % _ambience.shopfront_type())
	_settle(6.0)
	check(_ambience.shop_db() > -30.0, "and it comes up to %.1f dB" % _ambience.shop_db())

	# The calls: once a day each, counted, and silent until the pack brings a recording. The day is
	# started clean, because the settles above already walked the clock past three of them.
	_ambience._fired.clear()
	_ambience.calls_silent = 0
	_ambience.last_call = ""
	_life.clock.day = 0
	_life.clock.minutes = 300.0
	_settle(1.0)
	check(_ambience.calls_silent == 0, "before five there has been no call")
	_life.clock.minutes = 315.0
	_settle(1.0)
	check(_ambience.last_call == "fajr", "the dawn call is the first: %s" % _ambience.last_call)
	check(_ambience.calls_silent == 1, "and it is counted silent, because there is no recording: %d" % _ambience.calls_silent)
	_settle(1.0)
	check(_ambience.calls_silent == 1, "a call does not fire twice in one day")
	_life.clock.minutes = 1140.0
	_settle(1.0)
	check(_ambience.calls_silent == 4, "by seven in the evening four calls have come and gone: %d" % _ambience.calls_silent)
	_life.clock.day = 1
	_life.clock.minutes = 315.0
	_settle(1.0)
	check(_ambience.calls_silent == 5, "and the next day's dawn call fires again: %d" % _ambience.calls_silent)

	# A vehicle passing close by is heard from where it is.
	var before := _ambience.passes
	check(_ambience.pass_at(Vector2(10.0, 20.0), 1.0), "a pass-by can be played")
	check(_ambience.passes == before + 1, "and is counted")
	var pass_player := _ambience._passes[(_ambience._next_pass + 2) % 3]
	check(absf(pass_player.global_position.x - 10.0) < 0.01, "at the position it was given: %.1f" % pass_player.global_position.x)

	# The setting turns the city off, and everything stops.
	_ambience.set_enabled(false)
	check(not _ambience.is_bed_playing(), "turned off, the bed stops")
	_settle(2.0)
	check(not _ambience.is_bed_playing(), "and does not come back on its own")
	check(not _ambience.pass_at(Vector2.ZERO, 1.0), "nor does a pass-by play")
	_ambience.set_enabled(true)
	_settle(3.0)
	check(_ambience.is_bed_playing(), "turned on again, the city comes back")

	# Moving to another district changes the bed, and it comes up from nothing rather than cutting.
	var shubra: Dictionary = WorldLayout.shared().district("shubra")
	var shubra_centre: Vector2 = shubra["centre"]
	var was := _ambience.bed_db()
	_target.position = Vector3(shubra_centre.x, 0.0, shubra_centre.y)
	_ambience._process(0.25)
	check(_ambience.current_district() == "shubra", "the bed follows the vehicle into %s" % _ambience.current_district())
	check(_ambience.bed_db() < was, "and starts quiet, at %.1f dB, so it fades up" % _ambience.bed_db())
	_settle(6.0)
	var shubra_db := float(_ambience.table["districts"]["shubra"]["bed_db"])
	check(absf(_ambience.bed_db() - shubra_db) < 0.5, "then settles at shubra's own %.1f dB" % _ambience.bed_db())

	print("== ambience test: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)
