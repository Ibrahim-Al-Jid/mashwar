class_name SkyLight
extends Node3D
## The sun, the moon, the sky and the fog, driven by the hour and by Cairo's latitude.
##
## D-024: the sun is placed, not keyed. At the equinox declination the sun is up from 06:00 to
## 18:00 at any latitude and its noon altitude is 90 minus the latitude, so Cairo gets a sun
## that climbs to 60 degrees instead of one that hangs overhead. Everything around it (sky
## colour, ambient, fog, sun and moon energy) is interpolated from data/time/sky.json.
##
## The light is refreshed a few times a game hour, not every frame: a frame that recomputes an
## environment is a frame of battery spent on nothing a player can see.

const UPDATE_STEP_MINUTES := 10.0
const MINUTES_PER_DAY := 1440.0

var latitude_deg := 30.04
var keys: Array = []
var sunrise_min := 360.0
var sunset_min := 1080.0
var lights_on_min := 1100.0
var lights_off_min := 340.0
var brightness := 1.0
var updates := 0

var sun: DirectionalLight3D
var moon: DirectionalLight3D
var world_environment: WorldEnvironment
var sky_material: ProceduralSkyMaterial

## What the weather is doing to the air. The defaults are a clear day, so the phase 4 sky is
## exactly what it was until a weather is handed in: the fog scale multiplies the table's own
## density, the two tints colour the fog and the sky, and the sun scale dims the light a khamsin
## takes away. All of them are numbers this node already sets a few times a game hour.
var weather_fog_scale := 1.0
var weather_fog_tint := Color.WHITE
var weather_sky_tint := Color.WHITE
## How far the frame can see, which the fog is measured against. `main.gd` sets it with the
## camera's far plane; the default is the clear-day distance.
var view_distance_m := 480.0
var weather_sun_scale := 1.0
var weather_visibility := 1.0

var _last_update_minutes := -10000.0
var _clock: GameClock
var _shadow_on := true


## Load the sky table and build the light rig. Safe to call once; `refresh(true)` after.
func setup(sky_data: Dictionary, clock: GameClock) -> void:
	_clock = clock
	latitude_deg = float(sky_data.get("latitude_deg", latitude_deg))
	keys = sky_data.get("keys", [])
	sunrise_min = minutes_of(String(sky_data.get("sunrise", "06:00")))
	sunset_min = minutes_of(String(sky_data.get("sunset", "18:00")))
	lights_on_min = minutes_of(String(sky_data.get("street_lights_on", "18:20")))
	lights_off_min = minutes_of(String(sky_data.get("street_lights_off", "05:40")))

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.30
	sun.directional_shadow_max_distance = 65.0
	add_child(sun)

	moon = DirectionalLight3D.new()
	moon.name = "Moon"
	moon.shadow_enabled = false
	moon.light_color = Color(0.72, 0.78, 0.95)
	add_child(moon)

	sky_material = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = sky_material

	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.fog_enabled = true
	world_environment = WorldEnvironment.new()
	world_environment.name = "SkyEnvironment"
	world_environment.environment = environment
	add_child(world_environment)
	refresh(true)


## Hand in what the weather is doing. Takes a sample from Weather, which is data, and refreshes
## the light straight away so the change lands on the next frame rather than up to six game
## minutes later.
func apply_weather(weather_sample: Dictionary) -> void:
	weather_fog_scale = maxf(float(weather_sample.get("fog_scale", 1.0)), 0.05)
	weather_fog_tint = weather_sample.get("fog_tint", Color.WHITE)
	weather_sky_tint = weather_sample.get("sky_tint", Color.WHITE)
	weather_sun_scale = maxf(float(weather_sample.get("sun_scale", 1.0)), 0.0)
	weather_visibility = clampf(float(weather_sample.get("visibility_scale", 1.0)), 0.05, 1.0)
	refresh(true)


## Called every frame by the owner; does real work only when the clock has moved on.
func tick(clock: GameClock) -> void:
	refresh(false, clock.minutes)


func refresh(force: bool, at_minutes: float = -1.0) -> void:
	var now := at_minutes
	if now < 0.0:
		now = _clock.minutes if _clock != null else 720.0
	if not force and absf(now - _last_update_minutes) < UPDATE_STEP_MINUTES:
		return
	_last_update_minutes = now
	updates += 1

	var sample := sample_keys(keys, now)
	var sky_colour: Color = (sample["sky"] as Color) * weather_sky_tint
	var fog_colour: Color = (sample["fog"] as Color) * weather_fog_tint
	sky_material.sky_top_color = sky_colour
	# At the horizon the sky has to be the fog's own colour: any gap between the two draws the
	# skyline as an edge, which is the seam a player reads as the end of the world.
	sky_material.sky_horizon_color = fog_colour
	sky_material.ground_horizon_color = fog_colour
	sky_material.ground_bottom_color = sky_colour.darkened(0.45)

	var environment := world_environment.environment
	environment.ambient_light_color = sample["ambient"]
	environment.ambient_light_energy = 1.0 * brightness
	environment.fog_light_color = fog_colour
	# The fog is tied to the distance the camera can actually see: a density alone leaves the
	# far plane standing in the frame as a pale wall where the world ends. Depth fog saturates
	# before the far plane, and the sky's own horizon is the same colour, so the distance
	# dissolves into the sky instead of into a white band.
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_depth_begin = view_distance_m * 0.45
	environment.fog_depth_end = view_distance_m * 0.98
	environment.fog_density = float(sample["fog_density"]) * weather_fog_scale

	var v := sun_vector(latitude_deg, now)
	var elevation := rad_to_deg(asin(clampf(v.y, -1.0, 1.0)))
	_place(sun, v)
	sun.light_energy = float(sample["sun_energy"]) * brightness * weather_sun_scale
	sun.light_color = sun_colour(elevation)
	# Shadows cost a shadow map, so they exist only while the sun is actually up.
	var want_shadows := elevation > 0.5 and now > lights_off_min and now < lights_on_min
	if want_shadows != _shadow_on:
		_shadow_on = want_shadows
		sun.shadow_enabled = want_shadows

	var vm := sun_vector(latitude_deg, fposmod(now + 720.0, 1440.0))
	var moon_up := vm.y > 0.02
	if moon_up:
		_place(moon, vm)
	moon.light_energy = float(sample["moon_energy"]) * brightness if moon_up else 0.0


## Match the fog to the distance the camera draws. Called whenever the far plane changes, so a
## khamsin that clips the ring also pulls the fog in and never shows the edge of the world.
func set_view_distance(distance_m: float) -> void:
	var wanted := maxf(distance_m, 40.0)
	if is_equal_approx(wanted, view_distance_m):
		return
	view_distance_m = wanted
	refresh(true)


func _place(light: DirectionalLight3D, toward: Vector3) -> void:
	var up := Vector3.UP
	if absf(toward.normalized().y) > 0.99:
		up = Vector3.FORWARD
	light.look_at_from_position(Vector3.ZERO, -toward.normalized(), up)


## Street lights, headlights and lit windows all come on at the same key time, 18:20, and go
## out at 05:40, which is the dawn row of PLAN 5.7.
func lights_on(at_minutes: float) -> bool:
	return at_minutes >= lights_on_min or at_minutes < lights_off_min


func is_daylight(at_minutes: float) -> bool:
	return at_minutes > sunrise_min and at_minutes < sunset_min


static func sun_elevation_deg(latitude: float, at_minutes: float) -> float:
	return rad_to_deg(asin(clampf(sun_vector(latitude, at_minutes).y, -1.0, 1.0)))


## The unit vector from the ground toward the sun. Declination zero: at the equinox the sun
## rises due east at 06:00, stands due south at noon and sets due west at 18:00.
static func sun_vector(latitude: float, at_minutes: float) -> Vector3:
	var lat := deg_to_rad(latitude)
	var hour_angle := deg_to_rad(15.0 * (at_minutes / 60.0 - 12.0))
	var altitude := asin(clampf(cos(lat) * cos(hour_angle), -1.0, 1.0))
	var azimuth := atan2(-sin(hour_angle), -sin(lat) * cos(hour_angle))
	var horizontal := cos(altitude)
	return Vector3(sin(azimuth) * horizontal, sin(altitude), -cos(azimuth) * horizontal)


static func azimuth_deg(latitude: float, at_minutes: float) -> float:
	var v := sun_vector(latitude, at_minutes)
	return fposmod(rad_to_deg(atan2(v.x, -v.z)), 360.0)


## The sky keys are sparse and not evenly spaced, and the last one wraps to the first, so the
## sample is a circular interpolation rather than a walk down a list.
static func sample_keys(keys: Array, at_minutes: float) -> Dictionary:
	var fallback := {"sky": Color(0.62, 0.70, 0.78), "ambient": Color(0.55, 0.58, 0.62),
		"fog": Color(0.62, 0.70, 0.78), "fog_density": 0.001, "sun_energy": 1.0, "moon_energy": 0.0}
	if keys.is_empty():
		return fallback
	var points: Array = []
	for key in keys:
		points.append({"at": minutes_of(String(key.get("at", "00:00"))), "key": key})
	points.sort_custom(func(a, b): return float(a["at"]) < float(b["at"]))
	var before: Dictionary = points[points.size() - 1]
	var after: Dictionary = points[0]
	for i in points.size():
		var current: Dictionary = points[i]
		var next: Dictionary = points[(i + 1) % points.size()]
		var start := float(current["at"])
		var finish := float(next["at"])
		if finish <= start:
			finish += MINUTES_PER_DAY
		var probe := at_minutes
		if probe < start:
			probe += MINUTES_PER_DAY
		if probe >= start and probe <= finish:
			before = current
			after = next
			break
	var start_at := float(before["at"])
	var end_at := float(after["at"])
	if end_at <= start_at:
		end_at += MINUTES_PER_DAY
	var probe_at := at_minutes if at_minutes >= start_at else at_minutes + MINUTES_PER_DAY
	var span := maxf(end_at - start_at, 0.001)
	var t := clampf((probe_at - start_at) / span, 0.0, 1.0)
	var a: Dictionary = before["key"]
	var b: Dictionary = after["key"]
	return {
		"sky": _colour(a, "sky").lerp(_colour(b, "sky"), t),
		"ambient": _colour(a, "ambient").lerp(_colour(b, "ambient"), t),
		"fog": _colour(a, "fog").lerp(_colour(b, "fog"), t),
		"fog_density": lerpf(float(a.get("fog_density", 0.001)), float(b.get("fog_density", 0.001)), t),
		"sun_energy": lerpf(float(a.get("sun_energy", 0.0)), float(b.get("sun_energy", 0.0)), t),
		"moon_energy": lerpf(float(a.get("moon_energy", 0.0)), float(b.get("moon_energy", 0.0)), t),
	}


static func _colour(key: Dictionary, field: String) -> Color:
	return Color(String(key.get(field, "#808080")))


## "18:20" to 1100.0. Every time in the data files is written the way a person writes it.
static func minutes_of(text: String) -> float:
	var parts := text.split(":")
	if parts.size() < 2:
		return 0.0
	return float(int(parts[0])) * 60.0 + float(int(parts[1]))


## A low sun is orange, a high one is nearly white: the colour the keyed table cannot carry
## because it depends on the sun's place, not on the hour.
static func sun_colour(elevation_deg: float) -> Color:
	var low := Color(1.0, 0.55, 0.28)
	var high := Color(1.0, 0.96, 0.88)
	return low.lerp(high, clampf(elevation_deg / 40.0, 0.0, 1.0))

