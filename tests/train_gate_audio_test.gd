extends SceneTree
## What a station does to a ticket: the gate line taking one and the machine selling one. Both are
## one-shots on voices of their own, placed at the station the player is standing at, and both sound
## with no train in the platform.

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
	print("== train gate audio test")
	AudioDirector.ensure()
	var audio := TrainAudio.new()
	root.add_child(audio)
	check(audio.load_table(), "the metro table reads")
	audio._build_voices()
	check(audio._gate.size() >= 1 and audio._ticket.size() >= 1, "the gate and the machine have voices")
	check(audio._voices.size() >= 1, "the sets are still built beside them")
	check(audio._gate[0].bus == AudioDirector.AMBIENCE, "the gate plays on the %s bus" % AudioDirector.AMBIENCE)

	check(audio.gate_at(Vector3(12.0, 0.0, -4.0)), "the gate sounds")
	check(audio.gate_opens == 1, "the gate is counted once")
	check(audio._gate[0].playing, "the gate is actually playing")
	check(is_equal_approx(audio._gate[0].global_position.x, 12.0), "the gate sounds where the station is")

	check(audio.ticket_at(Vector3(-3.0, 0.0, 8.0)), "the machine sounds")
	check(audio.tickets_sold == 1, "the sale is counted once")
	check(audio._ticket[0].playing, "the machine is actually playing")
	check(is_equal_approx(audio._ticket[0].global_position.z, 8.0), "the machine sounds where it stands")

	# No train: a station with the metro stopped still sells tickets and still opens its gates.
	audio.service = null
	check(audio.gate_at(Vector3.ZERO) and audio.gate_opens == 2, "a gate sounds with no train in the platform")

	audio.set_enabled(false)
	check(not audio.gate_at(Vector3.ZERO) and not audio.ticket_at(Vector3.ZERO), "a disabled station is silent")
	check(not audio._gate[0].playing, "disabling stops the gate that was sounding")

	print("== train gate test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
	return false
