class_name TrafficReactions
extends RefCounted
## How the street reacts to the way the player drives: a car that has to stop for him honks, a
## pass that comes close is a near miss, and contact is a hit. Each of the three leaves a
## different mark - a honk costs nothing but noise, a near miss costs reputation, a hit costs
## reputation and bodywork - so the three are distinguishable in the world and not only in a
## counter.
##
## This file owns the judgement, not the sound: it counts the honks and names the event, and the
## audio phases play what it reports.

const HIT_M := 1.8
const NEAR_M := 3.8
const CLOSING_MPS := 4.0
const HONK_M := 14.0
const HONK_AFTER_S := 1.5
const NEAR_COOLDOWN_S := 5.0
const HIT_COOLDOWN_S := 8.0
const NEAR_REP := -1
const HIT_REP := -4
const PERSON_NEAR_M := 2.6
const PERSON_NEAR_REP := -2

var hits := 0
var near_misses := 0
var person_near_misses := 0
var honks := 0
## The sum of the marks this file has put on the store, for tests and for the driving report.
## The reputation itself is not kept here: Reputation.add is the one producer of that number.
var marks := 0
var damage := 0.0
var last_event := ""
var events: Array = []

var street: StreetLife = null
var player: Vehicle = null
var reputation: Reputation = null
var district := ""

var _cooldown: Dictionary = {}    # other id -> seconds before it can react again
var _blocked: Dictionary = {}     # car id -> seconds it has been held behind the player


func setup(street_data: StreetLife, player_data: Vehicle, reputation_data: Reputation, district_id: String) -> bool:
	street = street_data
	player = player_data
	reputation = reputation_data
	district = district_id
	return street != null and player != null


func step(delta: float) -> void:
	if street == null or player == null:
		return
	var me := Vector2(player.global_position.x, player.global_position.z)
	var my_speed: float = absf(player.speed)
	for id in _cooldown.keys():
		_cooldown[id] = float(_cooldown[id]) - delta
		if float(_cooldown[id]) <= 0.0:
			_cooldown.erase(id)
	for car in street.cars:
		var distance := me.distance_to(car.pos)
		var closing := my_speed + car.speed
		if distance <= HIT_M and my_speed > 1.0:
			if _cool("%d:hit" % car.id, HIT_COOLDOWN_S):
				_register("hit", car.id, distance, my_speed)
				var lost: float = player.take_impact(my_speed * 3.6)
				damage += lost
				_rep(HIT_REP)
			continue
		if distance <= NEAR_M and closing >= CLOSING_MPS:
			if _cool("%d:near" % car.id, NEAR_COOLDOWN_S):
				_register("near_miss", car.id, distance, closing)
				_rep(NEAR_REP)
				honks += 1    # the car leans on the horn as it goes past
			continue
		# A car held behind the player sounds its horn once it has waited long enough.
		var ahead := car.pos - me
		if ahead.length() <= HONK_M and ahead.dot(Vector2(cos(car.heading.angle()), sin(car.heading.angle()))) > 0.0:
			if car.speed < 1.0:
				_blocked[car.id] = float(_blocked.get(car.id, 0.0)) + delta
				if float(_blocked[car.id]) >= HONK_AFTER_S and _cool("%d:honk" % car.id, NEAR_COOLDOWN_S):
					_register("honk", car.id, distance, 0.0)
			else:
				_blocked.erase(car.id)
		else:
			_blocked.erase(car.id)
	for person in street.people:
		var to_person := me.distance_to(person.pos)
		if to_person <= PERSON_NEAR_M and my_speed > 1.0 and _cool("%d:person" % person.id, NEAR_COOLDOWN_S):
			_register("near_miss_person", person.id + 100000, to_person, my_speed)
			_rep(PERSON_NEAR_REP)
			honks += 1    # and so does a pedestrian he has just missed


func _cool(id: String, seconds: float) -> bool:
	if _cooldown.has(id):
		return false
	_cooldown[id] = seconds
	return true


func _rep(delta_rep: int) -> void:
	if reputation == null:
		return
	reputation.add(district, delta_rep)
	marks += delta_rep


func _register(kind: String, other: int, distance: float, speed: float) -> void:
	last_event = kind
	match kind:
		"hit":
			hits += 1
		"near_miss":
			near_misses += 1
		"near_miss_person":
			person_near_misses += 1
		"honk":
			honks += 1
	events.append({"kind": kind, "other": other, "distance": distance, "speed": speed})


func snapshot() -> Dictionary:
	return {
		"hits": hits,
		"near_misses": near_misses,
		"person_near_misses": person_near_misses,
		"honks": honks,
		"marks": marks,
		"damage": damage,
		"last": last_event,
	}
