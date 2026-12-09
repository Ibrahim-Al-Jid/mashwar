extends SceneTree
## The pause menu with the radio's tuning button, off and on, as pixels.
##   MASHWAR_PREVIEW=/downloads/pause xvfb-run -a godot --path . --script res://tests/preview_pause.gd
## writes /downloads/pause.png and /downloads/pause_on.png

var _frames := 0
var _base := ""
var _menu: PauseMenu


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	_base = OS.get_environment("MASHWAR_PREVIEW")
	if _base == "":
		_base = "/tmp/pause"
	RenderingServer.set_default_clear_color(Color(0.16, 0.18, 0.21))
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.20, 0.22, 0.26)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(backdrop)
	_menu = PauseMenu.new()
	root.add_child(_menu)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 2:
		_menu.visible = true
		# Off first, whatever the store was left on, so both states are in the two frames.
		_menu.radio.set_on(false)
		_menu._radio_button.text = _menu.radio.label_text()
	if _frames == 6:
		root.get_texture().get_image().save_png(_base + ".png")
	if _frames == 8:
		_menu.radio.set_on(true)
		if _menu._radio_button != null:
			_menu._radio_button.text = _menu.radio.label_text()
	if _frames == 14:
		root.get_texture().get_image().save_png(_base + "_on.png")
		return true
	return false
