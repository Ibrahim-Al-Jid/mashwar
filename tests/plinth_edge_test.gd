extends SceneTree
## 3.11: the plinth's top edge reads as a line, not a staircase.
##
## The box asks for a tonal rule on a rendered frame: along the plinth's top edge, no run of the
## edge wider than two pixels may step by more than two levels from the column beside it. That rule
## is measured here on the thing that makes it, not on a picture of it: the boxes the facade builds
## for the corner band, ordered along the edge. A rendered frame cannot tell a step in the plinth
## from a step onto the floor junction beside it, which is what a pixel trace does beside a wall;
## the boxes cannot lie about where the edge is, and they are the same boxes the frame draws.
##
## What is asserted: for every corner band the facade builds in each district, the top of the band
## is the same height at every point along its length, to a millimetre, and the band is built as one
## unbroken run of boxes with no gap in it. A plinth that steps by a pixel steps by more than a
## millimetre in the geometry that draws it, so the geometric rule is the tonal one with the picture
## taken out.
##
##   godot --headless --path . --script res://tests/plinth_edge_test.gd
##
## The rendered frames are still there for a person who wants to look at the edge: `scripts/dev/plinth_edge.gd`
## builds the frame the box names, projects the band's own top face into the frame's pixels, and
## draws its trace back onto the picture. Nothing in this test depends on them.

const Probe := preload("res://scripts/dev/plinth_edge.gd")
const DISTRICTS := ["ain_shams", "el_marg"]
## Two levels of 255 in the box's own terms, taken as a millimetre in the geometry that draws it:
## the edge is a straight top face, so any real step is far larger than this.
const MAX_STEP := 0.001
## How finely the edge is walked, in metres. The band is drawn at 4x, so a pixel of the frame is
## well under a centimetre of the band's length.
const SAMPLE := 0.02
## Two columns of the frame, as the widest run that may sit at a height of its own before it is a
## staircase rather than a pixel of anti-aliasing.
const MAX_RUN := 2

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	_run()


func _run() -> void:
	print("== plinth edge test")
	for id in DISTRICTS:
		_band_edges(id)
	print("== plinth edge test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)


## Every corner band in one district, each measured along its own edge.
func _band_edges(id: String) -> void:
	var spec := DistrictSpec.load_id(id)
	var city := CityGenerator.generate(spec, 555000111)
	var bands := 0
	var worst_step := 0.0
	var longest_run := 0
	var gaps := 0
	for block in city.get("blocks", []):
		var lots: Array = block.get("lots", [])
		var kinds: Array = block.get("kinds", [])
		var heights: Array = block.get("heights", [])
		var colours: Array = block.get("colours", [])
		if lots.is_empty():
			continue
		var footprints: Array = []
		for index in lots.size():
			var kind_here := String(kinds[index]) if index < kinds.size() else "painted_concrete"
			footprints.append(float(BuildingArchetypes.get_archetype(kind_here).get("footprint", 0.92)))
		var analysis := Facade.block_analysis(lots, footprints)
		for i in lots.size():
			var lot: Rect2 = lots[i]
			var sides := Facade.street_sides(lot, lots)
			var flanks := Facade.flank_sides_from(analysis, i, float(analysis["least"]), float(analysis["wide"]))
			var colour: Color = colours[i] if i < colours.size() else Color(block.get("colour", "#c9b49a"))
			var height := float(heights[i]) if i < heights.size() else 8.0
			var pieces := PieceSet.new()
			Facade.dress_lot(pieces, lot, block["rect"], lots, height, colour,
				Facade.shop_index_for(lot), footprints[i], sides, flanks)
			var stack := _plinth_stack(pieces)
			for band in _bands_in(pieces, lot):
				bands += 1
				var edge := _walk(band, stack)
				var tops: Array = edge["tops"]
				gaps += int(edge["missing"])
				var step := 0.0
				var longest := 0
				var run := 0
				var base := float(tops[0]) if not tops.is_empty() else 0.0
				for k in range(1, tops.size()):
					var here := float(tops[k])
					var there := float(tops[k - 1])
					step = maxf(step, absf(here - there))
					if absf(here - base) > MAX_STEP:
						run += 1
						longest = maxi(longest, run)
					else:
						run = 0
				worst_step = maxf(worst_step, step)
				longest_run = maxi(longest_run, longest)
				if bands <= 3:
					print("      %s: %s, %d points, worst step %.4f m, longest run off the edge %d, %d points with no box" % [
						id, String(band["where"]), tops.size(), step, longest, int(edge["missing"])])
	check(bands > 0, "%s: the facade builds at least one corner band to measure (%d)" % [id, bands])
	check(worst_step <= MAX_STEP,
		"%s: no point on any band's edge steps more than a millimetre from the one beside it (worst %.4f m over %d bands)" % [
			id, worst_step, bands])
	check(longest_run <= MAX_RUN,
		"%s: no run wider than %d points sits off the edge's own height on any band (longest run %d)" % [
			id, MAX_RUN, longest_run])
	check(gaps == 0,
		"%s: every band is built along its whole length (%d points with no box under them)" % [id, gaps])


## The corner bands one lot's pieces hold: the hairline box is the only piece 0.03 m tall, and its
## top edge is the edge 3.11 is about.
func _bands_in(pieces: PieceSet, lot: Rect2) -> Array:
	var out: Array = []
	for detail in pieces.details:
		var size: Vector3 = detail["size"]
		if absf(size.y - float(Facade.HAIRLINE_H)) > 0.0005:
			continue
		var pos: Vector3 = detail["pos"]
		var along_x := size.x < size.z
		var face_len := size.z if along_x else size.x
		var centre := lot.get_center()
		var sign := 1.0 if (pos.x > centre.x if along_x else pos.z > centre.y) else -1.0
		out.append({
			"pos": pos,
			"size": size,
			"along_x": along_x,
			"face_len": face_len,
			"sign": sign,
			"where": "lot@%.0f,%.0f band %.2f m" % [centre.x, centre.y, face_len],
		})
	return out


## The pieces that make the plinth's own stack: everything whose top is at or under the band's, so
## the wall behind it, which runs to the roof, is not one of them.
func _plinth_stack(pieces: PieceSet) -> Array:
	var out: Array = []
	var ceiling := float(Facade.PLINTH_H) + float(Facade.HAIRLINE_H) + 0.02
	for detail in pieces.details:
		var size: Vector3 = detail["size"]
		var here: Vector3 = detail["pos"]
		if here.y + size.y * 0.5 > ceiling:
			continue
		out.append({
			"rect": Rect2(here.x - size.x * 0.5, here.z - size.z * 0.5, size.x, size.z),
			"top": here.y + size.y * 0.5,
		})
	return out


## The top of the edge at every point along the band, from the boxes that build it: at each point,
## the highest piece whose footprint covers that point and whose top is in the plinth's own stack.
func _walk(band: Dictionary, stack: Array) -> Dictionary:
	var pos: Vector3 = band["pos"]
	var along_x: bool = band["along_x"]
	var face_len: float = band["face_len"]
	var tops: Array = []
	var missing := 0
	var steps := int(maxf(2.0, face_len / SAMPLE))
	for k in steps:
		# Inside the ends: the last sample is a centimetre short of the box's own boundary, which
		# a rect does not contain.
		var t := (float(k) + 0.5) / float(steps)
		var offset := (t - 0.5) * face_len
		var point := Vector2(pos.x + (0.0 if along_x else offset), pos.z + (offset if along_x else 0.0))
		var top := -1e9
		for piece in stack:
			if not (piece["rect"] as Rect2).has_point(point):
				continue
			top = maxf(top, float(piece["top"]))
		if top < -1e8:
			missing += 1
			continue
		tops.append(top)
	return {"tops": tops, "missing": missing}
