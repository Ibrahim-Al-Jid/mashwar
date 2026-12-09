extends SceneTree
## Every side of a lot that faces a visible gap and carries no dressing at all: the blank-panel
## class. Prints the pair, the gap in metres and both heights.
##
## It reads Facade.facades, which is written when a building is dressed and not when its pieces are
## replayed from PieceCache, so a side that reads undressed here may still carry pieces. Confirm a
## hit against the chunk's own pieces before calling it blank.
##   godot --headless --path . --script res://scripts/dev/blanks.gd

const DISTRICT := "downtown"


func _initialize() -> void:
	Facade.facades.clear()
	var city := CityGenerator.generate(DistrictSpec.load_id(DISTRICT), 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	view.streamer.build_all_full()
	var dressed := {}
	for value in Facade.facades:
		var f: Dictionary = value
		dressed["%s|%d" % [String(f["lot"]), int(f["side"])]] = String(f["kind"])
	var undressed := 0
	var shown := 0
	for block in city["blocks"]:
		var lots: Array = block.get("lots", [])
		var heights: Array = block.get("heights", [])
		var analysis := Facade.block_analysis(lots)
		for i in lots.size():
			var lot: Rect2 = lots[i]
			var key_prefix := "%0.1f,%0.1f" % [lot.get_center().x, lot.get_center().y]
			var row: Array = analysis["sides"][i]
			for side in 4:
				var e: Dictionary = row[side]
				if bool(e["street"]):
					continue
				var gap := float(e["gap"])
				if gap < Facade.FLANK_MIN or gap >= 20.0:
					continue
				if dressed.has("%s|%d" % [key_prefix, side]):
					continue
				undressed += 1
				if shown < 10:
					shown += 1
					var beyond := Facade._nearest_beyond(lot, lots, side)
					var other_h := float(heights[beyond]) if beyond >= 0 and beyond < heights.size() else 0.0
					print("undressed lot %s side %d gap %.2f m, height %.1f next to %.1f (floors %.0f and %.0f)" % [
						key_prefix, side, gap, float(heights[i]), other_h,
						float(heights[i]) / 3.6, other_h / 3.6])
	print("sides facing a gap and carrying nothing: %d" % undressed)
	quit(0)
