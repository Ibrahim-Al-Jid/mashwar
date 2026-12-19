class_name TouchControls
extends CanvasLayer
## On-screen controls for a phone: steer left and right on the left thumb, throttle, brake
## and the action button on the right. Each button is a plain Control, so it takes touches
## the same way the keyboard takes keys, and both feed the same vehicle input fields.

const BUTTON_SIZE := Vector2(124, 124)
## The gap between two buttons in a cluster and the margin from the screen edge, in pixels. One
## number each, so the pad is evenly spaced on every screen instead of placed by hand per button.
const GAP := 18
const MARGIN := 26
## How far a button shrinks while it is held. The press has to be visible at a glance on a phone
## held in two hands, and a control that only changes shade reads as a flat picture.
const PRESS_SCALE := 0.92
const PRESS_SECONDS := 0.06

var throttle := 0.0
var steer := 0.0
var braking := false
var interact := false

var _accelerate_down := false
var _brake_down := false
var _left_down := false
var _right_down := false
var _interact_down := false
var _press_count := {}
var _root: Control


func _ready() -> void:
	layer = 5
	visible = DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") or OS.has_environment("MASHWAR_FORCE_TOUCH")
	if not visible:
		return
	_root = Control.new()
	_root.name = "Root"
	Locale.shared().themed(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	# Left thumb: the two steering buttons side by side, the way a steering pad is held. Right
	# thumb: the action, the brake and the throttle, left to right, so the throttle is the corner
	# the thumb rests on and the brake is the one it reaches without looking.
	_add_button("SteerLeft", "<", Vector2(0, 0), Vector2(0, 0), Color(0.24, 0.26, 0.30), _on_left)
	_add_button("SteerRight", ">", Vector2(1, 0), Vector2(0, 0), Color(0.24, 0.26, 0.30), _on_right)
	_add_button("Action", Locale.shared().t("touch.act"), Vector2(-3, 0), Vector2(0, 0), Color(0.80, 0.62, 0.16), _on_interact)
	_add_button("Brake", Locale.shared().t("touch.stop"), Vector2(-2, 0), Vector2(0, 0), Color(0.72, 0.30, 0.24), _on_brake)
	_add_button("Accelerate", Locale.shared().t("touch.go"), Vector2(-1, 0), Vector2(0, 0), Color(0.20, 0.62, 0.32), _on_accelerate)
	get_viewport().size_changed.connect(_place_all)
	A11y.shared().changed.connect(_place_all)


func _add_button(node_name: String, label_text: String, from_left: Vector2, from_bottom: Vector2, colour: Color, on_press: Callable) -> void:
	var button := Button.new()
	button.set_meta("from_left", from_left)
	button.set_meta("from_bottom", from_bottom)
	button.set_meta("colour", colour)
	button.name = node_name
	button.text = label_text
	# "<" and ">" are direction marks, not words: in Arabic the text layout mirrors them, which
	# turned steer left into a right-pointing chevron. They are drawn left to right in every
	# language, so the arrow always points the way the button steers.
	if node_name.begins_with("Steer"):
		button.text_direction = Control.TEXT_DIRECTION_LTR
	button.custom_minimum_size = BUTTON_SIZE
	button.size = BUTTON_SIZE
	button.focus_mode = Control.FOCUS_NONE
	button.set_anchors_preset(Control.PRESET_TOP_LEFT)
	# Every state is a style of the same shape with the same margins, so nothing about the button
	# moves when it is pressed: only its colour and its scale change.
	button.add_theme_stylebox_override("normal", _style(colour, 0.74, 0.42))
	button.add_theme_stylebox_override("hover", _style(colour, 0.80, 0.48))
	button.add_theme_stylebox_override("pressed", _style(colour, 0.96, 0.75))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_font_size_override("font_size", 34)
	button.add_theme_color_override("font_color", Color(1, 1, 1, 0.94))
	button.add_theme_color_override("font_pressed_color", Color(1, 1, 1, 1))
	button.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.45))
	button.add_theme_constant_override("outline_size", 4)
	button.button_down.connect(on_press.bind(true))
	button.button_up.connect(on_press.bind(false))
	button.button_down.connect(_press_feel.bind(button, true))
	button.button_up.connect(_press_feel.bind(button, false))
	_root.add_child(button)
	_place(button, get_viewport().get_visible_rect().size)


## One style of the pad's shape: a rounded slab with a lit rim, a darker floor under it and a
## shadow, filled with the button's own colour at the given strength.
func _style(colour: Color, fill: float, rim: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(colour.r, colour.g, colour.b, fill)
	style.set_corner_radius_all(30)
	style.set_border_width_all(2)
	style.border_color = Color(minf(colour.r + 0.28, 1.0), minf(colour.g + 0.28, 1.0),
		minf(colour.b + 0.28, 1.0), rim)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	style.shadow_size = 6
	style.shadow_offset = Vector2(0, 3)
	style.content_margin_left = 6.0
	style.content_margin_right = 6.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	return style


## The press as motion: the button shrinks under the finger and springs back when it is released.
## It scales about its own centre, so the pad's layout never shifts.
func _press_feel(button: Button, down: bool) -> void:
	button.pivot_offset = button.size * 0.5
	var tween := button.create_tween()
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(button, "scale", Vector2.ONE * (PRESS_SCALE if down else 1.0), PRESS_SECONDS)


func _place_all() -> void:
	place_for(get_viewport().get_visible_rect().size)


## Lay the pad out for a given screen, so the layout is one function of one number and a test can
## ask what it does on a phone it cannot open.
func place_for(screen: Vector2) -> void:
	if _root == null:
		return
	for child in _root.get_children():
		_place(child as Button, screen)


## The pad is two clusters on one line at the bottom of the screen: steering under the left
## thumb, the pedals and the action under the right, spaced by one gap and one margin. A cluster
## is placed from the corner it belongs to, so the pad holds its shape on every aspect ratio.
func _place(button: Button, screen: Vector2) -> void:
	var from_left: Vector2 = button.get_meta("from_left")
	var from_bottom: Vector2 = button.get_meta("from_bottom")
	var size := BUTTON_SIZE
	# A short screen gets a smaller pad rather than a pad that covers the road.
	var scale_down: float = clampf((screen.x - 2.0 * MARGIN) / 900.0, 0.72, 1.0)
	size *= scale_down
	button.size = size
	button.custom_minimum_size = size
	var slot := int(from_bottom.y)
	var x: float = MARGIN + float(from_left.x) * (size.x + GAP) if from_left.x >= 0.0 \
		else screen.x - MARGIN - size.x - (float(-from_left.x) - 1.0) * (size.x + GAP)
	# A left-handed player gets the whole pad on the other side: the clusters swap edges and the
	# buttons keep their order, so steering is under the right thumb and the pedals under the left,
	# which is the same pad seen in a mirror rather than a second layout.
	if A11y.shared().left_handed:
		x = screen.x - x - size.x
	var y: float = screen.y - MARGIN - size.y - float(slot) * (size.y + GAP)
	button.position = Vector2(x, y)


## A button can be held by two fingers at once, and letting go with one of them must not
## cancel the other, so each button counts its own presses instead of tracking a bool.
func _held(node_name: String, down: bool) -> bool:
	var count := int(_press_count.get(node_name, 0)) + (1 if down else -1)
	count = maxi(count, 0)
	_press_count[node_name] = count
	return count > 0


func _on_accelerate(down: bool) -> void:
	_accelerate_down = _held("Accelerate", down)
	_refresh()


func _on_brake(down: bool) -> void:
	_brake_down = _held("Brake", down)
	_refresh()


func _on_left(down: bool) -> void:
	_left_down = _held("SteerLeft", down)
	_refresh()


func _on_right(down: bool) -> void:
	_right_down = _held("SteerRight", down)
	_refresh()


func _on_interact(down: bool) -> void:
	_interact_down = _held("Action", down)
	_refresh()


func _refresh() -> void:
	throttle = (1.0 if _accelerate_down else 0.0) - (1.0 if _brake_down else 0.0)
	steer = (1.0 if _right_down else 0.0) - (1.0 if _left_down else 0.0)
	braking = _brake_down
	interact = _interact_down
