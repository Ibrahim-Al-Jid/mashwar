class_name StationFinder
extends RefCounted
## PLAN 5.8's station finder: the nearest entrance to where the player is, the lines that station
## serves, and the next train on each of them from the same Timetable the trains run to.
##
## Nothing here invents a time. A line that is shut reads as shut rather than as a wait, and the
## minutes come from `Timetable.next_departure_in`, which is the function the service itself runs
## on, so the board on the map and the trains on the rails cannot disagree.

## The station whose entrance is nearest to `point`, with the lines the line files give it.
static func nearest_station(city: Dictionary, point: Vector2) -> Dictionary:
	var alignment := MetroAlignment.new()
	alignment.build(city)
	var best: Dictionary = {}
	var best_distance := INF
	for station in alignment.stations:
		var distance := (station["pos"] as Vector2).distance_to(point)
		if distance < best_distance:
			best_distance = distance
			best = station
	if best.is_empty():
		return {}
	var name := str(best["name"])
	return {
		"name": name,
		"pos": best["pos"],
		"distance_m": best_distance,
		"lines": lines_at(name),
		"entrance": int(best.get("entrance", -1)),
	}


## The lines that call at a station, read from the line files rather than from the built district,
## so a station whose district is not the one the player is in still answers with its lines.
static func lines_at(station_name: String) -> Array:
	var out: Array = []
	for entry in MetroAlignment.all_lines():
		for station in entry.get("stations", []):
			if str(station["name"]) == station_name:
				out.append(str(entry["id"]))
				break
	return out


## The next train on each line the station serves, in game minutes; -1 is a line that is shut.
static func next_trains(station_name: String, at_minutes: float, timetable: Timetable = null) -> Array:
	var table := timetable
	if table == null:
		table = Timetable.new()
		table.load_file()
	var out: Array = []
	for line in lines_at(station_name):
		out.append({"line": str(line), "minutes": table.next_departure_in(str(line), at_minutes)})
	return out


## The finder as the map page shows it: a row naming the station and how far it is, then one row
## per line it serves. The words come from the locale table, the numbers from the timetable.
static func rows(city: Dictionary, point: Vector2, at_minutes: float, timetable: Timetable = null) -> Array:
	var station := nearest_station(city, point)
	if station.is_empty():
		return [Locale.shared().t("map.station.none")]
	var out: Array = [Locale.shared().tf("map.station.nearest", [
		Locale.shared().station(str(station["name"])),
		int(round(float(station["distance_m"])))])]
	for entry in next_trains(str(station["name"]), at_minutes, timetable):
		var line_name := Locale.shared().station_line(str(entry["line"]))
		var minutes := float(entry["minutes"])
		if minutes < 0.0:
			out.append(Locale.shared().tf("map.station.shut", [line_name]))
		else:
			out.append(Locale.shared().tf("map.station.next", [line_name, int(round(minutes))]))
	return out
