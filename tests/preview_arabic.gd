extends SceneTree
## The game's own screens in Arabic, as pixels, so the glyphs and the mirrored edge can be looked
## at rather than inferred from a passing test.
##   MASHWAR_PREVIEW=/downloads/arabic xvfb-run -a godot --path . --script res://tests/preview_arabic.gd
## writes arabic_hud.png, arabic_settings.png and arabic_board.png

var _frames := 0
var _base := ""
var _hud: Hud
var _screen: SettingsScreen
var _board: JobBoard


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	_base = OS.get_environment("MASHWAR_PREVIEW")
	if _base == "":
		_base = "/tmp/arabic"
	RenderingServer.set_default_clear_color(Color(0.13, 0.15, 0.18))
	Locale.shared().set_language("ar")

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.17, 0.19, 0.23)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(backdrop)

	_hud = Hud.new()
	root.add_child(_hud)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 2:
		_hud.set_info("عين شمس", 42, 12450, 3)
		_hud.set_job("3 كراتين فاكهة من البركة إلى النصر · 4.2 كم · 85 ج.م")
		_hud.set_status("الوقود 62% · الهيكل 94% · الحمولة مستقرة")
	if _frames == 4:
		root.get_texture().get_image().save_png(_base + "_hud.png")
	if _frames == 5:
		var store := Settings.new()
		store.language = "ar"
		_screen = SettingsScreen.open(root, store, null, null)
	if _frames == 12:
		root.get_texture().get_image().save_png(_base + "_settings.png")
		_screen.close()
	if _frames == 14:
		_board = JobBoard.open(root, {
			"cargo_name": "3 كراتين فاكهة", "pickup": "بقالة البركة", "pickup_district": "عين شمس",
			"drop": "مخبز النصر", "drop_district": "المطرية", "distance_km": 4.2, "fee_egp": 85.0,
			"minutes": 12.0, "slots": 2, "fragile": true, "metro_leg": true,
		})
	if _frames == 20:
		root.get_texture().get_image().save_png(_base + "_board.png")
		return true
	return false
