class_name Hud
extends CanvasLayer
## The overlay: district, speed, money and deliveries on one line, the job line under it,
## the controls hint along the bottom, and a short toast when a delivery pays out.

var _info: Label
var _job: Label
var _status: Label
var _hint: Label
var _toast: Label
var _toast_left := 0.0


func _ready() -> void:
	layer = 3
	_info = _label(Vector2(24, 18), 22, Color(1, 1, 1))
	_job = _label(Vector2(24, 56), 20, Color(0.96, 0.94, 0.88))
	_status = _label(Vector2(24, 84), 17, Color(0.80, 0.79, 0.74))
	_hint = _label(Vector2(24, 690), 16, Color(0.85, 0.83, 0.78))
	_hint.text = "W or up to drive, S to reverse, A and D to steer, space to brake, E to accept, load and deliver, G for the garage, R to reset, Esc to pause"
	_toast = _label(Vector2(24, 140), 26, Color(0.98, 0.86, 0.45))
	_toast.visible = false


func _label(at: Vector2, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.position = at
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	add_child(label)
	return label


func set_info(district: String, speed_kmh: int, money: int, deliveries: int) -> void:
	_info.text = "%s    %d km/h    EGP %s    %d %s" % [
		district, speed_kmh, _thousands(money), deliveries,
		"delivery" if deliveries == 1 else "deliveries"]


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
	_job.text = text


func set_hint(text: String, y: float) -> void:
	_hint.text = text
	_hint.position.y = y


func toast(text: String) -> void:
	_toast.text = text
	_toast.visible = true
	_toast_left = 3.0


func _process(delta: float) -> void:
	if _toast_left <= 0.0:
		return
	_toast_left -= delta
	if _toast_left <= 0.0:
		_toast.visible = false
