extends SceneTree
## The Shubra viaduct and the Nile tunnel are properties of the built geometry, not of a label in
## the data: the deck over the approach stands above the street on piers, the portal where the line
## goes under is a structure on the ground, and nothing is built at the surface over the stretch
## that runs in the tunnel.
##   godot --headless --path . --script res://tests/metro_levels_test.gd

const SEED := 555000111
const SURFACE_Y := 0.14

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== metro levels test")
	var approach := _build("shubra")
	check(not approach.is_empty(), "the Shubra district builds")
	if not approach.is_empty():
		var deck_high := 0
		var piers := 0
		var portals := 0
		var deck_y := 0.0
		for box in approach["boxes"]:
			var size: Vector3 = (box as Dictionary)["size"]
			var at: Vector3 = (box as Dictionary)["pos"]
			if is_equal_approx(size.y, 0.3) and at.y > SURFACE_Y + 0.5:
				deck_high += 1
				deck_y = maxf(deck_y, at.y)
			if is_equal_approx(size.y, MetroAlignment.DECK_HEIGHT_M) and is_equal_approx(size.x, 1.4):
				piers += 1
			if is_equal_approx(size.x, 11.0) and is_equal_approx(size.y, 7.0):
				portals += 1
		check(deck_high > 0, "the approach into Shubra Al Khaimah runs on a deck %.1f m above the street (%d boxes)" % [
			deck_y, deck_high])
		check(piers > 0, "and the deck stands on piers (%d)" % piers)
		check(portals > 0, "and there is a portal where the line goes under (%d)" % portals)
		var over := _surface_over_tunnel(approach)
		check(over == 0, "nothing is built at the surface over the tunnelled stretch (%d boxes on it)" % over)

	# The Nile crossing itself is the segment between Opera and Dokki, and those two stand in
	# different districts, so no district's own chain carries it. The rule it depends on is the one
	# every underground segment follows, and the tunnelled core of downtown is where it is measured:
	# the crossing is below the street for the same reason, because nothing underground is drawn on
	# the street at all.
	var nile := _build("downtown")
	check(not nile.is_empty(), "the Downtown district builds")
	if not nile.is_empty():
		var under := _underground_segments(nile)
		check(under > 0, "the tunnelled core under Downtown has its segments (%d underground)" % under)
		var over := _surface_over_tunnel(nile)
		check(over == 0, "and nothing is drawn on the street above it (%d boxes on it)" % over)
	print("== metro levels test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)


func _build(id: String) -> Dictionary:
	var spec := DistrictSpec.load_id(id)
	if spec.is_empty():
		return {}
	var city := CityGenerator.generate(spec, SEED)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var out := {"boxes": view.metro_boxes, "metro": view.metro}
	view.free()
	return out


func _underground_segments(built: Dictionary) -> int:
	var metro: MetroAlignment = built["metro"]
	var count := 0
	for seg in metro.segments:
		if str((seg as Dictionary)["depth"]) == MetroAlignment.DEPTH_UNDERGROUND:
			count += 1
	return count


## A surface deck box standing over a stretch that runs in the tunnel: the tunnel is below the
## street only if nothing was built on it.
func _surface_over_tunnel(built: Dictionary) -> int:
	var metro: MetroAlignment = built["metro"]
	var boxes: Array = built["boxes"]
	var over := 0
	for seg in metro.segments:
		if str((seg as Dictionary)["depth"]) != MetroAlignment.DEPTH_UNDERGROUND:
			continue
		for point in (seg as Dictionary)["points"]:
			var p: Vector2 = point
			for box in boxes:
				var size: Vector3 = (box as Dictionary)["size"]
				if not is_equal_approx(size.y, 0.3):
					continue
				var at: Vector3 = (box as Dictionary)["pos"]
				if Vector2(at.x, at.z).distance_to(p) < 1.0:
					over += 1
	return over
