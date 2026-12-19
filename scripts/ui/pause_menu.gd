class_name PauseMenu
extends CanvasLayer
## Escape stops the game. This layer keeps running while the tree is paused.

signal resumed
signal save_and_quit
signal settings_opened
## The licences: the page the repository promises every player can read from inside the game.
signal credits_opened
## The two screens that used to exist without a way in. The pause menu is the door: it is the one
## screen the player can always reach, so anything that is not the game itself hangs off it.
signal board_opened
signal map_opened

var _radio_button: Button = null
var _opened_frame := -1
var _first_button: Button = null


## The radio lives with the pause menu, which is on the tree all day: one node, one voice, and
## the tuning button is the only UI it needs.
var radio: Radio = null


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.05, 0.06, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Locale.shared().themed(centre)
	add_child(centre)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(440, 0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.10, 0.11, 0.13, 1.0)
	panel_style.set_corner_radius_all(14)
	panel_style.border_color = Color(0.26, 0.27, 0.30)
	panel_style.set_border_width_all(2)
	panel.add_theme_stylebox_override("panel", panel_style)
	var padding := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		padding.add_theme_constant_override("margin_" + side, 26)
	panel.add_child(padding)
	centre.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	padding.add_child(box)

	var title := Label.new()
	title.text = Locale.shared().t("pause.title")
	title.add_theme_font_size_override("font_size", 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var resume := _button(Locale.shared().t("pause.resume"))
	resume.pressed.connect(_on_resume)
	box.add_child(resume)
	_first_button = resume

	var board := _button(Locale.shared().t("pause.board"))
	board.pressed.connect(_on_board)
	box.add_child(board)

	var map := _button(Locale.shared().t("pause.map"))
	map.pressed.connect(_on_map)
	box.add_child(map)

	var settings := _button(Locale.shared().t("pause.settings"))
	settings.pressed.connect(_on_settings)
	box.add_child(settings)

	var credits := _button(Locale.shared().t("pause.credits"))
	credits.pressed.connect(_on_credits)
	box.add_child(credits)

	radio = Radio.new()
	radio.name = "Radio"
	add_child(radio)
	radio.load_stations()
	var store := Settings.new()
	store.read()
	radio.adopt(store)
	_radio_button = _button(radio.label_text())
	_radio_button.tooltip_text = "Off, then the stations, then off again"
	_radio_button.pressed.connect(_on_radio)
	box.add_child(_radio_button)

	var quit := _button(Locale.shared().t("pause.quit"))
	quit.pressed.connect(_on_save_and_quit)
	box.add_child(quit)

	var note := Label.new()
	note.text = Locale.shared().t("pause.note")
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_color_override("font_color", Color(0.75, 0.73, 0.68))
	box.add_child(note)


## One button, three states: off, the first station, the second station, then off again.
func _on_radio() -> void:
	if radio == null:
		return
	radio.cycle()
	_sound("toggle")
	if _radio_button != null:
		_radio_button.text = radio.label_text()


func _button(label_text: String) -> Button:
	var button := Button.new()
	button.text = label_text
	button.custom_minimum_size = Vector2(0, 58)
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", 24)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.17, 0.19, 0.22, 1.0)
	normal.set_corner_radius_all(10)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.23, 0.25, 0.29, 1.0)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.30, 0.33, 0.38, 1.0)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", hover)
	return button


## B, Escape and the phone's back close the menu the same way the Resume button does: the tree is
## paused while this is up, so the menu has to listen for itself rather than leave it to the game.
func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	# The press that opened the menu is the same press this would close it with, so a press in the
	# frame the menu appeared is not a press at the menu.
	if Engine.get_process_frames() <= _opened_frame:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	visible = true
	_opened_frame = Engine.get_process_frames()
	get_tree().paused = true
	_sound("menu_open")
	# A gamepad and a keyboard reach this menu by focus alone, so the ring has to start
	# somewhere or the first press of up or down does nothing.
	if _first_button != null:
		_first_button.grab_focus()


func close() -> void:
	visible = false
	get_tree().paused = false
	_sound("menu_close")


func _on_resume() -> void:
	close()
	resumed.emit()


func _on_save_and_quit() -> void:
	get_tree().paused = false
	save_and_quit.emit()


## The settings are a page of their own: this menu steps out of the way and the game stays paused
## until the page is closed, which is what the caller reopens this menu on.
func _on_settings() -> void:
	visible = false
	settings_opened.emit()


## The board and the map are pages too: this menu steps aside and the game stays paused, so the
## clock cannot run on while the player is reading a map.
func _on_board() -> void:
	visible = false
	board_opened.emit()


func _on_map() -> void:
	visible = false
	map_opened.emit()


func _on_credits() -> void:
	visible = false
	credits_opened.emit()


func _sound(event: String) -> void:
	var audio := UiAudio.shared()
	if audio != null:
		audio.play(event)
