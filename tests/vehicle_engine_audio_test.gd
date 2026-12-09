extends SceneTree
## The engine per kind, driven the way main.gd will drive it: set the vehicle's speed, throttle and
## load, let _process run, and read what the audio path did. Printed as captured: the stream, the
## playing flag, the pitch and the volume at rest, at half speed and at full speed, and with the
## same speed empty and loaded.
##   godot --headless --path . --script res://tests/vehicle_engine_audio_test.gd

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
	print("== vehicle engine test")
	AudioDirector.ensure()


func _drive(audio: VehicleAudio, vehicle: Vehicle, speed: float, throttle: float, load: float, seconds: float) -> void:
	vehicle.speed = speed
	vehicle.throttle = throttle
	vehicle.load_fraction = load
	for i in int(seconds / 0.1):
		audio._process(0.1)


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	var streams := []
	for kind in ["motorcycle", "tuk_tuk", "microbus"]:
		var vehicle := VehicleSpec.make(kind)
		root.add_child(vehicle)
		var audio := VehicleAudio.new()
		root.add_child(audio)
		audio.load_table()
		audio.setup(vehicle)
		var top := VehicleSpec.top_speed_mps(vehicle.spec)
		streams.append(audio._engine.stream)

		_drive(audio, vehicle, 0.0, 0.0, 0.0, 2.0)
		print("      %s at rest: playing=%s" % [kind, audio.is_engine_sounding()])
		check(not audio.is_engine_sounding(), "%s: silent at rest" % kind)

		_drive(audio, vehicle, top * 0.5, 0.6, 0.0, 0.5)
		var half_pitch := audio.engine_pitch()
		var half_db := audio._engine.volume_db
		_drive(audio, vehicle, top, 1.0, 0.0, 0.5)
		var full_pitch := audio.engine_pitch()
		print("      %s half: playing=%s pitch=%.2f db=%.1f | full: pitch=%.2f db=%.1f bus=%s" % [kind, audio.is_engine_sounding(), half_pitch, half_db, full_pitch, audio._engine.volume_db, audio._engine.bus])
		check(audio.is_engine_sounding() and audio._engine.bus == AudioDirector.ENGINE, "%s: sounding on the Engine bus at speed" % kind)
		check(full_pitch > half_pitch, "%s: pitch rises with speed" % kind)

		_drive(audio, vehicle, top * 0.5, 0.6, 0.0, 0.5)
		var empty_db := audio._engine.volume_db
		var empty_pitch := audio.engine_pitch()
		_drive(audio, vehicle, top * 0.5, 0.6, 1.0, 0.5)
		print("      %s same speed empty vs loaded: pitch %.2f -> %.2f, db %.1f -> %.1f" % [kind, empty_pitch, audio.engine_pitch(), empty_db, audio._engine.volume_db])
		check(audio.engine_pitch() > empty_pitch and audio._engine.volume_db > empty_db, "%s: the load can be heard (7.1)" % kind)

		_drive(audio, vehicle, 0.0, 0.0, 0.0, 2.0)
		check(not audio.is_engine_sounding(), "%s: quiet again after the tail" % kind)

	check(streams[0] != streams[1] and streams[1] != streams[2] and streams[0] != streams[2], "each kind has its own engine stream")
	print("== engine test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
	return false
