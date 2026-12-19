class_name Ambience
extends Node
## The city's own sound, which is mostly the city and not the player: a bed for the district the
## vehicle is standing in, a crowd under it, the shopfront you are near when it is open, traffic that
## follows the hour, and the five calls.
##
## It reads CityLife's clock, graph and shop hours and changes nothing on them. The levels and the
## hour curve in data/audio/ambience.json are what the mix is built on, and every stream has a
## generated bed under it, so the city is audible with no pack at all. A recording dropped into
## assets/audio/ambience/ replaces the one stream it names and nothing else: bed_<district>.ogg,
## crowd.ogg, traffic.ogg, shop_<type>.ogg and call_<name>.ogg. One recording can stand for every
## call as call.ogg, which is what a single source for the adhan gives you; a named file wins over
## it, so a fajr that carries its own dawn line drops in beside the shared one. pack_missing lists
## what a full pack would still need, so the asset work is a list rather than a sentence about it.
##
## The calls are the one thing here that is not synthesized. A recording of the adhan is a recording
## of a person, and an approximation of it made by an oscillator would be neither respectful nor
## right, so a call fires, is counted, and stays silent until the pack supplies
## assets/audio/ambience/call_<name>.ogg. calls_silent is that number, and it is meant to fall to
## zero when the files arrive rather than to be hidden.

const TABLE_PATH := "res://data/audio/ambience.json"
const CALLS_PATH := "res://data/time/calls.json"
const PACK_DIR := "res://assets/audio/ambience/"
const CALL_DIR := PACK_DIR
const MIX_BUS := "Ambience"
const RATE := 22050
## The shops near the player are rescanned after this much movement, or when the half hour turns:
## a shop opening is not something a player should have to walk away from and back to hear.
const SCAN_METERS := 12.0
const QUIET_DB := -80.0
## How fast a bed comes up or goes down, in dB per second. A bed that snaps on is a bug you hear.
const FADE_DB_PER_S := 12.0

var life: Variant = null
var target: Node3D = null
var table: Dictionary = {}
var calls: Array = []
var enabled := true
var calls_fired := 0
var passes := 0
## calls_silent is the sum of the two reasons a call can come to nothing, kept apart because they
## are different defects: a pack with no recording in it, and a city with no mosque to call from.
var calls_silent := 0
var calls_no_recording := 0
var calls_no_mosque := 0
var last_call := ""
## How many of the streams playing came from the pack rather than from the generator, and what a
## full pack would still have to supply.
var recorded_streams := 0
## Districts the world built that the table does not name, in the order they were first stood in.
## They play the unlisted row rather than downtown's, and they are listed here rather than hidden.
var unlisted_districts: Array[String] = []
## The shopfronts the table does not name, which play the unlisted row. Named the way the
## unlisted districts are, so a trade the world adds later is visible rather than silent.
var unlisted_shopfronts: Array[String] = []
## The districts that had no authored row and got one derived from their own profile, so a district
## the world builds sounds like itself rather than like every other unauthored district.
var derived_districts: Array[String] = []
## Where the district profiles are read from, so a test can point it at a synthetic one.
var district_dir := "res://data/districts/"
var pack_missing: Array[String] = []
## Where the pack is read from. A test points this at a directory it can fill; the game leaves it.
var pack_dir := PACK_DIR

var _bed: AudioStreamPlayer
var _crowd: AudioStreamPlayer
var _traffic: AudioStreamPlayer
var _shop: AudioStreamPlayer
var _call: AudioStreamPlayer3D
## Three voices for traffic that passes close by, so a vehicle can be heard from where it is without
## every vehicle in the street owning a player.
var _passes: Array[AudioStreamPlayer3D] = []
var _next_pass := 0
## The horns of the traffic, on their own voices: a car that passes is a bed swelling, a car that
## honks is an event with a place. They are separate because they are separate things.
var _horns: Array[AudioStreamPlayer3D] = []
var _horn_streams: Array = []
var _next_horn := 0
var _last_honk_ms := -1000000
## How many horns the street has sounded, so a report can say the traffic is audible rather than
## that the code that would make it audible exists.
var honks := 0
var _bed_streams := {}
var _shop_streams := {}
var _district := ""
var _shop_type := ""
var _scanned_at := Vector2(INF, INF)
var _half_hour := -1
var _mosques: Array = []
var _mosque_scan_day := -1
var _fired := {}


func load_table(path: String = TABLE_PATH) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	table = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(table) != TYPE_DICTIONARY:
		return false
	var calls_file := FileAccess.open(CALLS_PATH, FileAccess.READ)
	if calls_file != null:
		var parsed: Variant = JSON.parse_string(calls_file.get_as_text())
		calls_file.close()
		if typeof(parsed) == TYPE_DICTIONARY:
			calls = (parsed as Dictionary).get("calls", [])
	return true


## Take the life the city is living and the node to listen from. Nothing is played until both exist,
## which is why the node is silent in a menu.
func setup(new_life: Variant, new_target: Node3D) -> void:
	life = new_life
	target = new_target
	if table.is_empty():
		load_table()
	_build_voices()


func set_enabled(value: bool) -> void:
	enabled = value
	if not enabled:
		silence()


func is_on() -> bool:
	return enabled


func current_district() -> String:
	return _district


func shopfront_type() -> String:
	return _shop_type


func bed_db() -> float:
	return _bed.volume_db if _bed != null else QUIET_DB


func crowd_db() -> float:
	return _crowd.volume_db if _crowd != null else QUIET_DB


func shop_db() -> float:
	return _shop.volume_db if _shop != null else QUIET_DB


func is_bed_playing() -> bool:
	return _bed != null and _bed.playing


func silence() -> void:
	for player in [_bed, _crowd, _traffic, _shop, _call]:
		if player != null:
			player.stop()


func _build_voices() -> void:
	if _bed == null:
		AudioDirector.ensure()
		var bus := AudioDirector.bus(MIX_BUS)
		_bed = _player("Bed", bus)
		_crowd = _player("Crowd", bus)
		_traffic = _player("Traffic", bus)
		_shop = _player("Shopfront", bus)
		var traffic_bed := _traffic_bed()
		for i in 3:
			var pass_player := AudioStreamPlayer3D.new()
			pass_player.name = "Pass%d" % i
			pass_player.bus = bus
			pass_player.unit_size = 6.0
			pass_player.max_distance = 60.0
			pass_player.stream = traffic_bed
			add_child(pass_player)
			_passes.append(pass_player)
		_call = AudioStreamPlayer3D.new()
		_call.name = "Call"
		_call.bus = bus
		_call.unit_size = 40.0
		_call.max_distance = float(table.get("calls", {}).get("max_m", 220.0))
		add_child(_call)
		var horn_row: Dictionary = table.get("horn", {})
		for i in maxi(int(horn_row.get("voices", 2)), 1):
			var horn := AudioStreamPlayer3D.new()
			horn.name = "Horn%d" % i
			horn.bus = bus
			horn.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
			horn.max_distance = float(horn_row.get("range_m", 45.0))
			horn.volume_db = QUIET_DB
			add_child(horn)
			_horns.append(horn)
		for kind in ["motorcycle", "tuk_tuk", "microbus"]:
			var horn_stream := AudioDirector.pack_stream("res://assets/audio/vehicles/horn_%s.wav" % kind)
			if horn_stream != null:
				_horn_streams.append(horn_stream)
		if _horn_streams.is_empty():
			for hz in [[330.0, 415.0], [262.0, 330.0]]:
				_horn_streams.append(_horn_tone(hz))
		_crowd.stream = _crowd_bed()
		for district in table.get("districts", {}):
			_bed_streams[district] = _district_bed_for(district)
		_scan_pack()


func _player(node_name: String, bus: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = node_name
	player.bus = bus
	player.volume_db = QUIET_DB
	add_child(player)
	return player


func _process(delta: float) -> void:
	if not enabled:
		return
	if life == null or target == null or _bed == null:
		return
	var pos := target.global_position
	var flat := Vector2(pos.x, pos.z)
	var district := WorldLayout.shared().district_of(flat)
	if district != _district:
		_switch_district(district)
	var minutes: float = life.clock.minutes
	var loud := _hour_weight(minutes)
	_approach(_bed, _bed_level(district), delta)
	_approach(_traffic, _traffic_level(loud), delta)
	_approach(_crowd, _crowd_level(district, loud), delta)
	_approach(_shop, _shop_level(), delta)
	if _bed.playing == false and _bed.volume_db > QUIET_DB:
		_bed.play()
	if _crowd.playing == false and _crowd.volume_db > QUIET_DB:
		_crowd.play()
	if _shop.playing == false and _shop.volume_db > QUIET_DB:
		_shop.play()
	if _traffic.playing == false and _traffic.volume_db > QUIET_DB:
		_traffic.play()
	_scan(flat, minutes)
	_fire_calls(minutes, flat)


## The bed comes up from nothing when the district changes: a street that changes character under a
## player is a place, a street that cuts is a bug.
## The row a district plays: its own, or the unlisted row when the table does not name it. A district
## the world builds and the mix has not been authored for sounds like an ordinary street rather than
## like whichever district happens to be first in the table.
func district_row(district: String) -> Dictionary:
	var rows: Dictionary = table.get("districts", {})
	if rows.has(district):
		return rows[district]
	var derived := _derived_row(district)
	if not derived.is_empty():
		if not derived_districts.has(district):
			derived_districts.append(district)
		return derived
	return table.get("unlisted", {})


## A district row read off the district's own profile: how tightly it is built and how tall it
## stands decide how low and how loud its bed sits. The authored rows win where they exist; this is
## what a district the table has not been authored for sounds like, and with a district per station
## that is most of the city. A district with no profile file at all still plays the unlisted row.
func _derived_row(district: String) -> Dictionary:
	var path := district_dir + "%s.json" % district
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var profile: Dictionary = parsed
	var density := clampf(float(profile.get("density", 0.5)), 0.0, 1.0)
	var height := 15.0
	var heights: Variant = profile.get("building_height_m", [8, 22])
	if typeof(heights) == TYPE_ARRAY and (heights as Array).size() >= 2:
		height = 0.5 * (float((heights as Array)[0]) + float((heights as Array)[1]))
	# A dense, tall street hums lower and louder than a low suburb: a canyon of six-storey blocks
	# traps the low end, and the empty edge of the city sits high and thin. Both terms pull the same
	# way, so a tight district is the low one and a sparse one is the high one.
	var bed_hz := clampf(96.0 - 28.0 * density - 0.9 * (height - 15.0), 52.0, 108.0)
	var bed_db := clampf(-24.0 + 6.0 * density, -24.0, -17.0)
	var crowd_scale := clampf(0.6 + 0.6 * density, 0.5, 1.2)
	return {
		"bed_hz": snappedf(bed_hz, 0.1),
		"bed_db": snappedf(bed_db, 0.1),
		"crowd_scale": snappedf(crowd_scale, 0.01),
		"derived_from": path,
	}


## The row a shopfront plays: its own, or the unlisted row when the table does not name that kind
## of shop. A trade the world paints and the mix has not been authored for sounds like an ordinary
## shopfront rather than falling silent, which is what it used to do.
func shopfront_row(shop_type: String) -> Dictionary:
	var rows: Dictionary = table.get("shopfronts", {})
	if rows.has(shop_type):
		return rows[shop_type]
	return table.get("shopfront_unlisted", {})


## Which recording a shopfront uses. A pack records the family, not each trade: five files cover
## twenty-six kinds of shop, and the generated bed keeps each trade's own tone.
func shopfront_family(shop_type: String) -> String:
	return String(shopfront_row(shop_type).get("family", "retail"))


func _switch_district(district: String) -> void:
	_district = district
	if not table.get("districts", {}).has(district):
		# A district with a profile of its own is derived from it; one with nothing at all is named
		# in unlisted_districts, which is the list that says the mix is missing a district.
		if _derived_row(district).is_empty() and not unlisted_districts.has(district):
			unlisted_districts.append(district)
	if not _bed_streams.has(district):
		_bed_streams[district] = _district_bed_for(district)
	_bed.stream = _bed_streams[district]
	_bed.volume_db = QUIET_DB
	_bed.play()


func _bed_level(district: String) -> float:
	return float(district_row(district).get("bed_db", -20.0))


func _crowd_level(district: String, loud: float) -> float:
	var row: Dictionary = district_row(district)
	var max_db := float(table.get("crowd", {}).get("max_db", -18.0))
	var scale := float(row.get("crowd_scale", 1.0))
	return lerpf(QUIET_DB, max_db, clampf(loud * scale, 0.0, 1.0))


func _shop_level() -> float:
	if _shop_type == "":
		return QUIET_DB
	return float(shopfront_row(_shop_type).get("db", -22.0))


## The hour curve, with the traffic level folded in: the street is quiet at three in the morning and
## loudest in the evening, and that one number drives the crowd and the traffic together.
func _hour_weight(minutes: float) -> float:
	var hours: Array = table.get("hours", [])
	if hours.is_empty():
		return 0.5
	var hour := int(minutes / 60.0) % 24
	var base := float(hours[clampi(hour, 0, hours.size() - 1)])
	var next := float(hours[(hour + 1) % hours.size()])
	return lerpf(base, next, clampf(fmod(minutes, 60.0) / 60.0, 0.0, 1.0))


func _traffic_level(loud: float) -> float:
	var traffic: Dictionary = table.get("traffic", {})
	return lerpf(float(traffic.get("min_db", -30.0)), float(traffic.get("max_db", -14.0)), clampf(loud, 0.0, 1.0))


## Which shopfront, if any, is close enough to hear and open now. The scan is not run every frame:
## it costs a walk over the graph, and nothing about it changes in a hundredth of a second.
func _scan(flat: Vector2, minutes: float) -> void:
	var half := int(minutes / 30.0)
	var moved := _scanned_at.distance_to(flat)
	if moved < SCAN_METERS and half == _half_hour:
		return
	_scanned_at = flat
	_half_hour = half
	var near := float(table.get("near_m", 60.0))
	var best := ""
	var best_distance := INF
	var graph: Variant = life.graph
	if graph == null:
		return
	for node in graph.nodes:
		var node_pos: Vector2 = node["pos"]
		var distance := node_pos.distance_to(flat)
		if distance > near or distance >= best_distance:
			continue
		var shop_type: String = life.shop_type_of(int(node["id"]))
		if shopfront_row(shop_type).is_empty():
			continue
		if not life.hours.is_open(shop_type, minutes):
			continue
		best = shop_type
		best_distance = distance
	if best != "" and not table.get("shopfronts", {}).has(best) and not unlisted_shopfronts.has(best):
		unlisted_shopfronts.append(best)
	if best != _shop_type:
		_shop_type = best
		if best != "":
			if not _shop_streams.has(best):
				_shop_streams[best] = _shopfront_bed(best)
			_shop.stream = _shop_streams[best]
			_shop.volume_db = QUIET_DB
			_shop.play()


## A vehicle going past at a position: one whoosh from where it is, so a microbus behind the player
## A horn, at a place: the traffic sounding at the player rather than around him. The same rule as
## the pass-by below - whoever moves the traffic owns the call - and the same reason: the ambience
## does not guess at traffic it cannot see. A gap keeps a junction full of impatient drivers from
## turning into one continuous horn, and a horn past the range is not played at all.
func honk_at(pos: Vector2, kind: String = "") -> bool:
	if not enabled or _horns.is_empty() or _horn_streams.is_empty():
		return false
	var row: Dictionary = table.get("horn", {})
	var now := Time.get_ticks_msec()
	if now - _last_honk_ms < int(row.get("min_gap_ms", 900)):
		return false
	var reach := float(row.get("range_m", 45.0))
	var distance := 0.0
	if target != null:
		var at := target.global_position
		distance = pos.distance_to(Vector2(at.x, at.z))
		if distance > reach:
			return false
	_last_honk_ms = now
	var voice := _horns[_next_horn % _horns.size()]
	_next_horn += 1
	voice.stream = _horn_streams[_horn_index(kind)]
	voice.global_position = Vector3(pos.x, 1.2, pos.y)
	voice.volume_db = _horn_level(distance, row, reach)
	voice.pitch_scale = randf_range(0.95, 1.05)
	voice.play()
	honks += 1
	return true


## How loud a horn is at this distance: the table's level at eight metres and 6 dB down for every
## doubling after that, floored where the table says the street stops carrying it.
func _horn_level(distance_m: float, row: Dictionary, reach: float) -> float:
	var near := maxf(distance_m, 8.0)
	var db := float(row.get("db", -10.0)) - 20.0 * log(near / 8.0) / log(10.0)
	return clampf(db, float(row.get("floor_db", -34.0)), float(row.get("db", -10.0)))


func _horn_index(kind: String) -> int:
	var order := ["motorcycle", "tuk_tuk", "microbus"]
	var at := order.find(kind)
	if at >= 0 and at < _horn_streams.size():
		return at
	return randi() % _horn_streams.size()


## A two-tone horn, for a build with no pack: the stand-in the recordings replace.
func _horn_tone(hz: Array) -> AudioStreamWAV:
	var seconds := 0.42
	var frames := int(seconds * float(RATE))
	var data := PackedByteArray()
	data.resize(frames * 2)
	var low := float(hz[0]) if hz.size() > 0 else 330.0
	var high := float(hz[1]) if hz.size() > 1 else low * 1.26
	for i in frames:
		var t := float(i) / float(RATE)
		var envelope := minf(minf(t / 0.01, 1.0), minf((seconds - t) / 0.03, 1.0))
		var sample := (sin(TAU * low * t) + sin(TAU * high * t)) * 0.5 * maxf(envelope, 0.0)
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = data
	return stream


## is behind the player. Whoever moves the traffic owns the call, because only they know when one
## comes close - the ambience does not guess at traffic it cannot see.
func pass_at(pos: Vector2, loud: float = 1.0) -> bool:
	if not enabled or _passes.is_empty():
		return false
	var player := _passes[_next_pass]
	_next_pass = (_next_pass + 1) % _passes.size()
	player.global_position = Vector3(pos.x, 1.0, pos.y)
	player.volume_db = lerpf(-24.0, -12.0, clampf(loud, 0.0, 1.0))
	player.play()
	passes += 1
	return true


## The five calls, once a day each, from the nearest mosque. A call with no recording behind it is
## counted and stays silent: see the note at the top of this file.
func _fire_calls(minutes: float, flat: Vector2) -> void:
	if calls.is_empty():
		return
	var day: int = int(life.clock.day)
	for entry in calls:
		var call: Dictionary = entry
		var name := String(call.get("name", ""))
		var at := _clock_minutes(String(call.get("at", "00:00")))
		if at < 0.0 or minutes < at:
			continue
		var key := "%s:%d" % [name, day]
		if _fired.has(key):
			continue
		_fired[key] = true
		last_call = name
		var stream := _call_stream(name)
		if stream == null:
			calls_no_recording += 1
			calls_silent += 1
			continue
		var mosque := _nearest_mosque(flat, day)
		if mosque == Vector2(INF, INF):
			calls_no_mosque += 1
			calls_silent += 1
			continue
		_call.global_position = Vector3(mosque.x, 12.0, mosque.y)
		_call.stream = stream
		_call.volume_db = float(table.get("calls", {}).get("db", -12.0))
		_call.play()
		calls_fired += 1


func _nearest_mosque(flat: Vector2, day: int) -> Vector2:
	if day != _mosque_scan_day:
		_mosque_scan_day = day
		_mosques.clear()
		var graph: Variant = life.graph
		if graph != null:
			for node in graph.nodes:
				if life.shop_type_of(int(node["id"])) == "mosque":
					_mosques.append(node["pos"])
	var best := Vector2(INF, INF)
	var best_distance := INF
	for pos in _mosques:
		var distance := (pos as Vector2).distance_to(flat)
		if distance < best_distance:
			best = pos
			best_distance = distance
	return best


func _clock_minutes(text: String) -> float:
	var parts := text.split(":")
	if parts.size() != 2:
		return -1.0
	return float(int(parts[0])) * 60.0 + float(int(parts[1]))


func _approach(player: AudioStreamPlayer, target_db: float, delta: float) -> void:
	player.volume_db = move_toward(player.volume_db, target_db, FADE_DB_PER_S * delta)


## A file from the pack, or null when it has not been dropped in. The import pipeline is the usual
## route, and an .ogg that has not been imported yet is read straight off disk, so a pack works in a
## dev build without an editor pass over it.
func _packed(file_name: String) -> AudioStream:
	var path := pack_dir + file_name
	if not FileAccess.file_exists(path):
		return null
	var stream := AudioDirector.pack_stream(path)
	if stream == null:
		push_warning("Ambience: %s is not an audio stream, the generated bed plays instead" % path)
	return stream


func _district_bed_for(district: String) -> AudioStream:
	var packed := _packed("bed_%s.ogg" % district)
	if packed != null:
		recorded_streams += 1
		return packed
	return _district_bed(district)


func _crowd_bed() -> AudioStream:
	var packed := _packed("crowd.ogg")
	if packed != null:
		recorded_streams += 1
		return packed
	return _noise(1.2, 0.55)


func _traffic_bed() -> AudioStream:
	var packed := _packed("traffic.ogg")
	if packed != null:
		recorded_streams += 1
		return packed
	return _noise(0.8, 0.3)


## The recording for one call: its own file if the pack has one, the shared call.ogg otherwise.
func _call_stream(name: String) -> AudioStream:
	var specific := _packed("call_%s.ogg" % name)
	if specific != null:
		return specific
	return _packed("call.ogg")


func _shopfront_bed(shop_type: String) -> AudioStream:
	var packed := _packed("shop_%s.ogg" % shopfront_family(shop_type))
	if packed != null:
		recorded_streams += 1
		return packed
	return _shopfront(shop_type)


## Every file a full pack would supply and this build does not have. Read once, at setup.
func _scan_pack() -> void:
	pack_missing.clear()
	for district in table.get("districts", {}):
		_need("bed_%s.ogg" % district)
	_need("crowd.ogg")
	_need("traffic.ogg")
	for family in table.get("shopfront_families", []):
		_need("shop_%s.ogg" % String(family))
	var named_calls := 0
	for entry in calls:
		var name := String((entry as Dictionary).get("name", ""))
		if FileAccess.file_exists(pack_dir + "call_%s.ogg" % name):
			named_calls += 1
	if named_calls < calls.size():
		_need("call.ogg")


func _need(file_name: String) -> void:
	if not FileAccess.file_exists(pack_dir + file_name):
		pack_missing.append(file_name)


## A bed for the district: filtered noise with a slow tone under it, so each district has a colour
## rather than all of them being the same hiss at a different level.
func _district_bed(district: String) -> AudioStreamWAV:
	return _bed_from_row(district_row(district))


func _bed_from_row(row: Dictionary) -> AudioStreamWAV:
	var hz := float(row.get("bed_hz", 70.0))
	var seconds := 2.0
	var frames := int(seconds * float(RATE))
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(hz * 100.0)
	var last := 0.0
	for i in frames:
		var t := float(i) / float(RATE)
		last = lerpf(last, rng.randf_range(-1.0, 1.0), 0.02)
		var tone := sin(TAU * hz * t) * 0.25
		data.encode_s16(i * 2, int(clampf((last * 0.5 + tone) * 0.6, -1.0, 1.0) * 32767.0))
	return _wav(data, frames)


## A shopfront: the murmur of a room, at the pitch of the trade behind the door.
func _shopfront(shop_type: String) -> AudioStreamWAV:
	var row: Dictionary = shopfront_row(shop_type)
	var hz := float(row.get("hz", 260.0))
	var frames := int(1.0 * float(RATE))
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(hz)
	var last := 0.0
	for i in frames:
		var t := float(i) / float(RATE)
		last = lerpf(last, rng.randf_range(-1.0, 1.0), 0.08)
		var body := sin(TAU * hz * t) * 0.2 * (0.6 + 0.4 * sin(TAU * 0.7 * t))
		data.encode_s16(i * 2, int(clampf((last * 0.6 + body) * 0.5, -1.0, 1.0) * 32767.0))
	return _wav(data, frames)


func _noise(seconds: float, smoothing: float) -> AudioStreamWAV:
	var frames := maxi(int(seconds * float(RATE)), 64)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(smoothing * 1000.0)
	var last := 0.0
	for i in frames:
		last = lerpf(last, rng.randf_range(-1.0, 1.0), 1.0 - smoothing)
		data.encode_s16(i * 2, int(clampf(last, -1.0, 1.0) * 32767.0))
	return _wav(data, frames)


func _wav(data: PackedByteArray, frames: int) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = frames
	return stream
