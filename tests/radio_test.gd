extends SceneTree
## The radio: two stations from the table, a loop built when the pack's file is not there, one
## button that cycles off, station, station, off, silence when it is off, the station it was left
## on surviving the store, and the loop being one stream rather than something rebuilt per frame.
##   godot --headless --path . --script res://tests/radio_test.gd

const TEST_PATH := "user://radio_test_settings.cfg"

var _checks := 0
var _failures := 0
var _radio: Radio
var _store: Settings
var _ran := false


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== radio test")
	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(TEST_PATH)
	_store = Settings.new()
	_store.read(TEST_PATH)
	_radio = Radio.new()
	root.add_child(_radio)
	_radio.load_stations()
	_radio.adopt(_store)


## The checks run on the first frame, because a player added during _initialize is not on the tree
## yet and an AudioStreamPlayer outside the tree refuses to play.
func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	var radio := _radio

	check(radio.stations.size() == 2, "the table carries 2 stations")
	check(radio.station_name() == "Cairo One", "the first station is %s" % radio.station_name())
	check(not radio.on, "the radio starts off")
	check(radio.label_text() == "Radio: off", "the button reads %s" % radio.label_text())

	var built := 0
	var empty := 0
	var looping := 0
	for station in radio.stations:
		var stream: AudioStream = station["stream"]
		if stream == null:
			empty += 1
			continue
		var wav := stream as AudioStreamWAV
		if wav == null:
			continue
		built += 1
		if wav.data.size() == 0:
			empty += 1
		if wav.loop_mode == AudioStreamWAV.LOOP_FORWARD and wav.loop_end > 0:
			looping += 1
	check(built == 2, "both stations have a stream")
	check(empty == 0, "neither stream is empty")
	check(looping == 2, "both streams loop forward over their whole length")

	# One press: on, at the first station.
	check(radio.cycle(), "one press turns the radio on")
	check(radio.on and radio.station_name() == "Cairo One", "on is %s" % radio.station_name())
	check(radio.label_text() == "Radio: Cairo One", "the button reads %s" % radio.label_text())
	check(radio.is_playing(), "the station is playing")
	check(is_equal_approx(radio._player.volume_db, radio.volume_db), "playing at %.1f dB" % radio._player.volume_db)

	# Two: the next station, one stream swapped, not rebuilt.
	var first_stream: AudioStream = radio.stations[0]["stream"]
	radio.cycle()
	check(radio.station_name() == "Shaabi", "the second press is %s" % radio.station_name())
	check(radio._player.stream == radio.stations[1]["stream"], "the player took the second station's stream")
	check(radio._player.stream != first_stream, "the player is no longer on the first station")
	check(radio.is_playing(), "the second station is playing")

	# Three: off, and off is silent.
	check(not radio.cycle(), "the third press turns it off")
	check(not radio.on, "the radio is off")
	check(not radio.is_playing(), "off is silent")
	check(radio.label_text() == "Radio: off", "the button reads %s again" % radio.label_text())

	# Ducking is a fixed cut under the engine, and it lifts again.
	radio.set_on(true)
	var plain: float = radio._player.volume_db
	radio.set_ducked(true)
	check(radio._player.volume_db < plain, "ducked to %.1f dB from %.1f dB" % [radio._player.volume_db, plain])
	radio.set_ducked(false)
	check(is_equal_approx(radio._player.volume_db, plain), "the duck lifts back to %.1f dB" % radio._player.volume_db)

	# The station survives the store: the file is read back by a fresh Settings. Turning it back
	# on comes up on the station it was left on, which is station two here.
	radio.set_on(true)
	check(radio.station_name() == "Shaabi" and radio.on, "left on %s" % radio.station_name())
	var again := Settings.new()
	again.read(TEST_PATH)
	check(again.radio_on, "the store remembers the radio was on")
	check(again.radio_station == 1, "the store remembers station %d" % again.radio_station)
	var fresh := Radio.new()
	root.add_child(fresh)
	fresh.load_stations()
	fresh.adopt(again)
	check(fresh.on and fresh.station_name() == "Shaabi", "a new radio comes up on %s" % fresh.station_name())
	check(fresh.label_text() == "Radio: Shaabi", "its button reads %s" % fresh.label_text())
	check(fresh.is_playing(), "and it is playing")

	# The store's other keys are not clobbered by a radio save.
	_store.set_brightness(1.4)
	_store.write()
	radio.set_on(false)
	var kept := Settings.new()
	kept.read(TEST_PATH)
	check(is_equal_approx(kept.brightness, 1.4), "the radio's save kept the brightness at %.2f" % kept.brightness)
	check(not kept.radio_on, "and wrote the radio off")

	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(TEST_PATH)
	print("== radio test: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)
	return true
