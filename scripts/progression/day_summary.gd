class_name DaySummary
extends Control
## The end of day screen: the shift's own numbers, on a scene of its own so it can be dropped
## into the running game when the wiring is approved.
##
## It holds no arithmetic of its own. Everything it shows comes from Shift.summary(), so the
## screen cannot disagree with the ledger, and the ledger is tested against the change in the
## wallet. What this file adds is the reading: which lines a player sees, in what order, and in
## what words.
##
## Money is shown to two decimals because the ledger carries two and a screen that rounded each
## line would show three numbers that do not add up. Phase 8 owns the wording and the Arabic.

signal closed

const SCENE_PATH := "res://scripts/progression/day_summary.tscn"
const ROW_ORDER := ["deliveries", "distance", "earned", "spent", "kept", "reputation", "next"]


## Put the summary on screen under `parent` and hand back the node.
static func open(parent: Node, summary: Dictionary, progress: Dictionary = {}) -> DaySummary:
	var packed: PackedScene = load(SCENE_PATH)
	if packed == null:
		push_error("DaySummary: cannot load %s" % SCENE_PATH)
		return null
	var node: DaySummary = packed.instantiate()
	parent.add_child(node)
	node.show_summary(summary, progress)
	return node


var _panel: PanelContainer
var _title: Label
var _subtitle: Label
var _grid: GridContainer
var _rows: Dictionary = {}
var _button: Button
var _built := false


func _ready() -> void:
	_build()


func _build() -> void:
	if _built:
		return
	_built = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Locale.shared().themed(centre)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(560, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.10, 0.11, 0.12, 0.97)
	style.border_color = Color(0.85, 0.65, 0.25)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(22)
	_panel.add_theme_stylebox_override("panel", style)
	centre.add_child(_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_panel.add_child(column)

	_title = Label.new()
	_title.text = Locale.shared().t("summary.title")
	_title.add_theme_font_size_override("font_size", 26)
	column.add_child(_title)

	_subtitle = Label.new()
	_subtitle.text = ""
	_subtitle.add_theme_font_size_override("font_size", 17)
	_subtitle.add_theme_color_override("font_color", Color(0.78, 0.78, 0.78))
	column.add_child(_subtitle)

	var rule := HSeparator.new()
	column.add_child(rule)

	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 26)
	_grid.add_theme_constant_override("v_separation", 6)
	column.add_child(_grid)

	for key in ROW_ORDER:
		var name_label := Label.new()
		name_label.text = _row_name(String(key))
		name_label.add_theme_color_override("font_color", Color(0.72, 0.74, 0.76))
		_grid.add_child(name_label)
		var value_label := Label.new()
		value_label.text = ""
		value_label.add_theme_font_size_override("font_size", 17)
		_grid.add_child(value_label)
		_rows[String(key)] = value_label

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	column.add_child(spacer)

	_button = Button.new()
	_button.text = Locale.shared().t("summary.continue")
	_button.custom_minimum_size = Vector2(0, 46)
	_button.add_theme_stylebox_override("normal", _button_style(Color(0.20, 0.21, 0.23)))
	_button.add_theme_stylebox_override("hover", _button_style(Color(0.27, 0.28, 0.30)))
	_button.add_theme_stylebox_override("pressed", _button_style(Color(0.16, 0.17, 0.18)))
	_button.add_theme_stylebox_override("focus", _button_style(Color(0.24, 0.25, 0.27)))
	_button.pressed.connect(close)
	column.add_child(_button)


func _button_style(colour: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = colour
	style.border_color = Color(0.85, 0.65, 0.25)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	return style


func _row_name(key: String) -> String:
	return Locale.shared().t("summary.row." + key)


## Fill the screen from a Shift.summary() and show it. `progress` is Reputation.progress(), for
## the line that says what the day's reputation bought.
func show_summary(summary: Dictionary, progress: Dictionary = {}) -> void:
	if not _built:
		_build()
	# The clock counts days from zero and a player counts shifts from one, so the screen says
	# one where the save says zero.
	var day := int(summary.get("day", 0)) + 1
	# A shift ends when the clock's day rolls, which is midnight, so the header has to say how
	# long the day was: "07:00 to 07:00" on its own reads as a bug, and the first shift of a new
	# game (07:00 to 00:00) is 17 game hours, not 24.
	_subtitle.text = Locale.shared().tf("summary.header", [
		day, String(summary.get("started_at", "")), String(summary.get("ended_at", "")),
		_hours_text(float(summary.get("game_hours", 0.0))),
	])
	_set_row("deliveries", "%d" % int(summary.get("deliveries", 0)))
	_set_row("distance", Locale.shared().tf("summary.km", [float(summary.get("distance_km", 0.0))]))
	_set_row("earned", _money(float(summary.get("earned", 0.0))))
	_set_row("spent", _money(float(summary.get("spent", 0.0))))
	_set_row("kept", _money(float(summary.get("net", 0.0))))
	_set_row("reputation", _reputation_text(summary))
	_set_row("next", _next_text(progress))
	show()


## "17 game hours", "24 game hours", "1 game hour". Whole hours drop the decimal so a full day
## reads as 24 and not 24.0, and the singular is there so a one hour day does not read as a typo.
func _hours_text(hours: float) -> String:
	var number := "%.0f" % hours if is_equal_approx(hours, roundf(hours)) else "%.1f" % hours
	var locale := Locale.shared()
	return locale.tf(locale.count_key("summary.hours.", hours), [number])


func _set_row(key: String, text: String) -> void:
	var label: Label = _rows.get(key, null)
	if label != null:
		label.text = text


## "EGP 930.04", and "EGP -168.72" when the day cost more than it made. The sign sits with the
## number so the line reads as one amount, and two decimals keep the three money lines adding up.
func _money(value: float) -> String:
	var whole := int(floor(absf(value)))
	var cents := int(round((absf(value) - float(whole)) * 100.0))
	if cents >= 100:
		whole += 1
		cents -= 100
	var sign_text := "-" if value < 0.0 else ""
	return Locale.shared().tf("summary.money", [sign_text, whole, cents])


func _reputation_text(summary: Dictionary) -> String:
	var change := int(summary.get("reputation_change", 0))
	var head := "+%d" % change if change > 0 else "%d" % change
	var by_district: Dictionary = summary.get("reputation_by_district", {})
	var parts: Array[String] = []
	for district in by_district.keys():
		var delta := int(by_district[district])
		if delta != 0:
			parts.append("%s %+d" % [Locale.shared().district(String(district)), delta])
	if parts.is_empty():
		return head
	return "%s (%s)" % [head, ", ".join(parts)]


## A missing progress dictionary is not the same as an open city. A caller that forgets the
## argument gets a line that says it does not know, rather than a screen telling the player the
## map is finished.
func _next_text(progress: Dictionary) -> String:
	if progress.is_empty():
		return Locale.shared().t("summary.next.unknown")
	var next := String(progress.get("next", ""))
	if next.is_empty():
		return Locale.shared().t("summary.next.open")
	var remaining := int(progress.get("remaining", 0))
	return Locale.shared().tf("summary.next.remaining", [Locale.shared().district(next), remaining, "" if (remaining == 1 or Locale.shared().language == "ar") else "s"])


## Every row as it reads on screen, top to bottom. What the test checks the screen against.
func lines() -> Array:
	var out: Array = []
	for key in ROW_ORDER:
		var label: Label = _rows.get(String(key), null)
		out.append("%s %s" % [_row_name(String(key)), label.text if label != null else ""])
	return out


## The line under the title: which shift it was, the hours it ran and how long it was.
func header() -> String:
	return _subtitle.text


## Where the panel sits, for the check that it is centred whatever the language's line widths are.
func get_panel_rect() -> Rect2:
	return _panel.get_global_rect()


func row_text(key: String) -> String:
	var label: Label = _rows.get(key, null)
	return label.text if label != null else ""


func close() -> void:
	hide()
	closed.emit()
