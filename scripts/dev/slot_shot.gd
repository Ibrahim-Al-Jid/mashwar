extends SceneTree
## The four-storey to seven-storey slot, rendered from the pavement and from the mouth of the slot,
## so the base line on the returns can be looked at rather than described.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/slot_shot.gd \
##       -- /downloads/out-street.png /downloads/out-mouth.png

const SETTLE := 40
const EYE := 1.7


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var out_street := String(args[0]) if args.size() > 0 else "/tmp/slot-street.png"
	var out_mouth := String(args[1]) if args.size() > 1 else "/tmp/slot-mouth.png"
	if args.size() > 2:
		Facade.plinth_proud = float(args[2])
	if args.size() > 3:
		Facade.plinth_tint = float(args[3])
	var city := CityGenerator.generate(DistrictSpec.load_id("downtown"), 555000111)
	var view := CityView.new()
	root.add_child(view)
	view.build(city)
	var streamer: ChunkManager = view.streamer
	var found := {}
	for block in city["blocks"]:
		var lots: Array = block.get("lots", [])
		var heights: Array = block.get("heights", [])
		var kinds: Array = block.get("kinds", [])
		var footprints: Array = []
		for i in lots.size():
			var kind_here := String(kinds[i]) if i < kinds.size() else "painted_concrete"
			footprints.append(float(BuildingArchetypes.get_archetype(kind_here).get("footprint", 0.92)))
		var analysis := Facade.block_analysis(lots, footprints)
		for i in lots.size():
			for side in 4:
				var e: Dictionary = analysis["sides"][i][side]
				if bool(e["street"]) or not bool(e.get("opens", false)):
					continue
				var gap := float(e["gap"])
				if gap < 0.85 or gap > 1.05:
					continue
				var beyond := Facade._nearest_beyond(lots[i], lots, side)
				if beyond < 0:
					continue
				var a := float(heights[i])
				var b := float(heights[beyond])
				var pair := (absf(a - 14.0) < 0.6 and absf(b - 25.8) < 0.6) \
					or (absf(a - 25.8) < 0.6 and absf(b - 14.0) < 0.6)
				if not pair:
					continue
				var lot: Rect2 = lots[i]
				var other: Rect2 = lots[beyond]
				var slot_mid := 0.0
				var along := 0.0
				# The two faces that make the slot: the lot's own edge and the neighbour's facing
				# edge, which is the far edge of the neighbour on the other side.
				if side <= 1:
					slot_mid = (lot.position.x + other.end.x) * 0.5 if side == 0 \
						else (lot.end.x + other.position.x) * 0.5
					along = lot.get_center().y
				else:
					slot_mid = (lot.position.y + other.end.y) * 0.5 if side == 2 \
						else (lot.end.y + other.position.y) * 0.5
					along = lot.get_center().x
				var street_side := -1
				for other_side in 4:
					if bool(analysis["sides"][i][other_side]["street"]) \
							and bool(analysis["sides"][beyond][other_side]["street"]):
						street_side = other_side
						break
				found = {"side": side, "gap": gap, "slot": slot_mid, "along": along,
					"rect": block["rect"], "heights": [a, b], "street_side": street_side}
				break
			if not found.is_empty():
				break
		if not found.is_empty():
			break
	if found.is_empty():
		print("[slot] no four-storey / seven-storey slot found")
		quit(1)
		return
	var rect: Rect2 = found["rect"]
	var side := int(found["side"])
	var slot := float(found["slot"])
	var along := float(found["along"])
	print("[slot] flank side %d, street side %d, gap %.2f m, heights %.1f and %.1f, block %s" % [side, int(found["street_side"]), float(found["gap"]),
		float(found["heights"][0]), float(found["heights"][1]), str(rect)])
	var outward := Vector3.ZERO
	var edge := 0.0
	match int(found["street_side"]):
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
	# The slot runs perpendicular to the street it opens onto, so the mouth is at the street edge
	# and the across-coordinate is the slot's own middle.
	var mouth := Vector3(slot, 1.3, edge) if int(found["street_side"]) >= 2 \
		else Vector3(edge, 1.3, slot)
	var here := Vector2(mouth.x, mouth.z)
	for frame in SETTLE:
		streamer.update_for(here)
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
	camera.fov = 70.0
	root.add_child(camera)
	# Stand on the pavement, off to one side of the slot, so the corner is seen at an angle and the
	# base line on the return is not edge-on.
	var sideways := Vector3(outward.z, 0.0, -outward.x)
	camera.global_position = mouth + outward * 4.5 + sideways * 2.5 + Vector3(0, EYE - 1.3, 0)
	camera.look_at(mouth + Vector3(0, -0.3, 0), Vector3.UP)
	camera.current = true
	view.signs.update_from(camera.global_position, streamer.chunks)
	for frame in 8:
		await process_frame
	var image := root.get_texture().get_image()
	image.save_png(out_street)
	print("[slot] street frame -> %s" % out_street)
	# Inside the slot, looking down it: the base line on both returns is in view at once.
	camera.global_position = mouth - outward * 1.8 + Vector3(0, EYE - 1.3, 0)
	camera.look_at(mouth - outward * 9.0 + Vector3(0, 0.2, 0), Vector3.UP)
	for frame in 8:
		await process_frame
	image = root.get_texture().get_image()
	image.save_png(out_mouth)
	# A tight frame on the foot of the slot: a narrow lens from the pavement, so the base line on
	# each return is a band across the picture and not a few pixels.
	camera.fov = 20.0
	camera.global_position = mouth + outward * 6.0 + sideways * 1.2 + Vector3(0, 1.2, 0)
	camera.look_at(mouth + Vector3(0, 0.55, 0), Vector3.UP)
	for frame in 8:
		await process_frame
	image = root.get_texture().get_image()
	image.save_png(out_mouth.replace(".png", "-base.png"))
	print("[slot] base frame -> %s" % out_mouth.replace(".png", "-base.png"))
	print("[slot] mouth frame -> %s" % out_mouth)
	quit(0)
