extends SceneTree
## The interface's voice: every event in the table has a sound, the pack's file when it exists and
## a generated tone until then, repeats are spaced, an unknown name is refused, a muted interface
## is silent, and the voices are on the tree before anything asks them to play.
##   godot --headless --path . --script res://tests/ui_audio_test.gd

var _checks := 0
var _failures := 0
var _audio: UiAudio
var _ran := false


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== ui audio test")
	_audio = UiAudio.new()
	root.add_child(_audio)
	_audio.load_table()


## The checks run on the first frame, because a node added during _initialize is not inside the
## tree yet and an AudioStreamPlayer outside the tree refuses to play.
func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	var audio := _audio
	for name in ["accept", "pickup", "delivery", "payout", "error", "menu_open", "menu_close"]:
		check(audio.events.has(name), "the table has the %s event" % name)
	var names := audio.event_names()
	check(names.size() >= 7, "the table carries %d events" % names.size())

	var silent: Array = []
	var wrong_path: Array = []
	var wrong_source: Array = []
	var from_pack := 0
	var table := FileAccess.open(UiAudio.TABLE_PATH, FileAccess.READ)
	var data: Variant = JSON.parse_string(table.get_as_text())
	table.close()
	var raw: Dictionary = (data as Dictionary).get("events", {})
	for name in names:
		var entry: Dictionary = audio.events[name]
		var stream := entry["stream"] as AudioStream
		if stream == null:
			silent.append(name)
		elif stream is AudioStreamWAV and (stream as AudioStreamWAV).data.size() == 0:
			silent.append(name)
		var path := String(entry.get("path", ""))
		if path == "" or not path.begins_with("res://assets/audio/ui/"):
			wrong_path.append(name)
		if audio.from_pack(name) != ResourceLoader.exists(path):
			wrong_source.append(name)
		if audio.from_pack(name):
			from_pack += 1
	check(silent.is_empty(), "every event has a sound with something in it (%s)" % str(silent))
	check(wrong_path.is_empty(), "every event names a file in the pack's own folder (%s)" % str(wrong_path))
	check(wrong_source.is_empty(), "and says truthfully whether the pack's file or the generated tone is playing (%s)" % str(wrong_source))
	print("      %d events, %d from the pack, %d generated" % [names.size(), from_pack, names.size() - from_pack])

	check(audio.voices() == UiAudio.VOICES, "the interface keeps %d voices, on the tree before anything plays" % audio.voices())

	check(audio.play("accept"), "a known event plays")
	check(audio.played == 1, "and is counted (%d played)" % audio.played)
	check(not audio.play("no_such_sound"), "an unknown event does not play")
	check(audio.unknown == 1, "and is counted as unknown (%d)" % audio.unknown)

	check(not audio.play("accept"), "a repeat inside the event's gap is dropped")
	OS.delay_msec(int((audio.events["toggle"] as Dictionary)["gap_ms"]) + 40)
	var before := audio.played
	check(audio.play("toggle"), "a different event plays at once")
	check(audio.played == before + 1, "counting only the sound that played (%d)" % audio.played)

	# Pitch stays inside the range the table gives it, so no event ever wanders into another's
	# territory however many times it is asked for.
	var lowest := 10.0
	var highest := 0.0
	for i in 40:
		OS.delay_msec(3)
		audio.play("error", randf_range(0.1, 4.0))
	for player in audio._players:
		if player.stream == null:
			continue
		lowest = minf(lowest, player.pitch_scale)
		highest = maxf(highest, player.pitch_scale)
	var entry: Dictionary = audio.events["error"]
	check(lowest >= float(entry["pitch_min"]) - 0.0001 and highest <= float(entry["pitch_max"]) + 0.0001,
		"pitch stays inside the event's range (%.3f to %.3f, allowed %.2f to %.2f)"
		% [lowest, highest, float(entry["pitch_min"]), float(entry["pitch_max"])])

	audio.set_enabled(false)
	var played_before := audio.played
	check(not audio.play("delivery"), "a muted interface plays nothing")
	check(audio.played == played_before, "and does not count a sound that never started")
	audio.set_enabled(true)

	print("== ui audio test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
	return false
