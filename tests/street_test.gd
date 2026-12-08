extends SceneTree
## The cross-section has to add up: every street in every district gets a class, the parts sum
## to the width the graph carries, and the alley that the microbus refuses is the same alley
## the cross-section calls an alley.
##   godot --headless --path . --script res://tests/street_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== street test")
	StreetSection.reload()
	var table := StreetSection.table()
	check(not table.is_empty(), "the cross-section table loads")
	check(StreetSection.classes().size() == 4, "four road classes: main, collector, local, alley")

	for w in [6.0, 10.0, 14.0, 20.0, 26.0]:
		var parts := StreetSection.of(w)
		var rebuilt: float = float(parts["carriageway"]) + 2.0 * (
			float(parts["sidewalk"]) + float(parts["parking"]) + float(parts["bike"]))
		check(absf(rebuilt - w) < 0.001, "%.1f m street: the parts add back up to the width (%.2f)" % [w, rebuilt])
		check(float(parts["carriageway"]) > 0.0, "%.1f m street has a carriageway (%.1f m)" % [w, float(parts["carriageway"])])

	var alley := StreetSection.of(5.0)
	check(String(alley["id"]) == "alley", "a 5 m street is an alley")
	check(float(alley["carriageway"]) < 4.0, "an alley's carriageway is under the 4 m a microbus needs")
	check(StreetSection.bays_on(5.0, 60.0) == 0, "an alley carries no parking bays")
	check(StreetSection.bays_on(20.0, 60.0) == 10, "a 60 m collector fits 10 bays")
	check(bool(StreetSection.of(26.0)["centre_line"]), "a main street is two-way with a centre line")

	var widths := {}
	var unclassified := 0
	for id in DistrictSpec.all_ids():
		var spec := DistrictSpec.load_id(id)
		var city := CityGenerator.generate(spec, 555000111)
		var graph: CityGraph = city["graph"]
		for edge in graph.edges:
			if int(edge["kind"]) != CityGraph.EdgeKind.ROAD:
				continue
			var w := float(edge["width"])
			var parts := StreetSection.of(w)
			widths[String(parts["id"])] = true
			if String(parts["id"]) == "unknown":
				unclassified += 1
			if float(parts["carriageway"]) <= 0.0:
				unclassified += 1
	check(unclassified == 0, "every street in every district has a cross-section (%d unknown)" % unclassified)
	print("      classes in use: %s" % str(widths.keys()))
	var main := StreetSection.of(26.0)
	print("      a main street: carriageway %.1f m, bike %.1f m, parking %.1f m, sidewalk %.1f m each side, %.1f m in all" % [
		float(main["carriageway"]), float(main["bike"]), float(main["parking"]),
		float(main["sidewalk"]), float(main["total"])])

	print("== street test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
