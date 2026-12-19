class_name SettingsScreen
extends Control
## The settings screen: the clock's mode and the night's brightness, in the two cards the player
## can reach without leaving the game.
##
## It holds no arithmetic of its own. The values live in Settings, which writes them the moment
## they change, so closing the screen is not the moment a setting is kept: pressing the toggle is.
## The brightness goes straight onto SkyLight, which multiplies the sun, the moon and the ambient
## light by it, and the light is refreshed at once so the change is visible while the slider moves.

signal closed
signal ambience_changed(on: bool)

const SCENE_PATH := "res://scripts/ui/settings_screen.tscn"

const BACKGROUND := Color(0.09, 0.10, 0.12)
const PANEL := Color(0.14, 0.15, 0.18)
const INK := Color(0.92, 0.93, 0.95)
const MUTED := Color(0.66, 0.68, 0.72)
const ACCENT := Color(0.95, 0.60, 0.12)

var settings: Settings
var clock: GameClock
var sky: SkyLight

var _built := false
var _toggle: Button
var _ambience_toggle: Button
var _slider: HSlider
var _percent: Label
var _clock_now: Label
var _mode_state: Label
var _quality_button: Button
var _controls_button: Button
var _controls_note: Label
var _steer_slider: HSlider
var _steer_percent: Label
var _invert_button: Button
var _vibration_button: Button
var _language_button: Button
## The accessibility rows: each one a choice the game applies the moment it changes.
var _text_button: Button
var _dim_slider: HSlider
var _dim_percent: Label
var _hand_button: Button
var _hold_button: Button
var _motion_button: Button
var _flash_button: Button
var _cues_button: Button
var _access_heading: Label
## Every label and button whose words come from the table, so a change of language rewrites them
## where they stand instead of leaving a screen half in each language until it is reopened.
var _keyed: Array = []
var _scroll: ScrollContainer
var _rows: VBoxContainer


## Put the settings on screen under `parent` and hand it back. `sky` may be null: the store still
## holds the brightness, which is what a screen with no world in front of it needs.
static func open(parent: Node, the_settings: Settings, the_clock: GameClock, the_sky: SkyLight = null) -> SettingsScreen:
	var packed: PackedScene = load(SCENE_PATH)
	if packed == null:
		push_error("SettingsScreen: cannot load %s" % SCENE_PATH)
		return null
	var node: SettingsScreen = packed.instantiate()
	parent.add_child(node)
	node.setup(the_settings, the_clock, the_sky)
	return node


func setup(the_settings: Settings, the_clock: GameClock, the_sky: SkyLight = null) -> void:
	settings = the_settings
	clock = the_clock
	sky = the_sky
	if not _built:
		_build()
	_apply_clock_mode()
	_apply_brightness()
	refresh()


## The mode the store holds is the mode the day runs in: a screen that showed one thing while the
## clock did another would be the same class of disagreement as two numbers for one count.
func _apply_clock_mode() -> void:
	if clock != null and clock.mode != settings.clock_mode:
		clock.set_mode(settings.clock_mode)


## The clock's mode, flipped by the player. The clock is told first, so the mode the store keeps is
## the mode the day is running in.
func toggle_clock() -> int:
	settings.set_clock_mode(GameClock.Mode.GAME if settings.clock_mode == GameClock.Mode.DEVICE else GameClock.Mode.DEVICE)
	if clock != null:
		clock.set_mode(settings.clock_mode)
	settings.write()
	refresh()
	return settings.clock_mode


## The city's sound, flipped by the player and written at once, and the world told so the street
## stops under the menu rather than at the next load.
func toggle_ambience() -> bool:
	settings.set_ambience(not settings.ambience_on)
	settings.write()
	refresh()
	ambience_changed.emit(settings.ambience_on)
	return settings.ambience_on


func ambience_text() -> String:
	return Locale.shared().t("settings.sound.on" if settings.ambience_on else "settings.sound.off")


## A brightness from the slider, held inside the range the screen offers and written at once.
func set_brightness(value: float) -> float:
	var held := settings.set_brightness(value)
	_apply_brightness()
	settings.write()
	refresh()
	return held


func brightness_value() -> float:
	return settings.brightness


## "game time" or "phone time", the words on the toggle.
func clock_mode_text() -> String:
	return Locale.shared().t("settings.clock.phone" if settings.clock_mode == GameClock.Mode.DEVICE else "settings.clock.game")


## "100%", the number beside the slider.
func brightness_text() -> String:
	return settings.brightness_text()


## The quality tier, one press per state, kept the moment it changes.
func cycle_quality() -> int:
	settings.set_quality((settings.quality + 1) % Settings.QUALITY_NAMES.size())
	settings.write()
	refresh()
	return settings.quality


func quality_text() -> String:
	return Locale.shared().t("settings.quality." + settings.quality_name().to_lower())


func cycle_controls() -> String:
	var index := Settings.INPUT_MODES.find(settings.input_mode)
	settings.set_input_mode(String(Settings.INPUT_MODES[(index + 1) % Settings.INPUT_MODES.size()]))
	settings.write()
	refresh()
	return settings.input_mode


func controls_text() -> String:
	return settings.input_mode


func set_steer(value: float) -> float:
	var applied := settings.set_steer_sensitivity(value)
	settings.write()
	refresh()
	return applied


func steer_text() -> String:
	return "%d%%" % int(round(settings.steer_sensitivity * 100.0))


## "inverted" or "normal", the words on the steering button.
func steering_text() -> String:
	return Locale.shared().t("settings.steering.inverted" if settings.invert_steering else "settings.steering.normal")


## "on" or "off", the words on the vibration button.
func vibration_text() -> String:
	return Locale.shared().t("settings.vibration.on" if settings.vibration else "settings.vibration.off")


## The language the game is in, in its own name: English is English in both languages, and Arabic
## is العربية rather than the word for it in whichever language is showing.
func language_text() -> String:
	return Locale.shared().t("settings.language." + settings.language)


## The other language, chosen and written at once. The table is told before the store is read back,
## so the button and every other line are already in the language the player just picked.
func cycle_language() -> String:
	var codes := Locale.LANGUAGES
	var index := codes.find(settings.language)
	Locale.shared().set_language(String(codes[(index + 1) % codes.size()]))
	settings.set_language(Locale.shared().language)
	settings.write()
	return settings.language


## Put every word back in the language now in force. The values the buttons read out are set by
## refresh(); this is the labels and the static buttons, which would otherwise keep the words they
## were built with.
func _retranslate() -> void:
	var locale := Locale.shared()
	locale.mirror(self)
	for pair in _keyed:
		var node: Variant = pair[0]
		if not is_instance_valid(node):
			continue
		var words := locale.t(String(pair[1]))
		if node is Label:
			(node as Label).text = words
		elif node is Button:
			(node as Button).text = words


func _on_language_changed(_language: String) -> void:
	_retranslate()
	refresh()


func toggle_invert() -> bool:
	settings.set_invert_steering(not settings.invert_steering)
	settings.write()
	refresh()
	return settings.invert_steering


func toggle_vibration() -> bool:
	settings.set_vibration(not settings.vibration)
	settings.write()
	refresh()
	return settings.vibration


## "day 2, 18:20", the hour the change is being made at.
func clock_now_text() -> String:
	if clock == null:
		return ""
	return Locale.shared().tf("settings.clock.now", [clock.day + 1, clock.clock_text()])


## What the toggle's card says under it, so the player reads the consequence and not only the name.
func mode_note_text() -> String:
	if settings.clock_mode == GameClock.Mode.DEVICE:
		return Locale.shared().t("settings.clock.note_device")
	return Locale.shared().t("settings.clock.note_game")


func close() -> void:
	closed.emit()
	visible = false
	queue_free()


func refresh() -> void:
	if not _built:
		return
	if _toggle != null:
		_toggle.text = Locale.shared().tf("settings.clock.button", [clock_mode_text()])
	if _mode_state != null:
		_mode_state.text = mode_note_text()
	if _slider != null:
		_slider.set_value_no_signal(settings.brightness)
	if _percent != null:
		_percent.text = brightness_text()
	if _clock_now != null:
		_clock_now.text = clock_now_text()
	if _ambience_toggle != null:
		_ambience_toggle.text = Locale.shared().tf("settings.sound.button", [ambience_text()])
	if _quality_button != null:
		_quality_button.text = Locale.shared().tf("settings.quality.button", [quality_text()])
	if _controls_button != null:
		_controls_button.text = Locale.shared().tf("settings.controls.button", [controls_text()])
	if _controls_note != null:
		_controls_note.text = Locale.shared().tf("settings.controls.reach", [Controls.pad_reachable().size(), Controls.keyboard_reachable().size()])
	if _steer_slider != null:
		_steer_slider.set_value_no_signal(settings.steer_sensitivity)
	if _steer_percent != null:
		_steer_percent.text = steer_text()
	if _invert_button != null:
		_invert_button.text = Locale.shared().tf("settings.steering.button", [steering_text()])
	if _vibration_button != null:
		_vibration_button.text = Locale.shared().tf("settings.vibration.button", [vibration_text()])
	if _language_button != null:
		_language_button.text = Locale.shared().tf("settings.language.button", [language_text()])
	if _text_button != null:
		_text_button.text = Locale.shared().tf("settings.text.button", [text_size_text()])
	if _dim_slider != null:
		_dim_slider.set_value_no_signal(A11y.shared().night)
	if _dim_percent != null:
		_dim_percent.text = dim_text()
	if _hand_button != null:
		_hand_button.text = Locale.shared().tf("settings.hand.button", [hand_text()])
	if _hold_button != null:
		_hold_button.text = Locale.shared().tf("settings.hold.button", [hold_text()])
	if _motion_button != null:
		_motion_button.text = Locale.shared().tf("settings.motion.button", [motion_text()])
	if _flash_button != null:
		_flash_button.text = Locale.shared().tf("settings.flash.button", [flash_text()])
	if _cues_button != null:
		_cues_button.text = Locale.shared().tf("settings.cues.button", [cues_text()])


## Scroll the page so the accessibility rows are the ones on screen, for the capture that proves
## what a player who needs them finds when he opens the page.
func scroll_to_access() -> void:
	if _scroll == null or _access_heading == null:
		return
	_scroll.scroll_vertical = int(_access_heading.position.y)


## The height the rows need, which is the number a small screen has to find room for.
func content_height() -> float:
	return _rows.get_combined_minimum_size().y if _rows != null else 0.0


## Whether there are more rows than fit, so the screen scrolls them instead of cutting the last
## one off at the edge.
func scrolls() -> bool:
	return _scroll != null and content_height() > _scroll.size.y + 0.5


func _apply_brightness() -> void:
	if sky == null:
		return
	sky.brightness = settings.brightness
	sky.refresh(true, clock.minute_of_day() if clock != null else -1.0)


func _build() -> void:
	_built = true
	Locale.shared().changed.connect(_on_language_changed)
	var page := ColorRect.new()
	page.color = BACKGROUND
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(page)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 48)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 18)
	column.add_child(header)
	var title := Label.new()
	_keyed.append([title, "settings.title"])
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", INK)
	header.add_child(title)
	_clock_now = Label.new()
	_clock_now.add_theme_font_size_override("font_size", 17)
	_clock_now.add_theme_color_override("font_color", MUTED)
	_clock_now.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_clock_now.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_clock_now)

	var subtitle := Label.new()
	_keyed.append([subtitle, "settings.subtitle"])
	subtitle.add_theme_font_size_override("font_size", 19)
	subtitle.add_theme_color_override("font_color", MUTED)
	column.add_child(subtitle)

	# The rows scroll rather than run off the bottom: eight settings at Arabic's line heights do not
	# fit a phone held sideways, and a row the edge cuts off is a string a player cannot read.
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_scroll)
	var rows := VBoxContainer.new()
	_rows = rows
	rows.add_theme_constant_override("separation", 14)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(rows)

	# The clock: one button, because there are two modes and a player who presses it reads the
	# other one. The note under the description says what the mode does, which a name alone does not.
	var clock_row := _row(rows, "settings.row.clock.title", "settings.row.clock.body")
	_toggle = _button("")
	_toggle.custom_minimum_size = Vector2(300, 58)
	_toggle.pressed.connect(_on_toggle_pressed)
	(clock_row["right"] as VBoxContainer).add_child(_toggle)
	_mode_state = Label.new()
	_mode_state.add_theme_font_size_override("font_size", 18)
	_mode_state.add_theme_color_override("font_color", ACCENT)
	_mode_state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	(clock_row["left"] as VBoxContainer).add_child(_mode_state)

	# The brightness: a slider, the number it stands at, and the line that says why it exists.
	var light_row := _row(rows, "settings.row.light.title", "settings.row.light.body")
	var slider_row := HBoxContainer.new()
	slider_row.add_theme_constant_override("separation", 18)
	(light_row["right"] as VBoxContainer).add_child(slider_row)
	_slider = HSlider.new()
	_slider.min_value = Settings.MIN_BRIGHTNESS
	_slider.max_value = Settings.MAX_BRIGHTNESS
	_slider.step = 0.05
	_slider.value = Settings.DEFAULT_BRIGHTNESS
	_slider.custom_minimum_size = Vector2(280, 40)
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.value_changed.connect(_on_brightness_changed)
	slider_row.add_child(_slider)
	_percent = Label.new()
	_percent.add_theme_font_size_override("font_size", 22)
	_percent.add_theme_color_override("font_color", INK)
	_percent.custom_minimum_size = Vector2(84, 0)
	_percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slider_row.add_child(_percent)

	# The city's sound: one button, because it is one thing to a player even though it is a bed, a
	# crowd, the shopfronts and five calls underneath.
	var sound_row := _row(rows, "settings.row.sound.title", "settings.row.sound.body")
	_ambience_toggle = _button("")
	_ambience_toggle.custom_minimum_size = Vector2(300, 58)
	_ambience_toggle.pressed.connect(_on_ambience_pressed)
	(sound_row["right"] as VBoxContainer).add_child(_ambience_toggle)

	# The quality tier: one button, four states, because the phone the player holds is the thing
	# that decides and "auto" is a real answer rather than a missing one.
	var quality_row := _row(rows, "settings.row.quality.title", "settings.row.quality.body")
	_quality_button = _button("")
	_quality_button.custom_minimum_size = Vector2(300, 58)
	_quality_button.pressed.connect(_on_quality_pressed)
	(quality_row["right"] as VBoxContainer).add_child(_quality_button)

	# The controls: which set is offered, and the line that says a pad can reach every action.
	var controls_row := _row(rows, "settings.row.controls.title", "settings.row.controls.body")
	_controls_button = _button("")
	_controls_button.custom_minimum_size = Vector2(300, 58)
	_controls_button.pressed.connect(_on_controls_pressed)
	(controls_row["right"] as VBoxContainer).add_child(_controls_button)
	_controls_note = Label.new()
	_controls_note.add_theme_font_size_override("font_size", 18)
	_controls_note.add_theme_color_override("font_color", ACCENT)
	_controls_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	(controls_row["left"] as VBoxContainer).add_child(_controls_note)

	# Steering: how far the wheel turns for a full stick, whether the wheel turns the other way,
	# and whether the phone buzzes. Three answers to "how it feels", so they share a row.
	var steer_row := _row(rows, "settings.row.steering.title", "settings.row.steering.body")
	var steer_box := HBoxContainer.new()
	steer_box.add_theme_constant_override("separation", 18)
	(steer_row["right"] as VBoxContainer).add_child(steer_box)
	_steer_slider = HSlider.new()
	_steer_slider.min_value = Controls.MIN_SENSITIVITY
	_steer_slider.max_value = Controls.MAX_SENSITIVITY
	_steer_slider.step = 0.05
	_steer_slider.value = Controls.DEFAULT_SENSITIVITY
	_steer_slider.custom_minimum_size = Vector2(200, 40)
	_steer_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_steer_slider.value_changed.connect(_on_steer_changed)
	steer_box.add_child(_steer_slider)
	_steer_percent = Label.new()
	_steer_percent.add_theme_font_size_override("font_size", 22)
	_steer_percent.add_theme_color_override("font_color", INK)
	_steer_percent.custom_minimum_size = Vector2(64, 0)
	steer_box.add_child(_steer_percent)
	_invert_button = _button("")
	_invert_button.custom_minimum_size = Vector2(200, 58)
	_invert_button.pressed.connect(_on_invert_pressed)
	steer_box.add_child(_invert_button)
	_vibration_button = _button("")
	_vibration_button.custom_minimum_size = Vector2(200, 58)
	_vibration_button.pressed.connect(_on_vibration_pressed)
	steer_box.add_child(_vibration_button)

	# The language: one button, because there are two and a player who presses it reads the other
	# one. It is written the moment it changes, so the next screen is already in the language he
	# chose rather than the one the game opened in.
	var language_row := _row(rows, "settings.row.language.title", "settings.row.language.body")
	_language_button = _button("")
	_language_button.custom_minimum_size = Vector2(300, 58)
	_language_button.pressed.connect(_on_language_pressed)
	(language_row["right"] as VBoxContainer).add_child(_language_button)

	_build_access(rows)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 18)
	column.add_child(footer)
	var close_button := _button(Locale.shared().t("settings.back"))
	_keyed.append([close_button, "settings.back"])
	close_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_button.pressed.connect(close)
	footer.add_child(close_button)
	# Every row is built, so the whole page is put on the side the language reads from once, here.
	Locale.shared().mirror(self)
	# A pad has to land on something: the first row's button takes the focus.
	if _toggle != null:
		_toggle.grab_focus()


## The accessibility rows (8.6). They sit under the settings that change the world rather than the
## player, because a player who needs them is looking for them by name: the text, the screen at
## night, the hand, the hold, the motion, the flash and the words for the sounds.
func _build_access(rows: VBoxContainer) -> void:
	var heading := Label.new()
	_access_heading = heading
	_keyed.append([heading, "settings.section.access"])
	heading.add_theme_font_size_override("font_size", 24)
	heading.add_theme_color_override("font_color", ACCENT)
	rows.add_child(heading)

	var text_row := _row(rows, "settings.row.text.title", "settings.row.text.body")
	_text_button = _button("")
	_text_button.custom_minimum_size = Vector2(300, 58)
	_text_button.pressed.connect(_on_text_pressed)
	(text_row["right"] as VBoxContainer).add_child(_text_button)

	var dim_row := _row(rows, "settings.row.dim.title", "settings.row.dim.body")
	var dim_box := HBoxContainer.new()
	dim_box.add_theme_constant_override("separation", 18)
	(dim_row["right"] as VBoxContainer).add_child(dim_box)
	_dim_slider = HSlider.new()
	_dim_slider.min_value = 0.0
	_dim_slider.max_value = 1.0
	_dim_slider.step = 0.05
	_dim_slider.value = 1.0
	_dim_slider.custom_minimum_size = Vector2(260, 40)
	_dim_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dim_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dim_slider.focus_mode = Control.FOCUS_ALL
	_dim_slider.value_changed.connect(_on_dim_changed)
	dim_box.add_child(_dim_slider)
	_dim_percent = Label.new()
	_dim_percent.add_theme_font_size_override("font_size", 22)
	_dim_percent.add_theme_color_override("font_color", INK)
	_dim_percent.custom_minimum_size = Vector2(84, 0)
	_dim_percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dim_box.add_child(_dim_percent)

	var hand_row := _row(rows, "settings.row.hand.title", "settings.row.hand.body")
	_hand_button = _button("")
	_hand_button.custom_minimum_size = Vector2(300, 58)
	_hand_button.pressed.connect(_on_hand_pressed)
	(hand_row["right"] as VBoxContainer).add_child(_hand_button)

	var hold_row := _row(rows, "settings.row.hold.title", "settings.row.hold.body")
	_hold_button = _button("")
	_hold_button.custom_minimum_size = Vector2(300, 58)
	_hold_button.pressed.connect(_on_hold_pressed)
	(hold_row["right"] as VBoxContainer).add_child(_hold_button)

	var motion_row := _row(rows, "settings.row.motion.title", "settings.row.motion.body")
	_motion_button = _button("")
	_motion_button.custom_minimum_size = Vector2(300, 58)
	_motion_button.pressed.connect(_on_motion_pressed)
	(motion_row["right"] as VBoxContainer).add_child(_motion_button)

	var flash_row := _row(rows, "settings.row.flash.title", "settings.row.flash.body")
	_flash_button = _button("")
	_flash_button.custom_minimum_size = Vector2(300, 58)
	_flash_button.pressed.connect(_on_flash_pressed)
	(flash_row["right"] as VBoxContainer).add_child(_flash_button)

	var cues_row := _row(rows, "settings.row.cues.title", "settings.row.cues.body")
	_cues_button = _button("")
	_cues_button.custom_minimum_size = Vector2(300, 58)
	_cues_button.pressed.connect(_on_cues_pressed)
	(cues_row["right"] as VBoxContainer).add_child(_cues_button)


## The words each row reads out, so the button says what is in force rather than what it would do.
func text_size_text() -> String:
	# The three steps by their own rows rather than by a key built from a name: a table row is
	# asked for as a literal so a missing one is found by the test that reads the scripts.
	match A11y.shared().text_name():
		"large":
			return Locale.shared().t("settings.text.large")
		"largest":
			return Locale.shared().t("settings.text.largest")
		_:
			return Locale.shared().t("settings.text.normal")


func hand_text() -> String:
	return Locale.shared().t("settings.hand.left" if A11y.shared().left_handed else "settings.hand.right")


func hold_text() -> String:
	return Locale.shared().t("settings.hold.hold" if A11y.shared().hold_to_interact else "settings.hold.tap")


func motion_text() -> String:
	return Locale.shared().t("settings.value.on" if A11y.shared().reduced_motion else "settings.value.off")


func flash_text() -> String:
	return Locale.shared().t("settings.value.on" if A11y.shared().flash_limit else "settings.value.off")


func cues_text() -> String:
	return Locale.shared().t("settings.value.on" if A11y.shared().cues else "settings.value.off")


func dim_text() -> String:
	return "%d%%" % int(round(A11y.shared().night * 100.0))


func _on_text_pressed() -> void:
	var a11y := A11y.shared()
	a11y.set_text_step((a11y.text_step + 1) % A11y.TEXT_STEPS.size())
	refresh()


func _on_dim_changed(value: float) -> void:
	A11y.shared().set_night(value)
	refresh()


func _on_hand_pressed() -> void:
	var a11y := A11y.shared()
	a11y.set_left_handed(not a11y.left_handed)
	refresh()


func _on_hold_pressed() -> void:
	var a11y := A11y.shared()
	a11y.set_hold_to_interact(not a11y.hold_to_interact)
	refresh()


func _on_motion_pressed() -> void:
	var a11y := A11y.shared()
	a11y.set_reduced_motion(not a11y.reduced_motion)
	refresh()


func _on_flash_pressed() -> void:
	var a11y := A11y.shared()
	a11y.set_flash_limit(not a11y.flash_limit)
	refresh()


func _on_cues_pressed() -> void:
	var a11y := A11y.shared()
	a11y.set_cues(not a11y.cues)
	refresh()


## One setting: what it is and what it does on the left, the control that changes it on the right,
## the two of them centred against each other in a row that takes its share of the page.
func _row(parent: VBoxContainer, title_key: String, body_key: String) -> Dictionary:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL
	style.set_corner_radius_all(14)
	style.border_color = Color(0.24, 0.25, 0.29)
	style.set_border_width_all(2)
	panel.add_theme_stylebox_override("panel", style)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	var padding := MarginContainer.new()
	for side in ["left", "right"]:
		padding.add_theme_constant_override("margin_" + side, 30)
	for side in ["top", "bottom"]:
		padding.add_theme_constant_override("margin_" + side, 14)
	panel.add_child(padding)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 30)
	padding.add_child(line)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(left)
	var title_label := Label.new()
	title_label.text = Locale.shared().t(title_key)
	_keyed.append([title_label, title_key])
	title_label.add_theme_font_size_override("font_size", 24)
	title_label.add_theme_color_override("font_color", INK)
	left.add_child(title_label)
	var body_label := Label.new()
	body_label.text = Locale.shared().t(body_key)
	_keyed.append([body_label, body_key])
	body_label.add_theme_font_size_override("font_size", 18)
	body_label.add_theme_color_override("font_color", MUTED)
	body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(body_label)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	right.size_flags_horizontal = Control.SIZE_SHRINK_END
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(right)
	return {"left": left, "right": right}


func _button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 58)
	# Focusable, because a page a pad cannot walk is a page a pad cannot use: the settings screen
	# is part of the whole game the pad has to play (8.5).
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", 23)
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
	button.add_theme_color_override("font_color", INK)
	return button


func _on_ambience_pressed() -> void:
	var audio := UiAudio.shared()
	if audio != null:
		audio.play("toggle")
	toggle_ambience()


func _on_quality_pressed() -> void:
	var audio := UiAudio.shared()
	if audio != null:
		audio.play("toggle")
	cycle_quality()


func _on_controls_pressed() -> void:
	var audio := UiAudio.shared()
	if audio != null:
		audio.play("toggle")
	cycle_controls()


func _on_steer_changed(value: float) -> void:
	var audio := UiAudio.shared()
	if audio != null:
		audio.play("toggle")
	set_steer(value)


func _on_invert_pressed() -> void:
	var audio := UiAudio.shared()
	if audio != null:
		audio.play("toggle")
	toggle_invert()


func _on_language_pressed() -> void:
	var audio := UiAudio.shared()
	if audio != null:
		audio.play("toggle")
	cycle_language()


func _on_vibration_pressed() -> void:
	var audio := UiAudio.shared()
	if audio != null:
		audio.play("toggle")
	toggle_vibration()


func _on_toggle_pressed() -> void:
	var audio := UiAudio.shared()
	if audio != null:
		audio.play("toggle")
	toggle_clock()


func _on_brightness_changed(value: float) -> void:
	# The slider raises this for every step of a drag; the event's own gap is what keeps it from
	# turning into a rattle.
	var audio := UiAudio.shared()
	if audio != null:
		audio.play("toggle")
	set_brightness(value)
