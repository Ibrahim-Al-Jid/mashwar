extends SceneTree
## Every district that carries a station draws rail through it. A set standing at a platform in a
## district with no rail is a set nobody can ride: the doors open, the passenger boards, and the
## carriage has nothing to move along.
##
##   godot --headless --path . --script res://tests/station_rail_test.gd

const SEED := 555000111

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== station rail test")
	var with_station := 0
	var with_rail := 0
	var bare: Array = []
	for id in DistrictSpec.all_ids():
		var spec := DistrictSpec.load_id(id)
		var stations: Array = spec.get("stations", [])
		if stations.is_empty():
			continue
		with_station += 1
		var city := CityGenerator.generate(spec, SEED)
		var alignment := MetroAlignment.new()
		alignment.build(city)
		if alignment.segments.is_empty():
			bare.append(String(id))
		else:
			with_rail += 1
	check(bare.is_empty(), "every district with a station draws rail through it (%d of %d)" % [with_rail, with_station])
	if not bare.is_empty():
		print("      no rail in %d districts: %s" % [bare.size(), ", ".join(bare.slice(0, 8))])
	print("== station rail test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
