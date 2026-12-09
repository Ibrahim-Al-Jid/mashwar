extends SceneTree
## Every side of a lot that faces a visible gap and carries no dressing at all: the blank-side
## class, read off the pieces the chunks actually built rather than off the dressing record, which
## is only written when a building is dressed and not when its pieces replay from the cache.
##   godot --headless --path . --script res://scripts/dev/blanks.gd

const DISTRICT := "downtown"


func _initialize() -> void:
	Chunk.record_all = true
	Chunk.recorded.clear()
	Facade.boards.clear()
	var city := CityGenerator.generate(DistrictSpec.load_id(DISTRICT), 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	view.streamer.build_all_full()
	var boxes: Array = Chunk.recorded
	print("pieces built: %d" % boxes.size())
	var blank := 0
	var party := 0
	var dressed := 0
	var shown := 0
	for block in city["blocks"]:
		var lots: Array = block.get("lots", [])
		var heights: Array = block.get("heights", [])
		var kinds: Array = block.get("kinds", [])
		var footprints: Array = []
		for i in lots.size():
			var kind_here := String(kinds[i]) if i < kinds.size() else "painted_concrete"
			footprints.append(float(BuildingArchetypes.get_archetype(kind_here).get("footprint", 0.92)))
		var analysis := Facade.block_analysis(lots, footprints)
		var least := maxf(Facade.FLANK_MIN, float(analysis["least"]) * 0.5)
		for i in lots.size():
			var lot: Rect2 = lots[i]
			var fp := float(footprints[i])
			var inset := (1.0 - fp) * 0.5
			var wall := Rect2(lot.position + Vector2(lot.size.x * inset, lot.size.y * inset),
				lot.size * fp)
			for side in 4:
				var e: Dictionary = analysis["sides"][i][side]
				if bool(e["street"]):
					continue
				var gap := float(e["gap"])
				var opens_here := bool(e.get("opens", false))
				if gap >= 20.0 or (gap < least and not opens_here):
					continue
				var face := 0.0
				var lo := 0.0
				var hi := 0.0
				var outward := 0.0
				match side:
					0:
						face = wall.position.x
						lo = wall.position.y
						hi = wall.end.y
						outward = -1.0
					1:
						face = wall.end.x
						lo = wall.position.y
						hi = wall.end.y
						outward = 1.0
					2:
						face = wall.position.y
						lo = wall.position.x
						hi = wall.end.x
						outward = -1.0
					_:
						face = wall.end.y
						lo = wall.position.x
						hi = wall.end.x
						outward = 1.0
				var count := 0
				for value in boxes:
					var b: Dictionary = value
					if String(b["layer"]) == "box":
						continue
					var pos: Vector3 = b["pos"]
					var along := pos.z if side < 2 else pos.x
					if along < lo - 0.4 or along > hi + 0.4:
						continue
					var across := pos.x if side < 2 else pos.z
					var d := (across - face) * outward
					if d < -0.1 or d > 0.7:
						continue
					count += 1
				var plain := bool(e.get("opens", false)) and gap < Facade.SEAM_MAX
				if count == 0 and plain:
					party += 1
					continue
				if count == 0:
					blank += 1
					if shown < 8:
						shown += 1
						print("blank: lot %0.1f,%0.1f side %d gap %.2f m height %.1f opens %s" % [
							lot.get_center().x, lot.get_center().y, side, gap, float(heights[i]),
							str(bool(e.get("opens", false)))])
				else:
					dressed += 1
	print("sides facing a gap: %d dressed, %d plain by design (party walls), %d undressed by accident" % [
		dressed, party, blank])
	quit(0)
