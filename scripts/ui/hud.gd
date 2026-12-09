class_name Hud
extends CanvasLayer
## The overlay: district, speed, money and deliveries on one line, the job line under it,
## the controls hint along the bottom, and a short toast when a delivery pays out.
##
## Every line spans the screen instead of starting at the left edge, so a right-to-left language is
## the same line read from the other end rather than a second layout to keep in step with this one.

const MARGIN := 24.0
const LINE_HEIGHT := 34.0

var _info: Label
var _job: Label
var _status: Label
var _hint: Label
var _toast: Label
var _toast_left := 0.0
## The last money and job the overlay drew, so a payout and a new offer can be heard the moment
## they happen rather than every time the line is refreshed.
var _money := -1
var _job_text := ""
## The last line drawn, kept so a change of language redraws it in the new words instead of
## leaving one English line under three Arabic ones.
var _info_values: Array = []
## Whether the hint is still the game's own line, which is the only case a language change
## rewrites it: a hint a caller set is the caller's to change.
var _hint_is_default := true


func _ready() -> void:
	layer = 3
	_info = _label(18, 22, Color(1, 1, 1))
	_job = _label(56, 20, Color(0.96, 0.94, 0.88))
	_status = _label(84, 17, Color(0.80, 0.79, 0.74))
	_hint = _label(690, 16, Color(0.85, 0.83, 0.78))
	_toast = _label(140, 26, Color(0.98, 0.86, 0.45))
	_toast.visible = false
	Locale.shared().changed.connect(_on_language_changed)
	apply_language()


func _label(y: float, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	label.offset_left = MARGIN
	label.offset_right = -MARGIN
	label.offset_top = y
	label.offset_bottom = y + LINE_HEIGHT
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	add_child(label)
	return label


## Put every line on the side the language reads from. The alignment is the whole of the mirroring
## because the rect already spans the screen; nothing is moved, so nothing can drift.
func apply_language() -> void:
	var align := HORIZONTAL_ALIGNMENT_RIGHT if Locale.shared().is_rtl() else HORIZONTAL_ALIGNMENT_LEFT
	for child in get_children():
		if child is Label:
			(child as Label).horizontal_alignment = align
	if _hint != null and _hint_is_default:
		_hint.text = Locale.shared().t("hud.hint.drive")


func _on_language_changed(_language: String) -> void:
	apply_language()
	_draw_info()


func set_info(district: String, speed_kmh: int, money: int, deliveries: int) -> void:
	_info_values = [district, speed_kmh, money, deliveries]
	_draw_info()
	if _money >= 0 and money > _money:
		_sound("payout")
	_money = money


func _draw_info() -> void:
	if _info_values.is_empty() or _info == null:
		return
	var locale := Locale.shared()
	var deliveries := int(_info_values[3])
	_info.text = locale.tf("hud.info", [
		String(_info_values[0]), int(_info_values[1]), _thousands(int(_info_values[2])), deliveries,
		locale.t("hud.delivery_one" if deliveries == 1 else "hud.delivery_many")])


## 12450 reads as 12,450: five and six figure balances have to stay legible at a glance.
func _thousands(value: int) -> String:
	var digits := str(absi(value))
	var out := ""
	var count := 0
	for i in range(digits.length() - 1, -1, -1):
		out = digits[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "," + out
	return ("-" if value < 0 else "") + out


## Fuel, body and cargo on one quiet line under the job, so a driver can see the cost of
## how they are driving without it shouting.
func set_status(text: String) -> void:
	_status.text = text


func set_job(text: String) -> void:
	if text != "" and text != _job_text:
		_sound("job_offer")
	_job_text = text
	_job.text = text


func set_hint(text: String, y: float) -> void:
	_hint_is_default = text == Locale.shared().t("hud.hint.drive")
	_hint.text = text
	_hint.offset_top = y
	_hint.offset_bottom = y + LINE_HEIGHT


func toast(text: String) -> void:
	_sound("notice")
	_toast.text = text
	_toast.visible = true
	_toast_left = 3.0


## The three moments of a job, so whoever owns the job flow calls one line per moment rather than
## knowing the event names. The payout is not here: it is heard from the money itself.
func job_accepted() -> void:
	_sound("accept")


func job_picked_up() -> void:
	_sound("pickup")


func job_delivered() -> void:
	_sound("delivery")


## One place the overlay asks for a sound, so a screen with no audio node yet (a test, a headless
## run) is quiet rather than broken.
func _sound(event: String) -> void:
	var audio := UiAudio.shared()
	if audio != null:
		audio.play(event)


func _process(delta: float) -> void:
	if _toast_left <= 0.0:
		return
	_toast_left -= delta
	if _toast_left <= 0.0:
		_toast.visible = false
