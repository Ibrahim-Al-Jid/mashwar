extends SceneTree

const StreetNamesLib := preload("res://scripts/world/street_names.gd")
## The street plates' names: every junction carries one, both scripts say the same thing, the name
## is the seed's and not the frame's, and no name is empty. 3.8.
##
##   godot --headless --path . --script res://tests/street_name_test.gd

var _checks := 0
var _failures := 0


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== street name test")
	var total_named := 0
	for id in ["downtown", "ain_shams", "el_marg"]:
		var spec := DistrictSpec.load_id(id)
		var city := CityGenerator.generate(spec, 555000111)
		var graph: CityGraph = city["graph"]
		var junctions := 0
		var unnamed := 0
		var mismatched := 0
		var forms := {}
		var sample := ""
		for node in graph.nodes:
			if int(node["kind"]) != CityGraph.NodeKind.JUNCTION:
				continue
			junctions += 1
			var tags: Dictionary = node.get("tags", {})
			var ar := String(tags.get("street_ar", ""))
			var en := String(tags.get("street_en", ""))
			if ar == "" or en == "":
				unnamed += 1
				continue
			forms[ar.split(" ")[0]] = true
			var expected: Dictionary = StreetNamesLib.name_for(int(node["id"]),
				graph.neighbours(int(node["id"])).size(), 555000111)
			if ar != String(expected["ar"]) or en != String(expected["en"]):
				mismatched += 1
			elif sample == "":
				sample = "%s / %s" % [ar, en]
		check(junctions > 0, "%s: the district has junctions to name (%d)" % [id, junctions])
		check(unnamed == 0, "%s: every junction carries a name (%d without)" % [id, unnamed])
		check(mismatched == 0, "%s: the name is the seed's own, recomputed (%d differed)" % [id, mismatched])
		check(forms.size() >= 2, "%s: the district has more than one street name (%d)" % [id, forms.size()])
		total_named += junctions
		print("      %s: %d junctions named, %d forms, e.g. %s" % [id, junctions, forms.size(), sample])
		var again := CityGenerator.generate(spec, 555000111)
		var other := CityGenerator.generate(spec, 555000112)
		var same := 0
		var differs := 0
		var span := mini(graph.nodes.size(), (again["graph"] as CityGraph).nodes.size())
		for i in span:
			var a := String((graph.nodes[i]["tags"] as Dictionary).get("street_ar", ""))
			var b := String(((again["graph"] as CityGraph).nodes[i]["tags"] as Dictionary).get("street_ar", ""))
			var c := String(((other["graph"] as CityGraph).nodes[i]["tags"] as Dictionary).get("street_ar", ""))
			if a == b:
				same += 1
			if a != c:
				differs += 1
		check(same == span, "%s: the same seed names the streets the same way (%d of %d)" % [id, same, span])
		check(differs > 0, "%s: a different seed renames them (%d of %d differ)" % [id, differs, span])
	check(total_named > 100, "the three districts name %d junctions between them" % total_named)
	print("street_name_test: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
