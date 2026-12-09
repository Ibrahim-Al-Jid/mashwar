class_name ShopHours
extends RefCounted
## When each kind of shop is open, from data/time/shop_hours.json.
##
## Closing times run past midnight (a cafe shuts at 02:00, a kiosk at 01:00), so a window is a
## wrap rather than a comparison, and 00:00 to 24:00 is open all day.

const PATH := "res://data/time/shop_hours.json"

var types: Dictionary = {}
## What a kind of shop the table does not name runs on: an ordinary shop day, shut at night.
var fallback: Dictionary = {}
## The kinds that have landed on the fallback, named the way the unlisted districts are.
var unlisted_kinds: Array[String] = []


func load_file(path: String = PATH) -> bool:
	if not FileAccess.file_exists(path):
		push_error("ShopHours: missing %s" % path)
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("ShopHours: %s is not an object" % path)
		return false
	var data: Dictionary = parsed
	types = data.get("types", {})
	fallback = data.get("fallback", {})
	return not types.is_empty()


func has_type(shop_type: String) -> bool:
	return types.has(shop_type)


## The row a kind runs on: its own, or the fallback when the table does not name it. A kind nobody
## authored used to count as open around the clock, which lit and sounded a shop at three in the
## morning; it now runs an ordinary shop day and is named in `unlisted_kinds`.
func row_for(shop_type: String) -> Dictionary:
	if types.has(shop_type):
		return types[shop_type]
	if not unlisted_kinds.has(shop_type):
		unlisted_kinds.append(shop_type)
	return fallback


func open_minutes(shop_type: String) -> float:
	var row: Dictionary = row_for(shop_type)
	return SkyLight.minutes_of(String(row.get("open", "06:00")))


func close_minutes(shop_type: String) -> float:
	var row: Dictionary = row_for(shop_type)
	return SkyLight.minutes_of(String(row.get("close", "23:00")))


## `all_night` is the one late pharmacy a district names: it stays open through the night
## whatever the table says for its kind.
func is_open(shop_type: String, at_minutes: float, all_night: bool = false) -> bool:
	if all_night:
		return true
	if not types.has(shop_type) and fallback.is_empty():
		return true
	var opens := open_minutes(shop_type)
	var closes := close_minutes(shop_type)
	var probe := fposmod(at_minutes, 1440.0)
	if closes <= opens:
		return probe >= opens or probe < closes
	return probe >= opens and probe < closes


## The next minute the shop changes state, which is what a scheduler needs instead of polling.
func next_change(shop_type: String, at_minutes: float) -> float:
	if not types.has(shop_type) and fallback.is_empty():
		return -1.0
	var probe := fposmod(at_minutes, 1440.0)
	var opens := open_minutes(shop_type)
	var closes := close_minutes(shop_type)
	var candidates: Array[float] = [opens, closes]
	if closes <= opens:
		candidates = [opens, closes]
	var soonest := 1440.0
	for candidate in candidates:
		var delta := fposmod(candidate - probe, 1440.0)
		if delta > 0.0001:
			soonest = minf(soonest, delta)
	return soonest


func type_names() -> Array:
	var names := types.keys()
	names.sort()
	return names
