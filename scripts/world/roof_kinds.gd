class_name RoofKinds
extends RefCounted
## The roof treatments a building can take, and the rule that dresses one. 3.8.
##
## The same idea as `WallKinds` one storey up: an archetype names a roof, the district's archetype
## weights decide how many of each stand in it, and the roof is what a player reads against the sky.
## Until this file every roof in the city was one flat deck behind one parapet, so seven districts
## with seven different mixes of buildings had one skyline.
##
## A roof kind dresses the deck inside the parapet and never the parapet itself: the parapet belongs
## to the facade, which draws it on every side of every building, and a second one here would be two
## coplanar bands fighting for depth. What a kind adds is what stands on the deck - a stair head, the
## steps of a tiled hip, a lean-to over half the roof, the rods of a slab that is still growing.
##
## Everything here is boxes for the reason the wall kinds are: one vertex-coloured MultiMesh per
## chunk, so a roof treatment costs the chunk instances and no draw call at all.

## The roof treatments. `stair_head` is one building in that many, or 0 for never; `steps` is how
## many slabs a hipped roof rises through; `shed` is a lean-to over the back half of the deck;
## `rebar` is the rods an unfinished slab carries.
const TABLE := {
	"flat_parapet": {
		"name": "Flat roof behind a parapet",
		"stair_head": 3,
		"steps": 0,
		"shed": false,
		"rebar": false,
	},
	"unfinished_slab": {
		"name": "Unfinished slab",
		"stair_head": 2,
		"steps": 0,
		"shed": false,
		"rebar": true,
	},
	"tiled_hip": {
		"name": "Tiled hip",
		"stair_head": 0,
		"steps": 2,
		"shed": false,
		"rebar": false,
		"tile": Color(0.55, 0.29, 0.22),
	},
	"lean_to": {
		"name": "Lean-to over the back half",
		"stair_head": 0,
		"steps": 0,
		"shed": true,
		"rebar": false,
		"shed_colour": Color(0.42, 0.44, 0.42),
	},
}

## Which roof each archetype wears. A villa has a tiled hip; a workshop and a market have a lean-to
## over the back; an unfinished brick block has the rods of a slab that is still growing.
const ARCHETYPE_ROOF := {
	"unfinished_brick": "unfinished_slab",
	"painted_concrete": "flat_parapet",
	"tiled_facade": "flat_parapet",
	"villa": "tiled_hip",
	"villa_compound": "tiled_hip",
	"mosque": "flat_parapet",
	"church": "flat_parapet",
	"school": "flat_parapet",
	"office": "flat_parapet",
	"mall": "flat_parapet",
	"workshop": "lean_to",
	"pharmacy": "flat_parapet",
	"market": "lean_to",
	"smallholding": "lean_to",
}

## The least roof, across either way, that can hold a stair head or a set of steps. A villa's lot is
## shallow and a stair head on it would be the whole roof.
const MIN_DECK_M := 3.6
## The rods of an unfinished slab, and the colour of the steel in them.
const REBAR := Color(0.42, 0.30, 0.24)
## What stands on the deck is lifted off it by this much. A piece whose underside sits exactly in the
## building's own top face is two faces in one plane, which is the shimmer `Coplanar` counts; two
## centimetres is invisible at street level and keeps the planes apart.
const DECK_LIFT := 0.02


static func kind_for(archetype: String) -> String:
	return String(ARCHETYPE_ROOF.get(archetype, "flat_parapet"))


static func kinds() -> Array:
	return TABLE.keys()


static func exists(kind: String) -> bool:
	return TABLE.has(kind)


## One building's roof, inside its own parapet. `roof` is the building's rectangle, the same one the
## walls stand on; `height` is the top of the mass; `index` is a stable number for this building, so
## the stair head lands on the same roofs every run instead of on whichever ones were built first.
##
## Returns how many pieces it added.
static func dress(host, roof: Rect2, height: float, colour: Color, kind: String, index: int) -> int:
	var spec: Dictionary = TABLE.get(kind, TABLE["flat_parapet"])
	var added := 0
	var wide := roof.size.x
	var deep := roof.size.y
	var deck := Vector3(roof.get_center().x, height, roof.get_center().y)

	# The stair head: every third roof in the city has one, because the stair has to come out
	# somewhere and it comes out in a box on the roof. One building in `stair_head`, keyed to the
	# building rather than to the build order.
	var every := int(spec.get("stair_head", 0))
	if every > 0 and (index % every) == 0 and wide > MIN_DECK_M + 1.6 and deep > MIN_DECK_M + 1.6:
		var size := Vector3(1.6, 2.1, 1.9)
		var at := Vector3(roof.position.x + 1.0 + size.x * 0.5, height + DECK_LIFT + size.y * 0.5,
			roof.position.y + 1.0 + size.z * 0.5)
		host.add_detail(size, at, WallKinds.shade(colour, 0.86))
		added += 1

	# The rods of a slab that is still growing: four lengths of steel out of the deck at one corner,
	# which is the single thing that reads as "unfinished" from the street in this city.
	if bool(spec.get("rebar", false)) and wide > 2.4 and deep > 2.4:
		for rod in 4:
			var offset := 0.5 + 0.28 * float(rod)
			host.add_detail(Vector3(0.05, 0.7, 0.05),
				Vector3(roof.position.x + 0.9 + offset, height + DECK_LIFT + 0.35, roof.position.y + 0.9),
				REBAR)
			added += 1

	# A tiled hip, as steps: two slabs, each smaller than the one below it and each raised, which is
	# what a roof pitched away from the street looks like from the pavement.
	var steps := int(spec.get("steps", 0))
	if steps > 0:
		var tile: Color = spec.get("tile", Color(0.55, 0.29, 0.22))
		var tinted := tile.lerp(colour, 0.25)
		for step in steps:
			var shrink := 0.85 * float(step + 1)
			var w := wide - shrink * 2.0
			var d := deep - shrink * 2.0
			if w < 1.2 or d < 1.2:
				break
			var h := 0.34
			# Each step starts a little below the top of the one under it rather than on it: a step
			# resting exactly on the step below is two faces in one plane, and the pair is exposed.
			host.add_detail(Vector3(w, h, d),
				Vector3(roof.get_center().x, height + DECK_LIFT + 0.30 * float(step) + h * 0.5, roof.get_center().y),
				tinted)
			added += 1

	# A lean-to over the back half of the deck: a workshop, a market stall's roof, a shed a family
	# keeps its things in.
	if bool(spec.get("shed", false)) and wide > 2.6 and deep > 3.4:
		var shed_colour: Color = spec.get("shed_colour", Color(0.42, 0.44, 0.42))
		var size := Vector3(wide * 0.92, 0.26, deep * 0.45)
		host.add_detail(size, Vector3(deck.x, height + DECK_LIFT + 0.13, deck.z + deep * 0.22),
			shed_colour.lerp(colour, 0.2))
		added += 1

	return added
