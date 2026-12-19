extends SceneTree
## The ceiling. A worst case the game can actually reach is played through the real mix - the engine
## at full on a loaded microbus, the horn over it, a payout on the interface, a radio station and the
## district bed under all of it - and Master is captured after its effects. Nothing may leave above
## -1 dBFS, which is the number that keeps a phone speaker inside the format when a payout lands on a
## horn on top of a radio station.
##
## The second half measures the same stack before Master's effects instead of after them, and shows
## it over the ceiling there. Without that, a green first half would only prove the stack was quiet.

var _checks := 0
var _failures := 0
var _ran := false
var _peak_limited := 0.0
var _peak_open := 0.0
var _capture: AudioEffectCapture
var _players: Array[AudioStreamPlayer] = []
var _limiter := -1


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run()
	return false


func _run() -> void:
	_start()
	await create_timer(0.6).timeout
	_peak_limited = _read()
	# The same stack measured before the chain instead of after it: the capture moves to the front of
	# Master, so what it reads is what the buses hand the compressor and the limiter.
	var at := AudioServer.get_bus_effect_count(0) - 1
	AudioServer.swap_bus_effects(0, at, 0)
	_capture.clear_buffer()
	await create_timer(0.6).timeout
	_peak_open = _read()
	_report()


func _start() -> void:
	print("== audio mix test")
	AudioDirector.ensure()
	var master := AudioServer.get_bus_index("Master")
	for i in AudioServer.get_bus_effect_count(master):
		if AudioServer.get_bus_effect(master, i) is AudioEffectHardLimiter:
			_limiter = i
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 4.0
	AudioServer.add_bus_effect(master, _capture)
	# A loaded microbus at full throttle: the loudest the engine row goes, plus its own +2 dB.
	_voice(AudioDirector.ENGINE, -6.0, 22050.0, 62.0, 0.8)
	_voice(AudioDirector.ENGINE, -3.0, 22050.0, 392.0, 0.9)
	_voice(AudioDirector.UI, -9.0, 22050.0, 990.0, 0.8)
	_voice(AudioDirector.MUSIC, -8.0, 22050.0, 196.0, 0.9)
	_voice(AudioDirector.AMBIENCE, -17.0, 22050.0, 58.0, 0.9)
	_capture.clear_buffer()


func _voice(bus: String, db: float, rate: float, hz: float, gain: float) -> void:
	var frames := int(rate)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		data.encode_s16(i * 2, int(sin(TAU * hz * float(i) / rate) * gain * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = int(rate)
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = frames
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = AudioDirector.bus(bus)
	player.volume_db = db
	root.add_child(player)
	player.play()
	_players.append(player)


func _read() -> float:
	var frames := _capture.get_buffer(_capture.get_frames_available())
	var peak := 0.0
	for v in frames:
		peak = maxf(peak, absf(v.x))
	return peak


func _report() -> void:
	var ceiling := db_to_linear(-1.0)
	print("      worst case through the mix: peak %.3f (%.2f dBFS) over %d frames" % [_peak_limited, linear_to_db(maxf(_peak_limited, 0.0001)), _capture.get_frames_available()])
	print("      the same stack before the compressor and limiter: peak %.3f (%.2f dBFS)" % [_peak_open, linear_to_db(maxf(_peak_open, 0.0001))])
	check(_limiter >= 0, "Master carries a hard limiter")
	check(_peak_limited > 0.05, "the worst case actually made a sound")
	check(_peak_limited <= ceiling, "nothing leaves Master above -1 dBFS")
	check(_peak_open > ceiling, "before the chain the same stack is over the ceiling, so the chain is what holds it")
	print("== audio mix test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
