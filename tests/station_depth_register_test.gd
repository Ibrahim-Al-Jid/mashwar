extends SceneTree
## The per-platform source and its actual slab must agree, including stations shared by lines.
## This is not a physics walkthrough. Graph nodes alone do not make a tunnel walkable.

const DATA := "res://data/metro/station_depths.json"
const EXPECTED := 89

func _initialize() -> void:
	var failures: Array[String] = []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	if not data is Dictionary:
		print("FAIL station depth register is not readable")
		quit(1)
		return
	var sources: Dictionary = data["sources"]
	var lines: Dictionary = data["lines"]
	var visited := {}
	for district in DistrictSpec.all_ids():
		var city := CityGenerator.generate(DistrictSpec.load_id(district), 555000111)
		var alignment := MetroAlignment.new()
		alignment.build(city)
		for station: Dictionary in alignment.stations:
			var boxes := []
			var shape := StationBuilder.boxes(station, city["graph"], boxes)
			var names: Array = station["lines"]
			var platforms: Array = shape["platforms"]
			if names.size() != platforms.size():
				failures.append("%s has the wrong number of platforms" % station["name"])
				continue
			for i in names.size():
				var name := str(station["name"])
				var line := str(names[i])
				var key := "%s/%s" % [line, name]
				var entry: Dictionary = lines.get(line, {}).get(name, {})
				var source_ids: Array = entry.get("sources", [])
				var evidence := str(entry.get("evidence", ""))
				if source_ids.is_empty() or evidence not in ["named", "section_inference", "conflicting"]:
					failures.append("%s lacks source evidence" % key)
				for id in source_ids:
					if not str(sources.get(id, {}).get("url", "")).begins_with("https://"):
						failures.append("%s has no usable source for %s" % [key, id])
				var depth := str(entry.get("depth", ""))
				var centre: Vector3 = platforms[i]
				if str(shape["platform_depths"][i]) != depth or not _correct_height(depth, centre.y):
					failures.append("%s is at %.2f m for depth %s" % [key, centre.y, depth])
				if not _has_walk_surface(centre, boxes):
					failures.append("%s has no slab at its reported platform" % key)
				visited[key] = true
	var entries := 0
	for line in lines:
		entries += (lines[line] as Dictionary).size()
	if entries != EXPECTED or visited.size() != EXPECTED:
		failures.append("depth register covers %d entries; built %d of %d" % [entries, visited.size(), EXPECTED])
	for issue in failures:
		print("FAIL ", issue)
	print("== station depth register: %d platforms, %d failures" % [visited.size(), failures.size()])
	quit(1 if not failures.is_empty() else 0)

func _correct_height(depth: String, height: float) -> bool:
	match depth:
		MetroAlignment.DEPTH_UNDERGROUND: return height < -3.0
		MetroAlignment.DEPTH_ELEVATED: return height >= MetroAlignment.DECK_HEIGHT_M
		MetroAlignment.DEPTH_AT_GRADE: return height > 0.0 and height < 1.5
		_: return false

func _has_walk_surface(centre: Vector3, boxes: Array) -> bool:
	for box in boxes:
		var size: Vector3 = box["size"]
		var pos: Vector3 = box["pos"]
		if size.y > 0.1 and size.x > 7.0 and is_equal_approx(size.z, StationBuilder.PLATFORM_WIDTH_M):
			if is_equal_approx(pos.x, centre.x) and is_equal_approx(pos.z, centre.z) and is_equal_approx(pos.y + size.y * 0.5, centre.y):
				return true
	return false
