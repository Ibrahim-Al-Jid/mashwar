class_name Garage
extends CanvasLayer
## Between jobs, pick what you drive. The list is built from data/vehicle_specs.json, so a
## new vehicle appears here without touching this file.

signal chosen(vehicle_id: String)
signal closed

var _panel: PanelContainer
var _rows: VBoxContainer
var _current_id := "tuk_tuk"


func _ready() -> void:
	layer = 12
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.05, 0.06, 0.66)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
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
	title.text = "Garage"
	title.add_theme_font_size_override("font_size", 30)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 10)
	box.add_child(_rows)

	var note := Label.new()
	note.text = "Switching is free until the economy arrives in phase 5."
	note.add_theme_color_override("font_color", Color(0.70, 0.69, 0.65))
	note.add_theme_font_size_override("font_size", 15)
	box.add_child(note)

	var close := Button.new()
	close.text = "Back to the street"
	close.custom_minimum_size = Vector2(0, 48)
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(close_garage)
	box.add_child(close)


func open(current_id: String) -> void:
	_current_id = current_id
	for child in _rows.get_children():
		child.queue_free()
	for id in ["motorcycle", "tuk_tuk", "microbus"]:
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
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var slots := int(spec.get("cargo_slots", 1))
	var price := int(spec.get("price", 0))
	button.text = "%s%s    %d km/h    %d %s    body %d    %s" % [
		String(spec.get("name", id)),
		"   (driving)" if id == _current_id else "",
		int(spec.get("top_speed_kmh", 0)),
		slots,
		"slot" if slots == 1 else "slots",
		int(spec.get("body_strength", 0)),
		"included" if price == 0 else "EGP %d" % price,
	]
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.17, 0.19, 0.22, 1.0)
	normal.set_corner_radius_all(10)
	if id == _current_id:
		normal.bg_color = Color(0.20, 0.28, 0.22, 1.0)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = normal.bg_color.lightened(0.12)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.pressed.connect(func() -> void:
		chosen.emit(id)
		close_garage()
	)
	return button
