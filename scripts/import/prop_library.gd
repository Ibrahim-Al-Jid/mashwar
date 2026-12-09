class_name PropLibrary
extends RefCounted
## The shipped props, by the kind the world asks for. 6.2.
##
## `scripts/world/furniture.gd` describes a street piece as a kind plus the boxes it is built from.
## This is the table that turns a kind into the model the game draws, so the swap is one call at the
## place the piece is placed. A kind with no model keeps its boxes: the fallback is what the world
## drew before, so a missing file degrades to a block-out instead of to a hole in the street.
##
## A model is placed where the boxes stood and turned the same way; nothing here scales one, because
## the conventions in `asset_rules.gd` put every model at real-world size with its pivot on the
## ground. The measured size is in the table below so a caller can check a piece fits its slot
## before it commits to the model.

const MODELS := {
	"lamp": "res://assets/models/props/street_lamp_01.glb",
	"bin": "res://assets/models/props/street_bin_01.glb",
	"hydrant": "res://assets/models/props/fire_hydrant_01.glb",
	"barrier": "res://assets/models/props/concrete_road_barrier.glb",
	"planter": "res://assets/models/props/planter_pot_clay.glb",
	"manhole": "res://assets/models/props/water_manhole_cover.glb",
	# 3.8: the dressing the district profiles name, which drew as block-out boxes until these
	# models existed. The kind names are the ones the district data uses, so the data is the
	# contract and a district asking for a kind means this table has to answer for it.
	"awning": "res://assets/models/props/awning_01.glb",
	"awning_striped": "res://assets/models/props/awning_02.glb",
	"ac": "res://assets/models/props/ac_unit_01.glb",
	"satellite": "res://assets/models/props/satellite_dish_01.glb",
	"crate": "res://assets/models/props/crate_01.glb",
	"water_tank": "res://assets/models/props/roof_tank_01.glb",
	"palm": "res://assets/models/props/palm_01.glb",
	"billboard": "res://assets/models/props/billboard_01.glb",
	"cafe_furniture": "res://assets/models/props/cafe_furniture_01.glb",
	"market_stall": "res://assets/models/props/market_stall_01.glb",
	"hedge": "res://assets/models/props/hedge_01.glb",
	"tree": "res://assets/models/props/tree_01.glb",
	"brick_pile": "res://assets/models/props/brick_pile_01.glb",
	"hand_cart": "res://assets/models/props/hand_cart_01.glb",
	"workshop": "res://assets/models/props/workshop_01.glb",
	"shop_sign": "res://assets/models/props/shop_sign_01.glb",
	"laundry": "res://assets/models/props/laundry_01.glb",
	# The cart only. The donkey is a rigged character and belongs with the people; the cart's
	# shafts are where the animal goes, and nothing should be bolted onto this mesh to stand in for
	# one.
	"donkey_cart": "res://assets/models/props/donkey_cart_01.glb",
}

## Measured from the shipped files by the import gate, in metres, longest side first: the size a
## caller reads instead of loading the scene to find out.
const SIZES := {
	"lamp": Vector3(0.69, 3.86, 0.39),
	"bin": Vector3(0.52, 0.97, 0.52),
	"hydrant": Vector3(0.39, 0.95, 0.32),
	"barrier": Vector3(1.54, 0.83, 0.63),
	"planter": Vector3(0.27, 0.22, 0.26),
	"manhole": Vector3(0.69, 0.07, 0.69),
	"awning": Vector3(2.40, 0.67, 1.10),
	"awning_striped": Vector3(2.40, 0.67, 1.10),
	"ac": Vector3(0.85, 0.74, 0.34),
	"satellite": Vector3(0.60, 0.70, 0.44),
	"crate": Vector3(0.62, 0.62, 0.62),
	"water_tank": Vector3(0.97, 1.42, 1.00),
	"palm": Vector3(2.82, 4.99, 2.95),
	"billboard": Vector3(6.10, 5.64, 0.46),
	"cafe_furniture": Vector3(0.70, 0.93, 1.48),
	"market_stall": Vector3(2.30, 2.24, 1.30),
	"hedge": Vector3(2.01, 1.03, 0.57),
	"tree": Vector3(2.19, 4.25, 1.90),
	"brick_pile": Vector3(1.28, 0.48, 0.11),
	"hand_cart": Vector3(1.70, 0.52, 0.74),
	"workshop": Vector3(1.90, 2.27, 1.39),
	"shop_sign": Vector3(2.48, 0.75, 0.42),
	"laundry": Vector3(2.55, 0.57, 0.36),
	"donkey_cart": Vector3(1.94, 1.20, 3.05),
}

## A uniform scale applied when the piece is placed, never a stretch. The lamp is the one piece that
## needs it: the source is 3.86 m tall and the street's box piece put its head at 5.3 m, which is the
## height the night lighting will hang its light on. 5.3 over 3.86, and the factor is recorded in
## CREDITS.md beside the triangle count. Everything else ships at its own size.
const SCALES := {"lamp": 1.3731}

static var _loaded := {}


## The uniform scale this kind is placed at. 1.0 is the file's own size.
static func scale_for(kind: String) -> float:
	return float(SCALES.get(kind, 1.0))


## The scale for a model path, so a gate can measure what the player sees rather than the file.
static func scale_for_path(path: String) -> float:
	for kind in MODELS.keys():
		if String(MODELS[kind]) == path:
			return scale_for(String(kind))
	return 1.0


## The size a piece takes once it is placed: the file's size times the scale.
static func scaled_size(kind: String) -> Vector3:
	return Vector3(SIZES.get(kind, Vector3.ZERO)) * scale_for(kind)


## The model for a kind, or null when the kind still has to be a box.
static func model_for(kind: String) -> PackedScene:
	if not MODELS.has(kind):
		return null
	if _loaded.has(kind):
		return _loaded[kind]
	var path: String = MODELS[kind]
	var scene: PackedScene = null
	if ResourceLoader.exists(path):
		var packed = load(path)
		if packed is PackedScene:
			scene = packed
	_loaded[kind] = scene
	return scene


## A placed model for a kind, or null when the caller should draw its boxes. The node is a plain
## Node3D holding the model, so the caller can position and rotate it like the boxes it replaces.
static func instance_for(kind: String) -> Node3D:
	var scene := model_for(kind)
	if scene == null:
		return null
	var root := Node3D.new()
	root.name = "Prop_%s" % kind
	var model := scene.instantiate()
	root.scale = Vector3.ONE * scale_for(kind)
	root.add_child(model)
	return root


static func has_model(kind: String) -> bool:
	return model_for(kind) != null


## The kinds the world can ask for and whether each one is a model yet, which is the list a
## block-out sweep reads.
static func report() -> Dictionary:
	var modelled: Array = []
	var boxes: Array = []
	for kind in MODELS.keys():
		if has_model(String(kind)):
			modelled.append(kind)
		else:
			boxes.append(kind)
	return {"modelled": modelled, "boxes": boxes}


## Forget what was loaded. The tests load a file, move it, and check the fallback.
static func clear_cache() -> void:
	_loaded.clear()
