extends SceneTree
## The player on foot: a step per metre walked and not per second, so a walk and a sprint are the
## same machine at two speeds and a player standing still is silent. The walker is a real Walker with
## its own physics turned off, so the state the audio reads is the state the game gives it.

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
	print("== footstep audio test")
	AudioDirector.ensure()
	var walker := Walker.new()
	root.add_child(walker)
	walker.set_physics_process(false)
	walker.state = Walker.State.ON_FOOT
	var audio := FootstepAudio.new()
	root.add_child(audio)
	audio.set_process(false)
	audio.load_table()
	audio.setup(walker)

	check(audio.stride_for(1.3) < audio.stride_for(2.4), "a sprint takes a longer stride than a walk")
	check(audio.db_for(2.4) > audio.db_for(1.3), "a sprint is louder than a walk")
	check(audio._players.size() >= 2, "more than one voice, so two steps can overlap")
	check(audio._streams.size() == 3, "three recordings, so the tenth step is not the first one again")

	walker.speed = 0.0
	audio._process(0.1)
	check(audio.steps == 0, "standing still is silent")
	check(not audio.walking(), "a stopped walker is not walking")

	walker.state = Walker.State.IN_VEHICLE
	walker.speed = 1.3
	for i in 20:
		audio._process(0.1)
	check(audio.steps == 0, "in the vehicle he does not step")

	walker.state = Walker.State.ON_FOOT
	walker.speed = 1.3
	audio.steps = 0
	audio.travel = 0.0
	# 2.6 m at a walking stride of 0.72 m is three steps and a bit.
	for i in 20:
		audio._process(0.1)
	print("      walked 2.6 m: %d steps" % audio.steps)
	check(audio.steps == 3 or audio.steps == 4, "2.6 m of walking is three or four steps")

	var walked := audio.steps
	audio.steps = 0
	audio.travel = 0.0
	walker.speed = 2.4
	for i in 20:
		audio._process(0.1)
	print("      sprinted 4.8 m: %d steps (walking the same two seconds: %d)" % [audio.steps, walked])
	check(audio.steps > walked, "the same time at a sprint is more steps than at a walk")

	# A step is a play, not a counter: the voice it landed on has to be sounding.
	audio.steps = 0
	audio.travel = 0.0
	walker.speed = 1.3
	audio._process(1.0)
	var sounding := false
	for player in audio._players:
		sounding = sounding or player.playing
	check(sounding, "a step actually plays on a voice")

	audio.set_enabled(false)
	audio.steps = 0
	audio.travel = 0.0
	for i in 20:
		audio._process(0.1)
	check(audio.steps == 0, "a disabled footstep voice does not step")

	print("== footstep test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
	return false
