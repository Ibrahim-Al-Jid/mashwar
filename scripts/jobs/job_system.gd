class_name JobSystem
extends Node
## Offers jobs, and runs one job through accepted, loaded, delivered.
##
## The clock is advanced by the caller (`tick`), not read from the engine, so a test can
## run a whole job in a few milliseconds and get the same answer every time.

signal offered(job: Job)
signal accepted(job: Job)
signal loaded(job: Job)
signal delivered(job: Job, quote: Dictionary)
signal expired(job: Job)

enum State { NONE, OFFERED, ACCEPTED, LOADED }

const CARGO_PATH := "res://data/cargo.json"
const INTERACT_RANGE_M := 8.0
const MIN_DISTANCE_M := 350.0
const MAX_DISTANCE_M := 1600.0
const HOLD_SECONDS := 1.5

var graph: CityGraph
var state := State.NONE
var current: Job
var clock := 0.0

var _rng := RandomNumberGenerator.new()
var _shops: Array[int] = []
var _homes: Array[int] = []
var _cargo: Array = []
var _next_id := 1


func setup(city: Dictionary, seed_value: int) -> void:
	graph = city["graph"]
	_shops = city["shops"]
	_homes = city["homes"]
	_rng.seed = seed_value + 7717
	_cargo = _load_cargo()


func _load_cargo() -> Array:
	if not FileAccess.file_exists(CARGO_PATH):
		push_error("JobSystem: missing %s" % CARGO_PATH)
		return []
	var file := FileAccess.open(CARGO_PATH, FileAccess.READ)
	if file == null:
		return []
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return []
	var data: Dictionary = parsed
	return data.get("cargo", [])


func tick(delta: float) -> void:
	clock += delta
	if current != null and state == State.ACCEPTED:
		if clock - current.accepted_at > current.time_limit_s * 1.6:
			state = State.NONE
			expired.emit(current)
			current = null


func offer() -> Job:
	# A job is only ever offered when nothing is in hand. Offering over an accepted or
	# loaded job would silently swap the cargo the player is carrying for another.
	if state != State.NONE:
		return null
	if _shops.is_empty() or _homes.is_empty() or _cargo.is_empty():
		return null
	for attempt in 40:
		var shop: int = _shops[_rng.randi() % _shops.size()]
		var home: int = _homes[_rng.randi() % _homes.size()]
		var points := graph.path(shop, home)
		if points.size() < 2:
			continue
		var distance := graph.path_length(points)
		if distance < MIN_DISTANCE_M or distance > MAX_DISTANCE_M:
			continue
		var job := Job.new()
		job.id = _next_id
		_next_id += 1
		job.cargo = _cargo[_rng.randi() % _cargo.size()]
		job.pickup = shop
		job.drop = home
		job.distance_m = distance
		job.base_fee = float(job.cargo.get("base_fee", 40.0))
		# 6 m/s is roughly 21 km/h average with junctions and turns, plus slack.
		job.time_limit_s = clampf(distance / 6.0 + 40.0, 90.0, 300.0)
		current = job
		state = State.OFFERED
		offered.emit(job)
		return job
	return null


func accept() -> bool:
	if state != State.OFFERED or current == null:
		return false
	current.accepted_at = clock
	state = State.ACCEPTED
	accepted.emit(current)
	return true


func pickup_position() -> Vector2:
	if current == null:
		return Vector2.ZERO
	return graph.node_pos(current.pickup)


func drop_position() -> Vector2:
	if current == null:
		return Vector2.ZERO
	return graph.node_pos(current.drop)


func in_pickup_range(vehicle_pos: Vector2) -> bool:
	return current != null and vehicle_pos.distance_to(pickup_position()) <= INTERACT_RANGE_M


func in_drop_range(vehicle_pos: Vector2) -> bool:
	return current != null and vehicle_pos.distance_to(drop_position()) <= INTERACT_RANGE_M


func load_cargo(vehicle_pos: Vector2) -> bool:
	if state != State.ACCEPTED or not in_pickup_range(vehicle_pos):
		return false
	state = State.LOADED
	loaded.emit(current)
	return true


func deliver(vehicle_pos: Vector2, vehicle: Dictionary) -> Dictionary:
	if state != State.LOADED or not in_drop_range(vehicle_pos):
		return {}
	var elapsed := clock - current.accepted_at
	var quote := Balance.quote(current.base_fee, current.distance_m, vehicle, elapsed, current.time_limit_s)
	state = State.NONE
	var finished := current
	current = null
	delivered.emit(finished, quote)
	return quote


func restore(job_data: Dictionary, saved_state: int, accepted_at: float, saved_clock: float) -> void:
	clock = saved_clock
	if job_data.is_empty():
		state = State.NONE
		current = null
		return
	current = Job.from_dict(job_data)
	current.accepted_at = accepted_at
	state = saved_state


func time_left() -> float:
	if current == null or state != State.ACCEPTED:
		return -1.0
	return maxf(current.time_limit_s - (clock - current.accepted_at), 0.0)


func state_name() -> String:
	match state:
		State.OFFERED: return "offered"
		State.ACCEPTED: return "accepted"
		State.LOADED: return "loaded"
		_: return "none"
