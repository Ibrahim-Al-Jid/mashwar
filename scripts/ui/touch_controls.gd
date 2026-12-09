class_name TouchControls
extends CanvasLayer
## On-screen controls for a phone: steer left and right on the left thumb, throttle, brake
## and the action button on the right. Each button is a plain Control, so it takes touches
## the same way the keyboard takes keys, and both feed the same vehicle input fields.

const BUTTON_SIZE := Vector2(112, 112)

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
	_add_button("SteerLeft", "<", Vector2(28, 0), Vector2(0, -150), Color(0.24, 0.26, 0.30), _on_left)
	_add_button("SteerRight", ">", Vector2(28, 0), Vector2(0, -270), Color(0.24, 0.26, 0.30), _on_right)
	_add_button("Accelerate", Locale.shared().t("touch.go"), Vector2(-260, 0), Vector2(0, -150), Color(0.20, 0.62, 0.32), _on_accelerate)
	_add_button("Brake", Locale.shared().t("touch.stop"), Vector2(-260, 0), Vector2(0, -270), Color(0.72, 0.30, 0.24), _on_brake)
	_add_button("Action", Locale.shared().t("touch.act"), Vector2(-150, 0), Vector2(0, -270), Color(0.80, 0.62, 0.16), _on_interact)
	get_viewport().size_changed.connect(_place_all)


func _add_button(node_name: String, label_text: String, from_left: Vector2, from_bottom: Vector2, colour: Color, on_press: Callable) -> void:
	var button := Button.new()
	button.set_meta("from_left", from_left)
	button.set_meta("from_bottom", from_bottom)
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
	var style := StyleBoxFlat.new()
	style.bg_color = Color(colour.r, colour.g, colour.b, 0.72)
	style.set_corner_radius_all(18)
	button.add_theme_stylebox_override("normal", style)
	var pressed_style := style.duplicate() as StyleBoxFlat
	pressed_style.bg_color = Color(colour.r, colour.g, colour.b, 1.0)
	button.add_theme_stylebox_override("pressed", pressed_style)
	button.add_theme_font_size_override("font_size", 28)
	button.button_down.connect(on_press.bind(true))
	button.button_up.connect(on_press.bind(false))
	_root.add_child(button)
	_place(button)


func _place_all() -> void:
	if _root == null:
		return
	for child in _root.get_children():
		_place(child as Button)


## Buttons sit a fixed distance from a screen corner, so they stay put whatever the
## phone's aspect ratio is.
func _place(button: Button) -> void:
	var screen := get_viewport().get_visible_rect().size
	var from_left: Vector2 = button.get_meta("from_left")
	var from_bottom: Vector2 = button.get_meta("from_bottom")
	var x := from_left.x if from_left.x > 0.0 else screen.x + from_left.x
	button.position = Vector2(x, screen.y + from_bottom.y)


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
