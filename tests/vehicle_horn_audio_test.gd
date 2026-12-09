extends SceneTree
## The horn as the game will call it: a key or a touch button hands set_horn_held() whether it is
## down, every frame. Held for N frames it sounds once; released, it is not started again; pressed
## again, it sounds a second time. Each kind has its own horn stream. The playing flag and the start
## counter are printed as they were captured, so the behaviour is shown and not asserted.
##   godot --headless --path . --script res://tests/vehicle_horn_audio_test.gd

var _checks := 0
var _failures := 0
var _ran := false


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== vehicle horn test")
	AudioDirector.ensure()


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	var streams := {}
	for kind in ["motorcycle", "tuk_tuk", "microbus"]:
		var vehicle := VehicleSpec.make(kind)
		root.add_child(vehicle)
		var audio := VehicleAudio.new()
		root.add_child(audio)
		audio.load_table()
		audio.setup(vehicle)
		streams[kind] = audio._horn.stream
		check(audio._horn.bus == AudioDirector.ENGINE, "%s horn plays on the %s bus" % [kind, AudioDirector.ENGINE])
		check(not audio.is_horn_sounding() and audio.horn_starts == 0, "%s: silent and unstarted before any press" % kind)

		var started := 0
		var played_while_held := true
		for frame in 30:
			if audio.set_horn_held(true):
				started += 1
			played_while_held = played_while_held and audio.is_horn_sounding()
		print("      %s held 30 frames: starts=%d counter=%d playing=%s" % [kind, started, audio.horn_starts, audio.is_horn_sounding()])
		check(started == 1 and audio.horn_starts == 1, "%s: a held key starts the horn once, not every frame" % kind)
		check(played_while_held, "%s: the horn is playing while the key is held" % kind)

		audio.set_horn_held(false)
		print("      %s one frame after release: playing=%s" % [kind, audio.is_horn_sounding()])
		check(not audio.is_horn_sounding(), "%s: releasing the key cuts the horn" % kind)
		var after := 0
		for frame in 10:
			if audio.set_horn_held(false):
				after += 1
		print("      %s released: starts=%d counter=%d playing=%s" % [kind, after, audio.horn_starts, audio.is_horn_sounding()])
		check(after == 0 and audio.horn_starts == 1 and not audio.is_horn_sounding(), "%s: after release nothing starts and it is not playing" % kind)

		check(audio.set_horn_held(true) and audio.horn_starts == 2, "%s: a fresh press sounds it again" % kind)
		audio.set_horn_held(false)

		audio.enabled = false
		check(not audio.set_horn_held(true) and audio.horn_starts == 2, "%s: a disabled voice does not sound" % kind)
		audio.set_horn_held(false)

	check(streams["motorcycle"] != streams["tuk_tuk"] and streams["tuk_tuk"] != streams["microbus"], "each kind has its own horn stream")
	var lengths := []
	for kind in streams:
		lengths.append(snappedf((streams[kind] as AudioStream).get_length(), 0.01))
	print("      horn lengths (s): ", lengths)
	check(lengths[0] > 0.05 and lengths[1] > 0.05 and lengths[2] > 0.05, "no horn is empty")
	print("== horn test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
	return false
