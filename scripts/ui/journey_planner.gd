class_name JourneyPlanner
extends Control
## The journey planner: a two-leg job's route as the player needs to read it, on a scene of its
## own so it can be dropped into the running game when the wiring is approved.
##
## It computes nothing. Every number on it comes from MetroFares.compare_two_leg() and the
## journey that comparison was built from, which are priced off the published tariff and timed
## off the line's own timetable figures. The screen decides only what to show, in what order and
## in what words, which is what keeps it from disagreeing with the quote the player is paid on.
##
## The one thing it does beyond printing is compare: it reads the two routes' own rates and says
## which is better and by how much, because that is the decision the screen exists to make.

signal closed

const SCENE_PATH := "res://scripts/ui/journey_planner.tscn"
const ROW_ORDER := [
	"route", "drive_to", "drive_from", "ticket", "ride", "wait", "walk",
	"ridden_time", "driven_time", "ridden_net", "driven_net",
	"ridden_rate", "driven_rate", "verdict",
]


## Put the planner under `parent` and hand back the node.
## `comparison` is MetroFares.compare_two_leg(); `route` is the names for the reading:
## {pickup, drop, line, station_in, station_out, stations, interchanges}.
static func open(parent: Node, comparison: Dictionary, route: Dictionary) -> JourneyPlanner:
	var packed: PackedScene = load(SCENE_PATH)
	if packed == null:
		push_error("JourneyPlanner: cannot load %s" % SCENE_PATH)
		return null
	var node: JourneyPlanner = packed.instantiate()
	parent.add_child(node)
	node.show_plan(comparison, route)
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
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(600, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.10, 0.11, 0.12, 0.97)
	style.border_color = Color(0.85, 0.65, 0.25)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(20)
	_panel.add_theme_stylebox_override("panel", style)
	centre.add_child(_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_panel.add_child(column)

	_title = Label.new()
	_title.text = Locale.shared().t("journey.title")
	_title.add_theme_font_size_override("font_size", 24)
	column.add_child(_title)

	_subtitle = Label.new()
	_subtitle.text = ""
	_subtitle.add_theme_font_size_override("font_size", 14)
	_subtitle.add_theme_color_override("font_color", Color(0.78, 0.78, 0.78))
	column.add_child(_subtitle)

	var rule := HSeparator.new()
	column.add_child(rule)

	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 26)
	_grid.add_theme_constant_override("v_separation", 4)
	column.add_child(_grid)

	for key in ROW_ORDER:
		var name_label := Label.new()
		name_label.text = _row_name(String(key))
		name_label.add_theme_color_override("font_color", Color(0.72, 0.74, 0.76))
		_grid.add_child(name_label)
		var value_label := Label.new()
		value_label.text = ""
		value_label.add_theme_font_size_override("font_size", 16)
		_grid.add_child(value_label)
		_rows[String(key)] = value_label

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 6)
	column.add_child(spacer)

	_button = Button.new()
	_button.text = Locale.shared().t("journey.close")
	_button.custom_minimum_size = Vector2(0, 44)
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
	return Locale.shared().t("journey.row." + key)


## Fill the screen from the comparison and the route names, and show it.
func show_plan(comparison: Dictionary, route: Dictionary) -> void:
	if not _built:
		_build()
	var metro: Dictionary = comparison.get("metro", {})
	var drive: Dictionary = comparison.get("drive", {})
	var stations := int(route.get("stations", comparison.get("stations", 0)))
	var changes := int(route.get("interchanges", comparison.get("interchanges", 0)))
	var locale := Locale.shared()
	# The route hands over the line's own name ("Line 3"), so the number in it is what the line
	# table is keyed on.
	var line_text := String(route.get("line", ""))
	if line_text.begins_with("Line "):
		line_text = locale.station_line(line_text.trim_prefix("Line "))
	_subtitle.text = locale.tf("journey.subtitle", [
		locale.station(String(route.get("station_in", ""))), locale.station(String(route.get("station_out", ""))),
		line_text])
	# The ticket is priced on the stations travelled, so this row names the quantity it counts: the
	# metro map counts the stations touched, which is one more for a journey of any length.
	_set_row("route", locale.tf("journey.route", [
		locale.tf(locale.count_key("journey.stations.", float(stations)), [stations]),
		locale.t("journey.no_change") if changes <= 0 else locale.tf(locale.count_key("journey.changes.", float(changes)), [changes])]))
	# The two legs that get the load to the platform and away from it. They are the ones the
	# player actually drives, so a route without them is half a route.
	_set_row("drive_to", locale.tf("journey.value.metres", [int(round(float(comparison.get("drive_to_station_m", 0.0))))]))
	_set_row("drive_from", locale.tf("journey.value.metres", [int(round(float(comparison.get("drive_from_station_m", 0.0))))]))
	_set_row("ticket", _money(float(comparison.get("fare", 0.0))))
	_set_row("ride", locale.tf("journey.value.game_min", [float(comparison.get("ride_game_min", 0.0))]))
	_set_row("wait", locale.tf("journey.value.game_min", [float(comparison.get("wait_game_min", 0.0))]))
	_set_row("walk", locale.tf("journey.value.game_min", [float(comparison.get("walk_game_min", 0.0))]))
	_set_row("ridden_time", locale.tf("journey.value.seconds", [int(round(float(metro.get("elapsed_s", 0.0))))]))
	_set_row("driven_time", locale.tf("journey.value.seconds", [int(round(float(drive.get("elapsed_s", 0.0))))]))
	_set_row("ridden_net", _money(float(metro.get("net", 0.0))))
	_set_row("driven_net", _money(float(drive.get("net", 0.0))))
	_set_row("ridden_rate", _rate(float(metro.get("net_per_hour", 0.0))))
	_set_row("driven_rate", _rate(float(drive.get("net_per_hour", 0.0))))
	_set_row("verdict", _verdict(metro, drive))
	Locale.shared().mirror(self)
	show()


## Which route is worth taking, in the comparison's own rates. It reads the two numbers and says
## which is bigger; it does not price anything.
func _verdict(metro: Dictionary, drive: Dictionary) -> String:
	var by_metro := float(metro.get("net_per_hour", 0.0))
	var by_road := float(drive.get("net_per_hour", 0.0))
	var gap := absf(by_metro - by_road)
	var locale := Locale.shared()
	if gap < 1.0:
		return locale.t("journey.verdict.same")
	if by_metro > by_road:
		return locale.tf("journey.verdict.metro", [_rate(gap)])
	return locale.tf("journey.verdict.driving", [_rate(gap)])


func _set_row(key: String, text: String) -> void:
	var label: Label = _rows.get(key, null)
	if label != null:
		label.text = text


## "EGP 12.00", and "EGP -168.72" when a route costs more than it pays, in the language in force.
func _money(value: float) -> String:
	var whole := int(floor(absf(value)))
	var cents := int(round((absf(value) - float(whole)) * 100.0))
	if cents >= 100:
		whole += 1
		cents -= 100
	return Locale.shared().money("-" if value < 0.0 else "", whole, cents)


## "933 an hour", which is the unit the earnings band is set in.
func _rate(value: float) -> String:
	var sign_text := "-" if value < 0.0 else ""
	return Locale.shared().tf("journey.value.rate", ["%s%d" % [sign_text, int(round(absf(value)))]] )


## Every row as it reads on screen, top to bottom.
func lines() -> Array:
	var out: Array = []
	for key in ROW_ORDER:
		var label: Label = _rows.get(String(key), null)
		out.append("%s %s" % [_row_name(String(key)), label.text if label != null else ""])
	return out


## The line under the title: the two stations and the line between them.
func header() -> String:
	return _subtitle.text


func row_text(key: String) -> String:
	var label: Label = _rows.get(key, null)
	return label.text if label != null else ""


func close() -> void:
	hide()
	closed.emit()
