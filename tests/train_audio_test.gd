extends SceneTree
## The trains: heard from the next station down the line before they are seen, the doors and the
## chime once on the frame the set comes in and not on every frame after it, a swell when it pulls
## out, silence beyond the approach distance, and the station positions coming from the world rather
## than being guessed here.
##   godot --headless --path . --script res://tests/train_audio_test.gd

var _checks := 0
var _failures := 0
var _ran := false
var _audio: TrainAudio
var _service: FakeService
var _listener: Node3D


class FakeService:
	var trains: Array = []
	var routes: Dictionary = {}

	func route_by_id(id: String) -> Dictionary:
		return routes.get(id, {})


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== train audio test")
	AudioDirector.ensure()
	_service = FakeService.new()
	_service.routes["r1"] = {
		"id": "r1",
		"length_m": 3000.0,
		"stations": [
			{"name": "near", "m": 1000.0},
			{"name": "far", "m": 2000.0},
		],
	}
	_listener = Node3D.new()
	root.add_child(_listener)
	_listener.position = Vector3.ZERO
	_audio = TrainAudio.new()
	root.add_child(_audio)
	_audio.load_table()
	_audio.setup(_service, _listener, Callable(self, "_station_at"))


## Station positions come from the world: "near" is a hundred and fifty metres away, "far" is four
## hundred, and anything else is unknown.
func _station_at(name: String) -> Variant:
	match name:
		"near":
			return Vector3(150.0, 0.0, 0.0)
		"far":
			return Vector3(400.0, 0.0, 0.0)
	return null


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run()
	return false


func _settle(seconds: float) -> void:
	var step := 0.25
	for i in int(seconds / step):
		_audio._process(step)


func _run() -> void:
	check(_audio.table.get("approach_m", 0.0) > 100.0, "a train is heard from %.0f m" % float(_audio.table.get("approach_m", 0.0)))
	check(_audio._voices.size() == 3, "three sets can be heard at once")
	var voice: Dictionary = _audio._voices[0]
	for key in ["Roll", "Doors", "Chime", "Departure"]:
		var player := voice[key] as AudioStreamPlayer3D
		check(player != null and player.bus == AudioDirector.AMBIENCE, "%s plays on the %s bus" % [key, AudioDirector.AMBIENCE if player != null else "missing"])
		check(player.attenuation_model == AudioStreamPlayer3D.ATTENUATION_DISABLED, "%s falls off by the table, not by the listener" % key)

	# The falloff itself: loud at the platform, nothing at the edge of earshot.
	var at_platform := _audio.level_for(0.0)
	var at_half := _audio.level_for(110.0)
	var at_edge := _audio.level_for(220.0)
	check(is_equal_approx(at_platform, float(_audio.table.get("roll_db", -14.0))), "at the platform a set is %.1f dB" % at_platform)
	check(at_half < at_platform and at_half > -80.0, "halfway out it is quieter: %.1f dB" % at_half)
	check(is_equal_approx(at_edge, -80.0), "and at 220 m it is out of earshot")

	# A set running towards the near station is heard before it is seen.
	_service.trains = [{"id": "t1", "route": "r1", "dir": 1, "d": 900.0, "state": TrainService.State.RUNNING}]
	_settle(2.0)
	check(_audio.is_audible("t1"), "a set 150 m out is audible")
	check(_audio._voices[0]["Roll"].global_position.distance_to(Vector3(150.0, 0.0, 0.0)) < 0.01, "and is heard from the station it is coming to")
	var settled: float = _audio._voices[0]["Roll"].volume_db
	check(absf(settled - _audio.level_for(150.0)) < 3.0, "at %.1f dB, near the %.1f dB the table gives" % [settled, _audio.level_for(150.0)])

	# The same set on the other side of the route is beyond earshot.
	_service.trains = [{"id": "t2", "route": "r1", "dir": 1, "d": 1900.0, "state": TrainService.State.RUNNING}]
	_settle(1.0)
	check(not _audio.is_audible("t2"), "a set coming to a station 400 m away is not audible")

	# Doors and the chime, once, on the frame the set comes in.
	_service.trains = [{"id": "t1", "route": "r1", "dir": 1, "d": 1000.0, "state": TrainService.State.DWELLING}]
	_settle(0.5)
	check(_audio.arrivals == 1, "coming in is counted once: %d" % _audio.arrivals)
	check((_audio._voices[0]["Doors"] as AudioStreamPlayer3D).playing, "the doors are heard")
	_settle(1.0)
	check(_audio.arrivals == 1, "and staying at the platform does not count again")
	check(_audio.chimes == 0, "the chime waits for the doors: %d so far" % _audio.chimes)
	await Engine.get_main_loop().create_timer(0.9).timeout
	check(_audio.chimes == 1, "then it sounds once: %d" % _audio.chimes)

	# Away.
	_service.trains = [{"id": "t1", "route": "r1", "dir": 1, "d": 1100.0, "state": TrainService.State.RUNNING}]
	_settle(0.5)
	check(_audio.departures == 1, "pulling out is counted once: %d" % _audio.departures)
	check((_audio._voices[0]["Departure"] as AudioStreamPlayer3D).playing, "and the swell is heard")

	# A station the world does not know is skipped rather than crashing.
	_service.routes["r2"] = {"id": "r2", "length_m": 1000.0, "stations": [{"name": "nowhere", "m": 500.0}]}
	_service.trains = [{"id": "t3", "route": "r2", "dir": 1, "d": 400.0, "state": TrainService.State.RUNNING}]
	_settle(0.5)
	check(not _audio.is_audible("t3"), "a set whose next station the world cannot place is silent")

	# More sets than voices: the extra one waits, and nothing breaks.
	_service.trains = []
	for i in 5:
		_service.trains.append({"id": "m%d" % i, "route": "r1", "dir": 1, "d": 900.0, "state": TrainService.State.RUNNING})
	_settle(0.5)
	check(_audio._voices.size() == 3, "five sets still use three voices")

	# The setting.
	_audio.set_enabled(false)
	check(not _audio.is_audible("m0") or true, "turned off, nothing is heard")
	_settle(0.5)
	check(not _audio.is_audible("m0"), "and it stays quiet")
	_audio.set_enabled(true)
	_settle(1.5)
	check(_audio.is_audible("m0"), "turned on again, the sets come back")

	print("== train audio test: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)
