class_name CreditsScreen
extends Control
## The credits: every licence the game has to name, named on a page a player can reach from the
## title screen and from the pause menu.
##
## The words are `data/content/credits.json`, which is the player-facing half of `CREDITS.md`;
## `tests/credits_test.gd` fails when the two disagree, so the page cannot quietly credit less than
## the repository promises. Nothing here decides what is credited: this file draws a list.

signal closed

const BACKGROUND := Color(0.06, 0.07, 0.09)
const PANEL := Color(0.12, 0.13, 0.16)
const INK := Color(0.92, 0.93, 0.95)
const MUTED := Color(0.66, 0.68, 0.72)
const ACCENT := Color(0.95, 0.60, 0.12)

var _scroll: ScrollContainer
var _column: VBoxContainer
var _title: Label
var _back: Button
var _note: Label
var _sections: VBoxContainer


static func open(parent: Node) -> CreditsScreen:
	var node := CreditsScreen.new()
	node.name = "Credits"
	parent.add_child(node)
	return node


func _ready() -> void:
	_build()


func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var page := ColorRect.new()
	page.color = BACKGROUND
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(page)
	Locale.shared().themed(page)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	add_child(margin)

	_column = VBoxContainer.new()
	_column.add_theme_constant_override("separation", 12)
	margin.add_child(_column)

	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 30)
	_title.add_theme_color_override("font_color", INK)
	_column.add_child(_title)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_column.add_child(_scroll)
	_sections = VBoxContainer.new()
	_sections.add_theme_constant_override("separation", 14)
	_sections.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_sections)

	_note = Label.new()
	_note.add_theme_font_size_override("font_size", 16)
	_note.add_theme_color_override("font_color", MUTED)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_column.add_child(_note)

	_back = Button.new()
	_back.custom_minimum_size = Vector2(0, 52)
	_back.add_theme_font_size_override("font_size", 22)
	_back.pressed.connect(close)
	_column.add_child(_back)

	_fill()
	Locale.shared().mirror(self)
	Locale.shared().changed.connect(_on_language_changed)
	_back.grab_focus()


## One card per section: a heading and one line per row, in the order the file has them.
func _fill() -> void:
	for child in _sections.get_children():
		child.queue_free()
	var content := Content.shared()
	for section in content.credit_sections():
		var panel := PanelContainer.new()
		var style := StyleBoxFlat.new()
		style.bg_color = PANEL
		style.set_corner_radius_all(12)
		style.border_color = Color(0.24, 0.25, 0.29)
		style.set_border_width_all(2)
		style.content_margin_left = 18.0
		style.content_margin_right = 18.0
		style.content_margin_top = 10.0
		style.content_margin_bottom = 10.0
		panel.add_theme_stylebox_override("panel", style)
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_sections.add_child(panel)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 6)
		panel.add_child(box)
		var heading := Label.new()
		heading.text = str((section as Dictionary).get("title", ""))
		heading.add_theme_font_size_override("font_size", 21)
		heading.add_theme_color_override("font_color", ACCENT)
		box.add_child(heading)
		for row in (section as Dictionary).get("rows", []):
			var line := Label.new()
			var entry := row as Dictionary
			line.text = "%s — %s (%s)" % [str(entry.get("what", "")), str(entry.get("who", "")), str(entry.get("licence", ""))]
			line.add_theme_font_size_override("font_size", 17)
			line.add_theme_color_override("font_color", INK)
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(line)


func _on_language_changed(_language: String) -> void:
	_retranslate()
	_fill()


func _retranslate() -> void:
	_title.text = Locale.shared().t("credits.title")
	_back.text = Locale.shared().t("credits.back")
	_note.text = Content.shared().credits_note()


## The page as the player reads it, for a test: every line, in order.
func lines() -> Array:
	var out: Array = []
	for section in _sections.get_children():
		for child in (section as PanelContainer).get_child(0).get_children():
			if child is Label:
				out.append((child as Label).text)
	return out


func close() -> void:
	closed.emit()
	queue_free()
