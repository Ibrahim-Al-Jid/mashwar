class_name BuildingArchetypes
extends RefCounted
## What a lot can be. Four residential archetypes and the landmark kinds a Cairo district
## actually has; each one carries the numbers the lot builder and the view need, so a new
## kind of building is a row here and nothing else.

const RESIDENTIAL := ["unfinished_brick", "painted_concrete", "tiled_facade", "villa"]

const TABLE := {
	"unfinished_brick": {
		"name": "Unfinished red brick", "landmark": false, "tint": -0.06, "lighten": 0.0,
		"height_factor": 1.0, "footprint": 0.94, "features": ["rebar", "unplastered"],
	},
	"painted_concrete": {
		"name": "Painted concrete", "landmark": false, "tint": 0.0, "lighten": 0.0,
		"height_factor": 1.0, "footprint": 0.92, "features": ["ac", "balcony", "shutters"],
	},
	"tiled_facade": {
		"name": "Tiled facade", "landmark": false, "tint": 0.05, "lighten": 0.06,
		"height_factor": 1.1, "footprint": 0.9, "features": ["tiles", "balcony"],
	},
	"villa": {
		"name": "Villa", "landmark": false, "tint": 0.1, "lighten": 0.14,
		"height_factor": 0.55, "footprint": 0.6, "features": ["wall", "gate", "garden"],
	},
	"mosque": {
		"name": "Mosque", "landmark": true, "tint": 0.02, "lighten": 0.1,
		"height_factor": 0.8, "footprint": 0.7, "features": ["dome", "minaret"],
	},
	"church": {
		"name": "Church", "landmark": true, "tint": 0.0, "lighten": 0.08,
		"height_factor": 0.9, "footprint": 0.65, "features": ["tower", "cross"],
	},
	"school": {
		"name": "School", "landmark": true, "tint": -0.02, "lighten": 0.04,
		"height_factor": 0.7, "footprint": 0.8, "features": ["yard", "slab"],
	},
	"office": {
		"name": "Office block", "landmark": true, "tint": 0.03, "lighten": 0.1,
		"height_factor": 1.6, "footprint": 0.7, "features": ["curtain_wall"],
	},
	"mall": {
		"name": "Mall", "landmark": true, "tint": 0.05, "lighten": 0.12,
		"height_factor": 0.9, "footprint": 0.85, "features": ["atrium", "parking"],
	},
	"workshop": {
		"name": "Workshop", "landmark": true, "tint": -0.04, "lighten": 0.0,
		"height_factor": 0.5, "footprint": 0.9, "features": ["shutter", "yard"],
	},
	"pharmacy": {
		"name": "Pharmacy", "landmark": true, "tint": 0.04, "lighten": 0.08,
		"height_factor": 0.9, "footprint": 0.85, "features": ["sign", "shutter"],
	},
	"market": {
		"name": "Market", "landmark": true, "tint": 0.0, "lighten": 0.02,
		"height_factor": 0.3, "footprint": 0.9, "features": ["stalls", "awnings"],
	},
	"smallholding": {
		"name": "Smallholding", "landmark": true, "tint": 0.02, "lighten": 0.0,
		"height_factor": 0.35, "footprint": 0.45, "features": ["plot", "shed"],
	},
	"villa_compound": {
		"name": "Villa compound", "landmark": true, "tint": 0.08, "lighten": 0.16,
		"height_factor": 0.6, "footprint": 0.55, "features": ["wall", "gate", "garden", "trees"],
	},
}


static func get_archetype(id: String) -> Dictionary:
	if TABLE.has(id):
		return TABLE[id]
	return TABLE["painted_concrete"]


static func exists(id: String) -> bool:
	return TABLE.has(id)


static func is_landmark(id: String) -> bool:
	return bool(get_archetype(id).get("landmark", false))


## The residential mix for a district, as a weighted list to draw from. A district that
## lists no weights falls back to an even split of the four.
static func weighted_pool(spec: Dictionary) -> Array[String]:
	var weights: Dictionary = spec.get("archetypes", {})
	var pool: Array[String] = []
	for id in RESIDENTIAL:
		var weight := int(weights.get(id, 1))
		for i in weight:
			pool.append(id)
	if pool.is_empty():
		pool = RESIDENTIAL.duplicate()
	return pool
