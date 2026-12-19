class_name TrainAudio
extends Node
## The trains, heard before they are seen. A set running is a roll from the next station down the
## line, fading in over the last 220 metres; at the platform the doors open and the chime sounds;
## when it goes, the roll swells and fades away behind it.
##
## The falloff is done here rather than by the 3D attenuation, with attenuation disabled on the
## players: the distance a train is heard from is a design number (approach_m), and it should be the
## same number in the mix, in a test and on a phone, not whatever the listener's curve happens to do.
##
## The running game steps this: main.gd builds it in _build_audio and hands it life.metro, the
## vehicle to listen from, and a station lookup, and the service advances the sets every frame. What
## a test proves and what the phone has to confirm are different things - the tests hold the levels
## and the placement, the phone holds "heard before it is seen".

const TABLE_PATH := "res://data/audio/metro.json"
const MIX_BUS := "Ambience"
const RATE := 22050

var service: Variant = null
var listener: Node3D = null
## Station name -> Vector3, supplied by whoever owns the world: the audio does not know where the
## stations are, and should not guess.
var station_position := Callable()
var table: Dictionary = {}
var enabled := true
var arrivals := 0
var departures := 0
var chimes := 0
var audible := 0

var _voices: Array[Dictionary] = []
## The two things a station does to a ticket, on voices of their own: a one-shot is not a set, and a
## gate does not stop sounding because no train is in the platform.
var _gate: Array[AudioStreamPlayer3D] = []
var _ticket: Array[AudioStreamPlayer3D] = []
var _next_gate := 0
var _next_ticket := 0
var gate_opens := 0
var tickets_sold := 0
var _states := {}
var _assigned := {}


func load_table(path: String = TABLE_PATH) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	table = JSON.parse_string(file.get_as_text())
	file.close()
	return typeof(table) == TYPE_DICTIONARY


func setup(service_data: Variant, listener_node: Node3D, pos_lookup: Callable) -> void:
	service = service_data
	listener = listener_node
	station_position = pos_lookup
	if table.is_empty():
		load_table()
	_build_voices()


func set_enabled(value: bool) -> void:
	enabled = value
	if not enabled:
		for voice in _voices:
			for key in ["Roll", "Doors", "Chime", "Departure"]:
				(voice[key] as AudioStreamPlayer3D).stop()
		# The gate and the machine are the station's own voices, so turning the station's sound off
		# stops them too: a gate that keeps clacking after the sound is off is a bug you hear.
		for player in _gate:
			player.stop()
		for player in _ticket:
			player.stop()


## The gate line taking a ticket and letting the player through, at the station he is standing in.
func gate_at(at: Vector3) -> bool:
	if not enabled or _gate.is_empty():
		return false
	var voice := _gate[_next_gate % _gate.size()]
	_next_gate += 1
	voice.global_position = at
	voice.volume_db = float(table.get("gate_db", -10.0))
	voice.pitch_scale = randf_range(0.97, 1.03)
	voice.play()
	gate_opens += 1
	return true


## The machine or the window selling a ticket, at the station the player is standing at.
func ticket_at(at: Vector3) -> bool:
	if not enabled or _ticket.is_empty():
		return false
	var voice := _ticket[_next_ticket % _ticket.size()]
	_next_ticket += 1
	voice.global_position = at
	voice.volume_db = float(table.get("ticket_db", -8.0))
	voice.pitch_scale = randf_range(0.98, 1.02)
	voice.play()
	tickets_sold += 1
	return true


func is_audible(train_id: String) -> bool:
	for voice in _voices:
		if String(voice["train"]) == train_id:
			return (voice["Roll"] as AudioStreamPlayer3D).playing
	return false


## How loud a set is at this distance, in dB, and -80 when it is out of earshot. One function, so the
## number the mix uses and the number the test asserts are the same number.
func level_for(distance_m: float) -> float:
	var reach := float(table.get("approach_m", 220.0))
	if distance_m >= reach:
		return -80.0
	var near := clampf(1.0 - distance_m / maxf(reach, 1.0), 0.0, 1.0)
	return float(table.get("roll_db", -14.0)) + linear_to_db(maxf(near, 0.001))


func _build_voices() -> void:
	if not _voices.is_empty():
		return
	AudioDirector.ensure()
	var bus := AudioDirector.bus(MIX_BUS)
	var count := int(table.get("voices", 3))
	for i in count:
		var root := Node3D.new()
		root.name = "Set%d" % i
		add_child(root)
		_voices.append({
			"root": root,
			"train": "",
			"Roll": _player(root, "Roll", bus, _roll_stream()),
			"Departure": _player(root, "Departure", bus, _roll_stream()),
			"Doors": _player(root, "Doors", bus, _doors_stream()),
			"Chime": _player(root, "Chime", bus, _chime_stream()),
		})
	# A holder for the one-shots: an AudioStreamPlayer3D needs a 3D parent to be placed in the
	# world, and this node is not one.
	var events_root := Node3D.new()
	events_root.name = "Events"
	add_child(events_root)
	for i in maxi(int(table.get("event_voices", 2)), 1):
		var gate := _player(events_root, "Gate%d" % i, bus, _gate_stream())
		gate.global_position = Vector3.ZERO
		_gate.append(gate)
		var ticket := _player(events_root, "Ticket%d" % i, bus, _ticket_stream())
		ticket.global_position = Vector3.ZERO
		_ticket.append(ticket)


func _player(parent: Node3D, node_name: String, bus: String, stream: AudioStream) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.name = node_name
	player.bus = bus
	player.stream = stream
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	player.volume_db = -80.0
	parent.add_child(player)
	return player


func _process(delta: float) -> void:
	if not enabled or service == null or listener == null or _voices.is_empty():
		return
	var here := listener.global_position
	var claimed := {}
	for train in service.trains:
		var id := String(train.get("id", ""))
		var state := int(train.get("state", TrainService.State.IN_DEPOT))
		var previous := int(_states.get(id, state))
		_states[id] = state
		var voice: Dictionary = _voice_for(id, claimed)
		if voice.is_empty():
			continue
		# The service keeps a route as an index into its routes array, not as a route id, so the
		# route is read the way the service reads it. A train with no route, or an index past the
		# array, is skipped rather than coerced.
		if not train.has("route"):
			continue
		var route_index := int(train["route"])
		var all_routes: Array = service.routes
		if route_index < 0 or route_index >= all_routes.size():
			continue
		var route: Dictionary = all_routes[route_index]
		var stop := _next_stop(route, float(train.get("d", 0.0)), int(train.get("dir", 1)))
		var level := -80.0
		var at := here
		if not stop.is_empty():
			var station := String(stop["name"])
			if station_position.is_valid():
				var where: Variant = station_position.call(station)
				if where is Vector3:
					at = where
					level = level_for(here.distance_to(at))
		if level > -60.0:
			audible += 1
		_place(voice, id, at, level, delta)
		# The platform: doors and the chime once, on the frame the state turns, not every frame.
		if state == TrainService.State.DWELLING and previous != TrainService.State.DWELLING:
			arrivals += 1
			_play(voice, "Doors", float(table.get("door_db", -12.0)))
			_chime_later(voice, float(table.get("chime_after_doors_s", 0.6)))
		# Away: the roll swells as it pulls out and then fades with the distance.
		if previous == TrainService.State.DWELLING and state == TrainService.State.RUNNING:
			departures += 1
			_play(voice, "Departure", float(table.get("roll_db", -14.0)) + 2.0)
	for voice in _voices:
		if claimed.has(String(voice["train"])):
			continue
		voice["train"] = ""
		(voice["Roll"] as AudioStreamPlayer3D).volume_db = move_toward((voice["Roll"] as AudioStreamPlayer3D).volume_db, -80.0, 40.0 * delta)
		if (voice["Roll"] as AudioStreamPlayer3D).volume_db <= -79.0:
			(voice["Roll"] as AudioStreamPlayer3D).stop()


func _place(voice: Dictionary, id: String, at: Vector3, level: float, delta: float) -> void:
	voice["train"] = id
	var roll := voice["Roll"] as AudioStreamPlayer3D
	roll.global_position = at
	roll.volume_db = move_toward(roll.volume_db, level, 60.0 * delta)
	if not roll.playing and roll.volume_db > -70.0:
		roll.play()


func _voice_for(id: String, claimed: Dictionary) -> Dictionary:
	for voice in _voices:
		if String(voice["train"]) == id:
			claimed[id] = true
			return voice
	for voice in _voices:
		if String(voice["train"]) == "":
			voice["train"] = id
			claimed[id] = true
			return voice
	return {}


func _play(voice: Dictionary, key: String, db: float) -> void:
	var player := voice[key] as AudioStreamPlayer3D
	player.volume_db = db
	player.play()


func _chime_later(voice: Dictionary, seconds: float) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var target := voice["Chime"] as AudioStreamPlayer3D
	tree.create_timer(seconds).timeout.connect(func() -> void:
		if not enabled:
			return
		chimes += 1
		target.volume_db = float(table.get("chime_db", -10.0))
		target.play())


## The station the set is running towards: ahead in its direction of travel, wrapping at the ends of
## the route, because a route is a line and a set at the last station is on its way back.
func _next_stop(route: Dictionary, d: float, dir: int) -> Dictionary:
	var stops: Array = route.get("stations", [])
	if stops.is_empty():
		return {}
	var best: Dictionary = {}
	var best_gap := INF
	for stop in stops:
		var m := float((stop as Dictionary).get("m", 0.0))
		var gap := (m - d) * float(dir)
		if gap < -0.5:
			gap += float(route.get("length_m", 1.0))
		if gap < best_gap:
			best_gap = gap
			best = stop
	return best


func _pack(file: String, looping: bool) -> AudioStream:
	var stream := AudioDirector.pack_stream("res://assets/audio/metro/" + file)
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = looping
	return stream


func _roll_stream() -> AudioStream:
	var recorded := _pack("roll.ogg", true)
	if recorded != null:
		return recorded
	return _loop(float(table.get("roll_hz", 55.0)), 0.6, 4)


func _doors_stream() -> AudioStream:
	var recorded := _pack("doors.wav", false)
	if recorded != null:
		return recorded
	var seconds := float(table.get("door_seconds", 0.7))
	var frames := int(seconds * float(RATE))
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var last := 0.0
	for i in frames:
		var t := float(i) / float(RATE)
		last = lerpf(last, rng.randf_range(-1.0, 1.0), 0.12)
		# A hiss that opens: the envelope is the door, the noise is the air.
		var envelope := clampf(minf(t / 0.05, (seconds - t) / 0.12), 0.0, 1.0)
		data.encode_s16(i * 2, int(clampf(last * envelope * 0.7, -1.0, 1.0) * 32767.0))
	return _wav(data, frames, false)


func _chime_stream() -> AudioStream:
	var recorded := _pack("chime.wav", false)
	if recorded != null:
		return recorded
	var notes: Array = table.get("chime_notes", [523.25, 659.25, 783.99])
	var note_seconds := float(table.get("chime_note_seconds", 0.32))
	var per_note := int(note_seconds * float(RATE))
	var frames := per_note * maxi(notes.size(), 1)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var note: float = float(notes[int(i / per_note) % notes.size()])
		var t := float(i % per_note) / float(RATE)
		var envelope := exp(-t / maxf(note_seconds * 0.5, 0.001))
		var sample := (sin(TAU * note * t) + 0.3 * sin(TAU * note * 2.0 * t)) * envelope * 0.4
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32767.0))
	return _wav(data, frames, false)


## The gate: the pack's turnstile, or a short clack with a beep over it.
func _gate_stream() -> AudioStream:
	var packed := _pack("gate.wav", false)
	if packed != null:
		return packed
	var seconds := 0.22
	var frames := int(seconds * float(RATE))
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 61
	var last := 0.0
	for i in frames:
		var t := float(i) / float(RATE)
		var envelope := exp(-t / 0.03)
		last = lerpf(last, rng.randf_range(-1.0, 1.0), 0.5)
		var sample := (last * 0.6 + sin(TAU * 880.0 * t) * 0.4) * envelope * 0.5
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32767.0))
	return _wav(data, frames, false)


## The ticket: the pack's machine, or two beeps and a short print.
func _ticket_stream() -> AudioStream:
	var packed := _pack("ticket.wav", false)
	if packed != null:
		return packed
	var seconds := 0.5
	var frames := int(seconds * float(RATE))
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var t := float(i) / float(RATE)
		var beep := 0.0
		if t < 0.12:
			beep = sin(TAU * 1046.5 * t) * exp(-t / 0.06)
		elif t > 0.2 and t < 0.34:
			beep = sin(TAU * 1318.5 * (t - 0.2)) * exp(-(t - 0.2) / 0.06)
		var print_edge := 0.0
		if t > 0.34:
			print_edge = sin(TAU * 220.0 * t) * 0.2 * exp(-(t - 0.34) / 0.08)
		data.encode_s16(i * 2, int(clampf(beep * 0.5 + print_edge, -1.0, 1.0) * 32767.0))
	return _wav(data, frames, false)


func _loop(hz: float, seconds: float, partials: int) -> AudioStreamWAV:
	var cycles := maxi(int(round(hz * seconds)), 1)
	var frames := maxi(int(round(float(cycles) * float(RATE) / hz)), 64)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var t := float(i) / float(RATE)
		var sample := 0.0
		for p in range(1, partials + 1):
			sample += sin(TAU * hz * float(p) * t) / float(p)
		data.encode_s16(i * 2, int(clampf(sample * 0.28, -1.0, 1.0) * 32767.0))
	return _wav(data, frames, true)


func _wav(data: PackedByteArray, frames: int, looping: bool) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = data
	if looping:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = frames
	return stream
