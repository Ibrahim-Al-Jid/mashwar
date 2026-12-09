class_name Radio
extends Node
## The radio in the cab: two stations, one voice, and nothing that runs every frame.
##
## It is optional in the plain sense - off is the state it starts in, and the tuning UI is one
## button that cycles off, station, station, off - and it is cheap: one AudioStreamPlayer with a
## looped stream, built once when the stations load, so a station costs nothing per frame beyond
## the mixer's own work.
##
## It does not fight the engine. The stream plays low, and whoever owns the vehicle's own audio
## (7.1) can call set_ducked(true) while the engine is loud; the duck is a fixed cut rather than a
## compressor, because a compressor on a music loop is how a mix starts pumping.

const TABLE_PATH := "res://data/audio/radio.json"
const BUS := "Master"
const RATE := 22050

var stations: Array = []
var index := 0
var on := false
var volume_db := -14.0
var duck_db := -6.0
var ducked := false

var settings: Settings = null

var _player: AudioStreamPlayer = null


## The radio keeps its voice while the game is paused: a pause menu that silences the station is
## not a pause, it is a cut.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if stations.is_empty():
		load_stations()


func load_stations(path: String = TABLE_PATH) -> bool:
	stations.clear()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var data: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(data) != TYPE_DICTIONARY:
		return false
	var table: Dictionary = data
	volume_db = float(table.get("volume_db", volume_db))
	duck_db = float(table.get("duck_db", duck_db))
	for entry in table.get("stations", []):
		var station: Dictionary = entry
		var path_in_pack := String(station.get("file", ""))
		var stream: AudioStream = null
		var from_pack := path_in_pack != "" and ResourceLoader.exists(path_in_pack)
		if from_pack:
			stream = load(path_in_pack) as AudioStream
		if stream == null:
			stream = _loop(station.get("notes", []), float(station.get("note_seconds", 0.4)))
		stations.append({
			"id": String(station.get("id", "")),
			"name": String(station.get("name", "")),
			"path": path_in_pack,
			"stream": stream,
			"from_pack": from_pack,
		})
	if _player == null:
		_player = AudioStreamPlayer.new()
		_player.name = "RadioPlayer"
		_player.bus = BUS
		add_child(_player)
	return not stations.is_empty()


## Take the store the station is remembered in, and come up the way it was left.
func adopt(store: Settings) -> void:
	settings = store
	if settings == null or stations.is_empty():
		return
	index = clampi(settings.radio_station, 0, stations.size() - 1)
	# Set directly rather than through set_on(): coming up as it was left is not a change, and it
	# must not write the store on boot.
	on = settings.radio_on and not stations.is_empty()
	_apply()


## Off, on, next station: one press of the one button the radio has.
func cycle() -> bool:
	if not on:
		return set_on(true)
	if index + 1 >= stations.size():
		return set_on(false)
	index += 1
	return set_on(true)


func _remember() -> void:
	if settings == null:
		return
	settings.set_radio(on, index)
	settings.write_radio()


func set_on(value: bool) -> bool:
	on = value and not stations.is_empty()
	_apply()
	_remember()
	return on


func next() -> int:
	if stations.is_empty():
		return -1
	index = (index + 1) % stations.size()
	if on:
		_apply()
	return index


func tune(station_index: int) -> int:
	if stations.is_empty():
		return -1
	index = clampi(station_index, 0, stations.size() - 1)
	if on:
		_apply()
	return index


func set_ducked(value: bool) -> void:
	ducked = value
	_apply_volume()


func station_name() -> String:
	if stations.is_empty():
		return ""
	return String((stations[index] as Dictionary)["name"])


## What the tuning button says: the station when it is on, and that it is off when it is off.
func label_text() -> String:
	if stations.is_empty():
		return "Radio: none"
	return "Radio: %s" % station_name() if on else "Radio: off"


func from_pack(station_index: int = -1) -> bool:
	var at := index if station_index < 0 else station_index
	if at < 0 or at >= stations.size():
		return false
	return bool((stations[at] as Dictionary).get("from_pack", false))


func is_playing() -> bool:
	return _player != null and _player.playing


func _apply() -> void:
	if _player == null:
		return
	if not on:
		_player.stop()
		return
	if not is_inside_tree():
		return
	_player.stream = (stations[index] as Dictionary)["stream"] as AudioStream
	_apply_volume()
	if not _player.playing:
		_player.play()


func _apply_volume() -> void:
	if _player == null:
		return
	_player.volume_db = volume_db + (duck_db if ducked else 0.0)


## A loop built from the station's own notes: one bar, seamless, so the placeholder does not click
## at the seam where the pack's own loop will be.
func _loop(notes: Array, note_seconds: float) -> AudioStreamWAV:
	var rate := RATE
	var per_note := maxi(int(maxf(note_seconds, 0.05) * float(rate)), 64)
	var frames := per_note * maxi(notes.size(), 1)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var note: float = float(notes[int(i / per_note) % notes.size()]) if not notes.is_empty() else 220.0
		var t := float(i % per_note) / float(rate)
		var envelope := exp(-t / maxf(note_seconds * 0.6, 0.001))
		var sample := sin(TAU * note * t) * envelope * 0.28
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = frames
	return stream
