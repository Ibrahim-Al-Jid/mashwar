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
	"barrier": "res://assets/models/props/concrete_road_barrier.glb",
	"planter": "res://assets/models/props/planter_pot_clay.glb",
	"manhole": "res://assets/models/props/water_manhole_cover.glb",
}

## Measured from the shipped files by the import gate, in metres, longest side first: the size a
## caller reads instead of loading the scene to find out.
const SIZES := {
	"lamp": Vector3(0.69, 3.86, 0.39),
	"barrier": Vector3(1.54, 0.83, 0.63),
	"planter": Vector3(0.27, 0.22, 0.26),
	"manhole": Vector3(0.69, 0.07, 0.69),
}

static var _loaded := {}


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
