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
const FILL := 0.8
## A line of type takes about this much of its point size, and the font's own height metric is
## not what a two-line board has to fit: this is the number the board is sized against.
const LINE_HEIGHT_EM := 1.35

var visible_count := 0
var refreshes := 0

var _labels: Array[Label3D] = []
var _font: FontFile = null
var _signature := ""


func setup() -> void:
	if _font == null and ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH) as FontFile
	if not _labels.is_empty():
		return
	for i in MAX_VISIBLE:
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
		label.visible = false
		add_child(label)
		_labels.append(label)


## Fill the pool from the boards around `pos`. Returns how many names are showing.
func update_from(pos: Vector3, chunks: Dictionary) -> int:
	setup()
	var candidates: Array = []
	for value in chunks.values():
		var chunk := value as Chunk
		if chunk == null or chunk.level != Chunk.LEVEL_FULL:
			continue
		for entry_value in chunk.signs():
			var entry: Dictionary = entry_value
			var anchor: Transform3D = entry["anchor"]
			var world: Vector3 = chunk.transform * anchor.origin
			var distance := world.distance_to(pos)
			if distance > RANGE:
				continue
			candidates.append({
				"d": distance,
				"pos": world,
				"basis": anchor.basis,
				"width": float(entry["width"]),
				"index": int(entry["index"]),
			})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["d"]) < float(b["d"]))
	if candidates.size() > MAX_VISIBLE:
		candidates = candidates.slice(0, MAX_VISIBLE)

	var signature := ""
	for candidate in candidates:
		var point: Vector3 = candidate["pos"]
		signature += "%d:%.1f:%.1f:%.1f;" % [int(candidate["index"]), point.x, point.y, point.z]
	if signature == _signature:
		return visible_count
	_signature = signature
	refreshes += 1

	for i in _labels.size():
		var label := _labels[i]
		if i >= candidates.size():
			label.visible = false
			label.text = ""
			continue
		var candidate: Dictionary = candidates[i]
		var index := int(candidate["index"])
		var arabic := Facade.shop_name(index)
		var latin := Facade.shop_name_en(index)
		label.text = arabic if latin == "" else "%s\n%s" % [arabic, latin]
		var basis: Basis = candidate["basis"]
		label.transform = Transform3D(basis.scaled(Vector3.ONE * _fit(label.text, float(candidate["width"]))),
			candidate["pos"])
		label.visible = true
	visible_count = candidates.size()
	return visible_count


## How much the name has to shrink to sit inside its board, measured rather than guessed, in both
## directions: a name that is wider than the board and a name whose two lines are taller than it
## both run off the paint, and the board is 0.75 m tall whichever name is on it.
func _fit(text: String, board_width: float) -> float:
	if _font == null or text == "":
		return 1.0
	var widest := 0.0
	var lines := 0
	for line in text.split("\n"):
		lines += 1
		widest = maxf(widest, _font.get_string_size(String(line), HORIZONTAL_ALIGNMENT_CENTER, -1, FONT_SIZE).x)
	var width_scale := 1.0 if widest < 1.0 else board_width * FILL / (widest * PIXEL_SIZE)
	var height_metres := FONT_SIZE * LINE_HEIGHT_EM * float(maxi(lines, 1)) * PIXEL_SIZE
	var height_scale := 1.0 if height_metres < 0.001 else Facade.BOARD_H * FILL / height_metres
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
	visible_count = 0
	_signature = ""
