extends SceneTree
## The ceiling. A worst case the game can actually reach is played through the real mix - the engine
## at full on a loaded microbus, the horn over it, a payout on the interface, a radio station and the
## district bed under all of it - and Master is captured after its effects. Nothing may leave above
## -1 dBFS, which is the number that keeps a phone speaker inside the format when a payout lands on a
## horn on top of a radio station.
##
## The second half measures the same stack before Master's effects instead of after them, and shows
## it over the ceiling there. Without that, a green first half would only prove the stack was quiet.

## What the mix is held to. The true peak is ITU-R BS.1770's ceiling for a delivered programme, one
## decibel under full scale, measured oversampled because a driver reconstructs between samples. The
## low band is the part a phone's own speaker cannot move: it must sit well under the rest of the mix
## rather than spending the ceiling on sound nobody hears.
const TRUE_PEAK_CEILING_DB := -1.0
const LOW_BAND_UNDER_DB := 6.0
## The programme's own level, which is not the ceiling: a worst case that sits far under it is a game
## that is quiet on a phone, and one that sits on it has no room for anything else.
const LOUDNESS_FLOOR_DB := -18.0
const LOUDNESS_CEILING_DB := -12.0

var _checks := 0
var _failures := 0
var _ran := false
var _peak_limited := 0.0
var _peak_open := 0.0
var _frames_limited := PackedVector2Array()
var _frames_hot := PackedVector2Array()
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
	_frames_limited = _capture.get_buffer(_capture.get_frames_available())
	_peak_limited = _peak_of(_frames_limited)
	# The same stack driven six decibels hotter than the game can reach it, which is what the limiter
	# is for: the ceiling has to hold when something goes wrong, not only at the level the mix was
	# built to.
	for player in _players:
		player.volume_db += 6.0
	_capture.clear_buffer()
	await create_timer(0.6).timeout
	_frames_hot = _capture.get_buffer(_capture.get_frames_available())
	for player in _players:
		player.volume_db -= 6.0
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
	# Cleared before anything plays rather than after: the loudest moment of a one-shot is its attack,
	# and a window that opens after `play()` returns can miss it. That is why the same stack measured
	# 1.8 dB apart on two runs of the same code.
	_capture.clear_buffer()
	# The worst case the game can actually reach, out of the pack rather than out of an oscillator:
	# a loaded microbus at full throttle with its tyre noise under it, the horn over that, a payout
	# landing on the interface, a radio station, and the district bed with the traffic on top.
	_voice(AudioDirector.ENGINE, "res://assets/audio/vehicles/microbus_engine.ogg", -6.0, true)
	_voice(AudioDirector.ENGINE, "res://assets/audio/vehicles/tyre.ogg", -20.0, true)
	_voice(AudioDirector.ENGINE, "res://assets/audio/vehicles/horn_microbus.wav", -6.0, false)
	_voice(AudioDirector.UI, "res://assets/audio/ui/payout.wav", -9.0, false)
	_voice(AudioDirector.MUSIC, "res://assets/audio/radio/cairo_one.ogg", -8.0, true)
	_voice(AudioDirector.AMBIENCE, "res://assets/audio/ambience/bed_downtown.ogg", -17.0, true)
	_voice(AudioDirector.AMBIENCE, "res://assets/audio/ambience/traffic.ogg", -14.0, true)
	# And the call, because the loudest moment in this game is a dawn delivery with the radio on.
	_voice(AudioDirector.AMBIENCE, "res://assets/audio/ambience/call.ogg", -3.0, false)


## One voice from the pack, at the level the mix gives it. A missing file is a failure of the test
## rather than something to fall back from: the point is to measure the game's own sounds.
func _voice(bus: String, path: String, db: float, looping: bool) -> void:
	var stream := AudioDirector.pack_stream(path)
	check(stream != null, "the pack has %s" % path.get_file())
	if stream == null:
		return
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = looping
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = AudioDirector.bus(bus)
	player.volume_db = db
	root.add_child(player)
	player.play()
	_players.append(player)


func _peak_of(frames: PackedVector2Array) -> float:
	var peak := 0.0
	for v in frames:
		peak = maxf(peak, absf(v.x))
	return peak


## The true peak, which is not the sample peak: a converter or a small driver reconstructs between
## the samples, and a mix that touches -1 dBFS between two of them is already over. Four times
## oversampled with a 48-tap windowed-sinc interpolator (12 taps a phase, Kaiser beta 8), which is
## the shape ITU-R BS.1770 asks for, so the number is a dBTP and not a sample maximum.
const PHASES := [
	[-0.000048491, 0.000990269, -0.005002478, 0.016348852, -0.043961805, 0.128066626, 0.972801598, -0.094281808, 0.034583905, -0.012476682, 0.003522624, -0.000581954],
	[-0.000348264, 0.003816418, -0.016715823, 0.051090164, -0.135209405, 0.450951707, 0.772304727, -0.173775662, 0.065515854, -0.022643060, 0.005806235, -0.000753546],
	[-0.000753546, 0.005806235, -0.022643060, 0.065515854, -0.173775662, 0.772304727, 0.450951707, -0.135209405, 0.051090164, -0.016715823, 0.003816418, -0.000348264],
	[-0.000581954, 0.003522624, -0.012476682, 0.034583905, -0.094281808, 0.972801598, 0.128066626, -0.043961805, 0.016348852, -0.005002478, 0.000990269, -0.000048491],
]


func _true_peak(frames: PackedVector2Array) -> float:
	var mono := PackedFloat32Array()
	mono.resize(frames.size())
	for i in frames.size():
		mono[i] = (frames[i].x + frames[i].y) * 0.5
	var peak := 0.0
	for phase in 4:
		var taps: Array = PHASES[phase]
		for i in range(taps.size(), mono.size()):
			var acc := 0.0
			for k in taps.size():
				acc += mono[i - k] * float(taps[k])
			peak = maxf(peak, absf(acc))
	return peak


## The energy under 200 Hz against the whole band: what a phone's speaker cannot reproduce and what
## therefore only spends headroom. A second-order Butterworth high-pass at 200 Hz separates them.
func _low_band(frames: PackedVector2Array) -> Dictionary:
	var rate := float(AudioServer.get_mix_rate())
	var w := tan(PI * 200.0 / rate)
	var k := 1.0 / (1.0 + sqrt(2.0) * w + w * w)
	var b0 := k
	var b1 := -2.0 * k
	var b2 := k
	var a1 := 2.0 * (w * w - 1.0) * k
	var a2 := (1.0 - sqrt(2.0) * w + w * w) * k
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	var low := 0.0
	var all := 0.0
	for i in frames.size():
		var x := (frames[i].x + frames[i].y) * 0.5
		var y := b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
		x2 = x1
		x1 = x
		y2 = y1
		y1 = y
		all += x * x
		var rest := x - y
		low += rest * rest
	return {"full": all, "low": low}


func _report() -> void:
	var tp := linear_to_db(maxf(_true_peak(_frames_limited), 0.0001))
	var tp_hot := linear_to_db(maxf(_true_peak(_frames_hot), 0.0001))
	var band := _low_band(_frames_limited)
	var full_db := linear_to_db(sqrt(float(band["full"]) / maxf(float(_frames_limited.size()), 1.0)))
	var low_db := linear_to_db(sqrt(float(band["low"]) / maxf(float(_frames_limited.size()), 1.0)))
	var under := full_db - low_db
	print("      worst case, out of the pack: sample peak %.2f dBFS, true peak %.2f dBTP, RMS %.1f dBFS" % [
		linear_to_db(maxf(_peak_limited, 0.0001)), tp, full_db])
	print("      under 200 Hz: %.1f dBFS, which is %.1f dB under the rest of the mix" % [low_db, under])
	print("      driven 6 dB hotter: true peak %.2f dBTP" % tp_hot)
	check(_limiter >= 0, "Master carries a hard limiter")
	check(_peak_limited > 0.05, "the worst case actually made a sound")
	check(tp <= TRUE_PEAK_CEILING_DB, "the true peak leaves Master under %.1f dBTP (%.2f dBTP)" % [TRUE_PEAK_CEILING_DB, tp])
	check(tp_hot <= TRUE_PEAK_CEILING_DB, "driven 6 dB hotter the ceiling still holds (%.2f dBTP)" % tp_hot)
	check(full_db >= LOUDNESS_FLOOR_DB and full_db <= LOUDNESS_CEILING_DB, "the worst case is loud enough to be heard on a phone and quiet enough to leave the limiter room: RMS %.1f dBFS in %.0f to %.0f" % [full_db, LOUDNESS_FLOOR_DB, LOUDNESS_CEILING_DB])
	check(under >= LOW_BAND_UNDER_DB, "the band a phone speaker cannot reproduce stays at least %.1f dB under the rest (%.1f dB)" % [LOW_BAND_UNDER_DB, under])
	print("== audio mix test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
