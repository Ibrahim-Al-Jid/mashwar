extends SceneTree
## The vehicle's voice: three engines that are tellable apart, pitch that follows speed and load, a
## tyre that is silent at rest, a skid only when the wheels lock at speed, a horn, and - the point of
## the whole file - silence when the vehicle is standing still rather than a loop at zero pitch.
## The engine also closes the duck 7.6 left open, and lets the music go when it settles.
##   godot --headless --path . --script res://tests/vehicle_audio_test.gd

var _checks := 0
var _failures := 0
var _ran := false
var _audio: VehicleAudio
var _vehicle: Vehicle


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== vehicle audio test")
	AudioDirector.ensure()
	_vehicle = VehicleSpec.make("motorcycle")
	root.add_child(_vehicle)
	_audio = VehicleAudio.new()
	root.add_child(_audio)
	_audio.load_table()
	_audio.setup(_vehicle)


## The checks run on the first frame, because the voices are players and a player outside the tree
## refuses to play. Time is driven by hand, so a tail of eight tenths of a second is eight calls.
func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run()
	return false


func _drive(delta: float, frames: int) -> void:
	for i in frames:
		_audio._process(delta)


func _run() -> void:
	check(_audio.table.get("vehicles", {}).size() == 3, "the table carries three vehicles")
	check(_audio.kind == "motorcycle", "the vehicle's own spec says which engine: %s" % _audio.kind)
	for name in ["Engine", "Tyre", "Skid", "Horn"]:
		var player := _audio.get_node_or_null(name) as AudioStreamPlayer
		check(player != null and player.bus == AudioDirector.ENGINE, "%s plays on the %s bus" % [name, AudioDirector.ENGINE if player != null else "missing"])
	var engine_voice: AudioStream = _audio._engine.stream
	check(engine_voice != null, "the engine has a stream")
	if engine_voice is AudioStreamOggVorbis:
		# The recorded engine from the pack: it must loop, and its seam is cut and crossfaded by the build.
		check((engine_voice as AudioStreamOggVorbis).loop, "the recorded engine loops")
		check(engine_voice.get_length() > 1.0, "and is a second or more long")
	else:
		var engine_wav := engine_voice as AudioStreamWAV
		check(engine_wav.loop_mode == AudioStreamWAV.LOOP_FORWARD, "the engine loop loops")
		# A loop that ends mid-cycle clicks once per revolution. Whole cycles means the seam is quiet.
		var seam := absi(engine_wav.data.decode_s16((engine_wav.loop_end - 1) * 2) - engine_wav.data.decode_s16(0))
		check(seam < 4000, "the engine loop ends where it began: seam of %d in 32767" % seam)

	# Standing still is silence.
	_vehicle.speed = 0.0
	_vehicle.throttle = 0.0
	_drive(0.1, 5)
	check(not _audio.is_engine_sounding(), "a vehicle standing still is silent, not a loop at zero pitch")
	check(not _audio._tyre.playing, "and has no tyre noise")

	# Under way: sound, and pitch that follows speed.
	_vehicle.speed = 8.0
	_vehicle.throttle = 1.0
	_audio._process(0.1)
	check(_audio.is_engine_sounding(), "a moving vehicle sounds")
	var slow_pitch := _audio.engine_pitch()
	var slow_db := _audio._engine.volume_db
	_vehicle.speed = 20.0
	_audio._process(0.1)
	check(_audio.engine_pitch() > slow_pitch, "faster is higher: %.2f then %.2f" % [slow_pitch, _audio.engine_pitch()])
	check(_audio._engine.volume_db > slow_db, "and louder: %.1f dB then %.1f dB" % [slow_db, _audio._engine.volume_db])

	# Load: the same speed sits higher with weight in the back.
	_vehicle.speed = 10.0
	_vehicle.throttle = 0.15
	_vehicle.load_fraction = 0.0
	_audio._process(0.1)
	var light := _audio.engine_pitch()
	_vehicle.throttle = 1.0
	_vehicle.load_fraction = 1.0
	_audio._process(0.1)
	check(_audio.engine_pitch() > light, "a loaded vehicle works harder: %.2f then %.2f" % [light, _audio.engine_pitch()])

	# The tail: it keeps sounding just after stopping, revs down, then goes quiet.
	_vehicle.speed = 0.0
	_vehicle.throttle = 0.0
	_vehicle.load_fraction = 0.0
	_audio._process(0.1)
	check(_audio.is_engine_sounding(), "the engine still sounds a moment after stopping")
	var at_stop := _audio.engine_pitch()
	_audio._process(0.4)
	check(_audio.engine_pitch() < at_stop, "and revs down: %.2f then %.2f" % [at_stop, _audio.engine_pitch()])
	_drive(0.1, 10)
	check(not _audio.is_engine_sounding(), "then it is silent at the light")

	# Tyre under way, and nothing at walking pace.
	_vehicle.speed = 0.2
	_vehicle.throttle = 0.4
	_drive(0.1, 12)
	check(not _audio._tyre.playing, "walking pace has no tyre noise")
	_vehicle.speed = 15.0
	_vehicle.throttle = 1.0
	_audio._process(0.1)
	check(_audio._tyre.playing, "tyre noise under way")

	# A skid is locked wheels at speed, and a slow stop does not squeal.
	_vehicle.braking = true
	_vehicle.speed = 12.0
	_audio._process(0.1)
	check(_audio._skid.playing, "locked wheels at 12 m/s skid")
	_vehicle.speed = 2.0
	_audio._process(0.1)
	check(not _audio._skid.playing, "the same braking at 2 m/s does not squeal")
	_vehicle.braking = false

	# The horn.
	check(_audio.horn(), "the horn sounds")
	check(_audio._horn.playing, "and it is playing")
	check(not ((_audio._horn.stream is AudioStreamWAV) and (_audio._horn.stream as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD), "the horn is a one-shot, not a loop")

	# The engine closes 7.6's duck, and lets the music go when it settles.
	AudioDirector.unduck(AudioDirector.MUSIC)
	_vehicle.speed = 24.0
	_vehicle.throttle = 1.0
	_audio._process(0.1)
	check(AudioDirector.ducked_db(AudioDirector.MUSIC) < 0.0, "a hard-working engine steps the music back to %.1f dB" % AudioDirector.ducked_db(AudioDirector.MUSIC))
	_vehicle.speed = 0.0
	_vehicle.throttle = 0.0
	_vehicle.braking = false
	_drive(0.1, 30)
	check(is_equal_approx(AudioDirector.ducked_db(AudioDirector.MUSIC), 0.0), "and lets it go at the light")
	check(not _audio.is_engine_sounding(), "with the engine silent")

	# One loop built once: a hundred frames do not build a hundred streams.
	var engine_stream: AudioStream = _audio._engine.stream
	var tyre_stream: AudioStream = _audio._tyre.stream
	_vehicle.speed = 12.0
	_vehicle.throttle = 0.6
	_drive(0.016, 100)
	check(_audio._engine.stream == engine_stream, "the engine loop is built once, not per frame")
	check(_audio._tyre.stream == tyre_stream, "so is the tyre's")

	# A second vehicle gets its own voice, from its own row.
	var bus := VehicleSpec.make("microbus")
	root.add_child(bus)
	var second := VehicleAudio.new()
	root.add_child(second)
	second.load_table()
	second.setup(bus)
	check(second.kind == "microbus", "a microbus asks for the microbus row: %s" % second.kind)
	check(second._engine.stream != engine_stream, "and does not share the motorcycle's engine loop")
	check(second.get_node("Engine") != _audio.get_node("Engine"), "each vehicle has its own voices")

	print("== vehicle audio test: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)
