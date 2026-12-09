class_name UiAudio
extends Node
## Every sound the interface makes, in one place: the event names, what each one costs in volume,
## how far its pitch may wander so the twentieth delivery does not sound like the first, and the
## shortest gap it may repeat at.
##
## The sounds themselves belong to the asset pack (6.1): data/audio/ui.json names a file per event
## and this plays it when the file is there. Until the pack lands every event falls back to a
## generated tone, so the interface has a voice today and the pack swaps in by path alone, with no
## code change and no event renamed.
##
## Nothing here decides the mix. AudioDirector owns the buses and the loudness target; this asks it
## for the interface's bus and falls back to Master when the mix has not been built.
##
## One thing here is a mix decision and belongs here: which interface sounds the music has to give
## way to. A payout that arrives under a radio station is a payout the player misses.

const TABLE_PATH := "res://data/audio/ui.json"
const MIX_BUS := "UI"
const DUCKING_EVENTS := ["payout", "delivery", "error", "purchase"]
const DUCK_DB := -6.0
const DUCK_SECONDS := 1.2
## A sound that repeats faster than this is noise rather than feedback, so a burst of toasts or a
## key held down does not turn into a rattle.
const MIN_GAP_MS := 60
## How many players the interface keeps for overlapping sounds. Four is enough for a payout over a
## menu click over a job offer; more would only mean more voices nobody can tell apart.
const VOICES := 4
const PLACEHOLDER_HZ := 22050

var events: Dictionary = {}
var enabled := true
var played := 0
var dropped := 0
var unknown := 0

var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _last_ms := {}

static var _shared: UiAudio = null


## The one the screens talk to. Built on first use and kept on the tree, so a screen does not have
## to be handed an audio node by whoever created it.
static func shared() -> UiAudio:
	if _shared != null and is_instance_valid(_shared):
		return _shared
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	var node := UiAudio.new()
	node.name = "UiAudio"
	node.load_table()
	tree.root.add_child(node)
	_shared = node
	return node


## The voices exist once the node is on the tree: an AudioStreamPlayer outside the tree refuses to
## play, and a screen can ask for a sound in its own _ready, before the tree has settled.
func _ready() -> void:
	_ensure_voices()


func _ensure_voices() -> void:
	if not _players.is_empty():
		return
	AudioDirector.ensure()
	var mix_bus := AudioDirector.bus(MIX_BUS)
	for i in VOICES:
		var player := AudioStreamPlayer.new()
		player.bus = mix_bus
		player.name = "Voice%d" % i
		add_child(player)
		_players.append(player)


## Read the event table and give every event its sound: the pack's file when it exists, a
## generated tone when it does not. Returns false only when the table itself cannot be read, since
## a missing sound file is a pack that has not landed yet, not an error.
func load_table(path: String = TABLE_PATH) -> bool:
	events.clear()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var data: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(data) != TYPE_DICTIONARY:
		return false
	var table: Dictionary = data.get("events", {})
	for name in table:
		var entry: Dictionary = table[name]
		var hz := float(entry.get("hz", 660.0))
		var seconds := float(entry.get("seconds", 0.09))
		var path_in_pack := String(entry.get("file", ""))
		var stream: AudioStream = null
		var packed := path_in_pack != "" and ResourceLoader.exists(path_in_pack)
		if packed:
			stream = load(path_in_pack) as AudioStream
		if stream == null:
			stream = _tone(hz, seconds)
		var pitch: Array = entry.get("pitch", [1.0, 1.0])
		events[String(name)] = {
			"stream": stream,
			"path": path_in_pack,
			"volume_db": float(entry.get("volume_db", -8.0)),
			"pitch_min": float(pitch[0]) if pitch.size() > 0 else 1.0,
			"pitch_max": float(pitch[1]) if pitch.size() > 1 else 1.0,
			"gap_ms": maxi(int(entry.get("gap_ms", MIN_GAP_MS)), MIN_GAP_MS),
			"from_pack": packed,
		}
	return true


## A short tone with a decay on it: the placeholder the pack replaces. A sine rather than a click,
## because a click on every toast is exactly the fatigue 7.4 is told to avoid.
func _tone(hz: float, seconds: float) -> AudioStreamWAV:
	var rate := PLACEHOLDER_HZ
	var frames := maxi(int(seconds * float(rate)), 32)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var t := float(i) / float(rate)
		var envelope := exp(-t / maxf(seconds * 0.35, 0.001))
		var sample := sin(TAU * hz * t) * envelope * 0.35
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	return stream


## Play one event. Returns true when a sound was started, false when it was not: an unknown name,
## the interface muted, the same event inside its own gap, or no tree to play into yet.
func play(event: String, pitch: float = 1.0) -> bool:
	if not enabled:
		dropped += 1
		return false
	if not events.has(event):
		unknown += 1
		return false
	if not is_inside_tree():
		dropped += 1
		return false
	var entry: Dictionary = events[event]
	var now := Time.get_ticks_msec()
	var last := int(_last_ms.get(event, -100000))
	if now - last < int(entry["gap_ms"]):
		dropped += 1
		return false
	_last_ms[event] = now
	_ensure_voices()
	var player := _voice()
	player.stream = entry["stream"] as AudioStream
	player.volume_db = float(entry["volume_db"])
	var low := float(entry["pitch_min"])
	var high := float(entry["pitch_max"])
	var chosen := clampf(pitch, low, high)
	if high > low:
		chosen = clampf(chosen * randf_range(low, high), low, high)
	player.pitch_scale = chosen
	player.play()
	played += 1
	if DUCKING_EVENTS.has(event):
		AudioDirector.duck(AudioDirector.MUSIC, DUCK_DB, DUCK_SECONDS)
	return true


func set_enabled(value: bool) -> void:
	enabled = value


func event_names() -> Array:
	var names := events.keys()
	names.sort()
	return names


## True when the event plays the pack's own file rather than the generated tone.
func from_pack(event: String) -> bool:
	if not events.has(event):
		return false
	return bool((events[event] as Dictionary).get("from_pack", false))


func voices() -> int:
	return _players.size()


func _voice() -> AudioStreamPlayer:
	var player := _players[_next % _players.size()]
	_next += 1
	return player
