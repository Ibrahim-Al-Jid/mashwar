extends SceneTree
## The frame 3.11 is measured on, and the numbers that come off it: the plinth's top edge on a
## corner band, the base line a return gets when it opens onto the street, seen from the pavement.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 2560x1440 \
##       --script res://scripts/dev/plinth_edge.gd -- /tmp/plinth.png [district] [along|square]
##
## The band is `facade.gd`'s `elif not shopfront and corner_band` branch, and only a flank that
## `flank_sides_from` marks `opens` and not `plain` gets it. The probe asks the facade's own two
## static functions which lot that is, then rebuilds the wall position the same way `_dress_side`
## does, so the camera stands in front of the band and not in front of a shopfront or an awning.
##
## `along` stands the camera on the pavement looking along the band; `square` puts it out in the
## street looking at the band face on. Both print the same trace: for every column, the row where
## the band's top edge sits, and the tone either side of it. The trace is drawn back onto a copy
## of the frame in red, because the numbers cannot say whether the edge being measured is the
## hairline or the floor junction beside it, and the marked frame can.

const SETTLE_FRAMES := 30


## The frame 3.11 is measured on, built here once so the probe and the test cannot drift apart:
## the district, the sun aimed at the band, the sky, and the camera in one of the box's two
## views. Returns the band and the camera; the caller renders and measures.
static func build_frame(parent: Node, id: String, mode: String) -> Dictionary:
	var spec := DistrictSpec.load_id(id)
	var city := CityGenerator.generate(spec, 555000111)
	var view := CityView.new()
	parent.add_child(view)
	view.build(city)
	var size: Vector2 = city["size"]
	var centre := Vector2(size.x * 0.5, size.y * 0.5)
	var band := find_band(city, centre)
	if band.is_empty():
		return {}
	var face: Vector3 = band["face"]
	var outward: Vector3 = band["outward"]
	var along: Vector3 = band["along"]
	var stand := Vector2(face.x, face.z) + Vector2(outward.x, outward.z) * 1.1
	for frame in SETTLE_FRAMES:
		view.streamer.update_for(stand)
	# The sun is aimed at the band rather than left at the district's default angle: a return that
	# opens onto the street is a slot between two buildings, and the default angle leaves it in
	# shadow, where a 3 cm near-black hairline has no tone to measure.
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	parent.add_child(sun)
	sun.global_position = face + outward * 9.0 + Vector3.UP * 11.0
	sun.look_at(face + Vector3.UP * 1.2, Vector3.UP)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_SKY
	world.environment.sky = Sky.new()
	world.environment.sky.sky_material = ProceduralSkyMaterial.new()
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	world.environment.ambient_light_energy = 0.7
	parent.add_child(world)
	var camera := Camera3D.new()
	camera.fov = 60.0
	parent.add_child(camera)
	if mode == "square":
		# Out in the street, looking at the band face on.
		# Far enough back to see the band across the frame, and no further than the slot allows:
		# standing six metres out of a three metre slot puts the camera inside the neighbour.
		var back := clampf(float(band.get("gap", 6.0)) - 0.8, 1.2, 6.0)
		var at := Vector2(face.x, face.z) + Vector2(outward.x, outward.z) * back
		camera.global_position = Vector3(at.x, 1.7, at.y)
		camera.look_at(Vector3(face.x, 1.1, face.z), Vector3.UP)
	else:
		# On the pavement beside the wall, looking along the band, the aim leaning into the wall so
		# the band runs down the frame instead of out of it.
		var here := Vector2(face.x, face.z) + Vector2(outward.x, outward.z) * 0.7 \
			+ Vector2(along.x, along.z) * float(band["face_len"]) * 0.42
		var aim := Vector2(face.x, face.z) + Vector2(outward.x, outward.z) * 0.2 \
			+ Vector2(along.x, along.z) * float(band["face_len"]) * -0.45
		camera.global_position = Vector3(here.x, 1.7, here.y)
		camera.look_at(Vector3(aim.x, 1.15, aim.y), Vector3.UP)
	camera.current = true
	return {"camera": camera, "band": band, "city": city}


## The band's top edge in the frame, read from the box that builds it: the top face's edge sampled
## along its length and projected. A straight line in the world projects to a straight line in the
## frame, so these samples say where the plinth's edge is in every column, and the picture only has
## to say where the hairline sits within a couple of rows of it. That is what keeps the trace on the
## plinth's own edge instead of wandering onto the floor junction beside it.
##
## The projection is scaled from the viewport's own space into the image's pixels: the project draws
## at 2x, so the viewport's visible rect is half the image it renders into.
static func edge_samples(camera: Camera3D, band: Dictionary, image_size: Vector2i) -> PackedVector2Array:
	var face: Vector3 = band["face"]
	var along: Vector3 = band["along"]
	var half: Vector3 = along * (float(band["face_len"]) * 0.5)
	var top := face + Vector3(0.0, float(band.get("top_h", Facade.PLINTH_H)), 0.0)
	var viewport := camera.get_viewport()
	var visible: Vector2 = viewport.get_visible_rect().size if viewport != null else Vector2(image_size)
	var scale := Vector2(image_size) / visible
	var edge := PackedVector2Array()
	for step in range(0, 81):
		var t := float(step) / 80.0
		var point: Vector3 = top + half * (t * 2.0 - 1.0)
		# The camera stands beside the band, so part of the edge is behind it: a point behind the
		# camera has no place in the frame, and asking for one returns a number that is not one.
		if camera.is_position_behind(point):
			continue
		var p := camera.unproject_position(point) * scale
		if p.x < 0.0 or p.x > float(image_size.x - 1) or p.y < 0.0 or p.y > float(image_size.y - 1):
			continue
		edge.append(p)
	return edge


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/plinth.png"
	var id: String = args[1] if args.size() > 1 else "ain_shams"
	var mode: String = args[2] if args.size() > 2 else "along"

	var built := build_frame(root, id, mode)
	if built.is_empty():
		print("[plinth] no corner band in %s" % id)
		quit(1)
		return
	var band: Dictionary = built["band"]
	var face: Vector3 = band["face"]
	var outward: Vector3 = band["outward"]
	var along: Vector3 = band["along"]
	for wait_frame in 20:
		await process_frame
	var image := root.get_texture().get_image()
	image.save_png(out)
	print("[plinth] %s %s, band at (%.1f, %.1f) facing (%.0f, %.0f) along (%.0f, %.0f), face_len %.2f, %s view, %dx%d -> %s" % [
		id, String(band["where"]), face.x, face.z, outward.x, outward.z, along.x, along.z,
		float(band["face_len"]), mode, image.get_width(), image.get_height(), out])
	var edge := edge_samples(built["camera"], band, image.get_size())
	var lo := 1e9
	var hi := -1e9
	for p in edge:
		lo = minf(lo, p.x)
		hi = maxf(hi, p.x)
	print("[plinth] the band's top edge covers %d columns of the frame (x %d..%d, %d samples)" % [
		int(hi - lo), int(lo), int(hi), edge.size()])
	var measured := measure(image, edge)
	if measured.is_empty():
		print("[plinth] no edge found in the window")
		quit(1)
		return
	print("[plinth] %d columns traced, fitted edge row = %.2f + %.4f * column, RMS residual %.2f px, %d columns more than two pixels off the line, worst %.2f px, worst tone step between neighbours %.1f of 255, longest run of columns stepping more than two levels %d at column %d" % [
		int(measured["columns"]), float(measured["intercept"]), float(measured["slope"]), float(measured["rms"]),
		int(measured["off_line"]), float(measured["worst_residual"]), float(measured["worst_step"]) * 255.0,
		int(measured["longest_run"]), int(measured["longest_at"])])
	# The trace drawn back onto the frame, in red: the numbers say whether the edge is straight,
	# this says whether the edge being measured is the hairline or something beside it.
	var marked := image.duplicate() as Image
	var xs: PackedInt32Array = measured["columns_x"]
	var rows: PackedInt32Array = measured["columns_row"]
	for i in xs.size():
		for dy in range(-1, 2):
			var y := rows[i] + dy
			if y >= 0 and y < image.get_height():
				marked.set_pixel(xs[i], y, Color(1.0, 0.0, 0.0))
	marked.save_png(String(out).replace(".png", "_trace.png"))
	quit(0)


## The corner band nearest the district's middle, read from the pieces the facade actually builds
## for the lot: `dress_lot` is run for the lot exactly as the view runs it, and the band is the
## hairline box that comes out. A lot whose wall carries no hairline is not a candidate whatever
## the flank rule predicted, so the frame can never be a picture of a wall that has no band on it.
static func find_band(city: Dictionary, centre: Vector2) -> Dictionary:
	var blocks: Array = city.get("blocks", [])
	var best: Dictionary = {}
	var best_gap := -1.0
	var best_distance := 1e9
	for block in blocks:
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
			var distance := lot.get_center().distance_to(centre)
			var sides := Facade.street_sides(lot, lots)
			var flanks := Facade.flank_sides_from(analysis, i, float(analysis["least"]), float(analysis["wide"]))
			var colour: Color = colours[i] if i < colours.size() else Color(block.get("colour", "#c9b49a"))
			var height := float(heights[i]) if i < heights.size() else 8.0
			var pieces := PieceSet.new()
			Facade.dress_lot(pieces, lot, block["rect"], lots, height, colour,
				Facade.shop_index_for(lot), footprints[i], sides, flanks)
			var found := band_from_pieces(pieces, lot)
			if found.is_empty():
				continue
			# The width of the slot the band faces, from the block analysis's own number for the
			# side whose wall the hairline sits on.
			var face: Vector3 = found["face"]
			for side in 4:
				var wall := band_geometry(lot, side, footprints[i])
				if wall.is_empty():
					continue
				if (wall["face"] as Vector3).distance_to(face) < 0.02:
					found["gap"] = float(analysis["sides"][i][side]["gap"])
					found["side"] = side
					break
			var gap := float(found.get("gap", 0.0))
			found["where"] = "lot@%.0f,%.0f side %s, slot %.2f m, %s" % [
				lot.get_center().x, lot.get_center().y, str(found.get("side", -1)),
				gap, String(found["where"])]
			# The widest slot the district offers, and the one nearest the middle among equals: a
			# camera has to stand somewhere, and a band with no slot in front of it is a picture of
			# the neighbour's wall.
			if gap > best_gap + 0.01 or (absf(gap - best_gap) <= 0.01 and distance < best_distance):
				best = found
				best_gap = gap
				best_distance = distance
	return best


## The band the facade built for one lot: the hairline box's own size and position, which is the
## edge 3.11 is about. It is the only piece 0.03 m tall, and its long axis is the band's.
static func band_from_pieces(pieces: PieceSet, lot: Rect2) -> Dictionary:
	for detail in pieces.details:
		var size: Vector3 = detail["size"]
		if absf(size.y - float(Facade.HAIRLINE_H)) > 0.0005:
			continue
		var pos: Vector3 = detail["pos"]
		var along_x := size.x < size.z
		var face_len := size.z if along_x else size.x
		var depth := size.x if along_x else size.z
		var centre := lot.get_center()
		var sign := 1.0 if (pos.x > centre.x if along_x else pos.z > centre.y) else -1.0
		var outward := Vector3(sign, 0.0, 0.0) if along_x else Vector3(0.0, 0.0, sign)
		var along := Vector3(0.0, 0.0, 1.0) if along_x else Vector3(1.0, 0.0, 0.0)
		# The plane a player sees is the outside of the box, half its depth out from its middle.
		var face := Vector3(pos.x, 0.0, pos.z) + outward * depth * 0.5
		return {
			"face": face,
			"outward": outward,
			"along": along,
			"face_len": face_len,
			"top_h": pos.y,
			"where": "hairline %.2f m long at %.2f m up" % [face_len, pos.y],
		}
	return {}


## Where the band's face is, from the same numbers `_dress_side` uses: the wall is the lot inset by
## half of what the footprint takes off each axis.
static func band_geometry(lot: Rect2, side: int, footprint: float) -> Dictionary:
	var inset := (1.0 - footprint) * 0.5
	var wall := Rect2(lot.position + Vector2(lot.size.x * inset, lot.size.y * inset),
		lot.size * footprint)
	var along_x := side < 2
	var face_len := wall.size.y if along_x else wall.size.x
	if face_len < 1.2:
		return {}
	var sign := 1.0 if (side == 1 or side == 3) else -1.0
	var centre := wall.get_center()
	var face := Vector3(centre.x + sign * wall.size.x * 0.5, 0.0, centre.y) if along_x \
		else Vector3(centre.x, 0.0, centre.y + sign * wall.size.y * 0.5)
	var outward := Vector3(sign, 0.0, 0.0) if along_x else Vector3(0.0, 0.0, sign)
	var along := Vector3(0.0, 0.0, 1.0) if along_x else Vector3(1.0, 0.0, 0.0)
	return {"face": face, "outward": outward, "along": along, "face_len": face_len}


## The top edge of the band, column by column: the row where a bright wall drops into the near-black
## hairline, and the tone either side of it.
static func measure(image: Image, edge: PackedVector2Array = PackedVector2Array()) -> Dictionary:
	var w := image.get_width()
	var h := image.get_height()
	# The band sits low in a pavement frame, and its signature is a bright wall above a near-black
	# hairline below: hairline_tint is 0.08 of the wall's own colour, so the drop is large and the
	# tone under it is dark. A window, a shadow or a car fails one of the two.
	var top := int(h * 0.45)
	var bottom := int(h * 0.95)
	var xs := PackedInt32Array()
	var rows := PackedInt32Array()
	if edge.size() >= 2:
		# The edge's own line, read from the box that builds it: the top face's edge sampled along
		# its length and projected. A straight 3D line projects to a straight 2D line, so a fit to
		# those samples is where the plinth's edge is in every column, and the picture only has to
		# say where the hairline sits within a couple of rows of it.
		var n_e := float(edge.size())
		var e_mx := 0.0
		var e_my := 0.0
		var e_lo := 1e9
		var e_hi := -1e9
		for p in edge:
			e_mx += p.x
			e_my += p.y
			e_lo = minf(e_lo, p.x)
			e_hi = maxf(e_hi, p.x)
		e_mx /= n_e
		e_my /= n_e
		var e_sxy := 0.0
		var e_sxx := 0.0
		for p in edge:
			var dx := p.x - e_mx
			e_sxy += dx * (p.y - e_my)
			e_sxx += dx * dx
		var e_slope := e_sxy / e_sxx if e_sxx > 0.0 else 0.0
		var e_intercept := e_my - e_slope * e_mx
		var left := maxi(int(floor(e_lo)), 0)
		var right := mini(int(ceil(e_hi)), w - 1)
		for x in range(left, right + 1):
			var want := e_intercept + e_slope * float(x)
			var found := -1
			var darkest := 1e9
			for y in range(int(round(want)) - 4, int(round(want)) + 5):
				if y < 0 or y >= h:
					continue
				var v := _luma(image.get_pixel(x, y))
				if v < darkest:
					darkest = v
					found = y
			# The hairline's signature is a bright wall above a near-black strip, so the test is the
			# drop against the wall above it rather than an absolute tone: a white district's
			# hairline is not the same number as a grey one's, but both are a fraction of the wall.
			var wall := _luma(image.get_pixel(x, clampi(int(round(want)) - 7, 0, h - 1)))
			if found < 0 or darkest > 0.24 or darkest > wall * 0.62:
				continue
			xs.append(x)
			rows.append(found)
	else:
		# No box to read the edge from: find the hairline in the middle column and follow it out
		# to both sides, each column allowed only three rows from the one beside it. Following it
		# is what keeps the trace on one edge, but the lowest qualifying edge in a column can be the
		# floor junction in one column and the hairline in the next, which is why the test reads the
		# edge from the box instead of leaning on this.
		var left := int(w * 0.20)
		var right := int(w * 0.80) - 1
		var mid := int(w * 0.50)
		var mid_row := -1
		var mid_dark := 1e9
		for y in range(top, bottom - 8):
			var v := _luma(image.get_pixel(mid, y))
			if v < mid_dark:
				mid_dark = v
				mid_row = y
		if mid_row < 0 or mid_dark > 0.22:
			return {}
		xs.append(mid)
		rows.append(mid_row)
		for direction in [1, -1]:
			var row := mid_row
			var x := mid
			while true:
				x += direction
				if x < left or x > right:
					break
				var found := -1
				var darkest := 1e9
				for y in range(row - 3, row + 4):
					if y < top or y >= bottom:
						continue
					var v := _luma(image.get_pixel(x, y))
					if v < darkest:
						darkest = v
						found = y
				if found < 0 or darkest > 0.22:
					break
				xs.append(x)
				rows.append(found)
				row = found
	if xs.is_empty():
		return {}
	# A line reads as a line: the edge row against the column is a straight line in a perspective
	# frame, so fit one and count the columns that leave it. A staircase is a column two or more
	# pixels off the fit, which is what the box's two-pixel rule is about.
	var n := float(xs.size())
	var mean_x := 0.0
	var mean_y := 0.0
	for i in xs.size():
		mean_x += float(xs[i])
		mean_y += float(rows[i])
	mean_x /= n
	mean_y /= n
	var sxy := 0.0
	var sxx := 0.0
	for i in xs.size():
		var dx := float(xs[i]) - mean_x
		sxy += dx * (float(rows[i]) - mean_y)
		sxx += dx * dx
	var slope := sxy / sxx if sxx > 0.0 else 0.0
	var intercept := mean_y - slope * mean_x
	var off := 0
	var worst := 0.0
	var sum_sq := 0.0
	for i in xs.size():
		var residual := absf(float(rows[i]) - (intercept + slope * float(xs[i])))
		sum_sq += residual * residual
		worst = maxf(worst, residual)
		if residual > 2.0:
			off += 1
	var rms := sqrt(sum_sq / n)
	var worst_step := 0.0
	# The box's own measurement: a run of columns wider than two pixels whose tone steps by more
	# than two levels from the column beside it. A single column that jumps is the hairline ending,
	# which the box allows; a run of them is a staircase, which it does not.
	var order: Array = []
	for i in xs.size():
		order.append(i)
	order.sort_custom(func(a, b): return xs[a] < xs[b])
	var run := 0
	var longest := 0
	var longest_at := -1
	var tone_steps := PackedFloat32Array()
	for k in range(1, order.size()):
		var here: int = int(order[k])
		var there: int = int(order[k - 1])
		var step := absf(_luma(image.get_pixel(xs[here], rows[here])) - _luma(image.get_pixel(xs[there], rows[there])))
		tone_steps.append(step)
		worst_step = maxf(worst_step, step)
		if step > 2.0 / 255.0:
			run += 1
			if run > longest:
				longest = run
				longest_at = xs[here]
		else:
			run = 0
	return {
		"columns": xs.size(),
		"intercept": intercept,
		"slope": slope,
		"rms": rms,
		"off_line": off,
		"worst_residual": worst,
		"worst_step": worst_step,
		"longest_run": longest,
		"longest_at": longest_at,
		"columns_x": xs,
		"columns_row": rows,
	}


static func _luma(colour: Color) -> float:
	return colour.r * 0.2126 + colour.g * 0.7152 + colour.b * 0.0722
