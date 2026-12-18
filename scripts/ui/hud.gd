class_name Hud
extends CanvasLayer
## The overlay: district, speed, money and deliveries on one line, the job line under it,
## the controls hint along the bottom, and a short toast when a delivery pays out.
##
## Every line spans the screen instead of starting at the left edge, so a right-to-left language is
## the same line read from the other end rather than a second layout to keep in step with this one.

const MARGIN := 24.0
const LINE_HEIGHT := 34.0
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

var _info: Label
var _job: Label
var _status: Label
var _hint: Label
var _toast: Label
var _minimap: Minimap
## The metro strip along the bottom of the screen: the line the player is nearest to, where he is
## on it and which way he is going. It hides itself when no line is near.
var _line_strip: LineStrip
var _map_button: Button
var _toast_left := 0.0
## The last money and job the overlay drew, so a payout and a new offer can be heard the moment
## they happen rather than every time the line is refreshed.
var _money := -1
var _job_text := ""
## The last line drawn, kept so a change of language redraws it in the new words instead of
## leaving one English line under three Arabic ones.
var _info_values: Array = []
## Whether the hint is still the game's own line, which is the only case a language change
## rewrites it: a hint a caller set is the caller's to change.
var _hint_is_default := true


## The language is followed from the moment the overlay exists rather than from _ready, so an
## overlay built before it enters the tree still re-letters its button and its hint.
func _init() -> void:
	Locale.shared().changed.connect(_on_language_changed)


func _ready() -> void:
	layer = 3
	_info = _label(18, 24, Color(1, 1, 1))
	_job = _label(56, 22, Color(0.96, 0.94, 0.88))
	_status = _label(86, 19, Color(0.80, 0.79, 0.74))
	_hint = _label(684, 18, Color(0.85, 0.83, 0.78))
	_toast = _label(140, 28, Color(0.98, 0.86, 0.45))
	_toast.visible = false
	apply_language()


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
	for child in get_children():
		if child is Label:
			(child as Label).horizontal_alignment = align
	if _map_button != null:
		_map_button.text = Locale.shared().t("hud.map")
	if _hint != null and _hint_is_default:
		_hint.text = Locale.shared().t("hud.hint.drive")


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
	_money = money


func _draw_info() -> void:
	if _info_values.is_empty() or _info == null:
		return
	var locale := Locale.shared()
	var deliveries := int(_info_values[3])
	_info.text = locale.tf("hud.info", [
		String(_info_values[0]), int(_info_values[1]), _thousands(int(_info_values[2])), deliveries,
		locale.t("hud.delivery_one" if deliveries == 1 else "hud.delivery_many")])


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


func set_job(text: String) -> void:
	if text != "" and text != _job_text:
		_sound("job_offer")
	_job_text = text
	_job.text = text


func set_hint(text: String, y: float) -> void:
	_hint_is_default = text == Locale.shared().t("hud.hint.drive")
	_hint.text = text
	_hint.offset_top = y
	_hint.offset_bottom = y + LINE_HEIGHT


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
	if _toast_left <= 0.0:
		return
	_toast_left -= delta
	if _toast_left <= 0.0:
		_toast.visible = false
