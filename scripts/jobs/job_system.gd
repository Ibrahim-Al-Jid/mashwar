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
signal cargo_refused(reason: String)
## One drop of a multi-drop order is handed over. No money moves until the last one.
signal drop_reached(job: Job, done: int)

enum State { NONE, OFFERED, ACCEPTED, LOADED }

const CARGO_PATH := "res://data/cargo.json"
const INTERACT_RANGE_M := 8.0
const MIN_DISTANCE_M := 350.0
const MAX_DISTANCE_M := 1600.0
const HOLD_SECONDS := 1.5
## A limit is about 1.7 times the clean time of the whole run the player has to drive, which is
## what makes the plan's time bonus reachable: a clean run uses about 59 percent of it, inside
## the 60 percent the bonus asks for.
##
## The run is longer than the loaded leg. The clock starts when the job is accepted, so the empty
## drive to the pickup is timed too, and the pickup is a random shop across the district: on Ain
## Shams, 60 offers put the empty leg at 0 to 994 m, a mean of 516 m, against a loaded leg of 363
## to 1063 m. A limit built from the loaded distance alone was therefore used to 78 to 111 percent
## of itself by a clean run, and a measured hour earned no bonus at all. Where the player starts
## is not known when the offer is made, so the empty leg is covered by an allowance of its measured
## mean. Charging the loaded leg only and then widening the factor does not fix it: at 2.4 times a
## loaded clean run, a clean hour still earned three bonuses out of nineteen.
const CLEAN_PACE_MPS := 6.0
const APPROACH_ALLOWANCE_M := 600.0
const TIME_LIMIT_FACTOR := 1.7
const MIN_TIME_LIMIT_S := 90.0
const MAX_TIME_LIMIT_S := 600.0
## A two-leg job's limit also has to cover the ride, which no amount of driving allowance pays
## for, so its ceiling is higher.
const TWO_LEG_MAX_TIME_LIMIT_S := 900.0
## One offer in three takes the metro, when the metro is the better route.
const TWO_LEG_SHARE := 0.34
## A multi-drop order carries two or three loads, as far as the vehicle has slots for them.
const MAX_DROPS := 3
const MULTI_DROP_SHARE := 0.25

var graph: CityGraph
var state := State.NONE
var current: Job
var loaded_cargo: Cargo
var clock := 0.0

## Two-leg orders are generated, but the switch is off: the ride, the parking and a marker for a
## destination in another district are phase 5.5's, and main.gd's drive-to-drop flow would take a
## two-leg job and pay it as if it were driven end to end. Turned on by the tests, and by the
## live loop once 5.5 lands.
var two_leg_enabled := false
var two_leg_share := TWO_LEG_SHARE
var two_leg: TwoLeg = null
## Multi-drop orders are generated behind their own switch for the same reason: the marker, the
## hand-over and the payout screen have to learn about a second drop before the live loop takes
## one, and until then every job the loop sees has exactly one.
var multi_drop_enabled := false
var multi_drop_share := MULTI_DROP_SHARE

var _city: Dictionary = {}

var _rng := RandomNumberGenerator.new()
var _shops: Array[int] = []
var _homes: Array[int] = []
var _cargo: Array = []
var _next_id := 1
var vehicle_spec: Dictionary = {}
## What the hour allows. Null means no gate, which is what the phase 1 to 3 tests expect; the
## application root hands in a JobClockGate so a job is only offered from a shop that is open
## and only a two-leg job while the metro is running (PLAN 5.7).
var availability: JobClockGate
## When each kind of order is placed during the day. Null means every hour, which is what the
## phase 1 to 3 tests expect; the table itself is data, in data/jobs/windows.json.
var windows: JobWindows = null


func setup(city: Dictionary, seed_value: int) -> void:
	graph = city["graph"]
	_city = city
	_shops.clear()
	for id in city["shops"]:
		_shops.append(int(id))
	_homes.clear()
	for id in city["homes"]:
		_homes.append(int(id))
	_rng.seed = seed_value + 7717
	_cargo = _load_cargo()
	windows = JobWindows.new()
	windows.load_file()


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


## The vehicle in the player's hands decides which streets a job can use. Called at boot and
## again whenever the garage swaps the vehicle.
func set_vehicle(spec: Dictionary) -> void:
	vehicle_spec = spec
	if state == State.OFFERED:
		# An offer that the new vehicle cannot drive to is replaced rather than left on screen.
		if current != null and not _fits(current.pickup, current.drop):
			current = null
			state = State.NONE


func min_street_width() -> float:
	return float(vehicle_spec.get("min_street_width_m", 0.0))


func _fits(pickup: int, drop: int) -> bool:
	var points := graph.path(pickup, drop)
	if points.size() < 2:
		return false
	return graph.path_min_width(points) >= min_street_width()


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
	# Only the kinds of order placed at this hour are in the draw, so a shut window cannot
	# waste the attempts below and leave the player with nothing to take.
	var pool := open_cargo()
	if pool.is_empty():
		return null
	for attempt in 40:
		# The cargo decides whether the job is possible at all: a motorcycle has one slot
		# and cannot take a two-slot load, so it must never be offered one. Filtering here
		# keeps every offer acceptable, instead of refusing it at the accept step and
		# leaving the player with an offer that will not go away.
		var cargo: Dictionary = pool[_rng.randi() % pool.size()]
		if int(cargo.get("slots", 1)) > int(vehicle_spec.get("cargo_slots", 1)):
			continue
		var shop: int = _shops[_rng.randi() % _shops.size()]
		var home: int = _homes[_rng.randi() % _homes.size()]
		# A shop that is shut at this hour cannot hand over cargo, so it is not offered.
		if not can_offer_at_shop(shop, false):
			continue
		var points := graph.path(shop, home)
		if points.size() < 2:
			continue
		var distance := graph.path_length(points)
		if distance < MIN_DISTANCE_M or distance > MAX_DISTANCE_M:
			continue
		if graph.path_min_width(points) < min_street_width():
			continue
		var job := Job.new()
		job.id = _next_id
		_next_id += 1
		job.cargo = cargo
		job.pickup = shop
		job.drop = home
		job.distance_m = distance
		job.base_fee = float(job.cargo.get("base_fee", 40.0))
		job.drops = [home]
		job.customer = Content.shared().customer_for(job.id)
		job.flavour_cargo = str(job.cargo.get("id", ""))
		_consider_multi_drop(job, cargo)
		# 6 m/s is roughly 21 km/h average with junctions and turns. The approach allowance is
		# what the empty drive to the pickup is expected to cost; the factor leaves the room the
		# plan's 25 percent bonus needs without turning a limit into a formality.
		var run_m := job.distance_m + APPROACH_ALLOWANCE_M
		job.time_limit_s = clampf(run_m / CLEAN_PACE_MPS * TIME_LIMIT_FACTOR, MIN_TIME_LIMIT_S, MAX_TIME_LIMIT_S)
		_consider_metro(job)
		current = job
		state = State.OFFERED
		offered.emit(job)
		return job
	return null


## Turns the offer into a multi-drop one when the vehicle has room for more than one load: the
## order then carries every drop it can, the route is pickup to drop to drop, and each drop pays
## its own fee. The load has to fit the slots, which is what limits a motorcycle to one.
func _consider_multi_drop(job: Job, cargo: Dictionary) -> void:
	if not multi_drop_enabled:
		return
	if _rng.randf() > multi_drop_share:
		return
	var slots := maxi(int(cargo.get("slots", 1)), 1)
	var capacity := int(vehicle_spec.get("cargo_slots", 1))
	var room := capacity / slots
	if room < 2:
		return
	var want := mini(room, MAX_DROPS)
	var here := job.drop
	var total := job.distance_m
	var guard := 0
	while job.drops.size() < want and guard < 24:
		guard += 1
		var next: int = _homes[_rng.randi() % _homes.size()]
		if job.drops.has(next) or next == job.pickup:
			continue
		var points := graph.path(here, next)
		if points.size() < 2:
			continue
		if graph.path_min_width(points) < min_street_width():
			continue
		var leg := graph.path_length(points)
		if leg < 1.0:
			continue
		total += leg
		job.drops.append(next)
		here = next
	if job.drops.size() < 2:
		return
	job.drop = here
	job.distance_m = total
	job.base_fee = float(job.cargo.get("base_fee", 40.0)) * float(job.drops.size())


## Turns the offer into a two-leg one when the metro is the better route. Nothing is offered
## while the switch is off, and nothing is offered when the fare module is not in this tree.
func _consider_metro(job: Job) -> void:
	if not two_leg_enabled:
		return
	# A ride and a round of drops do not go together: the cargo stays in the vehicle.
	if job.drops.size() > 1:
		return
	if two_leg == null:
		if availability == null or availability.timetable == null:
			return
		var planner := TwoLeg.new()
		if not planner.setup(_city, availability.timetable):
			return
		two_leg = planner
	if not two_leg.available():
		return
	if _rng.randf() > two_leg_share:
		return
	var minutes := 720.0
	if availability != null and availability.clock != null:
		minutes = availability.clock.minutes
	var built := two_leg.plan(job, minutes, vehicle_spec, _rng)
	if built.is_empty():
		return
	var ride := two_leg.describe(built)
	job.metro_leg = true
	job.metro = ride
	job.drop = int((_city["station"] as Dictionary).get("node", job.drop))
	job.distance_m = float(ride["to_station_m"]) + float(ride["ride_m"])
	# The limit has to pay for the ride as well as the drive to the station, so the ceiling is
	# the two-leg one.
	var drive_limit := (float(ride["to_station_m"]) + APPROACH_ALLOWANCE_M) / CLEAN_PACE_MPS * TIME_LIMIT_FACTOR
	job.time_limit_s = clampf(drive_limit + float(ride["ride_real_s"]), MIN_TIME_LIMIT_S, TWO_LEG_MAX_TIME_LIMIT_S)


## The kinds of order that can be placed at the current hour.
func open_cargo() -> Array:
	var out: Array = []
	for cargo in _cargo:
		if window_open(cargo):
			out.append(cargo)
	return out


## Whether this kind of order is placed at the current hour. With no clock or no table every
## hour is open, so the rule cannot change what the earlier phases do.
func window_open(cargo: Dictionary) -> bool:
	if windows == null or not windows.loaded():
		return true
	if availability == null or availability.clock == null:
		return true
	return windows.is_open(str(cargo.get("id", "")), availability.clock.minutes)


## The one place the job system asks the clock. With no gate set every hour is open, so the
## rule cannot change what the earlier phases do.
func can_offer_at_shop(shop: int, metro_leg: bool = false) -> bool:
	return availability == null or availability.can_offer(shop, metro_leg)


## Throws away an offer nobody has taken. The garage uses it when the vehicle changes under an
## offer: the new vehicle may not fit the streets that job needs, and a job in hand is a job the
## player has accepted, not one the game is showing.
func drop_offer() -> void:
	if state == State.OFFERED:
		current = null
		state = State.NONE


func accept() -> bool:
	if state != State.OFFERED or current == null:
		return false
	# The hour can turn between the offer and the accept: a shop that has just shut, or a metro
	# that has just stopped running, is not a job the player can start.
	if not window_open(current.cargo) or not can_offer_at_shop(current.pickup, current.metro_leg):
		# The hour turned between the offer and the accept. The offer is dropped and another
		# one is made, rather than leaving the player holding a job that will never open.
		current = null
		state = State.NONE
		offer()
		return false
	if not _fits(current.pickup, current.drop):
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
	return graph.node_pos(next_drop())


## The drop the player is driving to now: the next one not yet handed over.
func next_drop() -> int:
	if current == null:
		return -1
	if current.drops.is_empty():
		return current.drop
	return current.drops[mini(current.drops_done, current.drops.size() - 1)]


func in_pickup_range(vehicle_pos: Vector2) -> bool:
	return current != null and vehicle_pos.distance_to(pickup_position()) <= INTERACT_RANGE_M


func in_drop_range(vehicle_pos: Vector2) -> bool:
	return current != null and vehicle_pos.distance_to(drop_position()) <= INTERACT_RANGE_M


func load_cargo(vehicle_pos: Vector2) -> bool:
	if state != State.ACCEPTED or not in_pickup_range(vehicle_pos):
		return false
	var slots := int(current.cargo.get("slots", 1))
	var capacity := int(vehicle_spec.get("cargo_slots", 1))
	if slots > capacity:
		cargo_refused.emit(Locale.shared().tf("game.refused.slots", [current.cargo_name(), slots, capacity]))
		return false
	loaded_cargo = Cargo.from_data(current.cargo)
	state = State.LOADED
	loaded.emit(current)
	return true


func deliver(vehicle_pos: Vector2, vehicle: Dictionary) -> Dictionary:
	if state != State.LOADED or not in_drop_range(vehicle_pos):
		return {}
	# A multi-drop order is handed over one drop at a time. Only the last one pays, and it pays
	# for the whole run, so the time bonus is measured once against the whole limit instead of
	# being earned again at every door.
	if current.drops.size() > 1 and current.drops_done < current.drops.size() - 1:
		current.drops_done += 1
		drop_reached.emit(current, current.drops_done)
		return {}
	var elapsed := clock - current.accepted_at
	var condition := loaded_cargo.condition if loaded_cargo != null else 1.0
	var quote := Balance.quote(current.base_fee, current.distance_m, vehicle, elapsed, current.time_limit_s, condition)
	loaded_cargo = null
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
