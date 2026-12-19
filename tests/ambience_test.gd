extends SceneTree
## The city's sound: a bed per district that comes up when the district changes, a crowd and traffic
## that follow the hour, the shopfront you are near only while it is open, the five calls once a day
## each, a pass-by from where a vehicle is, and the setting that turns all of it off.
## The calls have their recording in the tree, so a call plays when the clock reaches it and there is a
## mosque to call from: both are checked, and a call with no mosque is still counted rather than
## hidden.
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
			"grocery":
				return at_minutes >= 420.0 and at_minutes < 1380.0
			"atm":
				return true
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
	# The game opens in Arabic; this file checks the English words, so it asks for them.
	Locale.shared().set_language("en")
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
	# A cafe five metres away, a bakery forty metres away and a mosque sixty metres away, all on the
	# graph. The mosque is outside the shopfront scan, so it is a place to call from and not a shop.
	_life.graph["nodes"] = [
		{"id": 0, "kind": 0, "pos": centre + Vector2(5.0, 0.0)},
		{"id": 1, "kind": 0, "pos": centre + Vector2(0.0, 40.0)},
		{"id": 2, "kind": 2, "pos": centre + Vector2(60.0, 0.0)},
	]
	_life.types = {0: "cafe", 1: "bakery", 2: "mosque"}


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

	# A trade the table never used to name is heard, not skipped: the shopfront rows cover every
	# trade the street paints, and the scan plays one instead of walking past it in silence.
	var here := Vector2(_target.position.x, _target.position.z)
	_life.graph["nodes"] = [{"id": 0, "kind": 0, "pos": here + Vector2(6.0, 0.0)}]
	_life.types = {0: "grocery"}
	_life.clock.minutes = 600.0
	_ambience._scanned_at = Vector2(INF, INF)
	_settle(8.0)
	check(_ambience.shopfront_type() == "grocery", "a grocery is heard, not skipped: %s" % _ambience.shopfront_type())
	check(absf(_ambience.shop_db() - float(_ambience.table["shopfronts"]["grocery"]["db"])) < 0.5, "at its own row's level %.1f dB" % _ambience.shop_db())
	# A kind the table does not name plays the unlisted row and is named in the list.
	_life.types = {0: "atm"}
	_ambience._scanned_at = Vector2(INF, INF)
	_settle(8.0)
	check(_ambience.shopfront_type() == "atm", "a kind the table does not name is still heard: %s" % _ambience.shopfront_type())
	check("atm" in _ambience.unlisted_shopfronts, "and named in unlisted_shopfronts (%s)" % str(_ambience.unlisted_shopfronts))
	check(absf(_ambience.shop_db() - float(_ambience.table["shopfront_unlisted"]["db"])) < 0.5, "at the unlisted row's level %.1f dB" % _ambience.shop_db())
	# Every trade the street paints has a row, and every row names a family the pack records.
	var painted: Array = []
	var names_file := FileAccess.open("res://data/shop_names.json", FileAccess.READ)
	if names_file != null:
		var names: Variant = JSON.parse_string(names_file.get_as_text())
		if typeof(names) == TYPE_DICTIONARY:
			painted = (names as Dictionary).get("trades", [])
	var no_row: Array = []
	var no_family: Array = []
	for trade in painted:
		if not _ambience.table.get("shopfronts", {}).has(String(trade)):
			no_row.append(trade)
		elif not _ambience.table.get("shopfront_families", []).has(_ambience.shopfront_family(String(trade))):
			no_family.append(trade)
	check(painted.size() == 23, "the street paints twenty-three trades (%d)" % painted.size())
	check(no_row.is_empty(), "and every one has a shopfront row: %s" % ("none missing" if no_row.is_empty() else str(no_row)))
	check(no_family.is_empty(), "and names a family a pack can record: %s" % ("all five" if no_family.is_empty() else str(no_family)))
	# A district with no authored row gets one from its own profile, so the station districts lane A
	# is publishing sound like themselves instead of all sharing one row. A synthetic profile is
	# written where a district file would go, because every district in the tree today is authored.
	var probe := Ambience.new()
	root.add_child(probe)
	probe.load_table()
	probe.district_dir = "user://districts/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://districts"))
	var made := FileAccess.open("user://districts/helwan.json", FileAccess.WRITE)
	if made != null:
		made.store_string(JSON.stringify({"id": "helwan", "density": 0.95, "building_height_m": [12, 30]}))
		made.close()
	var derived := probe.district_row("helwan")
	check(not derived.is_empty(), "a district with a profile and no authored row gets a row of its own")
	check(float(derived.get("bed_hz", 0.0)) >= 52.0 and float(derived.get("bed_hz", 0.0)) <= 108.0, "with a bed in the table's own range (%.1f Hz)" % float(derived.get("bed_hz", 0.0)))
	check(float(derived.get("bed_db", 0.0)) >= -24.0 and float(derived.get("bed_db", 0.0)) <= -17.0, "and a level in range (%.1f dB)" % float(derived.get("bed_db", 0.0)))
	check("helwan" in probe.derived_districts, "and it is named in derived_districts (%s)" % str(probe.derived_districts))
	var quiet_profile := FileAccess.open("user://districts/edge.json", FileAccess.WRITE)
	if quiet_profile != null:
		quiet_profile.store_string(JSON.stringify({"id": "edge", "density": 0.1, "building_height_m": [4, 8]}))
		quiet_profile.close()
	var edge := probe.district_row("edge")
	check(float(edge.get("bed_hz", 0.0)) > float(derived.get("bed_hz", 0.0)), "a sparse low district sits higher than a dense tall one (%.1f against %.1f Hz)" % [float(edge.get("bed_hz", 0.0)), float(derived.get("bed_hz", 0.0))])
	check(float(edge.get("bed_db", 0.0)) < float(derived.get("bed_db", 0.0)), "and quieter (%.1f against %.1f dB)" % [float(edge.get("bed_db", 0.0)), float(derived.get("bed_db", 0.0))])
	check(probe.district_row("nowhere_at_all").get("bed_hz", null) == probe.table["unlisted"]["bed_hz"], "a district with nothing at all still plays the unlisted row")
	# Every profile in the tree derives a row, and the authored rows still win where they exist.
	var derived_hz := {}
	var authored_kept := true
	for district in _ambience.table.get("districts", {}):
		var row := _ambience.district_row(str(district))
		authored_kept = authored_kept and row == _ambience.table["districts"][district]
	# The directory also holds its own README, which is not a district.
	var profiles: Array = []
	for file_path in DirAccess.get_files_at("res://data/districts"):
		if str(file_path).get_extension().to_lower() == "json":
			profiles.append(file_path)
	for file_path in profiles:
		var id := str(file_path.get_basename())
		var row: Dictionary = _ambience._derived_row(id)
		check(not row.is_empty(), "the profile for %s derives a row" % id)
		derived_hz[float(row.get("bed_hz", 0.0))] = true
	check(authored_kept, "an authored district keeps the row the mix gives it")
	check(derived_hz.size() >= 4, "and the profiles derive different beds rather than one (%d distinct across %d files)" % [derived_hz.size(), profiles.size()])
	for file_name in ["helwan.json", "edge.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://districts/" + file_name))
	probe.queue_free()

	# Back to the cafe and the bakery for the pack checks below, and a mosque to call from: the calls
	# are heard now that the recording is in the tree, and a call with nowhere to come from is still
	# counted rather than hidden.
	_life.graph["nodes"] = [
		{"id": 0, "kind": 0, "pos": here + Vector2(5.0, 0.0)},
		{"id": 1, "kind": 0, "pos": here + Vector2(0.0, 40.0)},
		{"id": 2, "kind": 2, "pos": here + Vector2(60.0, 0.0)},
	]
	_life.types = {0: "cafe", 1: "bakery", 2: "mosque"}
	_life.clock.minutes = 600.0
	_ambience._scanned_at = Vector2(INF, INF)
	_settle(1.0)

	# The pack: nothing has been recorded yet, so every stream is generated, and the list of what a
	# full pack would need is the asset work made concrete rather than a sentence about it. A file
	# that does arrive replaces the one stream it names and leaves the rest generated, which is
	# checked with a fixture Ogg written where a pack file would go.
	check(_ambience.recorded_streams >= 13, "the pack is in the tree, so the streams come from it (%d from the pack)" % _ambience.recorded_streams)
	check(_ambience.pack_missing.is_empty(), "nothing is missing from the pack, the adhan included (%d missing)" % _ambience.pack_missing.size())
	check(not ("bed_downtown.ogg" in _ambience.pack_missing), "bed_downtown.ogg is supplied")
	check(not ("call.ogg" in _ambience.pack_missing), "and call.ogg is in the tree, one recording standing for all five calls until a call gets its own")
	for district in _ambience.table.get("districts", {}):
		check(_ambience._bed_streams.has(district) and _ambience._bed_streams[district] != null, "every district has a bed to fall back on: %s" % district)
	var bytes := FileAccess.get_file_as_bytes("res://tests/fixtures/audio/silence_ogg.fixture")
	var wrote := 0
	for file_name in ["bed_downtown.ogg", "call.ogg"]:
		var out := FileAccess.open("user://" + file_name, FileAccess.WRITE)
		if out != null:
			out.store_buffer(bytes)
			out.close()
			wrote += 1
	check(wrote == 2 and bytes.size() > 0, "a fixture Ogg can be written where pack files would go (%d bytes each)" % bytes.size())
	var packed := Ambience.new()
	root.add_child(packed)
	packed.pack_dir = "user://"
	packed.setup(_life, _target)
	check(packed.recorded_streams == 1, "one file in the pack replaces one stream (%d from the pack)" % packed.recorded_streams)
	check(packed._bed_streams.get("downtown") is AudioStreamOggVorbis, "downtown plays the recording")
	check(packed._bed_streams.get("shubra") is AudioStreamWAV, "and shubra, with no file of its own, still plays the generated bed")
	check(packed.pack_missing.size() == 13 and "bed_downtown.ogg" not in packed.pack_missing and "call.ogg" not in packed.pack_missing, "and the list of what is still needed drops to %d" % packed.pack_missing.size())

	# With a recording in the pack the call is no longer silent, which is the whole point of it: the
	# same clock and the same mosque, and the sound that was missing plays.
	var mosque_life := FakeLife.new()
	mosque_life.clock = _life.clock
	mosque_life.graph = {"nodes": [{"id": 0, "kind": 0, "pos": Vector2(_target.position.x, _target.position.z) + Vector2(30.0, 0.0)}]}
	mosque_life.types = {0: "mosque"}
	packed.life = mosque_life
	packed._fired.clear()
	_life.clock.day = 9
	_life.clock.minutes = 315.0
	packed._process(0.25)
	check(packed.calls_fired == 1, "with the recording in the pack the dawn call plays (%d played, %d silent)" % [packed.calls_fired, packed.calls_silent])
	check(packed.calls_silent == 0 and packed.calls_no_recording == 0, "and nothing is counted silent: %d for want of a recording, %d for want of a mosque" % [packed.calls_no_recording, packed.calls_no_mosque])
	check(packed.last_call == "fajr", "the call that plays is the one the clock reached: %s" % packed.last_call)
	packed.queue_free()
	for file_name in ["bed_downtown.ogg", "call.ogg"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + file_name))

	# The calls: once a day each, counted, and silent until the pack brings a recording. The day is
	# started clean, because the settles above already walked the clock past three of them.
	_ambience._fired.clear()
	_ambience.calls_fired = 0
	_ambience.calls_silent = 0
	_ambience.calls_no_recording = 0
	_ambience.calls_no_mosque = 0
	_ambience.last_call = ""
	_life.clock.day = 0
	_life.clock.minutes = 300.0
	_settle(1.0)
	check(_ambience.calls_silent == 0, "before five there has been no call")
	_life.clock.minutes = 315.0
	_settle(1.0)
	check(_ambience.last_call == "fajr", "the dawn call is the first: %s" % _ambience.last_call)
	check(_ambience.calls_fired == 1, "and it plays, because the recording is in the tree: %d played" % _ambience.calls_fired)
	check(_ambience.calls_silent == 0 and _ambience.calls_no_recording == 0, "nothing is counted silent: %d for want of a recording, %d for want of a mosque" % [_ambience.calls_no_recording, _ambience.calls_no_mosque])
	_settle(1.0)
	check(_ambience.calls_fired == 1, "a call does not fire twice in one day")
	_life.clock.minutes = 1140.0
	_settle(1.0)
	check(_ambience.calls_fired == 4, "by seven in the evening four calls have come and gone: %d" % _ambience.calls_fired)
	_life.clock.day = 1
	_life.clock.minutes = 315.0
	_settle(1.0)
	print("      day %d at %.0f minutes: %d played, %d silent, %d with no mosque, last %s" % [
		int(_life.clock.day), _life.clock.minutes, _ambience.calls_fired, _ambience.calls_silent,
		_ambience.calls_no_mosque, _ambience.last_call])
	check(_ambience.calls_fired == 5, "and the next day's dawn call fires again: %d" % _ambience.calls_fired)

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

	# A district the table does not name is a district the world built and nobody has authored a row
	# for: it plays the unlisted row, which is the average of the authored ones, rather than whichever
	# district happens to be first in the table, and it is named rather than hidden.
	var unlisted: Dictionary = _ambience.table.get("unlisted", {})
	check(not unlisted.is_empty(), "the table carries a row for the districts it does not name")
	_ambience._switch_district("hadayek_el_zeitoun")
	check(_ambience.current_district() == "hadayek_el_zeitoun", "a station district with no row is the current district: %s" % _ambience.current_district())
	check(_ambience.unlisted_districts.has("hadayek_el_zeitoun"), "and is counted as unlisted rather than hidden")
	check(absf(_ambience._bed_level("hadayek_el_zeitoun") - float(unlisted.get("bed_db", 0.0))) < 0.01, "it plays the unlisted row's %.1f dB" % _ambience._bed_level("hadayek_el_zeitoun"))
	var downtown_level := float(_ambience.table["districts"]["downtown"]["bed_db"])
	check(absf(_ambience._bed_level("hadayek_el_zeitoun") - downtown_level) > 0.5, "not downtown's %.1f dB" % downtown_level)
	check(_ambience._bed_streams.has("hadayek_el_zeitoun") and _ambience._bed_streams["hadayek_el_zeitoun"] != null, "and it has a bed of its own to play")
	_ambience._switch_district("downtown")
	check(_ambience.current_district() == "downtown" and not _ambience.unlisted_districts.has("downtown"), "a district the table names is not counted as unlisted")

	print("== ambience test: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)
