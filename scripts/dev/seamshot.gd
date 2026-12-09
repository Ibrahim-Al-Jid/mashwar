extends SceneTree
## A passage of 1.2 m or more seen obliquely, where the base band should read, and a party wall
## under a metre seen from the street, where nothing should.

const SETTLE := 40


func _find(city: Dictionary, lo: float, hi: float) -> Dictionary:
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
				if gap < lo or gap > hi:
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
				return {"gap": gap, "slot": slot, "along": lot.get_center().y if side <= 1 \
					else lot.get_center().x, "rect": block["rect"], "street": street_side}
	return {}


func _shoot(streamer: ChunkManager, found: Dictionary, out: String, standoff: float,
		sideways: float, fov: float, height: float) -> void:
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
	var mouth := Vector3(found["slot"], 1.3, edge) if int(found["street"]) >= 2 \
		else Vector3(edge, 1.3, found["slot"])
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
	camera.fov = fov
	root.add_child(camera)
	var sideways_v := Vector3(outward.z, 0.0, -outward.x)
	camera.global_position = mouth + outward * standoff + sideways_v * sideways \
		+ Vector3(0, height, 0)
	camera.look_at(mouth - outward * 2.0 + Vector3(0, 0.9, 0), Vector3.UP)
	camera.current = true
	for frame in 8:
		await process_frame
	root.get_texture().get_image().save_png(out)
	print("[seam] gap %.2f m -> %s" % [float(found["gap"]), out])


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out_passage := String(args[0]) if args.size() > 0 else "/tmp/passage.png"
	var out_party := String(args[1]) if args.size() > 1 else "/tmp/party.png"
	var city := CityGenerator.generate(DistrictSpec.load_id("downtown"), 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var streamer: ChunkManager = view.streamer
	var passage := _find(city, 1.25, 1.6)
	if not passage.is_empty():
		await _shoot(streamer, passage, out_passage, 3.0, 3.0, 55.0, 1.6)
	var party := _find(city, 0.8, 1.0)
	if not party.is_empty():
		await _shoot(streamer, party, out_party, 6.0, 0.0, 70.0, 1.7)
	quit(0)
