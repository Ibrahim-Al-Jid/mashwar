class_name Hud
extends CanvasLayer
## The overlay: district, speed, money and deliveries on one line, the job line under it,
## the controls hint along the bottom, and a short toast when a delivery pays out.
##
## Every line spans the screen instead of starting at the left edge, so a right-to-left language is
## the same line read from the other end rather than a second layout to keep in step with this one.

const MARGIN := 24.0
const LINE_HEIGHT := 34.0
## The money chip: a score in a fixed place, not a line of text. It is the one number the player
## looks at between jobs, so it is the biggest thing on the overlay after the road.
const CHIP_BACK := Color(0.07, 0.08, 0.10, 0.86)
const CHIP_EDGE := Color(0.98, 0.80, 0.35, 0.9)
const MONEY_INK := Color(0.99, 0.87, 0.42)
const MONEY_SIZE := 34
const CHIP_MIN := Vector2(200, 86)
const PANEL_BACK := Color(0.07, 0.08, 0.10, 0.78)
const PANEL_EDGE := Color(0.92, 0.93, 0.95, 0.22)
## The minimap sits in the corner under the lines, at a fixed size and a fixed scale, with the
## button that opens the map screen beneath it. It is a window on the same drawing the map screen
## makes, so the corner and the page cannot show two different cities.
const MINIMAP_SIZE := Vector2(200, 200)
const MINIMAP_TOP := 176.0
const MINIMAP_GAP := 8.0
const BUTTON_HEIGHT := 44.0

## The map screen was asked for from the HUD. The overlay does not open screens itself: whoever
## owns the screen stack connects this, the same way the pause menu's own map line works.
signal map_requested
## The player asked the first-shift guide to get out of the way.
signal guide_skipped

## The guide card: the first shift's next step, said once, on the road. It is a card rather than a
## line of text because a stranger needs to see that it is one step of a few and that it is
## addressed to him, not the debug readout the old controls line was.
const GUIDE_WIDTH := 620.0
const GUIDE_BOTTOM := 12.0
const GUIDE_BACK := Color(0.06, 0.07, 0.09, 0.90)
const GUIDE_EDGE := Color(0.98, 0.80, 0.35, 0.85)

## The money chip: the balance, and the deliveries under it.
var _chip: PanelContainer
var _info: Label
var _deliveries: Label
## The objective card: what the player is doing and the state of the vehicle doing it.
var _card: PanelContainer
var _job: Label
var _status: Label
var _toast: Label
var _minimap: Minimap
## The metro strip along the bottom of the screen: the line the player is nearest to, where he is
## on it and which way he is going. It hides itself when no line is near.
var _line_strip: LineStrip
var _map_button: Button
var _toast_left := 0.0
## The guide card and the step it is showing, so a language change can re-letter it rather than
## leaving one English step under three Arabic lines.
var _guide: PanelContainer
var _guide_step: Label
var _guide_text: Label
var _guide_distance: Label
var _guide_skip: Button
var _guide_index := 0
var _guide_total := 0
var _guide_key := ""
var _guide_distance_m := -1.0
## The cue line: the words for a sound the player has to act on, for a player with the sound off.
var _cue: Label
var _cue_left := 0.0
const CUE_SECONDS := 2.6
## The last money and job the overlay drew, so a payout and a new offer can be heard the moment
## they happen rather than every time the line is refreshed.
var _money := -1
var _job_text := ""
## The last line drawn, kept so a change of language redraws it in the new words instead of
## leaving one English line under three Arabic ones.
var _info_values: Array = []
var _top: VBoxContainer
var _bottom: VBoxContainer


## The language is followed from the moment the overlay exists rather than from _ready, so an
## overlay built before it enters the tree still re-letters its button and its hint.
func _init() -> void:
	Locale.shared().changed.connect(_on_language_changed)


func _ready() -> void:
	layer = 3
	# The chip and the card live in one column at the top corner, and the cue and the guide in one
	# at the bottom edge. A box sizes its children from their own text, which is what keeps a
	# wrapped objective from being drawn over the line under it: the height is the sentence's, not
	# a number typed beside it.
	_build_bottom()
	_top = VBoxContainer.new()
	_top.name = "TopLeft"
	_top.add_theme_constant_override("separation", 10)
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_top)
	_chip = _panel(CHIP_MIN, CHIP_BACK, CHIP_EDGE)
	_top.add_child(_chip)
	_info = _chip_label(_chip, MONEY_SIZE, MONEY_INK)
	_deliveries = _chip_label(_chip, 14, Color(0.86, 0.85, 0.80))
	_card = _panel(Vector2(420, 0), PANEL_BACK, PANEL_EDGE)
	_top.add_child(_card)
	_job = _chip_label(_card, 20, Color(0.97, 0.95, 0.90))
	# The objective is a sentence, and a sentence has to wrap inside its card rather than run out of
	# it: the card is the frame, not a clipping box.
	_job.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_job.custom_minimum_size = Vector2(388, 0)
	_status = _chip_label(_card, 14, Color(0.80, 0.79, 0.74))
	_toast = Label.new()
	_toast.name = "Toast"
	Locale.shared().themed(_toast)
	_toast.add_theme_font_size_override("font_size", 26)
	_toast.add_theme_color_override("font_color", Color(0.98, 0.86, 0.45))
	_toast.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	_toast.add_theme_constant_override("outline_size", 5)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast.visible = false
	_bottom.add_child(_toast)
	_build_guide()
	_build_cue()
	_place_chips()
	apply_language()
	get_viewport().size_changed.connect(_place_chips)


## A rounded slab with a rim: the shape every reading on this overlay sits in, so the overlay reads
## as a game's furniture rather than as text printed on the road.
func _panel(min_size: Vector2, back: Color, edge: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = back
	style.set_corner_radius_all(14)
	style.set_border_width_all(2)
	style.border_color = edge
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = 6
	style.shadow_offset = Vector2(0, 3)
	style.content_margin_left = 16.0
	style.content_margin_right = 16.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size = min_size
	panel.size = min_size
	var column := VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 0)
	panel.add_child(column)
	return panel


## A line inside a panel. The panel is anchored, so these are laid out by the box and never by a
## screen coordinate.
func _chip_label(panel: PanelContainer, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	Locale.shared().themed(label)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	label.add_theme_constant_override("outline_size", 3)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	(panel.get_node("Column") as VBoxContainer).add_child(label)
	return label


## The chip and the card hang off the top-left corner with anchors, so they keep their place at any
## canvas size, and the card follows the chip's own height rather than a number typed beside it.
func _place_chips() -> void:
	if _top != null:
		_top.anchor_left = 0.0
		_top.anchor_right = 0.0
		_top.anchor_top = 0.0
		_top.anchor_bottom = 0.0
		_top.offset_left = MARGIN
		_top.offset_right = MARGIN + 420.0
		_top.offset_top = MARGIN
		_top.offset_bottom = MARGIN
		_top.grow_horizontal = Control.GROW_DIRECTION_END
		_top.grow_vertical = Control.GROW_DIRECTION_END
	if _bottom != null:
		_bottom.anchor_left = 0.0
		_bottom.anchor_right = 1.0
		_bottom.anchor_top = 1.0
		_bottom.anchor_bottom = 1.0
		_bottom.offset_left = MARGIN
		_bottom.offset_right = -MARGIN
		# Above the metro strip, which is the thing that owns the bottom edge of the screen.
		var lift: float = GUIDE_BOTTOM + LineStrip.HEIGHT + 8.0
		_bottom.offset_top = -lift - 360.0
		_bottom.offset_bottom = -lift
		_bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN


## The column along the bottom edge: the cue line over the guide card, both centred and both sized
## by their own words. Building it once means the two cannot overlap whatever either one says.
func _build_bottom() -> void:
	_bottom = VBoxContainer.new()
	_bottom.name = "Bottom"
	_bottom.alignment = BoxContainer.ALIGNMENT_END
	_bottom.add_theme_constant_override("separation", 8)
	_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bottom)


## The guide card along the bottom edge: the step count, the line, how far the thing it names is,
## and one button to make it stop. Hidden until a guide says something, so a player who has
## finished his first shift never sees it again.
func _build_guide() -> void:
	_guide = PanelContainer.new()
	_guide.name = "Guide"
	var style := StyleBoxFlat.new()
	style.bg_color = GUIDE_BACK
	style.set_corner_radius_all(12)
	style.set_border_width_all(2)
	style.border_color = GUIDE_EDGE
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = 6
	style.shadow_offset = Vector2(0, 3)
	style.content_margin_left = 16.0
	style.content_margin_right = 16.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	_guide.add_theme_stylebox_override("panel", style)
	_guide.visible = false
	var centre := CenterContainer.new()
	centre.name = "GuideCentre"
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom.add_child(centre)
	centre.add_child(_guide)
	var row := HBoxContainer.new()
	row.name = "Row"
	row.add_theme_constant_override("separation", 12)
	_guide.add_child(row)
	_guide_step = _guide_label(16, MONEY_INK)
	_guide_step.custom_minimum_size = Vector2(44, 0)
	row.add_child(_guide_step)
	var column := VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 0)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)
	_guide_text = _guide_label(20, Color(0.97, 0.95, 0.90))
	_guide_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_guide_text)
	_guide_distance = _guide_label(14, Color(0.80, 0.79, 0.74))
	column.add_child(_guide_distance)
	_guide_skip = Button.new()
	_guide_skip.name = "Skip"
	_guide_skip.text = Locale.shared().t("guide.skip")
	_guide_skip.custom_minimum_size = Vector2(96, 44)
	_guide_skip.add_theme_font_size_override("font_size", 16)
	_guide_skip.focus_mode = Control.FOCUS_ALL
	Locale.shared().themed(_guide_skip)
	_guide_skip.pressed.connect(func() -> void: guide_skipped.emit())
	row.add_child(_guide_skip)


## The cue line: one short sentence under the road, above the guide, with a mark in front of it so
## it is not mistaken for the objective card. Every sound the player must act on has one, and the
## setting that turns them off is the player's (8.6).
func _build_cue() -> void:
	# The line lives inside its own full-rect control rather than straight on the overlay: the
	# overlay's own children are the lines that span the screen, and a subtitle is not one of them.
	var holder := CenterContainer.new()
	holder.name = "CueHolder"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom.add_child(holder)
	_cue = Label.new()
	_cue.name = "Cue"
	Locale.shared().themed(_cue)
	_cue.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_cue.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cue.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cue.add_theme_font_size_override("font_size", 22)
	_cue.add_theme_color_override("font_color", Color(0.97, 0.95, 0.90))
	_cue.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	_cue.add_theme_constant_override("outline_size", 5)
	_cue.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cue.visible = false
	holder.add_child(_cue)


## `mark` is one of "!", "+", "." or "": a warning, money, a plain notice. The mark is a character
## rather than a colour, so the line still says what kind of thing it is without it.
func cue(text: String, mark: String = ".", seconds: float = CUE_SECONDS) -> void:
	if _cue == null or text == "":
		return
	if not A11y.shared().cues:
		return
	_cue.text = text if mark == "" else "%s %s" % [mark, text]
	_cue.visible = true
	_cue_left = maxf(seconds, 0.5)
	_place_cue()


func cue_text() -> String:
	return _cue.text if _cue != null and _cue.visible else ""


func _place_cue() -> void:
	# The cue sits in the bottom column above the guide and is placed by it.
	if _cue == null:
		return
	var screen := get_viewport().get_visible_rect().size
	_cue.custom_minimum_size.x = 0.0
	_cue.size.x = minf(GUIDE_WIDTH + 80.0, maxf(screen.x - 2.0 * MARGIN, 240.0))


func _guide_label(font_size: int, colour: Color) -> Label:
	var label := Label.new()
	Locale.shared().themed(label)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


## Put the guide on the road: `key` is the line's table key rather than the words, so the card
## follows a language change; `step` is one-based and `total` is the count the guide will show.
func set_guide(key: String, step: int, total: int, distance_m: float = -1.0) -> void:
	if _guide == null:
		return
	_guide_key = key
	_guide_index = step
	_guide_total = total
	_guide_distance_m = distance_m
	_guide.visible = key != ""
	_draw_guide()
	_place_guide()


## How far the thing the step names is, refreshed as the player drives. Nothing is drawn for a
## step that is a place he is already standing in.
func set_guide_distance(distance_m: float) -> void:
	if _guide_distance_m < 0.0 and distance_m < 0.0:
		return
	_guide_distance_m = distance_m
	_draw_guide()


func clear_guide() -> void:
	_guide_key = ""
	_guide_distance_m = -1.0
	if _guide != null:
		_guide.visible = false


func guide_visible() -> bool:
	return _guide != null and _guide.visible


func guide_text() -> String:
	return _guide_text.text if _guide_text != null else ""


func guide_distance_text() -> String:
	return _guide_distance.text if _guide_distance != null else ""


func _draw_guide() -> void:
	if _guide == null or _guide_key == "":
		return
	var locale := Locale.shared()
	_guide_text.text = locale.t(_guide_key)
	_guide_step.text = "%d/%d" % [_guide_index, _guide_total] if _guide_total > 0 else ""
	_guide_distance.text = "" if _guide_distance_m < 0.0 else locale.tf("guide.distance", [int(round(_guide_distance_m))])


## Bottom edge, centred, and never wider than the screen it is on: the card is a line to read, not
## a bar across the road, so it keeps clear of the pad clusters on both sides.
func _place_guide() -> void:
	if _guide == null:
		return
	var screen := get_viewport().get_visible_rect().size
	_guide.custom_minimum_size.x = minf(GUIDE_WIDTH, maxf(screen.x - 2.0 * MARGIN, 240.0))
	_place_cue()
	_guide.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_guide.grow_vertical = Control.GROW_DIRECTION_BEGIN


func _label(y: float, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	Locale.shared().themed(label)
	label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	label.offset_left = MARGIN
	label.offset_right = -MARGIN
	label.offset_top = y
	label.offset_bottom = y + LINE_HEIGHT
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	# No shadow: at the sizes these lines are drawn, a one pixel shadow under an Arabic word eats
	# the dots above ت and ن, and the letter stops being itself.
	add_child(label)
	return label


## Put every line on the side the language reads from. The alignment is the whole of the mirroring
## because the rect already spans the screen; nothing is moved, so nothing can drift.
func apply_language() -> void:
	var align := HORIZONTAL_ALIGNMENT_RIGHT if Locale.shared().is_rtl() else HORIZONTAL_ALIGNMENT_LEFT
	for label in _all_labels(self):
		label.horizontal_alignment = align
	if _map_button != null:
		_map_button.text = Locale.shared().t("hud.map")
	if _guide_skip != null:
		_guide_skip.text = Locale.shared().t("guide.skip")
	_draw_info()
	_draw_guide()
	_place_guide()
	_place_cue()


## Every label the overlay owns, panels included: the money and the objective live inside slabs, so
## a mirror pass that only looked at direct children would leave them pointing the wrong way.
func _all_labels(node: Node) -> Array:
	var out: Array = []
	for child in node.get_children():
		if child is Label:
			out.append(child)
		out.append_array(_all_labels(child))
	return out


func _on_language_changed(_language: String) -> void:
	apply_language()
	_draw_info()


## The minimap and the button that opens the map, in the corner of the overlay (PLAN 5.8). The
## city is read once here; nothing on this path rebuilds geometry, so the per-frame calls below
## are a position, a heading, two points, a route the caller already holds and a redraw.
func setup_minimap(city: Dictionary) -> void:
	if _minimap != null:
		return
	_minimap = Minimap.create(self, city)
	_minimap.size = MINIMAP_SIZE
	_map_button = Button.new()
	_map_button.name = "MapButton"
	_map_button.text = Locale.shared().t("hud.map")
	_map_button.custom_minimum_size = Vector2(MINIMAP_SIZE.x, BUTTON_HEIGHT)
	_map_button.size = Vector2(MINIMAP_SIZE.x, BUTTON_HEIGHT)
	Locale.shared().themed(_map_button)
	_map_button.add_theme_font_size_override("font_size", 18)
	_map_button.pressed.connect(func() -> void: map_requested.emit())
	add_child(_map_button)
	_place_minimap()


## The corner is hung off the right edge with anchors and fixed offsets rather than measured from
## a screen size: the project stretches with `canvas_items` and `expand`, so the canvas is not the
## window, and a position worked out from the window lands off the page on a screen whose scale
## is not 1. Anchored, the window keeps its size and its margin at any width.
func _place_minimap() -> void:
	if _minimap == null:
		return
	_place_at_corner(_minimap, MINIMAP_TOP, MINIMAP_SIZE.y)
	if _map_button != null:
		_place_at_corner(_map_button, MINIMAP_TOP + MINIMAP_SIZE.y + MINIMAP_GAP, BUTTON_HEIGHT)


## Right edge, fixed width, fixed top: the whole of the placement, in one place for both the
## window and the button under it.
func _place_at_corner(control: Control, top: float, height: float) -> void:
	control.anchor_left = 1.0
	control.anchor_right = 1.0
	control.anchor_top = 0.0
	control.anchor_bottom = 0.0
	control.offset_left = -(MINIMAP_SIZE.x + MARGIN)
	control.offset_right = -MARGIN
	control.offset_top = top
	control.offset_bottom = top + height
	control.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	control.grow_vertical = Control.GROW_DIRECTION_END


## The metro strip, built once from the alignment the game already has and placed in the gap
## between the two control clusters along the bottom edge.
func setup_line_strip(metro: MetroAlignment) -> void:
	if _line_strip != null or metro == null:
		return
	_line_strip = LineStrip.new()
	_line_strip.name = "LineStrip"
	add_child(_line_strip)
	_line_strip.setup(metro)
	_place_line_strip()


func _place_line_strip() -> void:
	if _line_strip == null:
		return
	var screen := get_viewport().get_visible_rect().size
	# The strip lives between the steering pad and the pedals, so it is as wide as the gap and
	# never under a thumb.
	var left_pad := TouchControls.BUTTON_SIZE.x * 2.0 + TouchControls.GAP + TouchControls.MARGIN
	var right_pad := TouchControls.BUTTON_SIZE.x * 3.0 + TouchControls.GAP * 2.0 + TouchControls.MARGIN
	# It is only ever as wide as the gap between the clusters: on a short screen it narrows rather
	# than sliding under a thumb.
	var gap: float = maxf(screen.x - left_pad - right_pad, 0.0)
	var width: float = clampf(gap - 40.0, 150.0, 680.0)
	_line_strip.anchor_left = 0.5
	_line_strip.anchor_right = 0.5
	_line_strip.anchor_top = 1.0
	_line_strip.anchor_bottom = 1.0
	# Centred in the gap between the clusters, not on the screen, so it never sits under a thumb.
	var gap_centre := left_pad + (screen.x - left_pad - right_pad) * 0.5
	var shift := gap_centre - screen.x * 0.5
	_line_strip.offset_left = shift - width * 0.5
	_line_strip.offset_right = shift + width * 0.5
	_line_strip.offset_top = -(TouchControls.MARGIN + LineStrip.HEIGHT)
	_line_strip.offset_bottom = -TouchControls.MARGIN
	_line_strip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_line_strip.grow_vertical = Control.GROW_DIRECTION_BEGIN


func set_line_player(pos: Vector2, facing: Vector2) -> void:
	if _line_strip == null:
		return
	_line_strip.set_player(pos, facing)


func set_minimap_player(pos: Vector2, heading: float) -> void:
	if _minimap == null:
		return
	_minimap.set_player(pos, heading)


func set_minimap_markers(pickup: Vector2, drop: Vector2) -> void:
	if _minimap == null:
		return
	_minimap.set_markers(pickup, drop)


func set_minimap_route(points: PackedVector2Array) -> void:
	if _minimap == null:
		return
	_minimap.set_route(points)


## The minimap itself and its button, read-only, for the tests and for a frame.
func minimap() -> Minimap:
	return _minimap


func map_button() -> Button:
	return _map_button


func set_info(district: String, speed_kmh: int, money: int, deliveries: int) -> void:
	_info_values = [district, speed_kmh, money, deliveries]
	_draw_info()
	if _money >= 0 and money > _money:
		_sound("payout")
		# The score moves when it is paid: the chip jumps under the eye and settles, so a payout is
		# seen even when the player is looking at the road.
		_pulse_money()
	_money = money


## The card is as tall as the sentence in it. A wrapped objective is two lines on a narrow screen
## and one on a wide one, and a card with a fixed height would cut the second line off.
func _fit_card() -> void:
	# The card is a child of the top column now, so its height is its own text's: nothing to
	# measure here. The call stays for the callers that make a card grow.
	if _card != null:
		_card.queue_sort()


## The money chip's own animation: a quick scale and a flash of the rim, then back.
func _pulse_money() -> void:
	if _chip == null:
		return
	var a11y := A11y.shared()
	# A payout is seen as well as heard: the chip jumps and the ink goes white for a moment. A
	# player who asked for less motion gets the colour and not the jump, and a player with the
	# flash limit on gets no more than one of these a second.
	if not a11y.reduced_motion:
		_chip.pivot_offset = _chip.size * 0.5
		var tween := _chip.create_tween()
		tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(_chip, "scale", Vector2(1.12, 1.12), 0.10)
		tween.tween_property(_chip, "scale", Vector2.ONE, 0.18)
	if _info != null and a11y.allow_flash():
		_info.add_theme_color_override("font_color", Color(1, 1, 1))
		var back := _info.create_tween()
		back.tween_interval(0.12)
		back.tween_callback(func() -> void: _info.add_theme_color_override("font_color", MONEY_INK))


func _draw_info() -> void:
	if _info_values.is_empty() or _info == null:
		return
	var locale := Locale.shared()
	var deliveries := int(_info_values[3])
	# The balance is the score, in its own chip, with the district and the count under it: a player
	# reads money first and everything else second.
	_info.text = locale.tf("hud.money", [_thousands(int(_info_values[2]))])
	if _deliveries != null:
		_deliveries.text = "%s · %s" % [String(_info_values[0]),
			locale.t("hud.delivery_one" if deliveries == 1 else "hud.delivery_many")] 			if deliveries <= 1 else "%s · %d %s" % [String(_info_values[0]), deliveries,
			locale.t("hud.delivery_many")]


## 12450 reads as 12,450: five and six figure balances have to stay legible at a glance.
func _thousands(value: int) -> String:
	var digits := str(absi(value))
	var out := ""
	var count := 0
	for i in range(digits.length() - 1, -1, -1):
		out = digits[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "," + out
	return ("-" if value < 0 else "") + out


## Fuel, body and cargo on one quiet line under the job, so a driver can see the cost of
## how they are driving without it shouting.
func set_status(text: String) -> void:
	_status.text = text
	_fit_card()


func set_job(text: String) -> void:
	if text != "" and text != _job_text:
		_sound("job_offer")
	_job_text = text
	_job.text = text
	_fit_card()


## The old controls line is gone: the pad on a phone and the keys on a keyboard are learned once,
## and a paragraph of instructions over the road is the debug overlay this replaced. The call stays
## so a caller that still sets a hint compiles and does nothing.
func set_hint(_text: String, _y: float) -> void:
	pass


func toast(text: String) -> void:
	_sound("notice")
	_toast.text = text
	_toast.visible = true
	_toast_left = 3.0


## The three moments of a job, so whoever owns the job flow calls one line per moment rather than
## knowing the event names. The payout is not here: it is heard from the money itself.
func job_accepted() -> void:
	_sound("accept")


func job_picked_up() -> void:
	_sound("pickup")


func job_delivered() -> void:
	_sound("delivery")


## One place the overlay asks for a sound, so a screen with no audio node yet (a test, a headless
## run) is quiet rather than broken.
func _sound(event: String) -> void:
	var audio := UiAudio.shared()
	if audio != null:
		audio.play(event)


func _process(delta: float) -> void:
	if _cue_left > 0.0:
		_cue_left -= delta
		if _cue_left <= 0.0 and _cue != null:
			_cue.visible = false
	if _toast_left <= 0.0:
		return
	_toast_left -= delta
	if _toast_left <= 0.0:
		_toast.visible = false
