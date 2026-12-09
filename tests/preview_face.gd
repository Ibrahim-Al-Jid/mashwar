extends SceneTree
## Which face draws in the overlay, the board and the settings screen: the font each control
## resolves, printed, and the same string at the same size in all three, as pixels.
##   MASHWAR_PREVIEW=/downloads/face xvfb-run -a godot --path . --script res://tests/preview_face.gd
const WORDS := "اتركها مفعّل فاكهة البركة سعة الحمولة"
var _frames := 0
var _base := ""
var _nodes := {}

func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	_base = OS.get_environment("MASHWAR_PREVIEW")
	if _base == "":
		_base = "/tmp/face"
	Locale.shared().set_language("ar")
	var bg := ColorRect.new()
	bg.color = Color(0.12, 0.13, 0.16)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)

func _process(_d: float) -> bool:
	_frames += 1
	if _frames == 2:
		var hud := Hud.new()
		root.add_child(hud)
		_nodes["hud"] = hud
		var board := JobBoard.open(root, {"cargo_name": WORDS, "distance_km": 1.0, "fee_egp": 10.0, "minutes": 5.0, "slots": 1})
		_nodes["board"] = board
		var screen := SettingsScreen.open(root, Settings.new(), null, null)
		_nodes["settings"] = screen
	if _frames == 4:
		for k in _nodes:
			var seen := {}
			_walk(_nodes[k], seen)
			print("%s: %s" % [k, str(seen)])
		var probe := Label.new()
		probe.text = WORDS
		root.add_child(probe)
		print("bare label font: %s" % probe.get_theme_font("font").resource_path)
		probe.queue_free()
	if _frames == 8:
		root.get_texture().get_image().save_png(_base + ".png")
		return true
	return false

func _walk(n: Node, seen: Dictionary) -> void:
	if n is Label or n is Button:
		var f: Font = (n as Control).get_theme_font("font")
		var key := "%s w=%s" % [f.resource_path.get_file(), str(f.get_font_weight()) if f.has_method("get_font_weight") else "?"]
		seen[key] = int(seen.get(key, 0)) + 1
	for c in n.get_children():
		_walk(c, seen)
