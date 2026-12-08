class_name JobWindows
extends RefCounted
## When each kind of order is placed during the day.
##
## PHASES 5.1 asks the generator for time windows. A window is when a kind of order is placed,
## not when a shop is open: the shop hours table already answers the second question, and a
## parcel depot that is open all day still does not take furniture orders at three in the
## morning. A cargo with no window in the table is offered at every hour, which is what keeps
## the table's absence from changing anything.

const PATH := "res://data/jobs/windows.json"

## cargo id -> Array of {from: float, to: float} in minutes of the day, either of which may wrap
## past midnight.
var rows: Dictionary = {}


func load_file(path: String = PATH) -> bool:
	rows.clear()
	if not FileAccess.file_exists(path):
		push_error("JobWindows: missing %s" % path)
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("JobWindows: %s is not an object" % path)
		return false
	for row in (parsed as Dictionary).get("windows", []):
		if typeof(row) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = row
		var cargo := str(entry.get("cargo", ""))
		if cargo.is_empty():
			continue
		if not rows.has(cargo):
			rows[cargo] = []
		(rows[cargo] as Array).append({
			"from": SkyLight.minutes_of(str(entry.get("from", "00:00"))),
			"to": SkyLight.minutes_of(str(entry.get("to", "00:00"))),
		})
	return not rows.is_empty()


func loaded() -> bool:
	return not rows.is_empty()


func has_cargo(cargo_id: String) -> bool:
	return rows.has(cargo_id)


## True when the kind of order is placed at that minute of the day. A cargo the table does not
## mention is open at every hour.
func is_open(cargo_id: String, minutes: float) -> bool:
	if not rows.has(cargo_id):
		return true
	for window in rows[cargo_id]:
		var from_minutes := float(window["from"])
		var to_minutes := float(window["to"])
		var probe := fposmod(minutes, 1440.0)
		if from_minutes <= to_minutes:
			if probe >= from_minutes and probe < to_minutes:
				return true
		elif probe >= from_minutes or probe < to_minutes:
			# The window runs past midnight.
			return true
	return false


## How long until this kind of order opens or shuts, in game minutes. -1 when the table says
## nothing about it, which is the same answer as "always open".
func next_change(cargo_id: String, minutes: float) -> float:
	if not rows.has(cargo_id):
		return -1.0
	var probe := fposmod(minutes, 1440.0)
	var best := -1.0
	for window in rows[cargo_id]:
		for edge in [float(window["from"]), float(window["to"])]:
			var delta := fposmod(edge - probe, 1440.0)
			if delta <= 0.0001:
				continue
			if best < 0.0 or delta < best:
				best = delta
	return best


## The sentence a card or a refusal can show.
func describe(cargo_id: String) -> String:
	if not rows.has(cargo_id):
		return "any hour"
	var parts: Array[String] = []
	for window in rows[cargo_id]:
		parts.append("%s to %s" % [_clock(float(window["from"])), _clock(float(window["to"]))])
	return " and ".join(parts)


func _clock(minutes: float) -> String:
	var whole := int(fposmod(minutes, 1440.0))
	return "%02d:%02d" % [whole / 60, whole % 60]
