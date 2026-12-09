class_name WallKinds
extends RefCounted
## The wall treatments a building can take, and the rule that dresses one. 3.8.
##
## The district profiles already weight their archetypes - six parts unfinished brick to two painted
## concrete in El Marg, five parts villa in Heliopolis - and until this file the archetype decided a
## tint, a footprint and a height and nothing else. Two districts with different mixes of buildings
## therefore came out with the same walls, and a wall was a flat plane of one colour from the plinth
## to the parapet. This is the reader: an archetype names its wall treatment, the district's own
## weights decide how many of each stand in it, and the treatment is what a person reads on the
## elevation - courses, a cornice, quoins, a tile band.
##
## The treatment is geometry, not a material: the world draws every box through one vertex-coloured
## MultiMesh, so a wall kind is a handful of thin boxes standing a centimetre off the wall, and the
## whole of it costs the chunk nothing it was not already paying. A kind that added a material per
## building would cost a draw call per building, which is the thing the batching exists to avoid.
##
## Every piece stands off the wall, the way the facade's own detail does: a piece whose back face
## sits in the wall's plane fights it for depth and shimmers in motion. The tints are derived from the
## building's own colour and never from a palette here, so a district's palette still reads on the
## wall under the treatment.
##
## The back of each kind of piece sits at its own standoff, a few millimetres apart from its
## neighbours and from the facade's own 0.012. Two faces in one plane shimmer where they overlap,
## and a treatment's pieces do overlap - a tile band and a course line can land on the same storey -
## so the planes are kept apart by construction rather than by luck. `tests/return_test.gd` counts
## the exposed coplanar pairs in a whole district, and this is what keeps that count where it was.
const COURSE_BACK := 0.014
const CORNICE_BACK := 0.018
const QUOIN_BACK := 0.022
const TILE_BACK := 0.026
const TOP_BACK := 0.030

## The wall treatments, as the pieces each one puts on an elevation. `courses` is how many storey
## lines the wall carries above the shopfront; `cornice` is the band under the parapet; `quoin` is
## the pair of corner strips a stucco villa has; `tile_band` is the tiled wainscot over the shop.
const TABLE := {
	"brick_courses": {
		"name": "Unfinished brick courses",
		"courses": 3,
		"course_h": 0.10,
		"course_proud": 0.03,
		"course_tint": 0.86,
		"cornice": false,
		"quoin": false,
		"tile_band": 0.0,
		"top_band": 0.85,
		"top_tint": 0.93,
	},
	"painted_plaster": {
		"name": "Painted plaster",
		"courses": 0,
		"cornice": true,
		"cornice_h": 0.18,
		"cornice_proud": 0.17,
		"cornice_tint": 1.10,
		"quoin": false,
		"tile_band": 0.0,
		"top_band": 0.0,
	},
	"tiled_facade": {
		"name": "Tiled facade",
		"courses": 1,
		"course_h": 0.12,
		"course_proud": 0.04,
		"course_tint": 1.12,
		"cornice": true,
		"cornice_h": 0.14,
		"cornice_proud": 0.12,
		"cornice_tint": 1.08,
		"quoin": false,
		"tile_band": 1.15,
		"tile_tint": 1.16,
		"top_band": 0.0,
	},
	"villa_stucco": {
		"name": "Stucco with quoins",
		"courses": 0,
		"cornice": true,
		"cornice_h": 0.22,
		"cornice_proud": 0.20,
		"cornice_tint": 1.14,
		"quoin": true,
		"quoin_w": 0.30,
		"quoin_proud": 0.05,
		"quoin_tint": 1.08,
		"tile_band": 0.0,
		"top_band": 0.0,
	},
	"bare_concrete": {
		"name": "Bare concrete with form joints",
		"courses": 2,
		"course_h": 0.07,
		"course_proud": 0.02,
		"course_tint": 0.92,
		"cornice": false,
		"quoin": false,
		"tile_band": 0.0,
		"top_band": 0.0,
	},
}

## Which treatment each building archetype takes. A new archetype is a row in
## `BuildingArchetypes.TABLE` and a row here, and the district weights then decide how much of the
## district wears it. The landmark kinds are here too: a mosque and a school are walls a player
## reads from the pavement like any other.
const ARCHETYPE_WALL := {
	"unfinished_brick": "brick_courses",
	"painted_concrete": "painted_plaster",
	"tiled_facade": "tiled_facade",
	"villa": "villa_stucco",
	"villa_compound": "villa_stucco",
	"mosque": "painted_plaster",
	"church": "painted_plaster",
	"school": "bare_concrete",
	"office": "bare_concrete",
	"mall": "tiled_facade",
	"workshop": "bare_concrete",
	"pharmacy": "tiled_facade",
	"market": "bare_concrete",
	"smallholding": "bare_concrete",
}

## The treatment an archetype wears. An archetype this file has never heard of gets painted plaster,
## which is what the fallback archetype itself wears, so a new kind of building is a wall and not a
## hole in one.
static func kind_for(archetype: String) -> String:
	return String(ARCHETYPE_WALL.get(archetype, "painted_plaster"))


static func kinds() -> Array:
	return TABLE.keys()


static func exists(kind: String) -> bool:
	return TABLE.has(kind)


## The tint of a wall colour: under 1 darkens toward black, over 1 lightens toward white. A wall
## kind never names a colour of its own, so the district palette still decides what its walls are.
static func shade(colour: Color, tint: float) -> Color:
	if tint >= 1.0:
		return colour.lerp(Color(1, 1, 1), clampf(tint - 1.0, 0.0, 1.0))
	return colour.lerp(Color(0, 0, 0), clampf(1.0 - tint, 0.0, 1.0))


## Where the wall of one side stands, given the building's own rectangle. The building stands
## inside its lot by its footprint, so this takes the wall rectangle, not the lot's.
##
## Returns the face's centre on the ground, the direction it looks, the direction along it, and
## whether the face runs along x. A face shorter than 1.2 m is not a wall a player reads and is
## answered with an empty result.
static func face_of(wall: Rect2, side: int) -> Dictionary:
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
	return {"face": face, "outward": outward, "along": along, "along_x": along_x,
		"face_len": face_len}


## One side's wall treatment. Returns how many pieces it added, so the build can count what a
## district's walls actually cost instead of assuming.
##
## Nothing is added above the parapet or below the shopfront head: the ground floor is the shopfront
## and the roof edge is the roof kind's business, so a course that landed in either would be a band
## across a shop's opening or a line hanging in the sky.
static func dress(host, wall: Rect2, side: int, height: float, colour: Color, kind: String) -> int:
	var face_data := face_of(wall, side)
	if face_data.is_empty():
		return 0
	var spec: Dictionary = TABLE.get(kind, TABLE["painted_plaster"])
	var face: Vector3 = face_data["face"]
	var outward: Vector3 = face_data["outward"]
	var along: Vector3 = face_data["along"]
	var along_x := bool(face_data["along_x"])
	var face_len := float(face_data["face_len"])
	var lowest := Facade.SHOPFRONT_H
	var highest := height - 0.95
	if highest - lowest < 1.2:
		return 0
	var added := 0

	# The storey lines. Spread over the wall's own height rather than at a fixed pitch, so a four
	# metre brick house carries its courses and a fourteen metre block does not carry four times as
	# many: the count is the treatment, the height is where they land.
	var courses := int(spec.get("courses", 0))
	var course_h := float(spec.get("course_h", 0.10))
	var course_proud := float(spec.get("course_proud", 0.03))
	var course_tint := float(spec.get("course_tint", 0.9))
	for i in courses:
		var y := lowest + (highest - lowest) * (float(i) + 1.0) / float(courses + 1)
		var size := Vector3(course_proud, course_h, face_len) if along_x \
			else Vector3(face_len, course_h, course_proud)
		host.add_detail(size, face + outward * (course_proud * 0.5 + COURSE_BACK) + Vector3(0.0, y, 0.0),
			shade(colour, course_tint))
		added += 1

	# The cornice under the parapet: the band that makes a painted wall read as a building that was
	# finished rather than one that stopped.
	if bool(spec.get("cornice", false)):
		var cornice_h := float(spec.get("cornice_h", 0.18))
		var cornice_proud := float(spec.get("cornice_proud", 0.17))
		var size := Vector3(cornice_proud, cornice_h, face_len) if along_x \
			else Vector3(face_len, cornice_h, cornice_proud)
		host.add_detail(size, face + outward * (cornice_proud * 0.5 + CORNICE_BACK)
			+ Vector3(0.0, height - 0.95 - cornice_h * 0.5, 0.0),
			shade(colour, float(spec.get("cornice_tint", 1.1))))
		added += 1

	# The quoins: the pair of corner strips that make a villa's stucco read as cut stone at the
	# corners. They run the whole elevation, so they are the one piece here taller than a storey.
	if bool(spec.get("quoin", false)):
		var quoin_w := float(spec.get("quoin_w", 0.30))
		var quoin_proud := float(spec.get("quoin_proud", 0.05))
		# The quoin stops a hand's width under the cornice: a quoin that ended in the cornice's own
		# top plane put two faces in one plane along the whole corner.
		var quoin_h := highest - lowest - 0.30
		if quoin_h > 0.5 and face_len > quoin_w * 4.0:
			for end_of_face in [-1.0, 1.0]:
				var offset := float(end_of_face) * (face_len * 0.5 - quoin_w * 0.5)
				var size := Vector3(quoin_proud, quoin_h, quoin_w) if along_x \
					else Vector3(quoin_w, quoin_h, quoin_proud)
				host.add_detail(size, face + outward * (quoin_proud * 0.5 + QUOIN_BACK)
					+ along * offset + Vector3(0.0, lowest + quoin_h * 0.5, 0.0),
					shade(colour, float(spec.get("quoin_tint", 1.08))))
				added += 1

	# The tile band over the shopfront: the one treatment that belongs to the ground floor, and it
	# sits above the opening rather than across it, so a shop is still a shop.
	var tile_band := float(spec.get("tile_band", 0.0))
	if tile_band > 0.1 and lowest + tile_band < highest:
		var size := Vector3(0.035, tile_band, face_len) if along_x \
			else Vector3(face_len, tile_band, 0.035)
		host.add_detail(size, face + outward * (0.035 * 0.5 + TILE_BACK)
			+ Vector3(0.0, lowest + tile_band * 0.5, 0.0),
			shade(colour, float(spec.get("tile_tint", 1.15))))
		added += 1

	# The band at the parapet line of a brick wall: the top of an unfinished building is a different
	# brick from the bottom of it, because it was laid in a different year.
	var top_band := float(spec.get("top_band", 0.0))
	if top_band > 0.1 and highest - top_band > lowest:
		var size := Vector3(0.025, top_band, face_len) if along_x \
			else Vector3(face_len, top_band, 0.025)
		host.add_detail(size, face + outward * (0.025 * 0.5 + TOP_BACK)
			+ Vector3(0.0, highest - top_band * 0.5, 0.0),
			shade(colour, float(spec.get("top_tint", 0.93))))
		added += 1

	return added
