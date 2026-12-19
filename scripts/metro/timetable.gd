class_name Timetable
extends RefCounted
## The metro as a function of the hour: first and last departures, a headway per band, and the
## 01:00 to 05:00 shutdown as a state other systems read.
##
## D-024 and D-009: the numbers come from the headway table in docs/METRO.md, which cites the operator,
## and the places where no source settles a figure are stated in data/time/metro_service.json
## rather than guessed in code. A full day is generated from the data, so the test can compare
## what the game runs against the published table instead of against a loop.

const PATH := "res://data/time/metro_service.json"

var bands: Array = []
var lines: Dictionary = {}
var dwell_stations: Dictionary = {}


func load_file(path: String = PATH) -> bool:
	if not FileAccess.file_exists(path):
		push_error("Timetable: missing %s" % path)
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Timetable: %s is not an object" % path)
		return false
	var data: Dictionary = parsed
	bands = data.get("bands", [])
	lines = data.get("lines", {})
	dwell_stations = data.get("dwell_stations", {})
	return not lines.is_empty()


func line_ids() -> Array:
	var ids := lines.keys()
	ids.sort()
	return ids


func first_minutes(line: String, west_leg: bool = false) -> float:
	var row: Dictionary = lines.get(line, {})
	var key := "first_west" if west_leg and row.has("first_west") else "first"
	return SkyLight.minutes_of(String(row.get(key, "05:00")))


func last_minutes(line: String, west_leg: bool = false) -> float:
	var row: Dictionary = lines.get(line, {})
	var key := "last_west" if west_leg and row.has("last_west") else "last"
	return SkyLight.minutes_of(String(row.get(key, "01:00")))


## The service window wraps past midnight for Lines 1 and 2 (05:00 to 01:00), so "running" is
## a wrap test rather than a between test.
func is_running(line: String, at_minutes: float, west_leg: bool = false) -> bool:
	if not lines.has(line):
		return false
	var opens := first_minutes(line, west_leg)
	var closes := last_minutes(line, west_leg)
	var probe := fposmod(at_minutes, 1440.0)
	if closes <= opens:
		return probe >= opens or probe < closes
	return probe >= opens and probe < closes


func is_system_running(at_minutes: float) -> bool:
	for line in line_ids():
		if is_running(line, at_minutes):
			return true
	return false


func is_peak(at_minutes: float) -> bool:
	var probe := fposmod(at_minutes, 1440.0)
	for band in bands:
		var from_minutes := SkyLight.minutes_of(String(band.get("from", "00:00")))
		var to_minutes := SkyLight.minutes_of(String(band.get("to", "00:00")))
		if probe >= from_minutes and probe < to_minutes:
			return true
	return false


func headway_minutes(line: String, at_minutes: float, west_leg: bool = false) -> float:
	var row: Dictionary = lines.get(line, {})
	var peak := is_peak(at_minutes)
	if west_leg and row.has("west_peak_headway_min"):
		return float(row.get("west_peak_headway_min" if peak else "west_off_peak_headway_min", 13.0))
	return float(row.get("peak_headway_min" if peak else "off_peak_headway_min", 6.0))


func cars(line: String) -> int:
	return int((lines.get(line, {}) as Dictionary).get("cars", 8))


func run_minutes(line: String, west_leg: bool = false) -> float:
	var row: Dictionary = lines.get(line, {})
	if west_leg and row.has("run_west_min"):
		return float(row.get("run_west_min", 60.0))
	return float(row.get("run_min", 40.0))


## The dwell at a platform, in seconds: the measured peak figure during a peak band and the
## measured off-peak figure outside one. The field study at El-Shohada and El-Sadaat measured 26.5 s
## in the morning peak, 22.3 s in the evening and 24.3 s at night, over a 20 to 40 s range at the
## busiest station, so the line average is the default and the two surveyed stations carry their
## own measured number.
func dwell_seconds(line: String, at_minutes: float = -1.0, station: String = "") -> float:
	var row: Dictionary = lines.get(line, {})
	var peak := is_peak(at_minutes) if at_minutes >= 0.0 else true
	if not station.is_empty():
		var measured: Dictionary = dwell_stations.get(station, {})
		if not measured.is_empty():
			return float(measured.get("peak" if peak else "off_peak", row.get("dwell_s", 26.5)))
	return float(row.get("dwell_s" if peak else "dwell_off_peak_s", 26.5))


## The dwell a route spends at each of its stops, in order: the two measured stations take their
## own figure and every other stop takes the line's.
func dwell_per_stop(line: String, stops: Array, at_minutes: float = 8.0 * 60.0) -> Array:
	var out: Array = []
	for stop_value in stops:
		out.append(dwell_seconds(line, at_minutes, String((stop_value as Dictionary).get("name", ""))))
	return out


## Every departure of one line over a full game day, as minutes of the day, starting at the
## first train and stopping at the last one. This is what "the timetable reproduces the
## published headways" is checked against.
func departures(line: String, west_leg: bool = false) -> Array[float]:
	var out: Array[float] = []
	if not lines.has(line):
		return out
	var start := first_minutes(line, west_leg)
	var stop := last_minutes(line, west_leg)
	if stop <= start:
		stop += 1440.0
	var at := start
	var guard := 0
	while at <= stop + 0.0001 and guard < 4000:
		out.append(fposmod(at, 1440.0))
		at += maxf(headway_minutes(line, fposmod(at, 1440.0), west_leg), 0.5)
		guard += 1
	return out


## How long until the next train, in game minutes, or -1 when the line is shut.
func next_departure_in(line: String, at_minutes: float, west_leg: bool = false) -> float:
	if not is_running(line, at_minutes, west_leg):
		return -1.0
	var headway := headway_minutes(line, at_minutes, west_leg)
	var since_first := fposmod(at_minutes - first_minutes(line, west_leg), 1440.0)
	return maxf(headway - fposmod(since_first, headway), 0.0)
