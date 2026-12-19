class_name CityView
extends Node3D
## Turns a generated district into meshes and collision.
##
## Phase 1 block-out: flat colour, no textures, no props. The point is that the streets,
## the blocks, the station and the anchors are all visible and solid, so the vehicle can
## be driven against them.

const ASPHALT := Color(0.21, 0.20, 0.19)
const METRO_CONCRETE := Color(0.55, 0.53, 0.50)
const PAVEMENT := Color(0.44, 0.41, 0.37)
const STATION_COLOUR := Color(0.72, 0.18, 0.16)  # Line 1 red, as a placeholder marker
## A rail is steel wherever it is, and a line's map colour belongs on the map and on the station
## marker, not painted along the street where it reads as a stripe of water on the road.
const RAIL_STEEL := Color(0.38, 0.37, 0.36)
const SHOP_COLOUR := Color(0.93, 0.60, 0.16)
const HOME_COLOUR := Color(0.22, 0.52, 0.58)
const DOOR_COLOUR := Color(0.19, 0.13, 0.09)
const DOOR_FRAME_COLOUR := Color(0.60, 0.56, 0.48)
const DOOR_STEP_COLOUR := Color(0.55, 0.53, 0.49)
const PARKING_ASPHALT := Color(0.30, 0.29, 0.28)
const PARKING_PAINT := Color(0.86, 0.85, 0.80)
const BAY_W_M := 2.4
const BAY_D_M := 5.2
## How far out from the station's entrance the bay sits: far enough to be on the road, near
## enough that the walk from the train to the vehicle is the same short walk.
const BAY_OFFSET_M := 7.0
const DOOR_W_M := 1.25
const DOOR_H_M := 2.25
const GARAGE_COLOUR := Color(0.24, 0.55, 0.28)
const PETROL_COLOUR := Color(0.85, 0.78, 0.20)

var city: Dictionary = {}

var _materials: Dictionary = {}
var _collision: StaticBody3D
var _station_floor: StaticBody3D
var _static_boxes: Array = []
var _built := false

## The chunk streamer that owns the blocks. It follows whatever node is set on it.
var streamer: ChunkManager = null
var signs: ShopSigns = null
## The street name plates pool. Its own, so a plate never takes a shop name off the street.
var plates: ShopSigns = null
var metro: MetroAlignment = null
## How many stations in one district get interior fittings. A district holds one or two stations,
## so this is a ceiling on the lights a district can add, not a sample.
const MAX_LIT_STATIONS := 3
const STATION_FONT := "res://assets/fonts/Cairo.ttf"
## What the station builder placed, one entry per station in this district. The station test
## reads it, so a station that loses its gates or its way down fails the suite.
var metro_boxes: Array = []  # the metro boxes this view committed, for the tests to read
## Every at-grade stretch built as a protected corridor, with the streets that cross it.
var metro_corridor_runs: Array = []
## How many lots the corridor took out of their blocks, so a test can prove it reserved its land.
var corridor_lots_removed := 0
var station_reports: Array = []
## What each depot station's yard placed, so a test can check the yard rather than trust it.
var depot_reports: Array = []
## The name board of every station in the district, with the name it reads. The name comes from the
## geo data, so a station sign never carries a generated label.
var station_signs: Array = []
## One ticket office per station, keyed by station name: the board of destinations, the fare the
## machine charges, and the gate that reads the ticket. The hall's machines and gate line are the
## furniture; this is the thing that answers them.
var ticket_offices: Dictionary = {}
## What the street pass drew, so a test can check that crossings and level crossings exist
## where they should instead of trusting that a function was called.
var road_counts := {"crossings": 0, "stop_bars": 0, "speed_bumps": 0, "alley_mouths": 0,
	"level_crossings": 0, "plates": 0}
## Pieces of street furniture placed in the last build, and how many of them carry a light.
var furniture_pieces := 0
var furniture_modelled := 0
var furniture_lit := 0
## Every home node's doorway, node id to the point outside the door a player stands on. Main
## rests the player at the door of the address the save carries, so a home with no entry here
## would be a house the player can see and cannot go into.
var home_doors: Dictionary = {}
## One marked bay per station entrance: where the vehicle stands, which way it faces, and the
## entrance it belongs to. A two-leg job leaves the vehicle on one of these and finds it there
## afterwards, so a station with no bay is a station a rider cannot leave from. It is a list and
## not a map because the graph gives more than one entrance the same node id.
var station_parking: Array = []


func build(city_data: Dictionary) -> void:
	city = city_data
	Facade.openings.clear()
	Facade.boards.clear()
	# The district's own trades and its own signage: a market street and a villa street draw their
	# shops from different lists and paint their boards in different colours.
	Facade.set_district_shops(city_data.get("spec", {}).get("shop_mix", {}),
		String(city_data.get("spec", {}).get("signage", "")))
	if _built:
		for child in get_children():
			child.queue_free()
		_materials.clear()
	_built = true
	_collision = StaticBody3D.new()
	_collision.name = "CityCollision"
	add_child(_collision)
	_build_ground()
	_build_landmarks()
	_build_metro()
	_clear_corridor_right_of_way()
	_clear_station_frontages()
	_settle_anchors()
	_build_anchor_markers()
	# After the metro: the station pass is what puts the entrances on the graph, so a bay drawn
	# before it would be a bay at a station that does not exist yet.
	_build_station_parking()
	_flush_boxes(_static_boxes, "CityFixtures", false)
	_static_boxes.clear()
	streamer = ChunkManager.new()
	streamer.name = "Chunks"
	add_child(streamer)
	streamer.setup(self, city)
	signs = ShopSigns.new()
	signs.name = "Signs"
	add_child(signs)
	signs.setup()
	plates = ShopSigns.new()
	plates.name = "Plates"
	plates.source = "plates"
	plates.max_visible = PLATE_POOL
	plates.range_m = PLATE_RANGE
	add_child(plates)
	plates.setup()


func _process(_delta: float) -> void:
	if streamer != null:
		streamer.step()
		if signs != null and streamer.target != null:
			signs.update_from(streamer.target.global_position, streamer.chunks)
		if plates != null and streamer.target != null:
			plates.update_from(streamer.target.global_position, streamer.chunks)
	_light_follow()


func _build_ground() -> void:
	var size: Vector2 = city["size"]
	var slab := Vector3(size.x + 160.0, 0.4, size.y + 160.0)
	var origin := Vector3(size.x * 0.5, -0.2, size.y * 0.5)
	_flush_boxes([{"size": slab, "pos": origin, "colour": ASPHALT}], "Ground", false)
	# The ground's collider is laid after the metro, because it has to be cut where a station's
	# well passes through it. The slab itself is drawn here and stays solid to look at.


## Draws one block's buildings. A chunk calls this so the meshes and their collision live
## with the chunk and can be freed together when it streams out.
func draw_block(block: Dictionary, host: Node3D, body: StaticBody3D) -> void:
	var lots: Array = block.get("lots", [])
	var heights: Array = block.get("heights", [])
	var colours: Array = block.get("colours", [])
	var kinds: Array = block.get("kinds", [])
	var rect: Rect2 = block["rect"]
	# Every building stands inside its lot by its own footprint, and the wall a player sees is the
	# gap between the buildings, so the block's footprints are part of the flank rule.
	var footprints: Array = []
	for index in lots.size():
		var kind_here := String(kinds[index]) if index < kinds.size() else "painted_concrete"
		footprints.append(float(BuildingArchetypes.get_archetype(kind_here).get("footprint", 0.92)))
	var analysis := Facade.block_analysis(lots, footprints)
	var setback := float(analysis["least"])
	var wide_gap := float(analysis["wide"])
	for i in lots.size():
		var lot: Rect2 = lots[i]
		var height: float = heights[i]
		var colour: Color = colours[i] if i < colours.size() else Color(block.get("colour", "#c9b49a"))
		var kind := String(kinds[i]) if i < kinds.size() else "painted_concrete"
		# How far the building stands back from the lot line is the same number the shopfront needs:
		# the room behind an opening has to fit in that gap.
		var footprint := float(BuildingArchetypes.get_archetype(kind).get("footprint", 0.92))
		# The street sides are decided once per lot and handed to both the mass and the dressing,
		# because a rebuild of the slowest chunk is a frame-time budget and this question is asked
		# of every lot twice otherwise.
		var sides := Facade.street_sides(lot, lots)
		var flanks := Facade.flank_sides_from(analysis, i, setback, wide_gap)
		var shop_index := Facade.shop_index_for(lot)
		# A building's pieces depend on its own inputs and not on where it sits in the build
		# order, so they are kept under those inputs and replayed into the next chunk that wants
		# them. A changed building misses and builds itself; nothing here can serve a stale one.
		# The cache key carries the flank treatment as well as the side, because a wall dressed for a
		# narrow gap is not the wall that belongs in a wide one.
		var flank_key: Array = []
		for entry in flanks:
			flank_key.append(int(entry["side"]) * 10 + (1 if bool(entry["rich"]) else 0)
				+ (2 if bool(entry.get("opens", false)) else 0)
				+ (4 if bool(entry.get("plain", false)) else 0))
		var key := PieceCache.lot_key(lot, kind, height, colour, shop_index, footprint, sides + flank_key)
		var pieces := PieceCache.get_pieces(key)
		if pieces == null:
			pieces = PieceSet.new()
			_build_lot(lot, kind, height, colour, pieces, body, lots, sides)
			Facade.dress_lot(pieces, lot, rect, lots, height, colour, shop_index, footprint, sides, flanks)
			PieceCache.put(key, pieces)
		if host is Chunk:
			(host as Chunk).absorb(pieces)
	_box(Vector3(rect.size.x, 0.18, rect.size.y),
		Vector3(rect.get_center().x, 0.09, rect.get_center().y), PAVEMENT, false, host)


## The cheap version: one box per block at the block's own height. This is what the ring
## outside the full-detail ring shows, so a fast vehicle never drives into empty ground.
## One street, built from its cross-section: carriageway, bicycle lanes, parking bays,
## kerbs and sidewalks, plus the dashes down the middle where the class is two-way.
## A street plate is blue enamel with white lettering, and its size follows the street it names:
## a plate on a main road has to be legible from a moving car, a plate on an alley is read at
## walking pace. Sizes are the plate's width, the height of its board and the height of its post,
## by road class.
const PLATE_SIZES := {
	"arterial": {"width": 1.5, "board_h": 0.34, "post_h": 2.7},
	"street": {"width": 1.1, "board_h": 0.30, "post_h": 2.4},
	"lane": {"width": 0.8, "board_h": 0.26, "post_h": 2.1},
}
const PLATE_POST := Color(0.28, 0.29, 0.30)
## The plate pool: a driver sees a few corners at once, not a parade of them.
const PLATE_POOL := 10
## Junction node id -> the road edge whose corner carries that junction's plate.
var _plate_arms := {}
const PLATE_RANGE := 70.0


func draw_road(edge: Dictionary, host: Node3D) -> void:
	var graph: CityGraph = city["graph"]
	var a: Vector2 = graph.node_pos(int(edge["a"]))
	var b: Vector2 = graph.node_pos(int(edge["b"]))
	var width := float(edge["width"])
	var boxes: Array = []
	StreetGeometry.boxes_for_edge(a, b, width, boxes)
	# The district's own dressing list goes with the street, so the kinds it names stand on its
	# pavements instead of sitting in the file unread.
	furniture_pieces += Furniture.pieces_for_edge(a, b, width, boxes,
		city["spec"].get("props", []))
	# A crossing on the corner of every junction, and one more every `crossing_every_m` along a
	# street long enough to need one, so there is always somewhere to cross. The band sits
	# CROSSING_FROM_NODE_M from the node, which is where a person stepping off the kerb at that
	# junction actually walks: the pedestrian code crosses at junction nodes and nowhere else.
	var run := a.distance_to(b)
	if run > 10.0:
		var direction := (b - a) / run
		var every := float(StreetSection.table().get("crossing_every_m", 140.0))
		for end in [[a, direction, int(edge["a"])], [b, -direction, int(edge["b"])]]:
			var node := int(end[2])
			if graph.neighbours(node).size() < 3:
				continue
			# One plate per junction, on the corner of the arm that carries the lowest road edge
			# id, so a crossing of four roads does not stand four plates. It names this street, the
			# one a driver is on, not the crossing he just went through.
			if _plate_arm(graph, node) == int(edge["id"]):
				_plate_at(end[0], end[1], width, edge, host)
			var back := StreetGeometry.crossing_distance(width)
			var at: Vector2 = (end[0] as Vector2) + (end[1] as Vector2) * back
			StreetGeometry.crossing(at, direction, width, boxes)
			road_counts["crossings"] = int(road_counts["crossings"]) + 1
			road_counts["stop_bars"] = int(road_counts["stop_bars"]) + 2
		var mid := int(floor(run / every)) - 1
		for i in maxi(mid, 0):
			StreetGeometry.crossing(a + direction * (every * (float(i) + 1.0)), direction, width, boxes)
			road_counts["crossings"] = int(road_counts["crossings"]) + 1
			road_counts["stop_bars"] = int(road_counts["stop_bars"]) + 2
	# Speed bumps on the residential streets: the road surface is where a street is calmed, not a
	# prop standing in it.
	road_counts["speed_bumps"] = int(road_counts.get("speed_bumps", 0)) \
		+ StreetGeometry.speed_bumps(a, b, width, boxes)
	# An alley mouth: the kerb drops and the tarmac runs out into the street it meets, which
	# is what a Cairo alley looks like where it joins a wider road.
	if String(StreetSection.of(width)["id"]) == "alley":
		var direction := (b - a) / run
		road_counts["alley_mouths"] = int(road_counts["alley_mouths"]) + 2
		for end_value in [a, b]:
			var end: Vector2 = end_value
			var inward := 1.0 if end.is_equal_approx(a) else -1.0
			var mouth: Vector2 = end + direction * (1.6 * inward)
			boxes.append({"size": Vector3(width + 1.6, 0.05, 3.2),
				"pos": Vector3(mouth.x, 0.05, mouth.y),
				"yaw": atan2(direction.x, direction.y), "colour": StreetGeometry.ASPHALT})
	# Through the chunk's own prop list rather than a batch built here, so a chunk with two streets
	# in it still ends up with one MultiMesh per kind instead of two nodes sharing a name.
	var piece_modelled := false
	for box in boxes:
		var prop := String(box.get("prop", ""))
		if not prop.is_empty():
			piece_modelled = (host as Chunk).add_prop(prop,
				Transform3D(Basis(Vector3.UP, float(box.get("yaw", 0.0))),
					box["pos"] - Vector3(0.0, float(box["size"].y) * 0.5, 0.0)))
			if piece_modelled:
				furniture_modelled += 1
				continue
		elif bool(box.get("prop_part", false)) and piece_modelled:
			continue
		(host as Chunk).add_box(box["size"], box["pos"], box["colour"], float(box.get("yaw", 0.0)))


## Which arm of a junction carries the street plate: the lowest road edge id there, so the choice
## is the same every run and does not depend on which edge happened to be built first.
func _plate_arm(graph: CityGraph, node: int) -> int:
	if _plate_arms.is_empty():
		for edge in graph.edges:
			if int(edge["kind"]) != CityGraph.EdgeKind.ROAD:
				continue
			for end in [int(edge["a"]), int(edge["b"])]:
				var held := int(_plate_arms.get(end, -1))
				if held < 0 or int(edge["id"]) < held:
					_plate_arms[end] = int(edge["id"])
	return int(_plate_arms.get(node, -1))


## The plate on the corner: a post on the pavement, a blue board on it, and the street name in
## white for the plate pool to draw. The board faces back down the street it names, square to the
## traffic coming along it, so a driver reads the name of the road he is on before he reaches the
## crossing rather than edge-on as he passes.
func _plate_at(node_pos: Vector2, inward: Vector2, width: float, edge: Dictionary, host: Node3D) -> void:
	var name_ar := String(edge.get("road_ar", ""))
	if name_ar.is_empty():
		return
	var size: Dictionary = PLATE_SIZES[StreetNames.road_class(width)]
	var across := Vector2(-inward.y, inward.x)
	var side := 1.0 if int(edge["id"]) % 2 == 0 else -1.0
	var back := StreetGeometry.crossing_distance(width) + 2.2
	var at: Vector2 = node_pos + inward * back + across * side * (width * 0.5 + 1.25)
	var outward := -inward
	var yaw := atan2(outward.x, outward.y)
	var post_h := float(size["post_h"])
	var board_h := float(size["board_h"])
	var board_w := float(size["width"])
	host.add_box(Vector3(0.07, post_h, 0.07), Vector3(at.x, post_h * 0.5, at.y), PLATE_POST)
	# The enamel is drawn by the plate pool as a child of the lettering, so the board and the text
	# cannot part company; only the post is chunk geometry here.
	(host as Chunk).add_plate(
		Transform3D(Basis(Vector3.UP, yaw),
			Vector3(at.x, post_h + board_h * 0.5, at.y) + Vector3(outward.x, 0.0, outward.y) * 0.035),
		board_w, name_ar, board_h)
	road_counts["plates"] = int(road_counts.get("plates", 0)) + 1


func draw_blockout(block: Dictionary, host: Node3D, body: StaticBody3D) -> void:
	var rect: Rect2 = block["rect"]
	var heights: Array = block.get("heights", [])
	var tallest := 8.0
	for h in heights:
		tallest = maxf(tallest, float(h))
	tallest *= 0.8
	var colour: Color = Color(block.get("colour", "#c9b49a")).darkened(0.08)
	_box(Vector3(rect.size.x, 0.18, rect.size.y),
		Vector3(rect.get_center().x, 0.09, rect.get_center().y), PAVEMENT, false, host)
	_box(Vector3(rect.size.x * 0.92, tallest, rect.size.y * 0.92),
		Vector3(rect.get_center().x, tallest * 0.5 + 0.18, rect.get_center().y), colour, true, host, body)


## One lot: the building box, then whatever makes that archetype read from the street.
func _build_lot(lot: Rect2, kind: String, height: float, colour: Color,
		host = null, body: StaticBody3D = null, lots: Array = [], sides: Array = []) -> void:
	var archetype := BuildingArchetypes.get_archetype(kind)
	var footprint := float(archetype.get("footprint", 0.92))
	var size := Vector3(lot.size.x * footprint, height, lot.size.y * footprint)
	var centre := lot.get_center()
	# The ground floor is built as the core of the block with its street sides cut back by the
	# shopfront depth, and the floors above stand full width over it. That is what makes a shopfront
	# opening a cavity under an overhang instead of a panel on a flat wall: the room the frontage
	# builds has somewhere to open into.
	var cut_left := 0.0
	var cut_top := 0.0
	var cut_right := 0.0
	var cut_bottom := 0.0
	if not lots.is_empty():
		for side_value in (sides if not sides.is_empty() else Facade.street_sides(lot, lots)):
			match int(side_value):
				0: cut_left = Facade.SHOP_DEPTH
				1: cut_right = Facade.SHOP_DEPTH
				2: cut_top = Facade.SHOP_DEPTH
				3: cut_bottom = Facade.SHOP_DEPTH
	var core := lot.grow_individual(-cut_left, -cut_top, -cut_right, -cut_bottom)
	# A building no taller than its own shopfront storey is one storey: the core runs to the
	# building's own height and there is nothing above it to build.
	var ground_h := minf(Facade.SHOPFRONT_H, height)
	var core_size := Vector3(core.size.x * footprint, ground_h, core.size.y * footprint)
	var core_centre := core.get_center()
	_box(core_size, Vector3(core_centre.x, ground_h * 0.5 + 0.18, core_centre.y), colour, true, host, body)
	var upper := height - ground_h
	if upper > 0.05:
		_box(Vector3(size.x, upper, size.z),
			Vector3(centre.x, ground_h + upper * 0.5 + 0.18, centre.y), colour, true, host, body)

	var top := height + 0.18
	match kind:
		"unfinished_brick":
			# Exposed rebar: the reason a Cairo skyline reads the way it does.
			for i in 3:
				var offset := Vector3(size.x * (float(i) - 1.0) * 0.3, top + 0.5, size.z * 0.2)
				_box(Vector3(0.12, 1.0, 0.12), Vector3(centre.x + offset.x, top + 0.4, centre.y + offset.z),
					Color(0.35, 0.22, 0.16))
		"mosque":
			_box(Vector3(size.x * 0.5, size.x * 0.28, size.z * 0.5),
				Vector3(centre.x, top + size.x * 0.12, centre.y), Color(0.86, 0.85, 0.81))
			var minaret_x := centre.x + size.x * 0.42
			_box(Vector3(1.4, 12.0, 1.4), Vector3(minaret_x, 6.2, centre.y), Color(0.86, 0.85, 0.81), true, host, body)
			_box(Vector3(2.0, 1.0, 2.0), Vector3(minaret_x, 12.6, centre.y), Color(0.6, 0.55, 0.4), false, host, body)
		"church":
			_box(Vector3(size.x * 0.35, height * 1.5, size.z * 0.35),
				Vector3(centre.x, height * 0.75 + 0.18, centre.y), colour.lightened(0.05), true)
			_box(Vector3(0.3, 2.2, 0.3), Vector3(centre.x, height * 1.5 + 1.3, centre.y), Color(0.92, 0.92, 0.88), false, host, body)
			_box(Vector3(1.4, 0.3, 0.3), Vector3(centre.x, height * 1.5 + 1.7, centre.y), Color(0.92, 0.92, 0.88), false, host, body)
		"school":
			_box(Vector3(lot.size.x * 0.9, 0.12, lot.size.y * 0.9),
				Vector3(centre.x, 0.25, centre.y), Color(0.55, 0.52, 0.48))
		"office":
			# A glazed band under the parapet and a plant room on the roof: what makes an office
			# block read as one from the street instead of as a taller flat.
			_box(Vector3(size.x * 1.01, height * 0.28, size.z * 1.01),
				Vector3(centre.x, height * 0.72 + 0.18, centre.y), colour.lightened(0.22))
			_box(Vector3(size.x * 0.34, 2.0, size.z * 0.34),
				Vector3(centre.x, top + 0.98, centre.y), colour.darkened(0.15), false, host, body)
		"mall":
			_box(Vector3(lot.size.x * 0.95, 0.1, lot.size.y * 0.95),
				Vector3(centre.x, 0.24, centre.y), Color(0.42, 0.42, 0.44))
		"workshop":
			_box(Vector3(size.x * 0.7, height * 0.7, 0.25),
				Vector3(centre.x, height * 0.35 + 0.18, centre.y + size.z * 0.5), Color(0.2, 0.2, 0.2))
		"pharmacy":
			_box(Vector3(1.6, 1.6, 0.2), Vector3(centre.x, height * 0.75, centre.y + size.z * 0.5), Color(0.1, 0.6, 0.25), false, host, body)
		"market":
			for i in 4:
				var sx := centre.x + (float(i % 2) - 0.5) * size.x * 0.45
				var sz := centre.y + (float(i / 2) - 0.5) * size.z * 0.45
				_box(Vector3(size.x * 0.35, 1.0, size.z * 0.35), Vector3(sx, 0.7, sz), Color(0.75, 0.28, 0.22), true, host, body)
				_box(Vector3(size.x * 0.4, 0.12, size.z * 0.4), Vector3(sx, 1.3, sz), Color(0.9, 0.86, 0.7), false, host, body)
		"smallholding":
			_box(Vector3(lot.size.x * 0.8, 0.1, lot.size.y * 0.8), Vector3(centre.x, 0.26, centre.y), Color(0.28, 0.48, 0.22), false, host, body)
			_box(Vector3(size.x * 0.5, 2.4, size.z * 0.5), Vector3(centre.x, 1.4, centre.y), colour.darkened(0.1), true, host, body)
		"villa", "villa_compound":
			# The wall and gate are what a Heliopolis street reads by.
			var wall_colour := colour.darkened(0.12)
			_box(Vector3(lot.size.x * 0.96, 1.8, 0.25), Vector3(centre.x, 1.08, centre.y + lot.size.y * 0.46), wall_colour, false, host, body)
			_box(Vector3(0.25, 1.8, lot.size.y * 0.96), Vector3(centre.x + lot.size.x * 0.46, 1.08, centre.y), wall_colour, false, host, body)
			_box(Vector3(2.4, 2.0, 0.3), Vector3(centre.x, 1.18, centre.y + lot.size.y * 0.46), Color(0.3, 0.28, 0.26), false, host, body)
			if kind == "villa_compound":
				for i in 2:
					var tx := centre.x - size.x * 0.4 + float(i) * size.x * 0.7
					_box(Vector3(1.2, 4.0, 1.2), Vector3(tx, 2.2, centre.y - lot.size.y * 0.3), Color(0.2, 0.42, 0.2), true, host, body)


func _build_landmarks() -> void:
	# Rail stations are drawn once by _build_metro, from their real street frontage.
	for box in Landmarks.garage(city["garage"]["rect"]):
		_box(box["size"], box["pos"], box["colour"], bool(box["collide"]))

	# The petrol station.
	var petrol_node: int = city["petrol"]["node"]
	var graph: CityGraph = city["graph"]
	var petrol_pos: Vector2 = graph.node_pos(petrol_node)
	_box(Vector3(14.0, 1.2, 10.0), Vector3(petrol_pos.x, 0.9, petrol_pos.y), PETROL_COLOUR, true)


## Every job anchor stands on its block's anchor lot. Two passes take lots out of blocks - the
## corridor's reserve and the station parcels - and either can take the lot an anchor stood on, so
## the invariant is settled once at the end rather than trusted to the order of the passes.
func _settle_anchors() -> void:
	var graph: CityGraph = city["graph"]
	for node_id in (city["shops"] as Array) + (city["homes"] as Array):
		var node: Dictionary = graph.nodes[int(node_id)]
		var here: Vector2 = node["pos"]
		var home := -1
		var lot := -1
		# The block the anchor actually stands in, if that block still has a building on it.
		for i in city["blocks"].size():
			var block: Dictionary = city["blocks"][i]
			var lots: Array = block.get("lots", [])
			if lots.is_empty():
				continue
			if not (block["rect"] as Rect2).has_point(here):
				continue
			for k in lots.size():
				if (lots[k] as Rect2).has_point(here):
					home = i
					lot = k
					break
			if home < 0:
				home = i
				lot = 0
			break
		if home < 0:
			# Nothing under the anchor keeps a building: take the nearest block that does, and
			# stand on its anchor lot.
			var best := INF
			for i in city["blocks"].size():
				var block: Dictionary = city["blocks"][i]
				var lots: Array = block.get("lots", [])
				if lots.is_empty():
					continue
				var centre := (block["rect"] as Rect2).get_center()
				var distance := centre.distance_to(here)
				if distance < best:
					best = distance
					home = i
			if home < 0:
				continue
			var target: Dictionary = city["blocks"][home]
			var target_lots: Array = target["lots"]
			var anchor_lot := int(target.get("anchor_lot", 0))
			lot = anchor_lot if anchor_lot >= 0 and anchor_lot < target_lots.size() else 0
			graph.move_node(int(node_id), (target_lots[lot] as Rect2).get_center())
		var settled: Dictionary = city["blocks"][home]
		node["tags"]["block"] = home
		settled["anchor_lot"] = lot
		var placed: Vector2 = node["pos"]
		if not (settled["lots"][lot] as Rect2).has_point(placed):
			graph.move_node(int(node_id), (settled["lots"][lot] as Rect2).get_center())


## Reserve the corridor's own land before anything is built on it. The line is a railway with a
## wall on each side, so a building standing in the corridor is not a building beside a railway: it
## is a building on the tracks. The band is the corridor's own half-width plus a metre, and every
## lot inside it is taken out of its block before the block is dressed, exactly as a station parcel
## is.
func _clear_corridor_right_of_way() -> void:
	if metro_corridor_runs.is_empty():
		return
	var corridor := preload("res://scripts/metro/corridor.gd")
	var half := corridor.reserve_half_width()
	var bands: Array = []
	for run in metro_corridor_runs:
		bands.append([run["a"], run["b"], half])
	var removed := 0
	# A job anchor is a node on the graph that stands on its block's anchor lot. Taking that lot
	# out of the block without moving the node leaves a delivery marker standing in the corridor,
	# so the node moves to the nearest lot the block keeps.
	var graph: CityGraph = city["graph"]
	var anchors_by_block := {}
	for node in graph.nodes:
		var tag := int(node["tags"].get("block", -1))
		if tag >= 0:
			anchors_by_block[tag] = int(node["id"])
	for block in city["blocks"]:
		var lots: Array = block.get("lots", [])
		if lots.is_empty():
			continue
		var source: Dictionary = block
		var kept: Array = []
		for i in lots.size():
			var lot: Rect2 = lots[i]
			var inside := false
			for band in bands:
				if _lot_touches_band(lot, band[0], band[1], float(band[2])):
					inside = true
					break
			if not inside:
				kept.append(i)
		if kept.size() == lots.size():
			continue
		var anchor := int(block.get("anchor_lot", -1))
		if kept.is_empty():
			# The corridor can cross a whole block. Its job anchor still has to stand somewhere,
			# so the lot the anchor occupies is kept and the corridor goes round that one building.
			kept.append(anchor if anchor >= 0 and anchor < lots.size() else 0)
		removed += lots.size() - kept.size()
		if kept.is_empty():
			# A block whose every lot is taken by a station parcel still has a job anchor standing
			# on it. Emptying the block would leave that anchor with nothing to stand on, so the
			# lot it occupies is kept and the rest of the parcel goes.
			kept.append(anchor if anchor >= 0 and anchor < lots.size() else 0)
		if anchor >= 0 and not kept.has(anchor) and not kept.is_empty():
			var old_position := (lots[anchor] as Rect2).get_center()
			kept.sort_custom(func(a: int, b: int) -> bool:
				return (lots[a] as Rect2).get_center().distance_squared_to(old_position) \
					< (lots[b] as Rect2).get_center().distance_squared_to(old_position))
			var block_index := int(block.get("index", -1))
			if anchors_by_block.has(block_index):
				graph.move_node(int(anchors_by_block[block_index]), (lots[kept[0]] as Rect2).get_center())
			anchor = int(kept[0])
			kept.sort()
		block["anchor_lot"] = kept.find(anchor)
		# Copy the lists before they are rebuilt: the block is its own source, and clearing a list
		# before reading it leaves nothing to read.
		var previous := {}
		for key in ["lots", "heights", "colours", "kinds"]:
			previous[key] = (block.get(key, []) as Array).duplicate()
		for key in ["lots", "heights", "colours", "kinds"]:
			var rebuilt: Array = []
			for i in kept:
				var values: Array = previous[key]
				if i < values.size():
					rebuilt.append(values[i])
			block[key] = rebuilt
	corridor_lots_removed = removed


## Whether a lot stands inside the band the corridor reserves, measured to the lot's own edge.
func _lot_touches_band(lot: Rect2, a: Vector2, b: Vector2, half: float) -> bool:
	var dir := a.direction_to(b)
	var across := Vector2(dir.y, -dir.x)
	var centre := lot.get_center()
	var along := clampf((centre - a).dot(dir), 0.0, a.distance_to(b))
	var nearest := a + dir * along
	var reach := absf(lot.size.x * across.x) * 0.5 + absf(lot.size.y * across.y) * 0.5
	return centre.distance_to(nearest) < half + reach


## Reserve the station parcel before the chunk builds its facades. Without this pass a standard
## lot can put its balconies, shopfront and collision inside the station's name band and doors.
## The old block-wide placeholder plot can return to normal dressing where it is not occupied.
func _clear_station_frontages() -> void:
	if station_reports.is_empty():
		return
	var graph: CityGraph = city["graph"]
	var cuts: Array[Rect2] = []
	for station in station_reports:
		cuts.append((station["footprint"] as Rect2).grow(1.0))
	for depot in depot_reports:
		cuts.append((depot["footprint"] as Rect2).grow(1.0))
	var legacy := int(city["station"]["block"])
	var anchors_by_block := {}
	for node in graph.nodes:
		var tag := int(node["tags"].get("block", -1))
		if tag >= 0:
			anchors_by_block[tag] = int(node["id"])
	for block in city["blocks"]:
		var rect: Rect2 = block["rect"]
		var index := int(block["index"])
		var hit := index == legacy
		for cut in cuts:
			hit = hit or cut.intersects(rect)
		if not hit:
			continue
		var lots: Array = block.get("lots", [])
		var source: Dictionary = block.duplicate()
		if index == legacy and lots.is_empty():
			var rng := RandomNumberGenerator.new()
			rng.seed = int(city["seed"]) ^ 0x1a4c
			source = LotBuilder.dress_block(rect, city["spec"], rng, "")
			lots = source["lots"]
		if lots.is_empty():
			continue
		var kept := []
		for i in lots.size():
			var occupied := false
			for cut in cuts:
				if cut.intersects(lots[i]):
					occupied = true
					break
			if not occupied:
				kept.append(i)
		var anchor := int(block.get("anchor_lot", -1))
		if anchor >= 0 and not kept.has(anchor) and not kept.is_empty():
			var old_position := (lots[anchor] as Rect2).get_center()
			kept.sort_custom(func(a: int, b: int) -> bool:
				return (lots[a] as Rect2).get_center().distance_squared_to(old_position) < (lots[b] as Rect2).get_center().distance_squared_to(old_position))
			if anchors_by_block.has(index):
				graph.move_node(int(anchors_by_block[index]), (lots[kept[0]] as Rect2).get_center())
			anchor = int(kept[0])
			kept.sort()
		block["anchor_lot"] = kept.find(anchor)
		for key in ["lots", "heights", "colours", "kinds"]:
			block[key] = []
			for i in kept:
				(block[key] as Array).append(source[key][i])


func _build_anchor_markers() -> void:
	var graph: CityGraph = city["graph"]
	for node_id in city["shops"]:
		_marker(graph.node_pos(node_id), SHOP_COLOUR)
	home_doors.clear()
	for node_id in city["homes"]:
		var pos: Vector2 = graph.node_pos(node_id)
		var facing := _street_facing(graph, pos)
		_marker(pos, HOME_COLOUR)
		var axis := _door_axis(facing)
		_home_door(pos, axis)
		home_doors[int(node_id)] = pos + axis * 1.25


func _marker(pos: Vector2, colour: Color) -> void:
	_box(Vector3(1.6, 4.0, 1.6), Vector3(pos.x, 2.2, pos.y), colour)


## Which way the street is from a home: the nearest junction, because that is the road the home
## is attached to. A door on the wrong side is a door in a wall nobody can walk up to.
func _street_facing(graph: CityGraph, pos: Vector2) -> Vector2:
	var best := Vector2.ZERO
	var best_distance := INF
	for id in graph.nodes_of_kind(CityGraph.NodeKind.JUNCTION):
		var spot := graph.node_pos(int(id))
		var distance := pos.distance_to(spot)
		if distance < best_distance:
			best_distance = distance
			best = spot - pos
	if best.length() < 0.01:
		return Vector2.RIGHT
	return best.normalized()


## Which face of the home the door is cut into: the side the street is on, snapped to the axis
## the block-out has pieces on. A door on the corner reads as a slab floating off the wall.
func _door_axis(facing: Vector2) -> Vector2:
	if absf(facing.x) >= absf(facing.y):
		return Vector2(1.0 if facing.x >= 0.0 else -1.0, 0.0)
	return Vector2(0.0, 1.0 if facing.y >= 0.0 else -1.0)


## The doorway itself: a dark leaf standing in the face of the home, a frame round it, and a step
## down to the pavement. The home's own marker is the wall it is cut into, so the door sits on
## that box's surface rather than inside it.
func _home_door(pos: Vector2, axis: Vector2) -> void:
	var along_x := absf(axis.x) > 0.5
	var face := pos + axis * 0.82
	var leaf := Vector3(0.14, DOOR_H_M, DOOR_W_M) if along_x else Vector3(DOOR_W_M, DOOR_H_M, 0.14)
	_box(leaf, Vector3(face.x, DOOR_H_M * 0.5, face.y), DOOR_COLOUR)
	var jamb := Vector3(0.18, DOOR_H_M + 0.2, 0.18)
	var across := Vector3(0.0, 0.0, 1.0) if along_x else Vector3(1.0, 0.0, 0.0)
	for side in [-1.0, 1.0]:
		var offset := across * (DOOR_W_M * 0.5 + 0.11) * float(side)
		_box(jamb, Vector3(face.x, (DOOR_H_M + 0.2) * 0.5, face.y) + offset, DOOR_FRAME_COLOUR)
	var lintel := Vector3(0.2, 0.2, DOOR_W_M + 0.4) if along_x else Vector3(DOOR_W_M + 0.4, 0.2, 0.2)
	_box(lintel, Vector3(face.x, DOOR_H_M + 0.12, face.y), DOOR_FRAME_COLOUR)
	var step := Vector3(0.7, 0.16, DOOR_W_M + 0.5) if along_x else Vector3(DOOR_W_M + 0.5, 0.16, 0.7)
	_box(step, Vector3(face.x + axis.x * 0.42, 0.08, face.y + axis.y * 0.42), DOOR_STEP_COLOUR)


## A bay beside every station entrance, painted on the road the station stands on. The vehicle
## parks parallel to the street, which is the only way it can leave again without a three point
## turn in traffic.
func _build_station_parking() -> void:
	station_parking.clear()
	var graph: CityGraph = city["graph"]
	for id in graph.nodes_of_kind(CityGraph.NodeKind.STATION_ENTRANCE):
		var entrance: Vector2 = graph.node_pos(int(id))
		var seen := false
		for bay in station_parking:
			if (bay["entrance"] as Vector2).distance_to(entrance) < 1.0:
				seen = true
				break
		if seen:
			continue
		var axis := _door_axis(_street_facing(graph, entrance))
		var centre := entrance + axis * BAY_OFFSET_M
		var along_x := absf(axis.x) > 0.5
		var bay := Vector3(BAY_D_M, 0.06, BAY_W_M) if along_x else Vector3(BAY_W_M, 0.06, BAY_D_M)
		_box(bay, Vector3(centre.x, 0.03, centre.y), PARKING_ASPHALT)
		var across := Vector3(0.0, 0.0, 1.0) if along_x else Vector3(1.0, 0.0, 0.0)
		var line := Vector3(BAY_D_M, 0.04, 0.14) if along_x else Vector3(0.14, 0.04, BAY_D_M)
		for side in [-1.0, 1.0]:
			var offset := across * (BAY_W_M * 0.5) * float(side)
			_box(line, Vector3(centre.x, 0.02, centre.y) + offset, PARKING_PAINT)
		station_parking.append({
			"node": int(id),
			"pos": centre,
			"heading_deg": 0.0 if along_x else 90.0,
			"entrance": entrance,
		})


## The metro on the ground: a track along the streets the line runs on, a deck and piers
## where it is on a viaduct, and a station marker where a station stands. Underground track
## shows nothing at the surface, which is what makes a tunnel portal read as one.
func _build_metro() -> void:
	station_reports.clear()
	depot_reports.clear()
	road_counts = {"crossings": 0, "stop_bars": 0, "speed_bumps": 0, "alley_mouths": 0,
		"level_crossings": 0}
	metro = MetroAlignment.new()
	metro.build(city)
	var boxes: Array = []
	for seg in metro.segments:
		var depth := str(seg["depth"])
		if depth == MetroAlignment.DEPTH_UNDERGROUND:
			continue
		var deck_y := 0.14 if depth == MetroAlignment.DEPTH_AT_GRADE else MetroAlignment.DECK_HEIGHT_M
		# At grade the line is a railway, not a tram: it runs on its own protected right-of-way
		# between the two stations, with a wall on each side and a main road beyond the wall, so the
		# street the player drives is beside the corridor and not under the rails. The stations keep
		# their street entrances and their platforms are drawn inside the corridor.
		if depth == MetroAlignment.DEPTH_AT_GRADE:
			_corridor_for(seg, boxes)
			continue
		var points := preload("res://scripts/metro/metro_train_visual.gd").display_path(seg["points"])
		# Follow the avenue beyond the local stops so an arriving consist still stands on rails.
		if seg["from"] == "Ezbet El-Nakhl" and seg["to"] == "Ain Shams" and points.size() == 2:
			var axis := points[0].direction_to(points[1])
			points = PackedVector2Array([points[0] - axis * 40.0, points[0], points[1], points[1] + axis * 40.0])
		for i in range(1, points.size()):
			var a := points[i - 1]
			var b := points[i]
			var run := a.distance_to(b)
			if run < 0.05:
				continue
			var mid := (a + b) * 0.5
			var yaw := atan2(b.x - a.x, b.y - a.y)
			boxes.append({"size": Vector3(MetroAlignment.TRACK_WIDTH_M, 0.3, run),
				"pos": Vector3(mid.x, deck_y, mid.y), "yaw": yaw, "colour": Color("625e58")})
			var across := Vector2((b - a).y, -(b - a).x).normalized()
			var visual = preload("res://scripts/metro/metro_train_visual.gd")
			for lane in [-1.0, 1.0]:
				for side in [-1.0, 1.0]:
					var rail_at: Vector2 = mid + across * (float(lane) * visual.TRACK_LANE_M + float(side) * visual.GAUGE_M * 0.5)
					boxes.append({"size": Vector3(0.16, visual.RAIL_HEIGHT_M, run),
						"pos": Vector3(rail_at.x, deck_y + 0.28, rail_at.y), "yaw": yaw, "colour": Color("a3a8a8")})
			if depth == MetroAlignment.DEPTH_ELEVATED:
				var piers := int(maxf(1.0, floor(run / 24.0)))
				for k in piers:
					var p := a.lerp(b, (float(k) + 0.5) / float(piers))
					boxes.append({"size": Vector3(1.4, MetroAlignment.DECK_HEIGHT_M, 1.4),
						"pos": Vector3(p.x, MetroAlignment.DECK_HEIGHT_M * 0.5, p.y),
						"yaw": yaw, "colour": METRO_CONCRETE})
	# Where a line changes level it needs a mouth: a portal where it goes underground, and a
	# ramp where a viaduct comes down to the street.
	var by_line := {}
	for seg in metro.segments:
		var id := str(seg["line"])
		if not by_line.has(id):
			by_line[id] = []
		(by_line[id] as Array).append(seg)
	for id in by_line:
		var chain: Array = by_line[id]
		for i in range(1, chain.size()):
			var before := str(chain[i - 1]["depth"])
			var after := str(chain[i]["depth"])
			if before == after:
				continue
			var at: Dictionary = metro.station_named(str(chain[i]["from"]))
			if at.is_empty():
				continue
			var p: Vector2 = at["pos"]
			if after == MetroAlignment.DEPTH_UNDERGROUND or before == MetroAlignment.DEPTH_UNDERGROUND:
				boxes.append({"size": Vector3(11.0, 7.0, 2.0), "pos": Vector3(p.x, 3.5, p.y),
					"yaw": 0.0, "colour": METRO_CONCRETE})
				boxes.append({"size": Vector3(7.0, 5.0, 2.4), "pos": Vector3(p.x, 2.5, p.y),
					"yaw": 0.0, "colour": Color(0.09, 0.09, 0.10)})
			if before == MetroAlignment.DEPTH_ELEVATED or after == MetroAlignment.DEPTH_ELEVATED:
				var step := MetroAlignment.DECK_HEIGHT_M / 5.0
				for k in 5:
					var y := MetroAlignment.DECK_HEIGHT_M - step * (float(k) + 0.5)
					boxes.append({"size": Vector3(MetroAlignment.TRACK_WIDTH_M, 0.4, 7.0),
						"pos": Vector3(p.x, y, p.y + 6.0 * float(k) - 14.0), "yaw": 0.0,
						"colour": METRO_CONCRETE})

	# A railway does not stop at a district boundary, and the authored map puts each station in its
	# own district, so there is no in-district segment left to carry the corridor. Each district
	# therefore builds the corridor from its own at-grade station outward along the line, to the
	# edge of its map: one owner per station, so no stretch is built twice.
	_corridor_from_stations(boxes)
	_level_crossings(boxes)
	for station in metro.stations:
		var report := StationBuilder.boxes(station, city["graph"], boxes)
		station_reports.append(report)
		# A depot station carries its yard: the sets that stand between runs stand somewhere.
		var yard := StationBuilder.yard(station, city["graph"], boxes)
		if not yard.is_empty():
			depot_reports.append(yard)
	_align_rail_to_platforms()
	_ticket_offices()
	_ground_with_holes()
	_station_nodes(city["graph"], station_reports)
	_station_signs(station_reports)
	metro_boxes = boxes
	# A station interior is a cavity: the sky reaches only its mouth, so a hall painted bright still
	# reads as a shadow. Its own surfaces are drawn with the interior material, which is lit by its
	# own colour the way a shop interior is, and the rest of the metro stays lit by the world.
	var outside: Array = []
	var inside: Array = []
	for box_value in boxes:
		var box: Dictionary = box_value
		if bool(box.get("interior", false)):
			inside.append(box)
		else:
			outside.append(box)
	_flush_boxes(outside, "Metro")
	if not inside.is_empty():
		_flush_boxes(inside, "MetroInterior", true, Chunk.interior_material())


## The corridor from every at-grade station in this district to the edge of the map, along the
## bearing the line leaves the station on. The station's neighbour is on the roster rather than in
## this scene, so the bearing comes from the station's own place in the line and the run stops at
## the map edge.
func _corridor_from_stations(boxes: Array) -> void:
	var corridor := preload("res://scripts/metro/corridor.gd")
	var size: Vector2 = city["size"]
	var centre := size * 0.5
	for station_value in metro.stations:
		var station: Dictionary = station_value
		if String(station.get("depth", "")) != MetroAlignment.DEPTH_AT_GRADE:
			continue
		var pos: Vector2 = station["pos"]
		# The line runs out of the district through this station: the bearing is the one that takes
		# the corridor away from the district's middle, which is the way the neighbour lies.
		var outward := pos - centre
		if outward.length() < 1.0:
			outward = Vector2(0, 1)
		outward = outward.normalized()
		var across := Vector2(outward.y, -outward.x)
		var street_side := pos - across * corridor.reserve_offset_m()
		var start: Vector2 = street_side
		# How far the corridor can run before it leaves the map, less the station itself.
		var reach := INF
		for axis in [Vector2(outward.x, 0.0), Vector2(0.0, outward.y)]:
			if absf(axis.x) > 0.01:
				reach = minf(reach, (0.0 if axis.x < 0.0 else size.x) - start.x if axis.x < 0.0 else size.x - start.x)
			if absf(axis.y) > 0.01:
				reach = minf(reach, start.y if axis.y < 0.0 else size.y - start.y)
		if reach == INF or reach < 20.0:
			continue
		var length := minf(reach - 2.0, 240.0)
		if length < 20.0:
			continue
		var pieces: Array = corridor.boxes(Vector3(start.x, 0.0, start.y), outward, length, [])
		for piece in pieces:
			boxes.append(piece)
		# The station itself: a platform for each direction, the stair between them, and the hall
		# with its machines and gate line on the street side, so the sequence a passenger walks
		# stands inside the corridor instead of only being described in data.
		for piece in corridor.station_boxes(Vector3(start.x, 0.0, start.y), outward, 70.0):
			boxes.append(piece)
		# The hall itself is the station building's, built once by StationBuilder for every station
		# whatever its depth: one owner, so no station ends up with two halls.
		metro_corridor_runs.append({"from": String(station.get("name", "")), "to": "map edge",
			"length": length, "crossings": 0, "a": start, "b": start + outward * length})


## One at-grade stretch of the line as a protected corridor: the chord between the two stations,
## built from `data/metro/corridor.json`, with a gap in the boundary wherever a street crosses and a
## station at each end carrying a platform for each direction and the stair between them.
func _corridor_for(seg: Dictionary, boxes: Array) -> void:
	var corridor := preload("res://scripts/metro/corridor.gd")
	var a_station: Dictionary = metro.station_named(str(seg["from"]))
	var b_station: Dictionary = metro.station_named(str(seg["to"]))
	if a_station.is_empty() or b_station.is_empty():
		return
	# The line has its own land: the chord between the two stations is moved off the street they
	# front on and into the blocks beside it, so the street keeps its traffic and the railway keeps
	# its walls, its catenary and a road on each side.
	var street_a: Vector2 = a_station["pos"]
	var street_b: Vector2 = b_station["pos"]
	var run_street := street_a.distance_to(street_b)
	if run_street < 8.0:
		return
	var street_dir := street_a.direction_to(street_b)
	var shift := Vector2(street_dir.y, -street_dir.x) * corridor.reserve_offset_m()
	var a: Vector2 = street_a + shift
	var b: Vector2 = street_b + shift
	var run := a.distance_to(b)
	if run < 8.0:
		return
	var forward := a.direction_to(b)
	var crossings: Array = []
	for edge in (city["graph"] as CityGraph).edges:
		if int(edge["kind"]) != CityGraph.EdgeKind.ROAD:
			continue
		var p: Vector2 = (city["graph"] as CityGraph).node_pos(int(edge["a"]))
		var q: Vector2 = (city["graph"] as CityGraph).node_pos(int(edge["b"]))
		var hit: Variant = Geometry2D.segment_intersects_segment(a, b, p, q)
		if hit == null:
			continue
		var point: Vector2 = hit
		var along := (point - a).dot(forward)
		if along > 6.0 and along < run - 6.0:
			crossings.append(along)
	var corridor_boxes: Array = corridor.boxes(Vector3(a.x, 0.0, a.y), forward, run, crossings)
	for piece in corridor_boxes:
		boxes.append(piece)
	metro_corridor_runs.append({"from": str(seg["from"]), "to": str(seg["to"]),
		"length": run, "crossings": crossings.size(), "a": a, "b": b})
	# The platforms sit inside the corridor at each station, on the outside of each track, with the
	# stair between them. The station's own street frontage is built by StationBuilder from the
	# graph, so the entrance still opens onto the street it serves.
	for station in [a_station, b_station]:
		var pos: Vector2 = station["pos"] + shift
		var station_boxes: Array = corridor.station_boxes(Vector3(pos.x, 0.0, pos.y), forward, 70.0)
		for piece in station_boxes:
			boxes.append(piece)
		# The hall is the station building's, as everywhere else: the corridor carries the tracks, the
		# platforms and the stair between them, and the building carries the hall.


## The ticket office at every station the metro built: the line's own station order, so a
## destination is a stop on the line and the fare is the number of stations between the two.

## The rail a district draws has to pass through the platform it draws. The alignment knows where
## the line runs from the published coordinates; the station builder knows where the platform
## stands on its street. Where the two disagree, a set rides a rail twenty metres from the platform
## a passenger stepped off, so each slice is moved onto its own station's platform.
func _align_rail_to_platforms() -> void:
	if metro == null:
		return
	for segment_value in metro.segments:
		var segment: Dictionary = segment_value
		if not bool(segment.get("straight", false)):
			continue
		var points: PackedVector2Array = segment["points"]
		if points.size() < 2:
			continue
		var from_name := String(segment.get("from", ""))
		var to_name := String(segment.get("to", ""))
		for report_value in station_reports:
			var report: Dictionary = report_value
			var name := String(report.get("name", ""))
			var here := from_name == name
			if here == (to_name == name):
				continue
			var tracks: Array = report.get("platform_tracks", [])
			if tracks.is_empty():
				continue
			var track_points: PackedVector2Array = (tracks[0] as Dictionary)["points"]
			if track_points.size() < 2:
				continue
			var mid: Vector2 = track_points[0].lerp(track_points[1], 0.5)
			var delta: Vector2 = mid - points[0 if here else 1]
			if delta.length() < 0.05:
				break
			var moved := PackedVector2Array()
			for p in points:
				moved.append(p + delta)
			segment["points"] = moved
			break


func _ticket_offices() -> void:
	ticket_offices.clear()
	for report_value in station_reports:
		var report: Dictionary = report_value
		var station := metro.station_named(String(report.get("name", "")))
		if station.is_empty():
			continue
		var lines: Array = station.get("lines", [])
		if lines.is_empty():
			continue
		var line_id := String(lines[0])
		var names: Array = []
		for row in (MetroAlignment.line(line_id).get("stations", []) as Array):
			names.append(String((row as Dictionary)["name"]))
		var office = preload("res://scripts/metro/ticket_office.gd").new()
		if office.setup(String(report.get("name", "")), line_id, names, true):
			ticket_offices[String(report.get("name", ""))] = office


## The station's door and platforms are where the building draws them: the graph's entrance node
## moves to the door and its platform nodes move onto the drawn platforms, so a change of lines is a
## walk inside the station rather than a route out of it and back in.
func _station_nodes(graph: CityGraph, reports: Array) -> void:
	for report in reports:
		var r: Dictionary = report
		var station: Dictionary = metro.station_named(str(r.get("name", "")))
		if station.is_empty():
			continue
		var entrance := int(station.get("entrance", -1))
		var door: Vector2 = r.get("door", Vector2.ZERO)
		if entrance >= 0:
			graph.move_node(entrance, door)
		var centres: Array = r.get("platforms", [])
		var nodes: Array = station.get("platforms", [])
		for i in mini(centres.size(), nodes.size()):
			var centre: Vector3 = centres[i]
			graph.move_node(int(nodes[i]), Vector2(centre.x, centre.z))


## The station's name, in Arabic on the band over the door and in Latin on the kerb sign. A
## district has one or two stations, so each carries its own label instead of sharing the shop
## pool, and the text is the station's real name from the geo data.
func _station_signs(reports: Array) -> void:
	station_signs.clear()
	for child in get_children():
		if child is Label3D and String(child.name).begins_with("StationSign_"):
			child.queue_free()
	var font: FontFile = null
	if ResourceLoader.exists(STATION_FONT):
		font = load(STATION_FONT) as FontFile
	for report in reports:
		var r: Dictionary = report
		var face := float(r.get("face_yaw", 0.0))
		var across := Vector3(sin(face), 0.0, cos(face))
		var band: Vector3 = (r.get("sign_pos", Vector3.ZERO) as Vector3) + across * 0.25
		var kerb: Vector3 = (r.get("kerb_pos", Vector3.ZERO) as Vector3) + across * 0.2
		var face_width := float(r.get("face_width", 8.0))
		var face_height := float(r.get("face_height", 0.9))
		var paint: Color = r.get("line_colour", Color(0.13, 0.22, 0.45))
		if r.has("band_box"):
			var band_spec: Dictionary = r["band_box"]
			var frame := MeshInstance3D.new()
			frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			frame.name = "StationBand_%d" % station_signs.size()
			var frame_mesh := BoxMesh.new()
			frame_mesh.size = band_spec.get("size", Vector3(5.0, 1.15, 0.35))
			frame.mesh = frame_mesh
			frame.material_override = _material(r.get("line_colour", Color(0.13, 0.22, 0.45)))
			frame.position = band_spec.get("pos", Vector3.ZERO)
			frame.rotation.y = float(r.get("face_yaw", 0.0))
			add_child(frame)
		if r.has("face_box"):
			var box_spec: Dictionary = r["face_box"]
			var panel := MeshInstance3D.new()
			panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			panel.name = "StationFace_%d" % station_signs.size()
			# The face is placed with the same basis the chunks use for their boxes, so the painted
			# panel and the band it sits on are oriented by one piece of arithmetic, not two.
			var mesh := BoxMesh.new()
			mesh.size = box_spec.get("size", Vector3(4.0, 0.9, 0.1))
			panel.mesh = mesh
			panel.material_override = _sign_paint()
			panel.position = box_spec.get("pos", Vector3.ZERO)
			panel.rotation.y = float(r.get("face_yaw", 0.0))
			add_child(panel)
		var fitted := {}
		_add_station_label("StationSign_ar_%d" % station_signs.size(), String(r.get("name_ar", "")), band, face, font, face_height, face_width, face_height, fitted, paint)
		_add_station_label("StationSign_en_%d" % station_signs.size(), String(r.get("name", "")), kerb, face, font, 0.55, 3.0, 0.0, {}, paint)
		# The platform direction boards: which line this platform serves and where it goes, in the
		# line's colour, on the white face the builder hung over the platform.
		var board_index := 0
		for board_value in (r.get("platform_boards", []) as Array):
			var board: Dictionary = board_value
			var names: Array = board.get("arabic", [])
			var board_text := ""
			for i in names.size():
				board_text += ("" if i == 0 else " / ") + String(names[i])
			if board_text.is_empty():
				continue
			# The face itself: a lit panel in the board's frame, because a painted panel in the shade
			# of a platform reads grey and the name stops being legible. A metro board is a light box.
			var panel := MeshInstance3D.new()
			panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			panel.name = "StationBoardFace_%d_%d" % [station_signs.size(), board_index]
			var panel_mesh := BoxMesh.new()
			panel_mesh.size = Vector3(float(board["width"]), float(board["height"]), 0.03)
			panel.mesh = panel_mesh
			var panel_material := StandardMaterial3D.new()
			panel_material.albedo_color = board.get("face", Color(0.95, 0.95, 0.93))
			panel_material.emission_enabled = true
			panel_material.emission = board.get("face", Color(0.95, 0.95, 0.93))
			panel_material.emission_energy_multiplier = 0.62
			panel.material_override = panel_material
			panel.position = (board["pos"] as Vector3) - Vector3(sin(float(board["yaw"])), 0.0,
				cos(float(board["yaw"]))) * 0.02
			panel.rotation.y = float(board["yaw"])
			add_child(panel)
			# Sized to the face less a margin at each end, in the board's own near black: the face
			# is white and carries the contrast, so the lettering is as dark as the palette allows.
			_add_station_label("StationBoard_ar_%d_%d" % [station_signs.size(), board_index], board_text,
				board["pos"] as Vector3, float(board["yaw"]), font, float(board["height"]),
				float(board["width"]) * 0.88, float(board["height"]) * 0.95, {},
				board.get("ink", Color(0.05, 0.05, 0.06)))
			board_index += 1
		station_signs.append({"name": String(r.get("name", "")), "name_ar": String(r.get("name_ar", "")),
			"pos": band, "kerb": kerb, "face_width": face_width, "face_height": face_height,
			"pixel_size": float(fitted.get("pixel_size", 0.0)),
			"text_px": fitted.get("text_px", Vector2.ZERO)})


func _add_station_label(label_name: String, text: String, pos: Vector3, face: float,
		font: FontFile, height_m: float, max_width_m: float, max_height_m: float = 0.0,
		record: Dictionary = {}, ink: Color = Color(0.98, 0.97, 0.94)) -> void:
	if text.is_empty():
		return
	var label := Label3D.new()
	label.name = label_name
	if font != null:
		label.font = font
	label.text = text
	label.font_size = 48
	# A 48 point glyph at this pixel size stands about `height_m` tall, which is what the band over
	# the door has room for and what reads from the far side of the street. The width is the
	# constraint that matters: the longest name in the roster is 19 Arabic characters, so the size
	# is fitted to the face box and a long name shrinks instead of running off the sign.
	label.pixel_size = height_m * 0.013
	if font != null:
		var size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size)
		if size.x > 0.0 and max_width_m > 0.0:
			label.pixel_size = minf(label.pixel_size, max_width_m / size.x)
		# The height is fitted too, and from the font's own line height rather than a Latin cap
		# height: an Arabic name with a hamza and a madda stands taller than a Latin capital, so a
		# width-only fit lets the lettering hang out of the bottom of the face and into the frame.
		if max_height_m > 0.0:
			var tall := _tallest_name_px(font, label.font_size)
			if tall > 0.0:
				label.pixel_size = minf(label.pixel_size, max_height_m * 0.92 / tall)
	if not record.is_empty():
		record["pixel_size"] = label.pixel_size
		record["text_px"] = (font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size)
			if font != null else Vector2.ZERO)
	# The lettering is the line's own colour on the white face, the way a station fascia is painted:
	# white lettering on a white face is a name nobody can read.
	label.modulate = ink
	label.outline_size = 0
	label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	label.double_sided = false
	label.position = pos
	label.rotation.y = face
	add_child(label)


## The tallest Arabic name in the roster, in pixels at this font size. Sizing the lettering to
## the longest name alone would be a width fit; the height has to come from the tallest form the
## font draws, because a hamza and a madda stand above and below what a Latin capital occupies.
static var _tallest_cache: Dictionary = {}


static func _tallest_name_px(font: FontFile, font_size: int) -> float:
	var key := font_size
	if _tallest_cache.has(key):
		return float(_tallest_cache[key])
	var tall := font.get_height(font_size)
	for station_name in MetroAlignment.arabic_names():
		var size := font.get_string_size(String(station_name), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		tall = maxf(tall, size.y)
	_tallest_cache[key] = tall
	return tall


## Where an at grade track crosses a street it needs a level crossing: the boards either side
## of the rails and a barrier post at each kerb. Without it a train running through traffic
## looks like a bug rather than a railway.
func _level_crossings(boxes: Array) -> void:
	var graph: CityGraph = city["graph"]
	var white := Color(0.93, 0.93, 0.90)
	var red := Color(0.72, 0.16, 0.14)
	for seg in metro.segments:
		if str(seg["depth"]) != MetroAlignment.DEPTH_AT_GRADE:
			continue
		var points: PackedVector2Array = seg["points"]
		for i in range(1, points.size()):
			var t0 := points[i - 1]
			var t1 := points[i]
			for edge in graph.edges:
				if int(edge["kind"]) != CityGraph.EdgeKind.ROAD:
					continue
				var r0: Vector2 = graph.node_pos(int(edge["a"]))
				var r1: Vector2 = graph.node_pos(int(edge["b"]))
				var hit: Variant = Geometry2D.segment_intersects_segment(t0, t1, r0, r1)
				if hit == null:
					continue
				var at := Vector2(hit)
				road_counts["level_crossings"] = int(road_counts["level_crossings"]) + 1
				var track_dir := (t1 - t0).normalized()
				var across := Vector2(track_dir.y, -track_dir.x)
				var road_dir := (r1 - r0).normalized()
				for side_value in [-1.0, 1.0]:
					var side := float(side_value)
					var board := at + across * (float(MetroAlignment.TRACK_WIDTH_M) * 0.5 + 1.1) * side
					boxes.append({"size": Vector3(0.5, 0.1, float(edge["width"]) * 0.9),
						"pos": Vector3(board.x, 0.1, board.y),
						"yaw": atan2(track_dir.x, track_dir.y), "colour": white})
					boxes.append({"size": Vector3(0.2, 0.1, float(edge["width"]) * 0.9),
						"pos": Vector3(board.x, 0.12, board.y),
						"yaw": atan2(track_dir.x, track_dir.y), "colour": red})
					# The barrier, at the kerb on the approach side.
					var post := at + across * (float(MetroAlignment.TRACK_WIDTH_M) * 0.5 + 1.6) * side \
						+ road_dir * (float(edge["width"]) * 0.5 + 1.0)
					boxes.append({"size": Vector3(0.24, 2.2, 0.24),
						"pos": Vector3(post.x, 1.1, post.y), "yaw": 0.0, "colour": red})
					boxes.append({"size": Vector3(0.5, 0.12, 0.12),
						"pos": Vector3(post.x, 2.0, post.y),
						"yaw": atan2(road_dir.x, road_dir.y), "colour": white})


## Anything static that is drawn once rather than streamed goes through here: one MultiMesh,
## one draw call, colour carried on the instance.
func _flush_boxes(entries: Array, node_name: String, casts_shadow: bool = true,
		material: Material = null) -> void:
	if entries.is_empty():
		return
	# A box marked walkable is somewhere the player stands: the concourse floor, a stair tread, a
	# platform slab. A box marked solid is something he cannot walk through: a gate, a ticket
	# machine. Those get a collider, the rest is what the player looks at.
	for e in entries:
		var entry: Dictionary = e
		if not bool(entry.get("walk", false)) and not bool(entry.get("solid", false)):
			continue
		_add_collision(entry["size"], entry["pos"], _station_body(), float(entry.get("yaw", 0.0)))
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = box
	multimesh.instance_count = entries.size()
	for i in entries.size():
		var e: Dictionary = entries[i]
		var rotation_basis := Basis.from_euler(Vector3(0, float(e.get("yaw", 0.0)), 0))
		var basis := rotation_basis.scaled_local(e["size"]) if e.get("local_scale", false) else rotation_basis.scaled(e["size"])
		multimesh.set_instance_transform(i, Transform3D(basis, e["pos"]))
		multimesh.set_instance_color(i, e["colour"])
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	instance.material_override = material if material != null else Chunk.shared_material()
	if not casts_shadow:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _box(size: Vector3, pos: Vector3, colour: Color, collide: bool = false,
		host = null, body: StaticBody3D = null) -> MeshInstance3D:
	# A building being drawn for the cache is drawn into a set of pieces, not into a chunk.
	if host is PieceSet:
		var set := host as PieceSet
		set.add_box(size, pos, colour)
		if collide:
			set.add_collider(size, pos)
		return null
	# Inside a chunk the box joins the chunk's MultiMesh instead of becoming its own node:
	# one draw call for the whole chunk, and the collider lands on the chunk's body.
	if host is Chunk:
		(host as Chunk).add_box(size, pos, colour)
		if collide:
			(host as Chunk).add_collider(size, pos)
		return null
	if host == null:
		# Home doors, job-address markers, landmarks and bay paint never move. Preserve their
		# transforms and collisions, but do not allocate a renderer object and shadow per piece.
		_static_boxes.append({"size": size, "pos": pos, "colour": colour})
		if collide:
			_add_collision(size, pos, body)
		return null
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _material(colour)
	instance.position = pos
	(host if host != null else self).add_child(instance)
	if collide:
		_add_collision(size, pos, body)
	return instance


## The fittings inside a station. A hall under the street gets no sun, and a platform four metres
## under it gets none at all: without its own lights the busiest room in the district is a cave. The
## fittings are placed from the station's own report, over the concourse and along the platform, and
## the count is kept small because every one of them is a light the renderer has to carry.
const STATION_LIGHT_GROUP := "station_light"
const STATION_LIGHT_ENERGY := 3.4
const STATION_LIGHT_RANGE_M := 16.0


## The station the player is standing in is the one that has to be lit. The fittings are capped at
## three stations, so which three matters: taking them in build order lit whichever stations happened
## to be built first and left the rest of the network as caves. Set the focus to the player's
## position before the build and the cap falls on the nearest stations instead.
var lighting_focus := Vector2.ZERO
var has_lighting_focus := false


var _last_light_at := Vector2(INF, INF)


## Keep the lit room where the player is. The fittings are capped at three stations' worth, so a
## fixed choice leaves the other eleven stations in the district dark; this re-aims them at the
## nearest station whenever the player has moved far enough for it to matter.
func _light_follow() -> void:
	if streamer == null or streamer.target == null or station_reports.is_empty():
		return
	var at := Vector2(streamer.target.global_position.x, streamer.target.global_position.z)
	if at.distance_to(_last_light_at) < 12.0:
		return
	_last_light_at = at
	var nearest := at
	var best := INF
	for report_value in station_reports:
		var report: Dictionary = report_value
		var centre: Vector2 = report.get("centre", Vector2.ZERO)
		var gap := centre.distance_to(at)
		if gap < best:
			best = gap
			nearest = centre
	if best > 140.0:
		return
	relight_for(nearest)


## Re-aim the station fittings at the room the player is in. The lights are rebuilt rather than
## accumulated, so a walk through the network does not leave a lamp behind at every station passed.
func relight_for(focus: Vector2) -> void:
	# By group, not by name: two lights with the same name are renamed by the scene tree, so a name
	# search finds one and leaves the rest behind.
	for node in get_tree().get_nodes_in_group(STATION_LIGHT_GROUP):
		if is_ancestor_of(node):
			node.queue_free()
	lighting_focus = focus
	has_lighting_focus = true
	_station_lighting()


func _station_lighting() -> void:
	var placed := 0
	var ordered: Array = station_reports
	if has_lighting_focus:
		ordered = station_reports.duplicate()
		ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return (a.get("centre", Vector2.ZERO) as Vector2).distance_to(lighting_focus) 				< (b.get("centre", Vector2.ZERO) as Vector2).distance_to(lighting_focus))
	for report_value in ordered:
		var report: Dictionary = report_value
		if not report.has("stair_drop_m"):
			continue
		if placed >= MAX_LIT_STATIONS:
			break
		placed += 1
		var centre: Vector2 = report.get("centre", Vector2.ZERO)
		var face := float(report.get("face_yaw", 0.0))
		var out := Vector2(sin(face), cos(face))
		var along := Vector2(-out.y, out.x)
		_add_station_fill(Vector3(centre.x, 2.2, centre.y))
		# The stairwell: a passenger walking down four metres under the street is in a shaft with no
		# sky in it, and without a fitting of its own the flight is a black hole between two lit rooms.
		if report.has("stair_pos"):
			var stair: Vector3 = report["stair_pos"]
			_add_station_lamp(Vector3(stair.x, stair.y + 2.2, stair.z))
		for step: float in [-5.0, 0.0, 5.0]:
			var at: Vector2 = centre + along * step
			_add_station_lamp(Vector3(at.x, 3.1, at.y))
		for platform_value in (report.get("platforms", []) as Array):
			var platform: Vector3 = platform_value
			# The platform is long and its lamps are spread thin: without a fill under it the far end
			# of the ceiling is a black band, because nothing in the room faces the lamp.
			_add_station_fill(Vector3(platform.x, platform.y + 2.0, platform.z))
			for step: float in [-8.0, 0.0, 8.0]:
				_add_station_lamp(Vector3(platform.x + step, platform.y + 3.0, platform.z))


## A dim fill in the middle of the room, standing in for the light that bounces off a tiled floor and
## back up. Six point lamps and no fill leave every corner of a hall black.
func _add_station_fill(at: Vector3) -> void:
	var fill := OmniLight3D.new()
	fill.position = at
	fill.light_energy = 1.1
	fill.omni_range = 26.0
	fill.light_color = Color(0.93, 0.95, 1.0)
	fill.name = "StationFill"
	fill.add_to_group(STATION_LIGHT_GROUP)
	add_child(fill)


func _add_station_lamp(at: Vector3) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_energy = STATION_LIGHT_ENERGY
	lamp.omni_range = STATION_LIGHT_RANGE_M
	lamp.light_color = Color(1.0, 0.96, 0.88)
	lamp.name = "StationLamp"
	lamp.add_to_group(STATION_LIGHT_GROUP)
	add_child(lamp)


## The ground collider, with a hole over every station well. A tunnel station's stair passes
## through the street slab, and a slab that runs across the top of the well is a lid: the player
## walks down the flight and stands on the street without ever reaching the platform. The pavement
## above still looks solid, because this cuts the collider and not the ground.
func _ground_with_holes() -> void:
	var size: Vector2 = city["size"]
	var whole := Rect2(-80.0, -80.0, size.x + 160.0, size.y + 160.0)
	var holes: Array = []
	for report_value in station_reports:
		var report: Dictionary = report_value
		var flight: Dictionary = report.get("flight_platform", {})
		if flight.is_empty():
			continue
		if not report.has("stair_drop_m"):
			continue
		var mouth: Vector3 = flight["mouth"]
		var bottom: Vector3 = flight["bottom"]
		var platforms: Array = report.get("platforms", [])
		var far: Vector3 = platforms[0] if not platforms.is_empty() else bottom
		var a := Vector2(minf(mouth.x, minf(bottom.x, far.x)), minf(mouth.z, minf(bottom.z, far.z)))
		var b := Vector2(maxf(mouth.x, maxf(bottom.x, far.x)), maxf(mouth.z, maxf(bottom.z, far.z)))
		var pad := 2.4
		holes.append(Rect2(a - Vector2(pad, pad), (b - a) + Vector2(pad, pad) * 2.0))
	var pieces: Array = [whole]
	for hole_value in holes:
		var hole: Rect2 = hole_value
		var next: Array = []
		for piece_value in pieces:
			var piece: Rect2 = piece_value
			if not piece.intersects(hole):
				next.append(piece)
				continue
			var cut: Array = _subtract(piece, hole)
			for part in cut:
				next.append(part)
		pieces = next
	for piece_value in pieces:
		var piece: Rect2 = piece_value
		if piece.size.x <= 0.05 or piece.size.y <= 0.05:
			continue
		_add_collision(Vector3(piece.size.x, 0.4, piece.size.y),
			Vector3(piece.position.x + piece.size.x * 0.5, -0.2, piece.position.y + piece.size.y * 0.5), null)


## One rectangle with another taken out of it, as up to four rectangles around the hole.
func _subtract(piece: Rect2, hole: Rect2) -> Array:
	var out: Array = []
	var left := hole.position.x - piece.position.x
	if left > 0.05:
		out.append(Rect2(piece.position, Vector2(left, piece.size.y)))
	var right := (piece.position.x + piece.size.x) - (hole.position.x + hole.size.x)
	if right > 0.05:
		out.append(Rect2(Vector2(hole.position.x + hole.size.x, piece.position.y), Vector2(right, piece.size.y)))
	var inner_x0 := maxf(piece.position.x, hole.position.x)
	var inner_x1 := minf(piece.position.x + piece.size.x, hole.position.x + hole.size.x)
	var inner_w := inner_x1 - inner_x0
	if inner_w > 0.05:
		var below := hole.position.y - piece.position.y
		if below > 0.05:
			out.append(Rect2(Vector2(inner_x0, piece.position.y), Vector2(inner_w, below)))
		var above := (piece.position.y + piece.size.y) - (hole.position.y + hole.size.y)
		if above > 0.05:
			out.append(Rect2(Vector2(inner_x0, hole.position.y + hole.size.y), Vector2(inner_w, above)))
	return out


## The station's own collision body, in its own group: the city's body already exists by the time
## the metro is built, and a walker standing four metres under the street has to be able to tell a
## platform from the road plane it pins itself to.
func _station_body() -> StaticBody3D:
	if _station_floor == null:
		_station_floor = StaticBody3D.new()
		_station_floor.name = "StationFloor"
		_station_floor.collision_layer = 1
		_station_floor.collision_mask = 1
		_station_floor.add_to_group("station_floor")
		add_child(_station_floor)
	return _station_floor


func _add_collision(size: Vector3, pos: Vector3, body: StaticBody3D, yaw: float = 0.0) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = pos
	shape.rotation = Vector3(0.0, yaw, 0.0)
	(body if body != null else _collision).add_child(shape)


## The painted face of a station name board, with a material of its own: unshaded, so the paint
## reads as paint whatever the canopy above it is doing to the light, instead of reading as the
## same grey as the wall behind it.
static var _sign_paint_material: StandardMaterial3D = null


func _sign_paint() -> StandardMaterial3D:
	if _sign_paint_material == null:
		_sign_paint_material = StandardMaterial3D.new()
		_sign_paint_material.albedo_color = Color(0.94, 0.94, 0.91)
		_sign_paint_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_sign_paint_material.roughness = 0.8
	return _sign_paint_material


func _material(colour: Color) -> StandardMaterial3D:
	var key := colour.to_html()
	if _materials.has(key):
		return _materials[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.95
	_materials[key] = material
	return material
