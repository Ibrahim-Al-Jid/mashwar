class_name CityLife
extends Node3D
## The city's day: the clock, the light, the street life and the metro service, in one node the
## application root adds. Everything else in lane B is reachable through this.
##
## It owns no geometry of its own and touches no phase 3 file: the light is its own nodes, the
## traffic is its own MultiMeshes, and the only thing it asks of the world is the generated city
## dictionary and the player's vehicle as a ring centre.

const SKY_PATH := "res://data/time/sky.json"
const WEATHER_PATH := "res://data/time/weather.json"
const DENSITY_PATH := "res://data/time/density.json"
const SHOP_PATH := "res://data/time/shop_hours.json"
const LIFE_PATH := "res://data/time/city_life.json"
const TIMETABLE_PATH := "res://data/time/metro_service.json"

var clock := GameClock.new()
var density := DensityCurve.new()
var hours := ShopHours.new()
var timetable := Timetable.new()
var gate := JobClockGate.new()
var sky: SkyLight
var lights: CityLights
var street: StreetLife
## The trains the timetable runs. Nothing else steps them: this is the driver, and it moves with
## the same clock the streets do.
var metro: TrainService
## The road graph the city was built from. Its nodes carry the shop ids, so a part that wants to
## know which shop is nearest reads this rather than keeping a second copy of the city. Ambience
## is the part that does, and it read a graph CityLife never had until the wiring put it in the
## running game.
var graph: CityGraph
var life_data: Dictionary = {}
## What the air is doing today. The day's weather is picked from the seed, the district and the
## day number, so it is not saved: a resumed game works it out again and gets the same answer.
var weather := Weather.new()
var weather_state: Dictionary = {}
var _seed := 0
var _weather_day := -1
var _weather_minutes := -10000.0
var shop_weights: Dictionary = {}
var district_id := ""

var _shop_types: Dictionary = {}
var _weight_roll := 0


func setup(city: Dictionary, ring_target: Node3D, district: String, saved_clock: Dictionary = {}) -> bool:
	district_id = district
	graph = city.get("graph", null)
	life_data = _read_json(LIFE_PATH)
	if life_data.is_empty():
		return false
	if not density.load_file(DENSITY_PATH):
		return false
	if not hours.load_file(SHOP_PATH):
		return false
	timetable.load_file(TIMETABLE_PATH)
	shop_weights = life_data.get("shop_types", {})
	for shop_type in shop_weights.keys():
		_weight_roll += int(shop_weights[shop_type])

	if saved_clock.is_empty():
		clock.set_minutes(float(life_data.get("start_minutes", 420.0)))
	else:
		clock.from_dict(saved_clock)

	var sky_data := _read_json(SKY_PATH)
	sky = SkyLight.new()
	sky.name = "Sky"
	add_child(sky)
	sky.setup(sky_data, clock)
	_seed = int(city.get("seed", 0))
	weather.load_file()
	_apply_weather(true)

	lights = CityLights.new()
	lights.name = "Lights"
	add_child(lights)
	lights.setup(city, clock, sky, hours, life_data, ring_target, Callable(self, "shop_type_of"))

	street = StreetLife.new()
	street.name = "StreetLife"
	add_child(street)
	street.setup(city, density, life_data, clock, ring_target, int(city.get("seed", 1234567)))
	if street.junctions != null:
		street.walk_allowed = Callable(street.junctions, "walkable")
		street.junctions.pedestrians = street.people
		if not street.people.is_empty():
			street.junctions.crossing_m = float(street.people[0].offset)

	gate.setup(hours, timetable, clock, Callable(self, "shop_type_of"))

	metro = TrainService.new()
	if not metro.setup(timetable):
		metro = null
	else:
		# The line is where the clock says it is: a save loaded at seven in the morning finds the
		# morning's running, not the first minute of the day.
		metro.reset(clock.minutes)
	return true


func _process(delta: float) -> void:
	tick(delta)


## One step of the city: the clock, the sky, the lamps, the streets and the trains. Everything
## that moves in time moves from here, so a test steps the same thing the game does.
func tick(delta: float) -> void:
	clock.advance(delta)
	if sky != null:
		sky.tick(clock)
	if lights != null:
		lights.tick(clock.minutes)
	_apply_weather(false)
	if street != null:
		street.tick(delta, clock.minutes)
	if metro != null:
		# The trains keep the city's clock rather than one of their own: a clock that jumps back
		# (a save loaded, a debug set) puts the line back where that hour has it.
		if clock.minutes < metro.minutes:
			metro.reset(clock.minutes)
		metro.minutes = clock.minutes
		metro.step(delta)


## Work the day's weather out again when the day turns or the hour has moved on, and hand it to
## the sky and the lamps. Ten game minutes is the same step the sky already refreshes on.
func _apply_weather(force: bool) -> void:
	if not weather.loaded() or sky == null:
		return
	if not force and clock.day == _weather_day and absf(clock.minutes - _weather_minutes) < 10.0:
		return
	_weather_day = clock.day
	_weather_minutes = clock.minutes
	weather_state = weather.state_for(_seed, district_id, clock.day)
	var sample := weather.sample(weather_state, clock.minutes)
	sky.apply_weather(sample)
	if lights != null:
		lights.set_visibility(float(sample["visibility_scale"]))


## How far the weather lets the player see: 1.0 is a clear day, a khamsin is a third of it. The
## camera far plane reads this, which is main.gd's line to set.
func visibility_scale() -> float:
	return sky.weather_visibility if sky != null else 1.0


func weather_name() -> String:
	return str(weather_state.get("name", ""))


func set_paused(value: bool) -> void:
	clock.paused = value


## Which kind of shop a shop node is. The generator does not type its anchors, so the type is
## drawn from the district's own weights, deterministically from the node id: the same street
## has the same bakery every launch, and a test can ask twice and get the same answer.
func shop_type_of(node_id: int) -> String:
	if _shop_types.has(node_id):
		return String(_shop_types[node_id])
	if shop_weights.is_empty():
		return "shopfront"
	var rng := RandomNumberGenerator.new()
	rng.seed = int(node_id) * 7919 + district_id.hash()
	var roll := rng.randi() % maxi(_weight_roll, 1)
	var running := 0
	var chosen := "shopfront"
	var names := shop_weights.keys()
	names.sort()
	for name in names:
		running += int(shop_weights[name])
		if roll < running:
			chosen = String(name)
			break
	_shop_types[node_id] = chosen
	return chosen


func metro_running() -> bool:
	return timetable.is_system_running(clock.minutes)


func to_dict() -> Dictionary:
	return {"clock": clock.to_dict(), "district": district_id}


func load_dict(data: Dictionary) -> void:
	if data.is_empty():
		return
	clock.from_dict(data.get("clock", {}))


func service_state() -> String:
	if metro_running():
		return "metro running"
	return "metro shut"


static func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("CityLife: missing %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("CityLife: %s is not an object" % path)
		return {}
	return parsed
