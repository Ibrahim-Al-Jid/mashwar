extends SceneTree
## A street you can cross, an alley that opens into it, and a level crossing where a train runs
## through traffic. The counters come from the view, so the test checks the world that was
## drawn rather than that a function was called.
##   godot --headless --path . --script res://tests/crossing_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== crossing test")
	var total_crossings := 0
	var total_alley_mouths := 0
	var total_level := 0
	for id in ["ain_shams", "downtown", "el_marg", "shubra"]:
		var spec := DistrictSpec.load_id(id)
		var city := CityGenerator.generate(spec, 555000111)
		var view := CityView.new()
		root.add_child(view)
		view.build(city)
		# The road pass runs when a chunk builds, so build the whole district at full detail.
		view.streamer.build_all_full()
		var crossings := int(view.road_counts["crossings"])
		var mouths := int(view.road_counts["alley_mouths"])
		var level := int(view.road_counts["level_crossings"])
		total_crossings += crossings
		total_alley_mouths += mouths
		total_level += level
		check(crossings > 0, "%s: streets are crossed at their junctions (%d crossings)" % [id, crossings])
		print("      %-10s %4d crossings, %3d alley mouths, %2d level crossings" % [id, crossings, mouths, level])
		view.queue_free()
	check(total_level > 0, "a train running at grade gets a level crossing (%d)" % total_level)
	check(total_alley_mouths > 0, "alleys open into the street they meet (%d mouths)" % total_alley_mouths)
	check(total_crossings > 100, "the four districts have %d crossings between them" % total_crossings)
	print("      alley mouths: %d, level crossings: %d" % [total_alley_mouths, total_level])
	print("== crossing test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
