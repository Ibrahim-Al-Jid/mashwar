extends SceneTree
## The vehicle's three events: the door shutting, the hit, and the load shifting in the back. The
## numbers asserted here are the table's own, so the mix and the test cannot drift apart.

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
	print("== vehicle event audio test")
	AudioDirector.ensure()
	var vehicle := VehicleSpec.make("tuk_tuk")
	root.add_child(vehicle)
	var audio := VehicleAudio.new()
	root.add_child(audio)
	audio.load_table()
	audio.setup(vehicle)

	check(audio._door.bus == AudioDirector.ENGINE, "the door plays on the %s bus" % AudioDirector.ENGINE)
	check(audio._impact.stream != null and audio._cargo.stream != null, "the hit and the load have streams")
	check(audio.door_plays == 0 and audio.impact_plays == 0, "nothing has happened yet")

	check(audio.door(), "the door sounds when he gets in or out")
	check(audio.door_plays == 1, "the door is counted once")
	check(audio._door.playing, "the door is actually playing")

	var slow: Dictionary = audio.impact(0.4)
	check(not bool(slow["played"]) and audio.impact_plays == 0, "a nudge at walking pace is not a hit")

	var light: Dictionary = audio.impact(4.0, false)
	var heavy: Dictionary = audio.impact(16.0, false)
	print("      light hit %.1f dB, heavy hit %.1f dB" % [float(light["db"]), float(heavy["db"])])
	check(bool(light["played"]) and bool(heavy["played"]), "a real hit plays")
	check(float(heavy["db"]) > float(light["db"]), "a faster hit is louder than a slower one")
	check(not bool(light["cargo"]) and not bool(heavy["cargo"]), "an empty vehicle shifts no load")

	var loaded: Dictionary = audio.impact(10.0, true)
	check(bool(loaded["cargo"]) and audio.cargo_plays == 1, "with cargo aboard a hard hit shifts the load")
	var soft_loaded: Dictionary = audio.impact(2.0, true)
	check(not bool(soft_loaded["cargo"]), "a light hit does not shift the load even when it is carrying")
	check(audio.impact_plays == 4, "every hit above the floor is counted")

	audio.enabled = false
	check(not audio.door() and audio.door_plays == 1, "a disabled vehicle voice does not sound")

	print("== vehicle event test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
	return false
