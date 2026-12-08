class_name Weather
extends RefCounted
## What the air is doing, by game day and by hour.
##
## PLAN 5.7: a haze that thickens through the afternoon, dust in the air after a windy day, and
## the occasional khamsin that turns the sky yellow and drops the far ring out of sight. There is
## no rain, and PLAN 10.3 says why, so no rain state exists in the table.
##
## A weather belongs to a game day: it is picked from a hash of the seed, the district and the day
## number, never from a running random generator, so the same day always gets the same weather,
## a save resumes into the weather it left, and a test can assert it instead of hoping. Only the
## intensity moves inside the day, which is where the afternoon haze lives.
##
## Nothing here draws anything. It hands the sky a fog scale, two tints, a sun scale and a
## visibility scale, all of which the phase 4 sky already sets a few times a game hour.

const PATH := "res://data/time/weather.json"
const MINUTES_PER_DAY := 1440.0
## FNV-1a, written out rather than taken from the engine so the day's weather does not depend on
## which engine build is running it.
const FNV_OFFSET := 2166136261
const FNV_PRIME := 16777619

var states: Array = []
var by_id: Dictionary = {}
var total_weight := 0


func load_file(path: String = PATH) -> bool:
	states.clear()
	by_id.clear()
	total_weight = 0
	if not FileAccess.file_exists(path):
		push_error("Weather: missing %s" % path)
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Weather: %s is not an object" % path)
		return false
	for row in (parsed as Dictionary).get("states", []):
		if typeof(row) != TYPE_DICTIONARY:
			continue
		var state: Dictionary = row
		var id := str(state.get("id", ""))
		if id.is_empty():
			continue
		var weight := maxi(int(state.get("weight", 0)), 0)
		states.append(state)
		by_id[id] = state
		total_weight += weight
	return not states.is_empty() and total_weight > 0


func loaded() -> bool:
	return not states.is_empty() and total_weight > 0


func ids() -> Array:
	var out: Array = []
	for state in states:
		out.append(str(state.get("id", "")))
	return out


func has_state(id: String) -> bool:
	return by_id.has(id)


## The day's weather. The same seed, district and day always give the same state.
func state_for(seed_value: int, district_id: String, day: int) -> Dictionary:
	if not loaded():
		return {}
	var pick := fnv1a("%d|%s|%d" % [seed_value, district_id, day]) % total_weight
	var running := 0
	for state in states:
		running += maxi(int(state.get("weight", 0)), 0)
		if pick < running:
			return state
	return states[states.size() - 1]


## What that weather is doing at a minute of the day: the state's own numbers, moved by its hour
## curve where it has one.
func sample(state: Dictionary, minutes: float) -> Dictionary:
	var out := {
		"id": str(state.get("id", "")),
		"name": str(state.get("name", "")),
		"fog_scale": float(state.get("fog_scale", 1.0)),
		"fog_tint": Color.from_string(str(state.get("fog_tint", "#ffffff")), Color.WHITE),
		"sky_tint": Color.from_string(str(state.get("sky_tint", "#ffffff")), Color.WHITE),
		"sun_scale": float(state.get("sun_scale", 1.0)),
		"visibility_scale": float(state.get("visibility_scale", 1.0)),
	}
	var curve: Array = state.get("hour_curve", [])
	if curve.is_empty():
		return out
	var probe := fposmod(minutes, MINUTES_PER_DAY)
	var before: Dictionary = {}
	var after: Dictionary = {}
	var before_at := -1.0
	var after_at := MINUTES_PER_DAY + 1.0
	for row in curve:
		if typeof(row) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = row
		var at := SkyLight.minutes_of(str(entry.get("at", "00:00")))
		if at <= probe and at > before_at:
			before_at = at
			before = entry
		if at >= probe and at < after_at:
			after_at = at
			after = entry
	if before.is_empty() and after.is_empty():
		return out
	if before.is_empty():
		before = after
		before_at = after_at
	if after.is_empty():
		after = before
		after_at = before_at
	var span := after_at - before_at
	var t := 0.0 if span <= 0.0001 else clampf((probe - before_at) / span, 0.0, 1.0)
	for key in ["fog_scale", "visibility_scale", "sun_scale"]:
		var from_value := float(before.get(key, out[key]))
		var to_value := float(after.get(key, out[key]))
		out[key] = lerpf(from_value, to_value, t)
	return out


## The visibility the weather leaves: 1.0 is a clear day, a khamsin is a third of it. The camera
## far plane and the city lights ring both read this.
func visibility_at(state: Dictionary, minutes: float) -> float:
	return float(sample(state, minutes)["visibility_scale"])


static func fnv1a(text: String) -> int:
	var hash_value := FNV_OFFSET
	for i in text.length():
		hash_value = (hash_value ^ text.unicode_at(i)) & 0xffffffff
		hash_value = (hash_value * FNV_PRIME) & 0xffffffff
	return hash_value
