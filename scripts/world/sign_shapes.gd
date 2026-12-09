class_name SignShapes
## What a shop's sign is made of follows the shop's trade, never the district and never the
## building, so two neighbours on one parade can be a pharmacy with a lit box over the pavement
## and a koshary shop with a painted fascia. That difference is what makes a street of signs read
## as a street instead of a texture.
##
## Every shape is a rule over the frontage it stands on: a board never takes more of the frontage
## than the frontage has, and nothing that stands out over the pavement hangs below head height.
## Both are asserted over the built world by tests/shop_sign_test.gd.

## The clearance a pedestrian walks under, the same one the station canopy keeps its band above.
const HEAD_CLEAR := 2.1
## How far above the shopfront opening a wall board's lowest edge sits.
const WALL_RISE := 0.15
## The least frontage a board takes, so a narrow shop still gets a readable sign.
const MIN_ALONG := 1.2
## How far a sign may stand out from the wall: further than this and it is over the carriageway
## rather than the pavement.
const MAX_PROJECT := 1.8
## The board keeps this much of its frontage at each end, so two neighbours' boards cannot touch.
const END_GAP := 0.2

## Trade to shape. Every trade in data/shop_names.json has one here, and the suite fails if the
## data grows a trade this table does not answer for.
const SHAPES := {
	"pharmacy": "box", "mobiles": "box", "optician": "box",
	"cafe": "blade", "juice": "blade", "sweets": "blade", "pastry": "blade", "barber": "blade",
	"grocery": "fascia", "bakery": "fascia", "koshary": "fascia", "foul": "fascia",
	"sandwich": "fascia", "fries": "fascia", "fish": "fascia", "butcher": "fascia",
	"produce": "fascia",
	"clothes": "panel", "shoes": "panel", "houseware": "panel", "hardware": "panel",
	"stationery": "panel", "herbs": "panel",
}

## The trade's own colours, so a pharmacy reads green and a cafe reads warm from down the street.
const TRADE_COLOURS := {
	"pharmacy": Color(0.16, 0.42, 0.30), "optician": Color(0.18, 0.30, 0.46),
	"mobiles": Color(0.14, 0.22, 0.40), "cafe": Color(0.52, 0.28, 0.14),
	"juice": Color(0.62, 0.34, 0.12), "sweets": Color(0.58, 0.22, 0.26),
	"bakery": Color(0.56, 0.38, 0.16), "koshary": Color(0.44, 0.30, 0.14),
	"barber": Color(0.22, 0.34, 0.40), "clothes": Color(0.36, 0.24, 0.36),
}


## The form a trade's board takes. A trade with no form is a fault and not a default: a silent
## fallback is how a whole parade ends up wearing one shape, so `tests/shop_sign_test.gd` fails on
## any trade the shop data names that this table does not.
static func has_shape(trade: String) -> bool:
	return SHAPES.has(trade)


static func shape_for(trade: String) -> String:
	return String(SHAPES.get(trade, "fascia"))


static func colour_for(trade: String) -> Color:
	return TRADE_COLOURS.get(trade, Color(0.12, 0.13, 0.15))


## Where a wall board's lowest edge sits: above the opening it belongs to.
static func wall_underside() -> float:
	return Facade.SHOPFRONT_H + WALL_RISE


## One board on a frontage. `along` is how much of the frontage it takes, `height` its own height,
## `project` how far it stands out from the wall, `underside` the lowest point of the board, and
## `text_width` the room the name has on it.
static func board(shape: String, face_len: float, board_h: float) -> Dictionary:
	var room := maxf(face_len - END_GAP * 2.0, MIN_ALONG)
	match shape:
		"box":
			return _wall("box", minf(face_len * 0.78, room), board_h * 1.05, 0.34, face_len)
		"panel":
			return _wall("panel", minf(face_len * 0.55, room), board_h * 0.8, 0.08, face_len)
		"blade":
			# A blade stands off the wall and reads down the street: narrow along the frontage,
			# deep out from it, and its lowest edge above head height.
			var project := clampf(face_len * 0.35, 0.8, MAX_PROJECT)
			var tall := board_h * 0.85
			return {"shape": shape, "along": 0.16, "height": tall, "project": project,
				"underside": HEAD_CLEAR + 0.15, "text_width": project}
		"banner":
			var wide := minf(face_len * 0.8, room)
			return {"shape": shape, "along": wide, "height": 0.55, "project": 0.75,
				"underside": HEAD_CLEAR + 0.2, "text_width": wide}
		_:
			return _wall("fascia", minf(face_len * 0.7, room), board_h, 0.1, face_len)


## A board on the wall: it takes what the frontage gives it and leaves END_GAP at each end, so a
## board can be small but can never reach a neighbour's line.
static func _wall(shape: String, along: float, height: float, project: float,
		face_len: float) -> Dictionary:
	var limit := maxf(face_len - END_GAP * 2.0, 0.4)
	var taken := clampf(along, minf(MIN_ALONG, limit), limit)
	return {"shape": shape, "along": taken, "height": height, "project": project,
		"underside": wall_underside(), "text_width": taken}
