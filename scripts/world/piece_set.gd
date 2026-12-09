class_name PieceSet
extends RefCounted
## The pieces one building contributes to a chunk, held as data instead of drawn into one.
##
## What a building looks like is a function of the building's own inputs, never of where it sits
## in the build order, so its pieces can be kept and replayed into the chunk that streams back in
## instead of being decided again. It answers the same calls a chunk answers, because the view
## draws a building into whatever it is handed, and this one is never in the tree.

var boxes: Array = []
var details: Array = []
var interiors: Array = []
var signs: Array = []
var plates: Array = []
var colliders: Array = []
## Shipped models a building puts on itself: an awning over its shopfront, a water tank on its
## roof, a dish on its wall. Held as a kind and a transform, so the chunk batches them the way it
## batches the street's dressing and one channel serves every kind rather than one per kind.
var props: Array = []


func add_box(size: Vector3, pos: Vector3, colour: Color, yaw: float = 0.0) -> void:
	Chunk._check_size(size, pos, "box")
	boxes.append({"size": size, "pos": pos, "colour": colour, "yaw": yaw})


func add_interior(size: Vector3, pos: Vector3, colour: Color, yaw: float = 0.0) -> void:
	Chunk._check_size(size, pos, "interior")
	interiors.append({"size": size, "pos": pos, "colour": colour, "yaw": yaw})


func add_detail(size: Vector3, pos: Vector3, colour: Color, yaw: float = 0.0) -> void:
	Chunk._check_size(size, pos, "detail")
	details.append({"size": size, "pos": pos, "colour": colour, "yaw": yaw})


## A shipped model on this building. The kind is the one `PropLibrary` knows; a kind with no model
## is dropped by the batch rather than drawn as a box, so the caller decides whether to keep its
## block-out piece.
func add_prop(kind: String, at: Transform3D, colour: Color = Color(1, 1, 1)) -> void:
	props.append({"kind": kind, "transform": at, "colour": colour})


func add_sign(anchor: Transform3D, width: float, name_index: int) -> void:
	signs.append({"anchor": anchor, "width": width, "index": name_index})


## Held, not built: the chunk that takes these pieces makes the shapes.
func add_plate(anchor: Transform3D, width: float, text: String, board_h: float) -> void:
	plates.append({"anchor": anchor, "width": width, "text": text, "board_h": board_h})


func add_collider(size: Vector3, pos: Vector3) -> void:
	Chunk._check_size(size, pos, "collider")
	colliders.append({"size": size, "pos": pos})


func piece_count() -> int:
	return boxes.size() + details.size() + interiors.size() + props.size()
