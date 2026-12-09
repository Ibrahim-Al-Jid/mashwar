extends SceneTree
## The in-game lines main.gd draws, in Arabic, as pixels: job line, status line, toasts.
##   MASHWAR_PREVIEW=/downloads/game xvfb-run -a godot --path . --script res://tests/preview_game_lines.gd
var _frames := 0
var _base := ""
var _hud: Hud

func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	_base = OS.get_environment("MASHWAR_PREVIEW")
	if _base == "":
		_base = "/tmp/game"
	Locale.shared().set_language("ar")
	var bg := ColorRect.new()
	bg.color = Color(0.17, 0.19, 0.23)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	_hud = Hud.new()
	root.add_child(_hud)

func _process(_d: float) -> bool:
	_frames += 1
	var l := Locale.shared()
	if _frames == 2:
		_hud.set_info("عين شمس", 42, 12450, 3)
		_hud.set_job(l.tf("game.job.collect", ["3 كراتين فاكهة", 640, l.tf("game.time_left", [4, 5])]))
		_hud.set_status(l.tf("game.status", ["07:12", "توك توك", 62.0, 94.0, l.tf("game.status.cargo", [98.0]), l.tf("game.status.repair", [40])]))
		_hud.toast(l.tf("game.tow", [l.t("game.tow.station"), 90]))
	if _frames == 6:
		root.get_texture().get_image().save_png(_base + "_a.png")
		_hud.set_job(l.tf("game.job.deliver", [300, l.tf("game.time_left", [3, 9])]))
		_hud.toast(l.tf("game.repair.short", [120, 85]))
	if _frames == 10:
		root.get_texture().get_image().save_png(_base + "_b.png")
		_hud.set_job(l.tf("game.job.offer", ["3 كراتين فاكهة", 800, 85]))
		_hud.toast(l.t("game.rest.none"))
	if _frames == 14:
		root.get_texture().get_image().save_png(_base + "_c.png")
		return true
	return false
