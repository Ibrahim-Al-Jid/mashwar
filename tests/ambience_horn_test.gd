extends SceneTree
## The traffic's horns: an event at a place, heard from where the car is, refused past the range and
## refused again inside the gap that keeps a jam from becoming one continuous horn.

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


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	print("== ambience horn test")
	AudioDirector.ensure()
	var ambience := Ambience.new()
	root.add_child(ambience)
	check(ambience.load_table(), "the ambience table reads")
	ambience._build_voices()
	check(ambience._horns.size() >= 2, "more than one horn voice, so two cars can sound at once")
	check(ambience._horn_streams.size() >= 1, "a horn stream is loaded")

	# No listener yet: a horn with nobody to hear it is still placed and played, which is what a
	# probe or a test without a scene needs.
	check(ambience.honk_at(Vector2(10.0, 4.0)), "a horn plays")
	check(ambience.honks == 1, "the horn is counted")
	var sounding := false
	for voice in ambience._horns:
		sounding = sounding or voice.playing
	check(sounding, "the horn is actually sounding on a voice")
	check(not ambience.honk_at(Vector2(10.0, 4.0)), "a second horn inside the gap is refused")
	check(ambience.honks == 1, "the refused horn is not counted")

	ambience._last_honk_ms = -1000000
	check(ambience.honk_at(Vector2(12.0, 6.0)), "after the gap a horn plays again")

	# A listener: a horn past the range is not played, one inside it is.
	var listener := Node3D.new()
	root.add_child(listener)
	listener.global_position = Vector3.ZERO
	ambience.target = listener
	ambience._last_honk_ms = -1000000
	check(not ambience.honk_at(Vector2(400.0, 0.0)), "a horn past the range is not played")
	ambience._last_honk_ms = -1000000
	check(ambience.honk_at(Vector2(6.0, 0.0)), "a horn inside the range plays")

	var near := ambience._horn_level(8.0, ambience.table.get("horn", {}), 45.0)
	var far := ambience._horn_level(32.0, ambience.table.get("horn", {}), 45.0)
	print("      8 m: %.1f dB, 32 m: %.1f dB" % [near, far])
	check(near > far, "a horn 8 m away is louder than the same horn 32 m away")
	check(far > -80.0, "a horn at 32 m is still audible rather than silent")

	ambience.set_enabled(false)
	ambience._last_honk_ms = -1000000
	check(not ambience.honk_at(Vector2(6.0, 0.0)), "a disabled ambience does not honk")

	print("== ambience horn test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
	return false
