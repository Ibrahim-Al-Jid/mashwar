class_name StatsScreen
extends Control
## The lifetime stats screen: the whole game so far, on a scene of its own so it can be dropped
## into the running game when the wiring is approved.
##
## It holds no arithmetic of its own beyond dividing two totals for a rate. Every figure comes
## from a ledger that already exists: the delivery count from GameState, which is the number the
## HUD shows and which main.gd increments on every delivery, the money and the outcomes from
## Lifetime, which is the sum of the finished days, and the reputation from Reputation. Nothing
## here re-derives money from the rates, so the screen cannot disagree with the day summaries the
## player already saw.
##
## Money is shown to two decimals for the same reason the summary does: a screen that rounded
## each line would show numbers that do not add up.

signal closed

const SCENE_PATH := "res://scripts/progression/stats_screen.tscn"
const ROW_ORDER := [
	"days", "deliveries", "distance", "earned", "spent", "kept",
	"fuel", "damage", "tickets", "repairs", "purchases", "rent",
	"expired", "crashes", "reputation", "best_day", "per_day",
]


## Put the screen under `parent` and hand back the node.
static func open(parent: Node, lifetime: Lifetime, reputation: Reputation, state: GameState) -> StatsScreen:
	var packed: PackedScene = load(SCENE_PATH)
	if packed == null:
		push_error("StatsScreen: cannot load %s" % SCENE_PATH)
		return null
	var node: StatsScreen = packed.instantiate()
	parent.add_child(node)
	node.show_stats(lifetime, reputation, state)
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
	_title.text = "So far"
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
	_button.text = "Back"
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
	match key:
		"days": return "Days worked"
		"deliveries": return "Deliveries"
		"distance": return "Distance"
		"earned": return "Earned"
		"spent": return "Spent"
		"kept": return "Kept"
		"fuel": return "Fuel"
		"damage": return "Damage"
		"tickets": return "Metro tickets"
		"repairs": return "Repairs"
		"purchases": return "Upgrades"
		"rent": return "Garage rent"
		"expired": return "Jobs abandoned"
		"crashes": return "Crashes"
		"reputation": return "Reputation"
		"best_day": return "Best day"
		"per_day": return "Kept a day"
		_: return key.capitalize()


## Fill the screen from the ledgers and show it. `lifetime` is the sum of the finished days,
## `reputation` the district ledger, `state` the wallet and the delivery count.
func show_stats(lifetime: Lifetime, reputation: Reputation, state: GameState) -> void:
	if not _built:
		_build()
	_subtitle.text = "Across %d day%s" % [lifetime.days, "" if lifetime.days == 1 else "s"]
	_set_row("days", "%d" % lifetime.days)
	_set_row("deliveries", "%d" % state.deliveries)
	_set_row("distance", "%.1f km" % (lifetime.distance_m / 1000.0))
	_set_row("earned", _money(lifetime.earned))
	_set_row("spent", _money(lifetime.spent))
	_set_row("kept", _money(lifetime.kept()))
	_set_row("fuel", _money(lifetime.fuel))
	_set_row("damage", _money(lifetime.damage))
	_set_row("tickets", _money(lifetime.tickets))
	_set_row("repairs", _money(lifetime.repairs))
	_set_row("purchases", _money(lifetime.purchases))
	_set_row("rent", _money(lifetime.rent))
	_set_row("expired", "%d" % lifetime.expired)
	_set_row("crashes", "%d" % lifetime.crashes)
	_set_row("reputation", "%d" % reputation.total())
	_set_row("best_day", "%s, %d delivered" % [_money(lifetime.best_day_net), lifetime.best_day_deliveries])
	_set_row("per_day", _money(lifetime.kept_per_day()))
	show()


func _set_row(key: String, text: String) -> void:
	var label: Label = _rows.get(key, null)
	if label != null:
		label.text = text


## "EGP 930.04", and "EGP -168.72" when the game has cost more than it made.
func _money(value: float) -> String:
	var whole := int(floor(absf(value)))
	var cents := int(round((absf(value) - float(whole)) * 100.0))
	if cents >= 100:
		whole += 1
		cents -= 100
	var sign_text := "-" if value < 0.0 else ""
	return "EGP %s%d.%02d" % [sign_text, whole, cents]


## Every row as it reads on screen, top to bottom.
func lines() -> Array:
	var out: Array = []
	for key in ROW_ORDER:
		var label: Label = _rows.get(String(key), null)
		out.append("%s %s" % [_row_name(String(key)), label.text if label != null else ""])
	return out


## The line under the title.
func header() -> String:
	return _subtitle.text


func row_text(key: String) -> String:
	var label: Label = _rows.get(key, null)
	return label.text if label != null else ""


func close() -> void:
	hide()
	closed.emit()
