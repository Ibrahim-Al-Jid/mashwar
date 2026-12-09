class_name AgentPool
extends RefCounted
## What may exist at once: the cars, the people and the trains inside the detail ring, capped by
## what the frame budget leaves after the world is drawn, and recycled instead of rebuilt.
##
## The cap is not a number chosen here. tests/budget_test.gd measures the worst ring a player can
## stand in and holds it against the frame budget in PLAN 12: 220 draw calls and 800,000
## triangles. Whatever is left after that ring is what the agents may use. Every agent instance
## in this game is a box in a MultiMesh - twelve triangles, and one draw call for the whole layer
## however many instances it holds - so the room left in triangles is the instance cap, and a
## heavier world lowers the cap by itself. Nobody has to remember a number.
##
## The pool does not own the agents: the street does, and it stays the one list of what exists.
## The pool decides how many may exist, takes back the ones that leave the ring, and hands them
## out again so that a shift does not churn thousands of objects through the allocator.

const FRAME_DRAW_CALLS := 220
const FRAME_TRIANGLES := 800000
const METRO_TRIANGLES := 160000      # the metro layer's own budget, per the budget test
const BOX_TRIANGLES := 12            # a box, which is what every body in this game is made of
const PERSON_BOXES := 3              # a body, a shoulder line and a head
const HEAVIEST_CAR_BOXES := 5        # the longest body in data/time/city_life.json, the pickup
const LAYERS := 3                    # cars, people, and the train layer when there is one
const LIFE_PATH := "res://data/time/city_life.json"

var ring_draw_calls := 0
var ring_triangles := 0
var metro_triangles := 0

## What one instance costs to draw. A person is three boxes and a car is however many boxes its
## kind's body is, so there is no single per-instance number to cap on: the street measures both
## from the meshes it actually builds and calls set_instance_cost, and until it does the pool
## assumes the heavier of the two rather than the lighter. An optimistic constant in a budget
## check stops being harmless quietly.
var car_triangles := HEAVIEST_CAR_BOXES * BOX_TRIANGLES
var person_triangles := PERSON_BOXES * BOX_TRIANGLES

var instances_cap := 0
var trains_cap := 0
var draw_room := 0

var car_radius := 280.0
var person_radius := 260.0

var peak := 0
var released := 0
var reused := 0
var allocated := 0
var dropped_for_budget := 0
var over_budget := 0

var _free_cars: Array[TrafficAgent] = []
var _free_people: Array[PedestrianAgent] = []


## The ring's own cost is what the budget test measured for the world that exists: 22 draw calls
## and 42,888 triangles at the worst ring, and the metro layer's heaviest district at 11,520.
func setup(ring_draws: int, ring_tris: int, metro_tris: int) -> bool:
	ring_draw_calls = ring_draws
	ring_triangles = ring_tris
	metro_triangles = metro_tris
	draw_room = FRAME_DRAW_CALLS - ring_draw_calls - LAYERS
	instances_cap = maxi(0, (FRAME_TRIANGLES - ring_triangles) / heaviest_instance())
	trains_cap = maxi(0, (METRO_TRIANGLES - metro_triangles) / heaviest_instance())
	load_radii()
	return draw_room >= 0 and instances_cap > 0


## What the street measured for the bodies it draws: one kind's car mesh, and a person.
func set_instance_cost(car_tris: int, person_tris: int) -> void:
	car_triangles = maxi(car_tris, 1)
	person_triangles = maxi(person_tris, 1)
	instances_cap = maxi(0, (FRAME_TRIANGLES - ring_triangles) / heaviest_instance())
	trains_cap = maxi(0, (METRO_TRIANGLES - metro_triangles) / heaviest_instance())


func heaviest_instance() -> int:
	return maxi(maxi(car_triangles, person_triangles), 1)


## How far from the player an agent may be before it is taken back, from the same file the street
## reads its own numbers from.
func load_radii() -> void:
	if not FileAccess.file_exists(LIFE_PATH):
		return
	var file := FileAccess.open(LIFE_PATH, FileAccess.READ)
	if file == null:
		return
	var data: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(data) != TYPE_DICTIONARY:
		return
	var traffic: Dictionary = data.get("traffic", {})
	var pedestrians: Dictionary = data.get("pedestrians", {})
	car_radius = float(traffic.get("despawn_radius_m", car_radius))
	person_radius = float(pedestrians.get("despawn_radius_m", person_radius))


## Whether one more agent may exist. The caller asks before it builds anything.
func admit(live_instances: int) -> bool:
	return live_instances < instances_cap


## Take back everything that has left the ring, and then everything over the cap, farthest
## first. This is the whole of the policy: distance from the player, and the frame budget.
func enforce(street: StreetLife, centre: Vector2) -> void:
	if street == null:
		return
	for i in range(street.cars.size() - 1, -1, -1):
		if street.cars[i].pos.distance_to(centre) > car_radius:
			recycle_car(street.cars[i])
			street.cars.remove_at(i)
			street.despawns += 1
	for i in range(street.people.size() - 1, -1, -1):
		if street.people[i].pos.distance_to(centre) > person_radius:
			recycle_person(street.people[i])
			street.people.remove_at(i)
			street.despawns += 1
	while street.cars.size() + street.people.size() > instances_cap:
		var far_car := _farthest_car(street.cars, centre)
		var far_person := _farthest_person(street.people, centre)
		var car_distance := -1.0
		var person_distance := -1.0
		if far_car >= 0:
			car_distance = street.cars[far_car].pos.distance_to(centre)
		if far_person >= 0:
			person_distance = street.people[far_person].pos.distance_to(centre)
		if car_distance < 0.0 and person_distance < 0.0:
			break
		dropped_for_budget += 1
		if car_distance >= person_distance:
			recycle_car(street.cars[far_car])
			street.cars.remove_at(far_car)
		else:
			recycle_person(street.people[far_person])
			street.people.remove_at(far_person)
		street.despawns += 1
	peak = maxi(peak, live(street))
	if not inside_budget(street):
		over_budget += 1


func live(street: StreetLife) -> int:
	if street == null:
		return 0
	return street.cars.size() + street.people.size()


## What this frame costs with the agents on it: their instances, their triangles, and the two
## draw calls the two layers take however full they are.
func account(street: StreetLife) -> Dictionary:
	var instances := live(street)
	var triangles := 0
	if street != null:
		triangles = street.cars.size() * car_triangles + street.people.size() * person_triangles
	var draws := LAYERS - 1
	return {
		"instances": instances,
		"triangles": triangles,
		"draw_calls": draws,
		"frame_draw_calls": ring_draw_calls + draws,
		"frame_triangles": ring_triangles + triangles,
		"cap": instances_cap,
		"car_triangles": car_triangles,
		"person_triangles": person_triangles,
		"inside": triangles + ring_triangles <= FRAME_TRIANGLES \
			and ring_draw_calls + draws <= FRAME_DRAW_CALLS \
			and instances <= instances_cap,
	}


func inside_budget(street: StreetLife) -> bool:
	return bool(account(street)["inside"])


## Trains are capped by the metro layer's own budget, the same way: whatever the layer does not
## use in triangles is how many box instances of train may be on it.
func trains_inside(count: int) -> bool:
	return count * heaviest_instance() + metro_triangles <= METRO_TRIANGLES


func take_car() -> TrafficAgent:
	if not _free_cars.is_empty():
		reused += 1
		return _free_cars.pop_back()
	allocated += 1
	return TrafficAgent.new()


func take_person() -> PedestrianAgent:
	if not _free_people.is_empty():
		reused += 1
		return _free_people.pop_back()
	allocated += 1
	return PedestrianAgent.new()


func recycle_car(agent: TrafficAgent) -> void:
	if agent == null or _free_cars.size() >= maxi(instances_cap, 1):
		return
	released += 1
	_free_cars.append(agent)


func recycle_person(agent: PedestrianAgent) -> void:
	if agent == null or _free_people.size() >= maxi(instances_cap, 1):
		return
	released += 1
	_free_people.append(agent)


func free_count() -> int:
	return _free_cars.size() + _free_people.size()


func snapshot(street: StreetLife = null) -> Dictionary:
	var out := account(street)
	out["peak"] = peak
	out["released"] = released
	out["reused"] = reused
	out["allocated"] = allocated
	out["free"] = free_count()
	out["dropped_for_budget"] = dropped_for_budget
	out["over_budget"] = over_budget
	out["car_radius"] = car_radius
	out["person_radius"] = person_radius
	out["trains_cap"] = trains_cap
	out["draw_room"] = draw_room
	return out


func _farthest_car(cars: Array[TrafficAgent], centre: Vector2) -> int:
	var worst := -1
	var worst_distance := -1.0
	for i in cars.size():
		var distance := cars[i].pos.distance_to(centre)
		if distance > worst_distance:
			worst_distance = distance
			worst = i
	return worst


func _farthest_person(people: Array[PedestrianAgent], centre: Vector2) -> int:
	var worst := -1
	var worst_distance := -1.0
	for i in people.size():
		var distance := people[i].pos.distance_to(centre)
		if distance > worst_distance:
			worst_distance = distance
			worst = i
	return worst
