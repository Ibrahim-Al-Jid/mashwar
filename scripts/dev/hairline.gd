extends SceneTree
## Measures the hairline the way the player sees it: the same frame rendered twice, once with the
## course at its tone and once with it set to the wall's own tone, so the difference between the two
## images is the hairline and nothing else. The step it reports is the step on screen.

const SETTLE := 40
const SHOTS := [[10.0, 3.0], [10.0, -3.0], [10.0, 6.0], [10.0, -6.0], [7.0, 4.0], [7.0, -4.0]]


func _find(city: Dictionary) -> Dictionary:
	for block in city["blocks"]:
		var lots: Array = block.get("lots", [])
		var kinds: Array = block.get("kinds", [])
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
				var gap := float(e["gap"])
				if gap < 1.25 or gap > 1.6:
					continue
				var street_side := -1
				for other in 4:
					if bool(analysis["sides"][i][other]["street"]):
						street_side = other
						break
				if street_side < 0:
					continue
				var lot: Rect2 = lots[i]
				var beyond := Facade._nearest_beyond(lot, lots, side)
				if beyond < 0:
					continue
				var other_lot: Rect2 = lots[beyond]
				var slot := 0.0
				if side == 0:
					slot = (lot.position.x + other_lot.end.x) * 0.5
				elif side == 1:
					slot = (lot.end.x + other_lot.position.x) * 0.5
				elif side == 2:
					slot = (lot.position.y + other_lot.end.y) * 0.5
				else:
					slot = (lot.end.y + other_lot.position.y) * 0.5
				return {"gap": gap, "slot": slot, "rect": block["rect"], "street": street_side}
	return {}


func _setup(found: Dictionary) -> Dictionary:
	var rect: Rect2 = found["rect"]
	var outward := Vector3.ZERO
	var edge := 0.0
	match int(found["street"]):
		0:
			outward = Vector3(-1, 0, 0)
			edge = rect.position.x
		1:
			outward = Vector3(1, 0, 0)
			edge = rect.end.x
		2:
			outward = Vector3(0, 0, -1)
			edge = rect.position.y
		_:
			outward = Vector3(0, 0, 1)
			edge = rect.end.y
	var mouth := Vector3(found["slot"], 1.2, edge) if int(found["street"]) >= 2 \
		else Vector3(edge, 1.2, found["slot"])
	return {"outward": outward, "mouth": mouth}


func _render_all(city: Dictionary, geo: Dictionary, tag: String) -> void:
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var streamer: ChunkManager = view.streamer
	var mouth: Vector3 = geo["mouth"]
	for frame in SETTLE:
		streamer.update_for(Vector2(mouth.x, mouth.z))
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
	camera.fov = 45.0
	root.add_child(camera)
	var outward: Vector3 = geo["outward"]
	var sideways_v := Vector3(outward.z, 0.0, -outward.x)
	var index := 0
	for shot in SHOTS:
		camera.global_position = mouth + outward * float(shot[0]) + sideways_v * float(shot[1]) \
			+ Vector3(0, 0.4, 0)
		camera.look_at(mouth + Vector3(0, 0.9, 0), Vector3.UP)
		camera.current = true
		for frame in 8:
			await process_frame
		var img: Image = root.get_texture().get_image()
		img.save_png("/tmp/hair_%s_%d.png" % [tag, index])
		index += 1
	root.remove_child(camera)
	root.remove_child(view)
	root.remove_child(sun)
	root.remove_child(world)
	camera.queue_free()
	view.queue_free()
	sun.queue_free()
	world.queue_free()
	await process_frame


func _diff(with_line: Image, without: Image) -> void:
	var w := with_line.get_width()
	var h := with_line.get_height()
	var columns := {}
	var total := 0
	var sum := 0.0
	var strongest := 0.0
	for x in w:
		var best := 0.0
		var best_y := -1
		for y in h:
			var a := with_line.get_pixel(x, y)
			var b := without.get_pixel(x, y)
			var la := 0.2126 * a.r + 0.7152 * a.g + 0.0722 * a.b
			var lb := 0.2126 * b.r + 0.7152 * b.g + 0.0722 * b.b
			var d := absf(la - lb) * 255.0
			if d > best:
				best = d
				best_y = y
		if best >= 3.0 and best_y >= 0:
			columns[x] = {"row": best_y, "step": best}
			total += 1
			sum += best
			strongest = maxf(strongest, best)
	if total == 0:
		print("[hair] no columns carry the line")
		return
	var rows: Array = []
	for x in columns:
		rows.append(float(columns[x]["row"]))
	rows.sort()
	var median: float = rows[rows.size() / 2]
	var same := 0
	var big := 0
	for x in columns:
		if absf(float(columns[x]["row"]) - median) <= 1.0:
			same += 1
		if float(columns[x]["step"]) >= 10.0:
			big += 1
	print("[hair] %d columns, mean step %.1f levels, strongest %.1f, >=10 levels on %.0f%%, same height on %.0f%%"
		% [total, sum / float(total), strongest, 100.0 * float(big) / float(total),
		100.0 * float(same) / float(total)])


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var tag := String(args[0]) if args.size() > 0 else "with"
	if tag == "plain":
		Facade.hairline_tint = 1.0
	var city := CityGenerator.generate(DistrictSpec.load_id("downtown"), 555000111)
	var found := _find(city)
	if found.is_empty():
		print("[hair] no passage found")
		quit(1)
		return
	var geo := _setup(found)
	print("[hair] %s: gap %.2f m, street side %d, mouth %s" % [tag, float(found["gap"]), int(found["street"]), str(geo["mouth"])])
	await _render_all(city, geo, tag)
	quit(0)
