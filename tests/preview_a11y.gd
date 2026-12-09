extends SceneTree
## The garage at the largest text step, and the same screen under the night dim.
##   MASHWAR_PREVIEW=/downloads/a11y xvfb-run -a godot --path . --script res://tests/preview_a11y.gd
var _frames := 0
var _base := ""
var _node: Node


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	_base = OS.get_environment("MASHWAR_PREVIEW")
	if _base == "":
		_base = "/tmp/a11y"
	Locale.shared().set_language("ar")
	var a := A11y.shared()
	a.text_step = 2
	a.night = 1.0
	var s := GameState.new()
	s.money = 5000.0
	_node = GarageScreen.open(root, s, UpgradeLevels.new(), ["motorcycle", "tuk_tuk", "microbus"])
	a.restyle(_node)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 8:
		root.get_texture().get_image().save_png(_base + "_text.png")
		# Same screen, normal text, the night slider at its darkest.
		var a := A11y.shared()
		a.text_step = 0
		a.night = 0.0
		a.restyle(_node)
		root.add_child(a.dim_overlay())
	if _frames == 16:
		root.get_texture().get_image().save_png(_base + "_night.png")
		return true
	return false
