class_name MainMenu
extends CanvasLayer
## The title screen: the one place a stranger arrives with nothing explained and has to be able
## to start, change how the game behaves, or leave.
##
## It is a root, not a stack screen. The router's stack sits above it, so opening Settings from
## here and pressing back lands back on the title, and the title itself is never popped: leaving
## it is a choice (New game, Continue, Quit), not a back press.

signal chosen(action: String)

const ACTIONS := ["continue", "new_game", "settings", "credits", "quit"]

var _buttons: Dictionary = {}
var _can_continue := false


## Put the title on screen under `parent`. `can_continue` is false on a fresh install, and then
## the Continue button is not there at all rather than present and dead: a dead button teaches a
## player that the menu lies.
static func open(parent: Node, can_continue: bool) -> MainMenu:
	var node := MainMenu.new()
	node.name = "MainMenu"
	node._can_continue = can_continue
	parent.add_child(node)
	return node


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_focus_first()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.05, 1.0)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Locale.shared().themed(centre)
	add_child(centre)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	box.custom_minimum_size = Vector2(360, 0)
	centre.add_child(box)

	var title := Label.new()
	title.text = Locale.shared().t("menu.title")
	title.add_theme_font_size_override("font_size", 64)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var premise := Label.new()
	premise.text = Locale.shared().t("menu.premise")
	premise.add_theme_font_size_override("font_size", 20)
	premise.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	premise.add_theme_color_override("font_color", Color(0.72, 0.74, 0.78))
	box.add_child(premise)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 26)
	box.add_child(spacer)

	if _can_continue:
		_add_button(box, "continue", Locale.shared().t("menu.continue"))
	_add_button(box, "new_game", Locale.shared().t("menu.new_game"))
	_add_button(box, "settings", Locale.shared().t("menu.settings"))
	_add_button(box, "credits", Locale.shared().t("menu.credits"))
	_add_button(box, "quit", Locale.shared().t("menu.quit"))


func _add_button(box: VBoxContainer, action: String, label: String) -> void:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(0, 52)
	button.add_theme_font_size_override("font_size", 24)
	button.pressed.connect(_on_pressed.bind(action))
	box.add_child(button)
	_buttons[action] = button


func _on_pressed(action: String) -> void:
	chosen.emit(action)


## The actions this menu actually offers on this install, in the order they are drawn.
func actions() -> Array:
	return _buttons.keys()


## The button for an action, for a test to press and for the focus ring to start on.
func button(action: String) -> Button:
	return _buttons.get(action, null)


## Keyboard and gamepad land on the first button that exists, so the whole menu is playable
## without a mouse from the first frame.
func _focus_first() -> void:
	for action in ACTIONS:
		var node: Button = _buttons.get(action, null)
		if node != null:
			node.grab_focus()
			return


func close() -> void:
	queue_free()
