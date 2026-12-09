class_name Garage
extends CanvasLayer
## Between jobs, pick what you drive. The list is built from data/vehicle_specs.json, so a
## new vehicle appears here without touching this file.

signal chosen(vehicle_id: String)
signal closed

var _panel: PanelContainer
var _rows: VBoxContainer
var _note: Label
var _current_id := "tuk_tuk"
## The wallet and the yard, when the world hands them over. Without them this is the phase 2
## picker it used to be, where every vehicle is free to sit in; with them, a vehicle that is not
## in the yard has to be bought first.
var state: GameState = null
var shift: Shift = null
var _status := ""


func _ready() -> void:
	layer = 12
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.05, 0.06, 0.66)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var centre := CenterContainer.new()
	Locale.shared().themed(centre)
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)

	_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.10, 0.11, 0.13, 1.0)
	style.set_corner_radius_all(14)
	style.border_color = Color(0.26, 0.27, 0.30)
	style.set_border_width_all(2)
	_panel.add_theme_stylebox_override("panel", style)
	centre.add_child(_panel)

	var padding := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		padding.add_theme_constant_override("margin_" + side, 24)
	_panel.add_child(padding)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	padding.add_child(box)

	var title := Label.new()
	title.text = Locale.shared().t("yard.title")
	title.add_theme_font_size_override("font_size", 30)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 10)
	box.add_child(_rows)

	_note = Label.new()
	_note.text = Locale.shared().t("yard.note")
	_note.add_theme_color_override("font_color", Color(0.70, 0.69, 0.65))
	_note.add_theme_font_size_override("font_size", 15)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size = Vector2(520, 0)
	box.add_child(_note)

	var close := Button.new()
	close.text = Locale.shared().t("yard.back")
	close.custom_minimum_size = Vector2(0, 48)
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(close_garage)
	box.add_child(close)


## Open the garage with the wallet behind it: a vehicle that is not in the yard is sold here, and
## one that is gets driven. The world calls this; without it the picker stays free.
func open_for(game_state: GameState, day_shift: Shift = null) -> void:
	state = game_state
	shift = day_shift
	open(game_state.vehicle_id if game_state != null else _current_id)


func status_text() -> String:
	return _status


func open(current_id: String) -> void:
	_current_id = current_id
	_status = ""
	for child in _rows.get_children():
		child.queue_free()
	_note.text = Locale.shared().t("yard.note")
	_note.add_theme_color_override("font_color", Color(0.70, 0.69, 0.65))
	for id in VehicleSpec.ids():
		var spec := VehicleSpec.load_one(id)
		if spec.is_empty():
			continue
		_rows.add_child(_row(id, spec))
	visible = true


func close_garage() -> void:
	visible = false
	closed.emit()


func _row(id: String, spec: Dictionary) -> Control:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(520, 64)
	button.alignment = HORIZONTAL_ALIGNMENT_RIGHT if Locale.shared().is_rtl() else HORIZONTAL_ALIGNMENT_LEFT
	var slots := int(spec.get("cargo_slots", 1))
	var price := int(spec.get("price", 0))
	var owned := state == null or state.owned.has(id)
	var locale := Locale.shared()
	button.text = locale.tf("yard.row", [
		locale.named("vehicle", id, String(spec.get("name", id))),
		locale.t("yard.driving") if id == _current_id else (locale.t("yard.yours_tag") if state != null and owned else ""),
		int(spec.get("top_speed_kmh", 0)),
		locale.slots(slots),
		int(spec.get("body_strength", 0)),
		locale.t("yard.included") if price == 0 else (locale.t("yard.yours") if owned and state != null else locale.tf("yard.price", [price])),
	])
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.17, 0.19, 0.22, 1.0)
	normal.set_corner_radius_all(10)
	# The row's words keep clear of its own edge, as the other screens' rows do.
	normal.content_margin_left = 14
	normal.content_margin_right = 14
	if id == _current_id:
		normal.bg_color = Color(0.20, 0.28, 0.22, 1.0)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = normal.bg_color.lightened(0.12)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.pressed.connect(func() -> void: _press(id))
	return button


## One row's press, for the world and for tests: the same path the button takes.
func press(id: String) -> void:
	_press(id)


## A press either drives a vehicle from the yard or buys one. A purchase that cannot be paid for
## changes nothing and says what is missing, in the line under the list.
func _press(id: String) -> void:
	if state == null or state.owned.has(id):
		chosen.emit(id)
		close_garage()
		return
	var result := VehicleShop.buy(state, id, shift)
	if bool(result.get("ok", false)):
		var sentence := Locale.shared().tf("yard.bought", [float(result.get("charged", 0.0))])
		open(state.vehicle_id)
		# After the reopen, so the list redraws and the line still says what just happened.
		_status = sentence
		_note.text = sentence
		_note.add_theme_color_override("font_color", Color(0.55, 0.85, 0.60))
		return
	_status = String(result.get("reason", ""))
	_note.text = _status
	_note.add_theme_color_override("font_color", Color(0.95, 0.55, 0.45))
