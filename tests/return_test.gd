extends SceneTree
## A return between two frontages on the same street is a wall the player walks past from the
## pavement, so it carries a base line at ground level. A true flank, seen only through a slot
## behind the street, does not. Both are asserted on the built world, and the coplanar count is
## asserted on the same build so a new piece cannot quietly bring the shimmer back.
##   godot --headless --path . --script res://tests/return_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== return test")
	Chunk.record_all = true
	Chunk.recorded.clear()
	Facade.boards.clear()
	var city := CityGenerator.generate(DistrictSpec.load_id("downtown"), 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	view.streamer.build_all_full()
	# Boxes only: a shipped model recorded as a prop is not a box, and its bounding size is not a
	# face, so a coplanar count over the props would be counting something the world never draws.
	var boxes: Array = []
	for value in Chunk.recorded:
		if String((value as Dictionary).get("layer", "")) != "prop":
			boxes.append(value)
	var returns := 0
	var returns_with_base := 0
	var flanks := 0
	var flanks_with_base := 0
	var seams := 0
	var seams_with_base := 0
	var returns_with_line := 0
	var flanks_with_line := 0
	var seams_with_line := 0
	for block in city["blocks"]:
		var lots: Array = block["lots"]
		var kinds: Array = block.get("kinds", [])
		# The block's own footprints are part of the flank rule: the gap the rule measures is the gap
		# between the buildings, and a building stands inside its lot by its footprint.
		var footprints: Array = []
		for i in lots.size():
			var kind_here := String(kinds[i]) if i < kinds.size() else "painted_concrete"
			footprints.append(float(BuildingArchetypes.get_archetype(kind_here).get("footprint", 0.92)))
		var analysis := Facade.block_analysis(lots, footprints)
		var least := maxf(Facade.FLANK_MIN, float(analysis["least"]) * 0.5)
		var wide := float(analysis["wide"])
		for i in lots.size():
			var lot: Rect2 = lots[i]
			var fp := float(footprints[i]) if i < footprints.size() else 0.92
			var inset := (1.0 - fp) * 0.5
			var wall := Rect2(lot.position + Vector2(lot.size.x * inset, lot.size.y * inset),
				lot.size * fp)
			for side in 4:
				var e: Dictionary = analysis["sides"][i][side]
				if bool(e["street"]):
					continue
				var gap := float(e["gap"])
				# The narrow slots only: a wide one already carries a full plinth and a door, and
				# this test is about the metre-wide return that used to carry nothing.
				var opens := bool(e.get("opens", false))
				var plain := opens and gap < Facade.SEAM_MAX
				if not plain and (gap >= minf(wide, 20.0) or (gap < least and not opens)):
					continue
				var face := 0.0
				var lo := 0.0
				var hi := 0.0
				match side:
					0:
						face = wall.position.x
						lo = wall.position.y
						hi = wall.end.y
					1:
						face = wall.end.x
						lo = wall.position.y
						hi = wall.end.y
					2:
						face = wall.position.y
						lo = wall.position.x
						hi = wall.end.x
					_:
						face = wall.end.y
						lo = wall.position.x
						hi = wall.end.x
				var base := false
				var line := false
				for value in boxes:
					var b: Dictionary = value
					var size: Vector3 = b["size"]
					var pos: Vector3 = b["pos"]
					var along := pos.z if side < 2 else pos.x
					if along < lo - 0.3 or along > hi + 0.3:
						continue
					var across := pos.x if side < 2 else pos.z
					if absf(across - face) > 0.45:
						continue
					if absf(size.y - Facade.PLINTH_H) <= 0.05 \
							and absf(pos.y - Facade.PLINTH_H * 0.5) <= 0.15:
						base = true
					if absf(size.y - Facade.HAIRLINE_H) <= 0.01 \
							and absf(pos.y - (Facade.PLINTH_H + Facade.HAIRLINE_H * 0.5)) <= 0.05:
						line = true
				if plain:
					seams += 1
					if base:
						seams_with_base += 1
					if line:
						seams_with_line += 1
				elif opens:
					returns += 1
					if base:
						returns_with_base += 1
					if line:
						returns_with_line += 1
				else:
					flanks += 1
					if base:
						flanks_with_base += 1
					if line:
						flanks_with_line += 1
	check(returns > 0, "the built world has passages of 1.2 m and wider (%d)" % returns)
	check(returns_with_base == returns,
		"every return carries a base line at ground level (%d of %d)" % [returns_with_base, returns])
	check(flanks > 0, "the built world has true flanks (%d)" % flanks)
	check(flanks_with_base == 0,
		"no true flank carries a base line (%d of %d)" % [flanks_with_base, flanks])
	check(seams > 0, "the built world has party walls under 1.2 m (%d)" % seams)
	check(returns_with_line == returns,
		"every return carries the hairline at the band's top edge (%d of %d)" % [returns_with_line, returns])
	check(flanks_with_line == 0,
		"no true flank carries the hairline (%d of %d)" % [flanks_with_line, flanks])
	check(seams_with_line == 0,
		"no party wall carries the hairline (%d of %d)" % [seams_with_line, seams])
	check(seams_with_base == 0,
		"no party wall carries a base band (%d of %d)" % [seams_with_base, seams])
	var counted := Coplanar.count(boxes)
	check(int(counted["exposed"]) <= 29,
		"exposed coplanar pairs do not creep back up over the 29 accepted at a5319e8 (%d)" % int(counted["exposed"]))
	print("== return test: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)
