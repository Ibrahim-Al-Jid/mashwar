class_name ShopSigns
extends Node3D
## The shop names on the street, drawn from a pool.
##
## A name board is part of the chunk's detail, so a district carries thousands of boards for one
## draw call. Text cannot work that way: a label is a draw call of its own, and a district has
## hundreds of boards. So the names live in a fixed pool that follows the player: the nearest
## boards within RANGE get their name, everything else stays a blank board until the player comes
## back to it. The pool is what bounds the cost of the city's text by the pool size and not by the
## size of the city, and it is the same rule in every district.
##
## The name comes from the board's own index into `data/shop_names.json`, so the same shop keeps
## the same name across runs and the district reads the same way twice.

## The pool is sized to what the street can hold in view at once rather than to the cheapest
## thing that worked: forty names inside RANGE, which is a block's worth of shops either side of
## the player. The cost is forty labels, and it is bounded by the pool and not by the city.
const MAX_VISIBLE := 40
const RANGE := 55.0
const FONT_PATH := "res://assets/fonts/Cairo.ttf"
const FONT_SIZE := 48
const PIXEL_SIZE := 0.0055
const INK := Color(0.96, 0.94, 0.89)
## A street plate is white lettering on blue enamel, and the enamel is the board behind it.
const PLATE_INK := Color(0.97, 0.97, 0.96)
const PLATE_BLUE := Color(0.09, 0.21, 0.50)
const FILL := 0.8
## A line of type takes about this much of its point size, and the font's own height metric is
## not what a two-line board has to fit: this is the number the board is sized against.
const LINE_HEIGHT_EM := 1.35

## Which list of anchors this pool draws: the shop boards, or the street name plates. The two run
## as separate instances, so a street name never takes one of the forty shop names off the street
## and each pool is bounded by its own cap.
var source := "signs"
## The cap on this pool. Forty shop names is what a block's worth of shops needs; a plate pool is
## smaller because a driver passes a handful of corners in view, not a parade of them.
var max_visible := MAX_VISIBLE
var range_m := RANGE

var visible_count := 0
var refreshes := 0

var _labels: Array[Label3D] = []
## The enamel behind a plate's lettering. It is a child of the label, so the board and the text on
## it cannot end up in two different planes: one transform carries both.
var _boards: Array[MeshInstance3D] = []
var _font: FontFile = null
var _signature := ""


func setup() -> void:
	if _font == null and ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH) as FontFile
	if not _labels.is_empty():
		return
	for i in max_visible:
		var label := Label3D.new()
		label.name = "Sign_%d" % i
		if _font != null:
			label.font = _font
		label.font_size = FONT_SIZE
		label.pixel_size = PIXEL_SIZE
		label.modulate = INK
		label.outline_size = 0
		label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		label.double_sided = false
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		# Centred on the board it belongs to: left-aligned Arabic runs off the board's edge, and the
		# label's origin is the board's centre, not its left end.
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.visible = false
		add_child(label)
		_labels.append(label)
		var board := MeshInstance3D.new()
		board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		board.name = "Board_%d" % i
		var quad := QuadMesh.new()
		quad.size = Vector2(1.0, 1.0)
		board.mesh = quad
		var paint := StandardMaterial3D.new()
		paint.albedo_color = PLATE_BLUE
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		paint.roughness = 0.45
		board.material_override = paint
		board.visible = false
		label.add_child(board)
		_boards.append(board)


## Fill the pool from the boards around `pos`. Returns how many names are showing.
func update_from(pos: Vector3, chunks: Dictionary) -> int:
	setup()
	var candidates: Array = []
	for value in chunks.values():
		var chunk := value as Chunk
		if chunk == null or chunk.level != Chunk.LEVEL_FULL:
			continue
		var entries: Array = chunk.plates() if source == "plates" else chunk.signs()
		for entry_value in entries:
			var entry: Dictionary = entry_value
			var anchor: Transform3D = entry["anchor"]
			var world: Vector3 = chunk.transform * anchor.origin
			var distance := world.distance_to(pos)
			if distance > range_m:
				continue
			candidates.append({
				"d": distance,
				"pos": world,
				"basis": anchor.basis,
				"width": float(entry["width"]),
				"index": int(entry.get("index", -1)),
				"text": String(entry.get("text", "")),
				"board_h": float(entry.get("board_h", Facade.BOARD_H)),
			})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["d"]) < float(b["d"]))
	if candidates.size() > max_visible:
		candidates = candidates.slice(0, max_visible)

	var signature := ""
	for candidate in candidates:
		var point: Vector3 = candidate["pos"]
		signature += "%d:%s:%.1f:%.1f:%.1f;" % [int(candidate["index"]), String(candidate["text"]),
			point.x, point.y, point.z]
	if signature == _signature:
		return visible_count
	_signature = signature
	refreshes += 1

	for i in _labels.size():
		var label := _labels[i]
		if i >= candidates.size():
			label.visible = false
			label.text = ""
			_boards[i].visible = false
			continue
		var candidate: Dictionary = candidates[i]
		var index := int(candidate["index"])
		var own := String(candidate["text"])
		if own.is_empty():
			var arabic := Facade.shop_name(index)
			var latin := Facade.shop_name_en(index)
			label.text = arabic if latin == "" else "%s\n%s" % [arabic, latin]
			label.modulate = INK
		else:
			# A plate is one line of white on blue, and its own board height decides how big the
			# type can be: the plate is sized off the street class, not one size for every street.
			label.text = own
			label.modulate = PLATE_INK
		var basis: Basis = candidate["basis"]
		var fit := _fit(label.text, float(candidate["width"]), float(candidate["board_h"]))
		label.transform = Transform3D(basis.scaled(Vector3.ONE * fit), candidate["pos"])
		label.visible = true
		# The board rides on the label's own transform, so the enamel and the lettering are one
		# plane by construction. Its size is divided back out of the text fit, because the plate is
		# a fixed size on the street and only the type shrinks.
		var board := _boards[i]
		if own.is_empty():
			board.visible = false
		else:
			var board_w := float(candidate["width"])
			var board_h := float(candidate["board_h"])
			board.transform = Transform3D(
				Basis.IDENTITY.scaled(Vector3(board_w / fit, board_h / fit, 1.0)),
				Vector3(0.0, 0.0, -0.001 / fit))
			board.visible = true
	visible_count = candidates.size()
	return visible_count


## How much the name has to shrink to sit inside its board, measured rather than guessed, in both
## directions: a name that is wider than the board and a name whose two lines are taller than it
## both run off the paint, and the board is 0.75 m tall whichever name is on it.
func _fit(text: String, board_width: float, board_h: float = Facade.BOARD_H) -> float:
	if text == "":
		return 1.0
	if _font == null:
		# Without the font there is nothing to measure, and a name drawn at full size runs off its
		# board. Estimate the advance from the character count instead of trusting the type to fit.
		var widest_line := 0
		for line in text.split("\n"):
			widest_line = maxi(widest_line, String(line).length())
		var estimate := float(widest_line) * float(FONT_SIZE) * 0.55 * PIXEL_SIZE
		var fit_w := 1.0 if estimate < 0.001 else board_width * FILL / estimate
		var fit_h := 1.0 if board_h < 0.001 else board_h * FILL / (FONT_SIZE * LINE_HEIGHT_EM * PIXEL_SIZE)
		return clampf(minf(fit_w, fit_h), 0.2, 1.8)
	var widest := 0.0
	var lines := 0
	for line in text.split("\n"):
		lines += 1
		widest = maxf(widest, _font.get_string_size(String(line), HORIZONTAL_ALIGNMENT_CENTER, -1, FONT_SIZE).x)
	var width_scale := 1.0 if widest < 1.0 else board_width * FILL / (widest * PIXEL_SIZE)
	var height_metres := FONT_SIZE * LINE_HEIGHT_EM * float(maxi(lines, 1)) * PIXEL_SIZE
	var height_scale := 1.0 if height_metres < 0.001 else board_h * FILL / height_metres
	return clampf(minf(width_scale, height_scale), 0.2, 1.8)


func texts() -> Array:
	var out: Array = []
	for label in _labels:
		if label.visible:
			out.append(label.text)
	return out


func shown_positions() -> Array:
	var out: Array = []
	for label in _labels:
		if label.visible:
			out.append(label.position)
	return out


func hide_all() -> void:
	for label in _labels:
		label.visible = false
		label.text = ""
	for board in _boards:
		board.visible = false
	visible_count = 0
	_signature = ""
