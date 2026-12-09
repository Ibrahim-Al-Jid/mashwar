extends SceneTree
## The mix: five buses with the trims the mix is built on, a compressor and a limiter on Master and
## nothing over -1 dBFS, the radio on the music bus and the interface on its own, and a duck that
## steps the music back for the sounds a player must not miss, then lifts itself.
##   godot --headless --path . --script res://tests/audio_director_test.gd

var _checks := 0
var _failures := 0
var _ran := false
var _radio: Radio
var _audio: UiAudio


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== audio director test")
	AudioDirector.ensure()
	_radio = Radio.new()
	root.add_child(_radio)
	_radio.load_stations()
	_audio = UiAudio.new()
	root.add_child(_audio)
	_audio.load_table()


## The checks run on the first frame, because players added during _initialize are not on the tree
## yet and a player outside the tree refuses to play.
func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run()
	return false


func _run() -> void:
	# The buses, and where they send.
	for name in [AudioDirector.MUSIC, AudioDirector.UI, AudioDirector.ENGINE, AudioDirector.AMBIENCE]:
		var index := AudioServer.get_bus_index(name)
		check(index != -1, "the %s bus exists" % name)
		if index != -1:
			check(AudioServer.get_bus_send(index) == AudioDirector.MASTER, "%s sends to Master" % name)
	check(AudioDirector.bus(AudioDirector.MUSIC) == AudioDirector.MUSIC, "the music bus is asked for by name")
	check(AudioDirector.bus("Nope") == AudioDirector.MASTER, "a bus that does not exist falls back to Master")

	# Idempotent: asking twice does not stack a second set of buses or a second limiter.
	var count_before := AudioServer.bus_count
	AudioDirector.ensure()
	AudioDirector.ensure()
	check(AudioServer.bus_count == count_before, "a second ensure() adds nothing: %d buses" % AudioServer.bus_count)

	# The trims the mix is built on.
	for name in [AudioDirector.MUSIC, AudioDirector.UI, AudioDirector.ENGINE, AudioDirector.AMBIENCE]:
		var index := AudioServer.get_bus_index(name)
		if index == -1:
			continue
		var want := float(AudioDirector.TRIM_DB[name])
		check(is_equal_approx(AudioDirector.trim(name), want), "%s sits at %.1f dB" % [name, want])
		check(is_equal_approx(AudioServer.get_bus_volume_db(index), want), "%s's volume is that trim" % name)

	# Master: one compressor, one limiter, and the ceiling that keeps a phone speaker inside the format.
	var master := AudioServer.get_bus_index(AudioDirector.MASTER)
	var compressors := 0
	var limiters := 0
	var ceiling := 0.0
	var threshold := 0.0
	var ratio := 0.0
	for i in AudioServer.get_bus_effect_count(master):
		var effect := AudioServer.get_bus_effect(master, i)
		if effect is AudioEffectCompressor:
			compressors += 1
			threshold = (effect as AudioEffectCompressor).threshold
			ratio = (effect as AudioEffectCompressor).ratio
		elif effect is AudioEffectHardLimiter:
			limiters += 1
			ceiling = (effect as AudioEffectHardLimiter).ceiling_db
	check(compressors == 1, "Master has one compressor, not %d" % compressors)
	check(limiters == 1, "Master has one limiter, not %d" % limiters)
	check(is_equal_approx(ceiling, AudioDirector.CEILING_DB), "the limiter's ceiling is %.1f dBFS" % ceiling)
	check(is_equal_approx(threshold, AudioDirector.COMPRESSOR_THRESHOLD_DB), "compression starts at %.0f dB" % threshold)
	check(is_equal_approx(ratio, AudioDirector.COMPRESSOR_RATIO), "at a ratio of %.1f to 1" % ratio)

	# The players are on their own buses.
	check(_radio._player != null and _radio._player.bus == AudioDirector.MUSIC, "the radio plays on %s" % (_radio._player.bus if _radio._player != null else "nothing"))
	check(_audio.play("accept"), "the interface starts a sound")
	check(not _audio._players.is_empty() and _audio._players[0].bus == AudioDirector.UI, "the interface plays on %s" % (_audio._players[0].bus if not _audio._players.is_empty() else "nothing"))

	# A duck steps the music back by its own depth and leaves the trim where it was.
	var music := AudioServer.get_bus_index(AudioDirector.MUSIC)
	check(AudioDirector.duck(AudioDirector.MUSIC, -6.0, 30.0), "the music can be ducked")
	check(is_equal_approx(AudioServer.get_bus_volume_db(music), -12.0), "ducked to %.1f dB" % AudioServer.get_bus_volume_db(music))
	check(is_equal_approx(AudioDirector.trim(AudioDirector.MUSIC), -6.0), "the trim is still %.1f dB" % AudioDirector.trim(AudioDirector.MUSIC))
	check(is_equal_approx(AudioDirector.ducked_db(AudioDirector.MUSIC), -6.0), "the duck is %.1f dB deep" % AudioDirector.ducked_db(AudioDirector.MUSIC))

	# Two ducks that overlap keep the deeper one, and one release lifts it all.
	AudioDirector.duck(AudioDirector.MUSIC, -10.0, 30.0)
	check(is_equal_approx(AudioServer.get_bus_volume_db(music), -16.0), "the deeper duck wins: %.1f dB" % AudioServer.get_bus_volume_db(music))
	AudioDirector.unduck(AudioDirector.MUSIC)
	check(is_equal_approx(AudioServer.get_bus_volume_db(music), -6.0), "one release lifts it all: %.1f dB" % AudioServer.get_bus_volume_db(music))
	check(is_equal_approx(AudioDirector.ducked_db(AudioDirector.MUSIC), 0.0), "and nothing is left ducked")
	check(not AudioDirector.duck("Nope", -6.0, 1.0), "a bus that does not exist cannot be ducked")

	# A sound a player must not miss ducks the music; a menu click does not.
	_audio.play("accept")
	check(is_equal_approx(AudioDirector.ducked_db(AudioDirector.MUSIC), 0.0), "a menu click leaves the music alone")
	AudioDirector.unduck(AudioDirector.MUSIC)
	check(_audio.play("payout"), "the interface plays a payout")
	check(is_equal_approx(AudioDirector.ducked_db(AudioDirector.MUSIC), UiAudio.DUCK_DB), "the payout ducks the music by %.1f dB" % AudioDirector.ducked_db(AudioDirector.MUSIC))
	AudioDirector.unduck(AudioDirector.MUSIC)

	# And the duck lifts itself after its own time, without anyone calling unduck.
	AudioDirector.duck(AudioDirector.MUSIC, -6.0, 0.08)
	check(is_equal_approx(AudioServer.get_bus_volume_db(music), -12.0), "ducked for a tenth of a second: %.1f dB" % AudioServer.get_bus_volume_db(music))
	await Engine.get_main_loop().create_timer(0.25).timeout
	check(is_equal_approx(AudioServer.get_bus_volume_db(music), -6.0), "and lifts itself back to %.1f dB" % AudioServer.get_bus_volume_db(music))

	# What the mix costs to drive. The engine does not expose the mixer's own DSP time, so the number
	# that can be measured here is the cost of my side of it: a duck and a release, which happen on an
	# event and never per frame. A thousand of them is the whole budget for a busy minute.
	var started := Time.get_ticks_usec()
	for i in 1000:
		AudioDirector.duck(AudioDirector.MUSIC, -6.0, 0.0)
		AudioDirector.unduck(AudioDirector.MUSIC)
	var per_call := float(Time.get_ticks_usec() - started) / 2000.0
	check(per_call < 200.0, "a duck or a release costs %.1f us" % per_call)
	print("      mix cost: %.1f us per duck/release over 2000 calls" % per_call)

	# A pack file is read one way wherever it is read: through the import pipeline when the project has
	# imported it, straight off disk when it has not, and null when there is no file, so every caller
	# keeps its generated sound instead of going quiet.
	var wav := FileAccess.get_file_as_bytes("res://tests/fixtures/audio/tone_wav.fixture")
	var out := FileAccess.open("user://tone.wav", FileAccess.WRITE)
	check(out != null and wav.size() > 0, "a fixture WAV can be written where a pack file would go (%d bytes)" % wav.size())
	if out != null:
		out.store_buffer(wav)
		out.close()
	check(AudioDirector.pack_stream("user://tone.wav") is AudioStreamWAV, "a WAV that has not been imported is read off disk")
	check(AudioDirector.pack_stream("user://not_there.wav") == null, "a path with no file behind it is null, so the caller keeps its generated sound")
	check(AudioDirector.pack_stream("") == null, "and an empty path is null rather than an error")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://tone.wav"))

	var summary: Dictionary = AudioDirector.describe()
	print("      mix: %d buses, Master effects %s" % [summary["bus_count"], str(summary["master_effects"])])
	print("== audio director test: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)
