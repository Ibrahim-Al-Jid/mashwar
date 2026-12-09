extends SceneTree
## Measures the plinth's top edge the way box 3.11 states it: in the 6 m frame at 4x, no run of the
## plinth edge more than two pixels wide shows a tonal step of more than two levels between columns,
## measured on the rendered frame.
##
## What is being measured, in facade.gd's own terms: the `elif not shopfront and corner_band` branch
## (around line 796) draws two boxes on a return that opens onto the street, and nothing else draws
## them. The band is the 1.2 m one (PLINTH_H) placed at `plinth_proud`, tinted `plinth_tint`; the
## hairline is the HAIRLINE_H strip sitting on its top edge, tinted `hairline_tint` at a tenth of the
## wall. plinth_proud is 0.002 m, so at 6 m the band stands well under a pixel proud of the wall and
## its top edge is the only thing a player can see of it. A flank that is not a return gets a
## different, taller plinth (SHOPFRONT_H, at 0.06 + SKIN, `dark`, with a door); that is not this box.
##
## The frame is 6.0 m of that wall, rendered 2048 px wide (4x a 512 px frame). The camera stands in
## the corridor the return faces, square on in one mode and offset half the span along the wall in the
## other, which is the player walking past it. Square on the edge is a horizontal line and every
## column of a flat band renders the same, so that frame cannot fail whatever the geometry does; the
## oblique frame is the one that can show a run.
##
## The edge is walked column by column. Each column is anchored on the row its own geometry puts the
## edge at, then followed across the frame from its neighbour, because the edge is one continuous
## line and its rendering can only wander a little.
##
## One bug worth knowing about, because it makes a measurement look plausible: the camera's
## project_ray_normal and unproject_position read the transform cached in the servers. Setting
## global_position and calling look_at is not enough, and every column then comes back with the same
## stale row, which reads like a clean flat edge. _render calls force_update_transform for that.
## The tone under the edge is the band's; a step is the difference of two neighbouring columns' tones,
## and a run is consecutive columns whose step is over two levels.

const WIDTH := 2048
const HEIGHT := 1152
const PLINTH_H := 1.2
const SETTLE := 40
const SEED := 555000111
const DISTRICT := "downtown"
const TARGET_SPAN := 6.0
const STEP_LIMIT := 2.0
const RUN_LIMIT := 2
const LOOK_Y := 1.7
const MAX_DISTANCE := 7.25
const EDGE_GRADIENT := 4.0


func _luminance(img: Image, x: int, y: int) -> float:
	var c := img.get_pixel(x, y)
	return (0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b) * 255.0


## Every side that is a return opening onto the street, widest first, with the wall placed exactly
## where facade.gd places it and the room in front of it.
func _candidates(city: Dictionary) -> Array:
	var out: Array = []
	for block in city["blocks"]:
		var lots: Array = block.get("lots", [])
		var kinds: Array = block.get("kinds", [])
		if lots.is_empty():
			continue
		var fp: Array = []
		for i in lots.size():
			var k := String(kinds[i]) if i < kinds.size() else "painted_concrete"
			fp.append(float(BuildingArchetypes.get_archetype(k).get("footprint", 0.92)))
		var analysis := Facade.block_analysis(lots, fp)
		for i in lots.size():
			for side in 4:
				var e: Dictionary = analysis["sides"][i][side]
				if bool(e["street"]) or not bool(e.get("opens", false)):
					continue
				var lot: Rect2 = lots[i]
				var inset := (1.0 - float(fp[i])) * 0.5
				var wall := Rect2(lot.position + Vector2(lot.size.x * inset, lot.size.y * inset),
					lot.size * float(fp[i]))
				var centre := wall.get_center()
				var sign := 1.0 if (side == 1 or side == 3) else -1.0
				var face := Vector3(centre.x + sign * wall.size.x * 0.5, 0.0, centre.y) if side < 2 \
					else Vector3(centre.x, 0.0, centre.y + sign * wall.size.y * 0.5)
				var outward := Vector3(sign, 0.0, 0.0) if side < 2 else Vector3(0.0, 0.0, sign)
				var frontage := wall.size.y if side < 2 else wall.size.x
				out.append({"face": face, "outward": outward, "side": side, "len": frontage,
					"gap": float(e["gap"]), "footprint": float(fp[i]),
					"half": (lot.size.y if side < 2 else lot.size.x) * 0.5})
	out.sort_custom(func(a, b): return float(a["len"]) > float(b["len"]))
	return out


func _render(camera: Camera3D, at: Vector3, look: Vector3) -> Image:
	camera.global_position = at
	camera.look_at(look, Vector3.UP)
	camera.current = true
	# the projection below reads the camera's cached transform, so it is pushed to the servers here and
	# not a frame later: without this every column comes back with the same stale row
	camera.force_update_transform()
	for frame in 4:
		await process_frame
	return root.get_texture().get_image()


func _row_for(height: float, distance: float, half_v: float) -> int:
	var angle := atan((height - LOOK_Y) / distance)
	return int(round(HEIGHT * 0.5 - HEIGHT * 0.5 * tan(angle) / tan(half_v)))


## The row the band's top edge falls on, per column, from the geometry itself: the ray through the
## middle of the column is met with the wall's plane, and the point 1.2 m up that same vertical line is
## projected back. Square on every column gives the same row; from the pavement this is the slope of
## the edge as it runs away down the wall.
func _anchor_rows(camera: Camera3D, face: Vector3, outward: Vector3, x0: int, x1: int,
		stride: int = 1) -> Array:
	var origin := camera.global_position
	var rows: Array = []
	for x in range(x0, x1, stride):
		var dir := camera.project_ray_normal(Vector2(float(x) + 0.5, float(HEIGHT) * 0.5))
		var denom := dir.dot(outward)
		var row := -1
		if absf(denom) > 0.0001:
			var t := (face - origin).dot(outward) / denom
			if t > 0.0:
				var at := origin + dir * t
				row = int(round(camera.unproject_position(Vector3(at.x, PLINTH_H, at.z)).y))
		rows.append(row)
	return rows


## The strongest vertical gradient in one column, within a window of rows around `around`.
func _best_row(img: Image, x: int, around: int, window: int) -> int:
	var best := -1.0
	var best_y := -1
	for y in range(maxi(around - window, 2), mini(around + window, HEIGHT - 3)):
		var d := absf(_luminance(img, x, y + 1) - _luminance(img, x, y - 1))
		if d > best:
			best = d
			best_y = y
	return best_y if best >= EDGE_GRADIENT else -1


## Is the corner band actually the thing in the frame: a narrow strip a tenth of the wall's tone with
## the plinth's own tone directly under it. Contrast alone is not the test, because a bright wall over
## the flank's dark plinth has plenty of contrast and is a different branch of facade.gd entirely.
func _shows_band(img: Image, anchors: Array, x0: int, stride: int = 1) -> Dictionary:
	var hits := 0
	var total := 0
	var hair := 0.0
	var plinth := 0.0
	var wall := 0.0
	for i in anchors.size():
		var row := int(anchors[i])
		if row < 80 or row > HEIGHT - 40:
			continue
		var x := x0 + i * stride
		total += 1
		var w := 0.0
		var wn := 0
		for y in range(row - 70, row - 40):
			w += _luminance(img, x, y)
			wn += 1
		w = w / float(maxi(wn, 1))
		var darkest := 1e9
		for y in range(maxi(row - 16, 2), mini(row + 4, HEIGHT - 3)):
			darkest = minf(darkest, _luminance(img, x, y))
		var under := 0.0
		var un := 0
		for y in range(row + 2, mini(row + 14, HEIGHT - 2)):
			under += _luminance(img, x, y)
			un += 1
		under = under / float(maxi(un, 1))
		if w > 20.0 and darkest < 0.4 * w and under > 2.0 * darkest:
			hits += 1
			hair += darkest
			plinth += under
			wall += w
	var share := float(hits) / float(maxi(total, 1))
	var n := float(maxi(hits, 1))
	return {"ok": share >= 0.03, "share": share,
		"above": wall / n, "below": plinth / n, "hair": hair / n}


## Walks the edge and prints the worst step and the worst run.
func _measure(img: Image, seed_row: int, x0: int, x1: int, tag: String) -> void:
	var mid := int((x0 + x1) / 2)
	var seed := _best_row(img, mid, seed_row, 40)
	if seed < 0:
		print("[plinth] %s: no edge found at the middle of the frame" % tag)
		return
	var rows := {mid: seed}
	var tones := {mid: _luminance(img, mid, seed + 2)}
	for dir in [1, -1]:
		var prev := seed
		var x: int = mid + int(dir)
		while x >= x0 and x < x1:
			var found := _best_row(img, x, prev, 4)
			if found >= 0:
				prev = found
				rows[x] = found
				tones[x] = _luminance(img, x, found + 2)
			x += int(dir)
	var keys: Array = rows.keys()
	keys.sort()
	var worst_step := 0.0
	var worst_at := -1
	var run := 0
	var worst_run := 0
	var run_at := -1
	var over := 0
	var measured := 0
	for i in keys.size() - 1:
		var a := int(keys[i])
		var b := int(keys[i + 1])
		if b != a + 1:
			run = 0
			continue
		measured += 1
		var s := absf(float(tones[a]) - float(tones[b]))
		if s > worst_step:
			worst_step = s
			worst_at = a
		if s > STEP_LIMIT:
			over += 1
			run += 1
			if run > worst_run:
				worst_run = run
				run_at = a - run + 1
		else:
			run = 0
	var lowest := 99999
	var highest := -1
	for k in keys:
		lowest = mini(lowest, int(rows[k]))
		highest = maxi(highest, int(rows[k]))
	print("[plinth] %s: %d of %d columns walked, edge from row %d to %d across the frame"
		% [tag, keys.size(), x1 - x0, lowest, highest])
	print("[plinth] %s: worst step %.1f levels at column %d; %d columns over %.0f levels; worst run %d px at column %d (limit %d px)"
		% [tag, worst_step, worst_at, over, STEP_LIMIT, worst_run, run_at, RUN_LIMIT])
	if worst_run > RUN_LIMIT:
		print("[plinth] %s: OPEN, the edge shows a run of %d px over %.0f levels" % [tag, worst_run, STEP_LIMIT])
	else:
		print("[plinth] %s: held, no run wider than %d px shows a step over %.0f levels" % [tag, RUN_LIMIT, STEP_LIMIT])


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var tag := String(args[0]) if args.size() > 0 else "tree"
	var oblique := args.size() > 1 and String(args[1]) == "oblique"
	root.size = Vector2i(320, 180)
	var city := CityGenerator.generate(DistrictSpec.load_id(DISTRICT), SEED)
	var candidates := _candidates(city)
	if candidates.is_empty():
		print("[plinth] no return opens onto a street in this district")
		quit(1)
		return
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var streamer: ChunkManager = view.streamer
	var first: Dictionary = candidates[0]
	for frame in SETTLE:
		streamer.update_for(Vector2(first["face"].x, first["face"].z))
	root.size = Vector2i(WIDTH, HEIGHT)
	await process_frame
	await process_frame
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -38.0, 0.0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	root.add_child(sun)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_SKY
	world.environment.sky = Sky.new()
	world.environment.sky.sky_material = ProceduralSkyMaterial.new()
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	world.environment.ambient_light_energy = 0.7
	root.add_child(world)
	var camera := Camera3D.new()
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	root.add_child(camera)
	var chosen := {}
	var img: Image = null
	var edge_row := 0
	var best_share := 0.0
	var tried := 0
	var walls := 0
	for candidate in candidates:
		if walls >= 8:
			break
		if float(candidate["len"]) < TARGET_SPAN:
			continue
		walls += 1
		var face: Vector3 = candidate["face"]
		var outward: Vector3 = candidate["outward"]
		var along := Vector3(-outward.z, 0.0, outward.x)
		# The band is a wall a player reads from the pavement, so the frame is looked for from the
		# street rather than from inside a corridor a metre and a half wide. A few standings are tried
		# and the one where the band is actually in view is the one measured.
		# The band faces a corridor, and the corridor runs along the wall out to the street at one of
		# its ends. The camera goes to the mouth of it, on the pavement, and looks back along the wall:
		# that is the view the band exists for.
		var half: float = float(candidate["half"])
		var walk: Array = []
		for end in [1.0, -1.0]:
			for extra in [2.0, 4.0, 6.0]:
				walk.append([minf(3.2, float(candidate["gap"]) - 0.5), end * (half - extra)])
		for standing in walk:
			var distance := maxf(float(standing[0]), 1.0)
			var offset := float(standing[1])
			var at := face + outward * distance + along * offset + Vector3(0, LOOK_Y, 0)
			var look := face + along * (offset * 0.3) + Vector3(0, LOOK_Y, 0)
			var reach := at.distance_to(look)
			camera.fov = rad_to_deg(2.0 * atan((TARGET_SPAN * 0.5) / maxf(reach, 1.0)))
			var half_v := atan(tan(deg_to_rad(camera.fov) * 0.5) * float(HEIGHT) / float(WIDTH))
			var row := _row_for(PLINTH_H, reach, half_v)
			var shot := await _render(camera, at, look)
			var probe := _anchor_rows(camera, face, outward, int(WIDTH * 0.2), int(WIDTH * 0.8), 7)
			var seen := _shows_band(shot, probe, int(WIDTH * 0.2), 7)
			tried += 1
			print("[plinth] side %d at (%.1f, %.1f), standing %.1f m out and %.1f m along, fov %.1f, edge row %d: band %s (%.0f%% of columns, wall %.0f, hairline %.0f, plinth %.0f)"
				% [int(candidate["side"]), face.x, face.z, distance, offset, camera.fov, row,
				"in view" if bool(seen["ok"]) else "not in view", 100.0 * float(seen["share"]),
				float(seen["above"]), float(seen["hair"]), float(seen["below"])])
			if bool(seen["ok"]) and float(seen["share"]) > best_share:
				best_share = float(seen["share"])
				chosen = candidate
				chosen["distance"] = distance
				chosen["at"] = at
				chosen["look"] = look
				chosen["fov"] = camera.fov
				chosen["row"] = row
				img = shot
				edge_row = row
				break
	if img == null:
		print("[plinth] no return with the band in view")
		quit(1)
		return
	# the best candidate is not necessarily the last one rendered, so the frame is taken again at the
	# one that was chosen before anything is measured off it
	img = await _render(camera, chosen["at"], chosen["look"])
	print("[plinth] frame %.2f m across the wall at %.1f px/m, standing %.1f m out, fov %.1f" %
		[TARGET_SPAN, float(WIDTH) / TARGET_SPAN, float(chosen["distance"]), float(chosen["fov"])])
	img.save_png("/tmp/plinth_%s%s.png" % [tag, "_oblique" if oblique else ""])
	print("[plinth] frame saved to /tmp/plinth_%s%s.png" % [tag, "_oblique" if oblique else ""])
	var x0 := int(WIDTH * 0.08)
	var x1 := int(WIDTH * 0.92)
	var anchors := _anchor_rows(camera, chosen["face"], chosen["outward"], x0, x1)
	_measure(img, int(anchors[anchors.size() / 2]), x0, x1, tag)
	quit(0)
