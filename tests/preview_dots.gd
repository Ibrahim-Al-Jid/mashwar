extends SceneTree
## Does Cairo draw the dots that tell ت from ن, ع from غ, ة from ه? Printed at three sizes so the
## answer is pixels rather than an opinion.
##   xvfb-run -a godot --path . --script res://tests/preview_dots.gd

var _frames := 0
var _base := ""


func _initialize() -> void:
	root.size = Vector2i(900, 600)
	_base = OS.get_environment("MASHWAR_PREVIEW")
	if _base == "":
		_base = "/tmp/dots"
	RenderingServer.set_default_clear_color(Color(0.10, 0.11, 0.13))
	Locale.shared().install_font()
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.10, 0.11, 0.13)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(backdrop)
	var words := "اتركها ت ن ث ب ي ة ه ع غ مفعّل فاكهة البركة"
	var y := 20.0
	for size in [21, 34, 64]:
		var label := Label.new()
		label.text = words
		label.position = Vector2(20, y)
		label.add_theme_font_size_override("font_size", size)
		label.add_theme_color_override("font_color", Color(1, 1, 1))
		root.add_child(label)
		var plain := Label.new()
		plain.text = "built-in font, same size: " + words
		plain.position = Vector2(20, y + size + 8)
		plain.add_theme_font_size_override("font_size", size)
		plain.add_theme_color_override("font_color", Color(0.8, 0.8, 0.6))
		root.add_child(plain)
		y += 2.0 * size + 30.0


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 6:
		root.get_texture().get_image().save_png(_base + "_dots.png")
		return true
	return false
