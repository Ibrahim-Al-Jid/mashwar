class_name VehicleAudio
extends Node
## The vehicle's own voice: an engine pitched by speed and load, tyre noise under it, a skid when the
## wheels are locked, and a horn. It reads Vehicle's public state and changes nothing on it.
##
## Standing still is silence, not a loop at zero pitch. A parked vehicle in this game is a vehicle
## whose driver is reading a job, and an idle that hums through the whole of it would be the loudest
## thing in the mix at exactly the moment nothing is happening. What there is instead is a short tail:
## when the vehicle stops the engine keeps sounding for less than a second while it revs down, then
## goes quiet. If 7.1's pack ever brings an idle loop, that is the decision to revisit, and this is
## the file to revisit it in.
##
## The engine also closes the duck 7.6 left open: while the vehicle is working hard the music bus
## steps back, and when it settles the station comes back.

const TABLE_PATH := "res://data/audio/vehicles.json"
const MIX_BUS := "Engine"
const RATE := 22050
## Below this the vehicle is standing: the plan's own speeds are metres per second and a walking
## pace is 1.4, so a third of a metre per second is stopped with the noise of the world around it.
const STOP_SPEED := 0.3
## How long the engine sounds after the vehicle stops, so the cut is a rev-down and not a switch.
const IDLE_TAIL_SECONDS := 0.8
## Locked wheels only matter above this, or a car braking at a junction squeals at every stop.
const SKID_SPEED := 6.0

var vehicle: Vehicle = null
var table: Dictionary = {}
var kind := ""
var enabled := true
var engine_db := 0.0

var _engine: AudioStreamPlayer
var _tyre: AudioStreamPlayer
var _skid: AudioStreamPlayer
var _horn: AudioStreamPlayer
var _still_for := 0.0
## What the engine was last being asked for, so the tail can rev down from there rather than snap to
## the floor.
var _last_fraction := 0.0
var _last_load := 0.0
var _skidding := false
var _duck_clock := 0.0
var _ducking := false


func load_table(path: String = TABLE_PATH) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	table = JSON.parse_string(file.get_as_text())
	file.close()
	return typeof(table) == TYPE_DICTIONARY


## Take the vehicle to speak for. The kind comes from the vehicle's own spec, so a new vehicle is a
## row in the table rather than a branch in here.
func setup(new_vehicle: Vehicle) -> void:
	vehicle = new_vehicle
	if table.is_empty():
		load_table()
	kind = String(vehicle.spec.get("id", "")) if vehicle != null else ""
	if not table.get("vehicles", {}).has(kind):
		kind = String(table.get("vehicles", {}).keys()[0]) if not table.get("vehicles", {}).is_empty() else ""
	_build_voices()


## How many times the horn has been started, so a test (or a report) can tell one sound from a
## sound restarted every frame.
var horn_starts := 0
var _horn_held := false


## The horn is the one thing the driver does on purpose, so it is a call and not a state.
func horn() -> bool:
	if _horn == null or not enabled:
		return false
	_horn.stop()
	_horn.play()
	horn_starts += 1
	return true


## The call for a key or a touch button to make every frame with whether it is down. The horn
## starts on the press and not again while it is held: a held key firing every frame would restart
## the sound sixty times a second. Releasing and pressing again sounds it again. Returns true on
## the frame that started it.
func set_horn_held(held: bool) -> bool:
	var rising := held and not _horn_held
	_horn_held = held
	if rising:
		return horn()
	# Letting go cuts the horn: a honk lasts as long as the key, not as long as the file.
	if not held and _horn != null and _horn.playing:
		_horn.stop()
	return false


func is_horn_sounding() -> bool:
	return _horn != null and _horn.playing


func is_engine_sounding() -> bool:
	return _engine != null and _engine.playing


func engine_pitch() -> float:
	return _engine.pitch_scale if _engine != null else 0.0


func _build_voices() -> void:
	if _engine == null:
		AudioDirector.ensure()
		var bus := AudioDirector.bus(MIX_BUS)
		_engine = _player("Engine", bus)
		_tyre = _player("Tyre", bus)
		_skid = _player("Skid", bus)
		_horn = _player("Horn", bus)
	var row: Dictionary = table.get("vehicles", {}).get(kind, {})
	var engine: Dictionary = table.get("engine", {})
	var base_hz := float(row.get("base_hz", 70.0))
	engine_db = float(row.get("engine_db", 0.0))
	# The recorded file where the pack has one, the synthesised stand-in where it does not.
	_engine.stream = _pack("%s_engine.ogg" % kind, true)
	if _engine.stream == null:
		_engine.stream = _loop(base_hz, float(engine.get("loop_seconds", 0.5)), 3)
	_tyre.stream = _pack("tyre.ogg", true)
	if _tyre.stream == null:
		_tyre.stream = _loop_noise(0.6, 0.35)
	_skid.stream = _pack("skid.ogg", true)
	if _skid.stream == null:
		_skid.stream = _loop_noise(0.4, 0.9)
	_horn.stream = _pack("horn_%s.wav" % kind, false)
	if _horn.stream == null:
		_horn.stream = _horn_tone(row.get("horn_hz", [330.0, 415.0]))


## One file from the pack, looped when it is a bed, or null when it is not there.
func _pack(file: String, looping: bool) -> AudioStream:
	var stream := AudioDirector.pack_stream("res://assets/audio/vehicles/" + file)
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = looping
	return stream


func _player(node_name: String, bus: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = node_name
	player.bus = bus
	player.volume_db = -80.0
	add_child(player)
	return player


func _process(delta: float) -> void:
	if vehicle == null or _engine == null or not enabled:
		return
	var speed := absf(vehicle.speed)
	var top := maxf(VehicleSpec.top_speed_mps(vehicle.spec), 1.0)
	var fraction := clampf(speed / top, 0.0, 1.0)
	# Load is what the engine is being asked for: the pedal, and the weight in the back.
	var load := clampf(vehicle.throttle * 0.7 + vehicle.load_fraction * 0.3, 0.0, 1.0)
	var working := speed > STOP_SPEED or load > 0.05

	if working:
		_still_for = 0.0
		_last_fraction = fraction
		_last_load = load
		_sound_engine(fraction, load)
	elif not _engine.playing:
		# An engine that was never started has no tail to run: a vehicle waiting at the kerb before
		# the player gets in is silent from the first frame, not revving down from nothing.
		_still_for = IDLE_TAIL_SECONDS
	else:
		_still_for += delta
		if _still_for >= IDLE_TAIL_SECONDS:
			_stop_engine()
		else:
			# The tail: the revs fall from where they were and the volume with them, so the engine
			# dies away instead of stopping on a frame.
			var left := 1.0 - _still_for / IDLE_TAIL_SECONDS
			_sound_engine(_last_fraction * left, _last_load * left, left)

	_sound_tyre(fraction, working)
	_sound_skid(speed, working)
	_duck(delta, fraction, load, working)


func _sound_engine(fraction: float, load: float, gain: float = 1.0) -> void:
	var engine: Dictionary = table.get("engine", {})
	var floor_pitch := float(engine.get("floor_pitch", 0.7))
	var top_pitch := float(engine.get("top_pitch", 2.3))
	# Speed sets most of the pitch and load the rest: the same 40 km/h sounds different in a loaded
	# microbus than in an empty one, which is the whole of what "hear the load" means.
	var band := clampf(fraction * 0.75 + load * 0.25, 0.0, 1.0)
	_engine.pitch_scale = lerpf(floor_pitch, top_pitch, band)
	var idle_db := float(engine.get("idle_db", -26.0))
	var full_db := float(engine.get("full_db", -8.0))
	_engine.volume_db = lerpf(idle_db, full_db, clampf(fraction * 0.6 + load * 0.4, 0.0, 1.0)) + engine_db
	if gain < 1.0:
		_engine.volume_db += linear_to_db(maxf(gain, 0.001))
	if not _engine.playing:
		_engine.play()


func _stop_engine() -> void:
	if _engine.playing:
		_engine.stop()


func _sound_tyre(fraction: float, working: bool) -> void:
	var tyre: Dictionary = table.get("tyre", {})
	var quiet := -80.0
	if not working or fraction < 0.02:
		if _tyre.playing:
			_tyre.stop()
		return
	_tyre.pitch_scale = clampf(0.8 + fraction * 0.6, 0.8, 1.6)
	_tyre.volume_db = lerpf(quiet, float(tyre.get("max_db", -20.0)), clampf(fraction * 2.5, 0.0, 1.0))
	if not _tyre.playing:
		_tyre.play()


func _sound_skid(speed: float, working: bool) -> void:
	var skid: Dictionary = table.get("skid", {})
	var locking := working and vehicle.braking and speed > float(skid.get("speed_mps", SKID_SPEED))
	if locking and not _skidding:
		_skidding = true
		_skid.volume_db = float(skid.get("db", -14.0))
		_skid.play()
	elif not locking and _skidding:
		_skidding = false
		_skid.stop()


## The engine steps the music back while it is working hard, and lets it go when it settles. The
## duck is refreshed while it lasts rather than re-issued every frame, because a duck per frame is a
## timer per frame.
func _duck(delta: float, fraction: float, load: float, working: bool) -> void:
	var duck: Dictionary = table.get("duck", {})
	var loud := working and (fraction > float(duck.get("speed_fraction", 0.35)) or load > 0.5)
	var db := float(duck.get("db", -6.0))
	var seconds := float(duck.get("seconds", 1.0))
	if loud:
		_duck_clock -= delta
		# Re-issue when the duck has run out under us as well as on the clock: something else may have
		# lifted the music, and a station that comes back while the engine is still working is the
		# hole this refresh exists to close.
		if not _ducking or _duck_clock <= 0.0 or is_zero_approx(AudioDirector.ducked_db(AudioDirector.MUSIC)):
			AudioDirector.duck(AudioDirector.MUSIC, db, seconds)
			_ducking = true
			_duck_clock = float(duck.get("refresh_seconds", 0.8))
	elif _ducking:
		AudioDirector.unduck(AudioDirector.MUSIC)
		_ducking = false
		_duck_clock = 0.0


## A stacked harmonic loop: the fundamental with two partials over it, which is a rough engine and
## the placeholder the pack replaces.
func _loop(hz: float, seconds: float, partials: int) -> AudioStreamWAV:
	# Whole cycles only: a loop that ends mid-cycle clicks once per revolution, which on an engine
	# loop is a tick you hear over the engine itself.
	var cycles := maxi(int(round(hz * seconds)), 1)
	var frames := maxi(int(round(float(cycles) * float(RATE) / hz)), 64)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var t := float(i) / float(RATE)
		var sample := 0.0
		for p in range(1, partials + 1):
			sample += sin(TAU * hz * float(p) * t) / float(p)
		sample = clampf(sample * 0.32, -1.0, 1.0)
		data.encode_s16(i * 2, int(sample * 32767.0))
	return _wav(data, frames, true)


## Noise smoothed once, which is a hiss rather than a click: tyre roar and a skid are the same
## generator at two different smoothings.
func _loop_noise(seconds: float, smoothing: float) -> AudioStreamWAV:
	var frames := maxi(int(seconds * float(RATE)), 64)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(smoothing * 1000.0)
	var last := 0.0
	for i in frames:
		last = lerpf(last, rng.randf_range(-1.0, 1.0), 1.0 - smoothing)
		data.encode_s16(i * 2, int(clampf(last, -1.0, 1.0) * 32767.0))
	return _wav(data, frames, true)


func _horn_tone(hz: Array) -> AudioStreamWAV:
	var seconds := 0.45
	var frames := int(seconds * float(RATE))
	var data := PackedByteArray()
	data.resize(frames * 2)
	var low := float(hz[0]) if hz.size() > 0 else 330.0
	var high := float(hz[1]) if hz.size() > 1 else low * 1.26
	for i in frames:
		var t := float(i) / float(RATE)
		# A square-edged envelope with short ramps: a horn is either on or off, not a swell.
		var envelope := minf(minf(t / 0.01, 1.0), minf((seconds - t) / 0.03, 1.0))
		var sample := (sin(TAU * low * t) + sin(TAU * high * t)) * 0.5 * maxf(envelope, 0.0)
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32767.0))
	return _wav(data, frames, false)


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
