extends SceneTree
## The HUD corner in Arabic: the minimap window, its next turn and the button that opens the map,
## over a dark street rather than an empty screen.
##   MASHWAR_PREVIEW=/downloads/hud_map xvfb-run -a godot --path . --script res://tests/preview_hud_map.gd
const DISTRICT := "res://data/districts/ain_shams.json"
const SEED := 1234567

var _frames := 0
var _base := ""
var _hud: Hud


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	_base = OS.get_environment("MASHWAR_PREVIEW")
	if _base == "":
		_base = "/tmp/hud_map"
	var language := OS.get_environment("MASHWAR_LANG")
	Locale.shared().set_language(language if language != "" else "ar")
	var city := CityGenerator.generate(DistrictSpec.load_file(DISTRICT), SEED)
	var background := ColorRect.new()
	background.color = Color(0.17, 0.19, 0.23)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(background)
	_hud = Hud.new()
	root.add_child(_hud)
	_hud.setup_minimap(city)
	var player: Vector2 = city["spawn"]
	_hud.set_minimap_player(player, 0.7)
	_hud.set_minimap_markers(city["graph"].node_pos(int(city["shops"][0])), player + Vector2(-90, 70))
	_hud.set_minimap_route(MapScreen.route_line(city["graph"], city["graph"].nearest_node(player), int(city["shops"][0])))


func _process(_delta: float) -> bool:
	_frames += 1
	# The overlay's own lines are written after it has entered the tree, which is when its labels
	# exist: _initialize runs before _ready.
	if _frames == 2:
		var locale := Locale.shared()
		_hud.set_info(locale.district("Ain Shams"), 42, 12450, 3)
		_hud.set_job(locale.tf("game.job.collect", ["3 كراتين فاكهة", 640, locale.tf("game.time_left", [4, 5])]))
		_hud.set_status(locale.tf("game.status", ["07:12", "توك توك", 62.0, 94.0, locale.tf("game.status.cargo", [98.0]), locale.tf("game.status.repair", [40])]))
	if _frames < 8:
		return false
	root.get_texture().get_image().save_png(_base + ".png")
	print("saved, minimap turn: %s" % _hud.minimap().next_turn_text())
	return true
