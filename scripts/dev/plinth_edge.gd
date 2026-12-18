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
		var at := Vector2(face.x, face.z) + Vector2(outward.x, outward.z) * 6.0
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
	var measured := measure(image)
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


## The first corner band near the district's middle: a flank that `flank_sides_from` marks as
## opening onto the street and not plain, which is the only way `facade.gd` reaches the branch.
static func find_band(city: Dictionary, centre: Vector2) -> Dictionary:
	var blocks: Array = city.get("blocks", [])
	var best: Dictionary = {}
	var best_distance := 1e9
	for block in blocks:
		var lots: Array = block.get("lots", [])
		var kinds: Array = block.get("kinds", [])
		if lots.is_empty():
			continue
		var footprints: Array = []
		for index in lots.size():
			var kind_here := String(kinds[index]) if index < kinds.size() else "painted_concrete"
			footprints.append(float(BuildingArchetypes.get_archetype(kind_here).get("footprint", 0.92)))
		var analysis := Facade.block_analysis(lots, footprints)
		var setback := float(analysis["least"])
		var wide_gap := float(analysis["wide"])
		for i in lots.size():
			var lot: Rect2 = lots[i]
			var distance := lot.get_center().distance_to(centre)
			if distance > best_distance:
				continue
			var flanks := Facade.flank_sides_from(analysis, i, setback, wide_gap)
			for entry in flanks:
				if entry is Dictionary and bool(entry.get("opens", false)) and not bool(entry.get("plain", false)):
					var found := band_geometry(lot, int(entry["side"]), footprints[i])
					if found.is_empty():
						continue
					found["where"] = "lot@%.0f,%.0f side %d" % [lot.get_center().x, lot.get_center().y, int(entry["side"])]
					best = found
					best_distance = distance
					break
	return best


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
static func measure(image: Image) -> Dictionary:
	var w := image.get_width()
	var h := image.get_height()
	# The band sits low in a pavement frame, and its signature is a bright wall above a near-black
	# hairline below: hairline_tint is 0.08 of the wall's own colour, so the drop is large and the
	# tone under it is dark. A window, a shadow or a car fails one of the two.
	var top := int(h * 0.45)
	var bottom := int(h * 0.95)
	# Two passes: find the hairline in every column, then follow it from the strongest column out
	# to both sides, each column allowed only three rows from the one beside it. Following it is
	# what keeps the trace on one edge: the lowest qualifying edge in a column can be the floor
	# junction in one column and the hairline in the next, and a fit over that mixture measures
	# nothing. If the band's edge steps, the trace steps with it, which is the thing being measured.
	var candidates := {}
	var strongest := -1
	var strongest_drop := 0.0
	for x in range(int(w * 0.20), int(w * 0.80)):
		var best_row := -1
		var best_drop := 0.0
		# The hairline is a dark line with wall on both sides of it: bright above, near-black in it,
		# and the plinth band below it. A step down into the floor is dark below with nothing under
		# it, which is why the first version of this traced the floor junction instead.
		for y in range(top, bottom - 4):
			var here := _luma(image.get_pixel(x, y))
			var above := _luma(image.get_pixel(x, y - 2))
			var below := _luma(image.get_pixel(x, y + 3))
			var dark := (above + below) * 0.5 - here
			if here < 0.30 and above - here > 0.03 and below - here > 0.02 and dark > best_drop:
				best_drop = dark
				best_row = y
		if best_row < 0:
			continue
		candidates[x] = best_row
		if best_drop > strongest_drop:
			strongest_drop = best_drop
			strongest = x
	var xs := PackedInt32Array()
	var rows := PackedInt32Array()
	var steps := PackedFloat32Array()
	if strongest < 0:
		return {}
	var left := int(w * 0.20)
	var right := int(w * 0.80) - 1
	var row := int(candidates[strongest])
	xs.append(strongest)
	rows.append(row)
	for x in range(strongest + 1, right + 1):
		var found := -1
		for y in range(row - 6, row + 7):
			if candidates.get(x, -1) == y:
				found = y
				break
		if found < 0:
			break
		xs.append(x)
		rows.append(found)
		steps.append(absf(_luma(image.get_pixel(x, found)) - _luma(image.get_pixel(x - 1, found))))
		row = found
	row = int(candidates[strongest])
	for x in range(strongest - 1, left - 1, -1):
		var found := -1
		for y in range(row - 6, row + 7):
			if candidates.get(x, -1) == y:
				found = y
				break
		if found < 0:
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
	for i in steps.size():
		worst_step = maxf(worst_step, steps[i])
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
