class_name FootstepAudio
extends Node
## The player on foot: a step every stride, three recordings so the tenth step is not the first one
## again, and a cadence that comes from how fast he is actually moving rather than from a timer.
##
## It reads Walker and changes nothing on it. A step is played per metre travelled, not per second:
## that is what makes a walk and a sprint the same machine at two speeds, and it is why a player
## standing still is silent instead of stepping in place.
##
## The steps play on the Engine bus, which is the player's own noise: the engine, the tyre, the horn
## and his feet are all the sounds of the thing he is driving or being. The street is the Ambience
## bus and does not duck for him.

const TABLE_PATH := "res://data/audio/steps.json"
const MIX_BUS := "Engine"
const RATE := 22050

var walker: Walker = null
var table: Dictionary = {}
var enabled := true
var steps := 0
## Metres walked since the last step, so the cadence follows distance and not the frame rate.
var travel := 0.0
var last_stride_m := 0.0

var _players: Array[AudioStreamPlayer] = []
var _streams: Array[AudioStream] = []
var _next := 0
var _voice := 0


func load_table(path: String = TABLE_PATH) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	table = JSON.parse_string(file.get_as_text())
	file.close()
	return typeof(table) == TYPE_DICTIONARY


## Take the walker to speak for, and build the voices once. Safe to call again when the player
## changes vehicle: the voices are kept and only the walker is replaced.
func setup(new_walker: Walker) -> void:
	walker = new_walker
	if table.is_empty():
		load_table()
	_build_voices()


func set_enabled(value: bool) -> void:
	enabled = value
	if not enabled:
		stop()


func stop() -> void:
	for player in _players:
		if player.playing:
			player.stop()


## The stride for a speed, in metres: a walk and a sprint are the two the walker has, and anything
## between them is between them. One function, so the test and the game read the same number.
func stride_for(speed: float) -> float:
	var band: Dictionary = table.get("stride_m", {})
	var speeds: Dictionary = table.get("speed_mps", {})
	var walk_speed := maxf(float(speeds.get("walk", 1.3)), 0.01)
	var sprint_speed := maxf(float(speeds.get("sprint", 2.4)), walk_speed + 0.01)
	var t := clampf((absf(speed) - walk_speed) / (sprint_speed - walk_speed), 0.0, 1.0)
	return lerpf(float(band.get("walk", 0.72)), float(band.get("sprint", 1.05)), t)


## How loud a step is at this speed: quiet walking, present sprinting.
func db_for(speed: float) -> float:
	var band: Dictionary = table.get("db", {})
	var speeds: Dictionary = table.get("speed_mps", {})
	var walk_speed := maxf(float(speeds.get("walk", 1.3)), 0.01)
	var sprint_speed := maxf(float(speeds.get("sprint", 2.4)), walk_speed + 0.01)
	var t := clampf((absf(speed) - walk_speed) / (sprint_speed - walk_speed), 0.0, 1.0)
	return lerpf(float(band.get("walk", -20.0)), float(band.get("sprint", -14.0)), t)


## Whether he is walking at all: on foot, moving, and not in a menu.
func walking() -> bool:
	if walker == null:
		return false
	if walker.state != Walker.State.ON_FOOT:
		return false
	return absf(walker.speed) >= float(table.get("min_speed_mps", 0.12))


func _process(delta: float) -> void:
	if not enabled or _players.is_empty() or not walking():
		# A step already in the air finishes; a stopped player is silent rather than stepping on.
		travel = 0.0
		return
	var speed := absf(walker.speed)
	last_stride_m = stride_for(speed)
	travel += speed * delta
	if travel < last_stride_m:
		return
	travel = fmod(travel, last_stride_m)
	_step(db_for(speed))


## One step: the next recording, the next voice, a small pitch and level wander so no two steps are
## the same sample twice in a row.
func _step(db: float) -> bool:
	if _streams.is_empty() or _players.is_empty():
		return false
	var pitch: Array = table.get("pitch", [0.94, 1.06])
	var player := _players[_voice % _players.size()]
	_voice += 1
	player.stream = _streams[_next % _streams.size()]
	_next += 1
	player.volume_db = db + randf_range(-1.0, 1.0)
	player.pitch_scale = randf_range(float(pitch[0]), float(pitch[1]))
	player.play()
	steps += 1
	return true


func _build_voices() -> void:
	if not _players.is_empty():
		return
	AudioDirector.ensure()
	var bus := AudioDirector.bus(MIX_BUS)
	for i in maxi(int(table.get("voices", 2)), 1):
		var player := AudioStreamPlayer.new()
		player.name = "Step%d" % i
		player.bus = bus
		player.volume_db = -80.0
		add_child(player)
		_players.append(player)
	var files: Array = table.get("files", [])
	for file in files:
		var stream := AudioDirector.pack_stream(String(file))
		if stream != null:
			_streams.append(stream)
	if _streams.is_empty():
		# No pack: a step is a short noise burst with a low body under it, which is a foot on a hard
		# pavement and not a click. The pack replaces it by path alone.
		for i in 3:
			_streams.append(_fallback_step(0.9 + 0.1 * float(i)))


func _fallback_step(pitch: float) -> AudioStreamWAV:
	var frames := int(0.09 * float(RATE))
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(pitch * 100.0)
	var last := 0.0
	for i in frames:
		var t := float(i) / float(RATE)
		var envelope := exp(-t / 0.02)
		last = lerpf(last, rng.randf_range(-1.0, 1.0), 0.55)
		var sample := (last * 0.6 + sin(TAU * 110.0 * pitch * t) * 0.4) * envelope * 0.5
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = data
	return stream
