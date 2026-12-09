extends SceneTree
## The station list is data, and this is what keeps it true: every station of every line, in line
## order, with the position the alignment gives it inside its own district. Regenerated here from
## the line files and the district files, so a district that moves or a station that changes order
## cannot leave the published list behind.

const DATA_PATH := "res://data/metro/station_positions.json"
const SEED := 555000111

var _failures := 0


func _initialize() -> void:
	var file := FileAccess.open(DATA_PATH, FileAccess.READ)
	check(file != null, "the station list is on disk")
	if file == null:
		finish()
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	check(typeof(parsed) == TYPE_DICTIONARY, "the station list parses as an object")
	if typeof(parsed) != TYPE_DICTIONARY:
		finish()
		return
	var data: Dictionary = parsed
	var placed := _positions_by_name()
	# The list is regenerated rather than typed: with MASHWAR_REGEN set, the published file is
	# written from the line files and the alignment, so the numbers in it are the numbers the
	# game computes. The checks below then run against the file that was just written.
	if OS.get_environment("MASHWAR_REGEN") != "":
		_regen(data, placed)
		var reread: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if typeof(reread) == TYPE_DICTIONARY:
			data = reread
	var lines: Dictionary = data.get("lines", {})
	var total := 0
	var placed_count := 0
	var missing: Array = []
	for line_id in MetroAlignment.LINE_IDS:
		var line_data := MetroAlignment.line(line_id)
		var expected: Array = line_data.get("stations", [])
		var published: Array = (lines.get(line_id, {}) as Dictionary).get("stations", [])
		check(published.size() == expected.size(), "%s lists every station (%d of %d)" % [line_id, published.size(), expected.size()])
		for i in mini(published.size(), expected.size()):
			var row: Dictionary = published[i]
			var want := String((expected[i] as Dictionary)["name"])
			check(String(row.get("name", "")) == want, "%s %d is %s" % [line_id, i + 1, want])
			total += 1
			if row.get("pos") == null:
				missing.append(String(row.get("name", "")))
				continue
			placed_count += 1
			var at := Vector2(float((row["pos"] as Array)[0]), float((row["pos"] as Array)[1]))
			var live: Variant = placed.get(String(row["name"]))
			check(live != null, "%s stands in a district that exists (%s)" % [row["name"], String(row.get("district", ""))])
			if live != null:
				var where: Dictionary = live
				var live_pos: Vector2 = where["pos"]
				check(at.distance_to(live_pos) < 0.01, "%s is where the alignment puts it (%.2f, %.2f)" % [row["name"], live_pos.x, live_pos.y])
				var size: Vector2 = where["size"]
				check(at.x >= 0.0 and at.y >= 0.0 and at.x <= size.x and at.y <= size.y, "%s stands inside its district (%.0f x %.0f m)" % [row["name"], size.x, size.y])
	print("      %d stations, %d with ground, %d without" % [total, placed_count, missing.size()])
	check(placed_count > 0, "some stations have ground (%d)" % placed_count)
	check(lines.size() == MetroAlignment.LINE_IDS.size(), "all three lines are in the list (%d)" % lines.size())
	finish()


## The published list keeps the order its keys were written in, which JSON.stringify does not:
## it sorts them. The numbers are stringified by the engine so a float in the file is the float
## the game computed, to the digit.
func _json(value: Variant, depth: int) -> String:
	var pad := " ".repeat(depth)
	var inner := " ".repeat(depth + 1)
	if typeof(value) == TYPE_DICTIONARY:
		var pairs: Array = []
		for key in (value as Dictionary).keys():
			pairs.append("%s%s: %s" % [inner, JSON.stringify(String(key)), _json((value as Dictionary)[key], depth + 1)])
		return "{}" if pairs.is_empty() else "{\n%s\n%s}" % [",\n".join(pairs), pad]
	if typeof(value) == TYPE_ARRAY:
		var items: Array = []
		for item in (value as Array):
			items.append(inner + _json(item, depth + 1))
		return "[]" if items.is_empty() else "[\n%s\n%s]" % [",\n".join(items), pad]
	return JSON.stringify(value)


## Write the published list from the line files and the alignment.
func _regen(data: Dictionary, placed: Dictionary) -> void:
	var lines := {}
	for line_id in MetroAlignment.LINE_IDS:
		var line_data := MetroAlignment.line(line_id)
		var rows: Array = []
		for station in line_data.get("stations", []):
			var name := String(station["name"])
			var row := {
				"name": name,
				"index": int(station["index"]),
				"district": station.get("district"),
				"depth": String(station.get("depth", "")),
			}
			var live: Variant = placed.get(name)
			if live == null:
				row["pos"] = null
			else:
				var pos: Vector2 = (live as Dictionary)["pos"]
				row["pos"] = [pos.x, pos.y]
			rows.append(row)
		lines[line_id] = {"name": String(line_data.get("name", "")), "station_count": rows.size(), "stations": rows}
	var out := {
		"_what": String(data.get("_what", "")),
		"_generated_by": "tests/station_positions_test.gd",
		"seed": SEED,
		"lines": lines,
	}
	var file := FileAccess.open(DATA_PATH, FileAccess.WRITE)
	if file == null:
		push_error("cannot write %s" % DATA_PATH)
		return
	file.store_string(_json(out, 0) + "\n")
	file.close()
	print("      wrote %s" % DATA_PATH)


## Where the alignment puts each station, computed now rather than read from the file.
func _positions_by_name() -> Dictionary:
	var out := {}
	var ids: Array = []
	for name in DirAccess.get_files_at("res://data/districts"):
		if String(name).ends_with(".json"):
			ids.append(String(name).get_basename())
	ids.sort()
	for id in ids:
		var spec := DistrictSpec.load_id(String(id))
		var city := CityGenerator.generate(spec, SEED)
		var align := MetroAlignment.new()
		align.build(city)
		for station in align.stations:
			out[String(station["name"])] = {"pos": station["pos"], "size": align.size}
	return out


func check(ok: bool, what: String) -> void:
	if ok:
		print("ok    %s" % what)
	else:
		print("FAIL  %s" % what)
		_failures += 1


func finish() -> void:
	if _failures == 0:
		print("== station positions test: all green")
	else:
		print("== station positions test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
