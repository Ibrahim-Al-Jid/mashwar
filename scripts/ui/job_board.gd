class_name JobBoard
extends CanvasLayer
## The order as the player reads it before taking it: what is being carried, from where to where,
## how far, what it pays, and how long there is. The offer itself lives in JobSystem; this screen
## only draws it, which is why it takes a plain dictionary and can be tested without a world.

signal accepted
signal declined
signal closed
## The player asked how the metro compares on this order. The board does not price anything: the
## caller builds the comparison from the same fare module the job is paid on.
signal route_requested

const ROW_ORDER := ["cargo", "customer", "pickup", "drop", "distance", "fee", "time", "cargo_hold", "note", "flavour"]

var _rows: Dictionary = {}
var _facts: Dictionary = {}


## `facts` carries what the screen draws, and every key is optional except the cargo name:
##   cargo_name, pickup, pickup_district, drop, drop_district, distance_km, fee_egp, minutes,
##   slots, fragile, metro_leg, window
static func open(parent: Node, facts: Dictionary) -> JobBoard:
	var node := JobBoard.new()
	node.name = "JobBoard"
	node._facts = facts.duplicate(true)
	parent.add_child(node)
	return node


## What JobSystem already knows, turned into what this screen draws. The two labels come from the
## caller because a shop's name belongs to the world, not to the job.
static func facts_for(job: Job, pickup_label: String, drop_label: String) -> Dictionary:
	if job == null:
		return {}
	var cargo: Dictionary = job.cargo
	var minutes := float(job.time_limit_s) / 60.0
	return {
		"cargo_name": job.cargo_name(),
		"customer": job.customer,
		"flavour": job.flavour(),
		"pickup": pickup_label,
		"drop": drop_label,
		"distance_km": float(job.distance_m) / 1000.0,
		"fee_egp": float(job.base_fee),
		"minutes": minutes,
		"slots": int(cargo.get("slots", 1)),
		"fragile": job.is_fragile(),
		"metro_leg": job.metro_leg,
	}


func _ready() -> void:
	layer = 12
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.05, 0.06, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Locale.shared().themed(centre)
	add_child(centre)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(560, 0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.10, 0.11, 0.13, 1.0)
	panel_style.set_corner_radius_all(14)
	panel_style.border_color = Color(0.26, 0.27, 0.30)
	panel_style.set_border_width_all(2)
	panel.add_theme_stylebox_override("panel", panel_style)
	var padding := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		padding.add_theme_constant_override("margin_" + side, 24)
	panel.add_child(padding)
	centre.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	padding.add_child(box)

	var title := Label.new()
	title.text = _row_value("cargo")
	title.add_theme_font_size_override("font_size", 30)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	for key in ROW_ORDER:
		var label := Label.new()
		label.text = _row_name(key)
		label.add_theme_font_size_override("font_size", 18)
		label.add_theme_color_override("font_color", Color(0.66, 0.68, 0.72))
		grid.add_child(label)
		var value := Label.new()
		value.text = _row_value(key)
		value.add_theme_font_size_override("font_size", 20)
		grid.add_child(value)
		_rows[key] = value

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 14)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(buttons)

	var take := Button.new()
	take.text = Locale.shared().t("board.take")
	take.custom_minimum_size = Vector2(180, 48)
	take.add_theme_font_size_override("font_size", 24)
	take.pressed.connect(_on_accept)
	buttons.add_child(take)

	# The comparison is offered on every order rather than only on a two-leg one: "should I put
	# this on the metro" is a question a driver asks himself on any run across the city, and the
	# page that answers it is priced by the fare module the payout uses.
	var route := Button.new()
	route.text = Locale.shared().t("board.route")
	route.custom_minimum_size = Vector2(180, 48)
	route.add_theme_font_size_override("font_size", 22)
	route.pressed.connect(func() -> void: route_requested.emit())
	buttons.add_child(route)

	var leave := Button.new()
	leave.text = Locale.shared().t("board.leave")
	leave.custom_minimum_size = Vector2(180, 48)
	leave.add_theme_font_size_override("font_size", 24)
	leave.pressed.connect(_on_decline)
	buttons.add_child(leave)
	_rows["take"] = take

	# Nothing on the board is a fact the player has to be told twice: with no order there is
	# nothing to accept, so the button is not offered.
	if _facts.is_empty():
		take.disabled = true
	# Every row of the card is read from the side the language reads from, values included: a
	# Latin street name in an Arabic row belongs on the right with the rest of the row.
	Locale.shared().mirror(self)
	take.grab_focus()


func _row_name(key: String) -> String:
	return Locale.shared().t("board.row." + key)


func _row_value(key: String) -> String:
	match key:
		"cargo":
			var name := String(_facts.get("cargo_name", ""))
			return name if not name.is_empty() else Locale.shared().t("board.empty")
		"customer":
			var who := String(_facts.get("customer", ""))
			return who if not who.is_empty() else Locale.shared().t("board.unknown")
		"flavour":
			var line := String(_facts.get("flavour", ""))
			return line if not line.is_empty() else Locale.shared().t("board.note.none")
		"pickup":
			var shop := String(_facts.get("pickup", ""))
			var district := String(_facts.get("pickup_district", ""))
			if shop.is_empty():
				return district if not district.is_empty() else Locale.shared().t("board.unknown")
			return "%s%s%s" % [shop, Locale.shared().t("board.list_sep"), district] if not district.is_empty() else shop
		"drop":
			var place := String(_facts.get("drop", ""))
			var district := String(_facts.get("drop_district", ""))
			if place.is_empty():
				return district if not district.is_empty() else Locale.shared().t("board.unknown")
			return "%s%s%s" % [place, Locale.shared().t("board.list_sep"), district] if not district.is_empty() else place
		"distance":
			return Locale.shared().tf("board.value.distance", [float(_facts.get("distance_km", 0.0))])
		"fee":
			return Locale.shared().tf("board.value.fee", [int(round(float(_facts.get("fee_egp", 0.0))))])
		"time":
			var minutes := float(_facts.get("minutes", 0.0))
			if minutes <= 0.0:
				return Locale.shared().t("board.unknown")
			return Locale.shared().tf("board.value.minutes", [int(round(minutes))])
		"cargo_hold":
			var slots := int(_facts.get("slots", 0))
			var text := ""
			if slots == 1:
				text = Locale.shared().t("board.value.slot_one").replace("%d", str(slots))
			elif slots == 2:
				text = Locale.shared().t("board.value.slot_two").replace("%d", str(slots))
			else:
				text = Locale.shared().tf("board.value.slot_many", [slots])
			if bool(_facts.get("fragile", false)):
				text += Locale.shared().t("board.value.fragile")
			return text
		"note":
			var parts: Array[String] = []
			if bool(_facts.get("metro_leg", false)):
				parts.append(Locale.shared().t("board.note.metro"))
			var window := String(_facts.get("window", ""))
			if not window.is_empty():
				parts.append(window)
			return Locale.shared().t("board.list_sep").join(parts) if not parts.is_empty() else Locale.shared().t("board.note.none")
		_:
			return ""


func _on_accept() -> void:
	accepted.emit()
	close()


func _on_decline() -> void:
	declined.emit()
	close()


## The text of one row as it reads on screen, for a test.
func row_text(key: String) -> String:
	var node: Variant = _rows.get(key, null)
	if node is Label:
		return (node as Label).text
	if node is Button:
		return (node as Button).text
	return ""


func close() -> void:
	if visible:
		visible = false
	closed.emit()
	queue_free()
