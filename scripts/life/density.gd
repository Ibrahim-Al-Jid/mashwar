class_name DensityCurve
extends RefCounted
## How many cars and how many people are out, read from data/time/density.json.
##
## D-025: the curve is data, keyed by half hour, as a multiplier of the peak. The peak is the
## number the traffic budget has to fit, so the counts are always peak times multiplier and a
## test can check the quiet hours are a tenth of the rush.

const PATH := "res://data/time/density.json"

var cars_at_peak := 30
var people_at_peak := 60
var curve: Array = []


func load_file(path: String = PATH) -> bool:
	if not FileAccess.file_exists(path):
		push_error("DensityCurve: missing %s" % path)
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("DensityCurve: %s is not an object" % path)
		return false
	var data: Dictionary = parsed
	cars_at_peak = int(data.get("cars_at_peak", cars_at_peak))
	people_at_peak = int(data.get("people_at_peak", people_at_peak))
	curve = data.get("curve", [])
	return not curve.is_empty()


func row_at(at_minutes: float) -> Dictionary:
	var probe := fposmod(at_minutes, 1440.0)
	for row in curve:
		var from_minutes := SkyLight.minutes_of(String(row.get("from", "00:00")))
		var to_minutes := SkyLight.minutes_of(String(row.get("to", "24:00")))
		if to_minutes <= from_minutes:
			to_minutes = 1440.0
		if probe >= from_minutes and probe < to_minutes:
			return row
	return curve[0] if not curve.is_empty() else {}


func multiplier(at_minutes: float) -> Vector2:
	var row := row_at(at_minutes)
	return Vector2(float(row.get("cars", 1.0)), float(row.get("people", 1.0)))


func counts(at_minutes: float) -> Dictionary:
	var m := multiplier(at_minutes)
	return {
		"cars": int(round(float(cars_at_peak) * m.x)),
		"people": int(round(float(people_at_peak) * m.y)),
	}


func peak_counts() -> Dictionary:
	return {"cars": cars_at_peak, "people": people_at_peak}


## The quiet hours are the rows where the traffic is at or under a tenth of the peak, which is
## the 01:00 to 05:00 stretch PLAN 5.7 names.
func is_quiet(at_minutes: float) -> bool:
	return multiplier(at_minutes).x <= 0.1 + 0.0001
