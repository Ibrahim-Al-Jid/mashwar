extends SceneTree
## One frame of each screen, at the size a phone draws it, so a layout can be looked at rather than
## assumed. It boots the real scene once and asks it for each page in turn.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://scripts/dev/ui_shot.gd \
##       -- board,map,planner /downloads ar 2400 1080
##
## Arguments: comma-separated scenarios, output directory, language, width, height. A scenario is
## one of
##   drive       the road with the overlay and the first-shift guide
##   board       the order card
##   map         the map page with the district line and the station finder
##   network     the metro network page
##   planner     the journey planner on a real two-leg comparison
##   settings    the settings page, scrolled to the accessibility rows
##   credits     the credits page
##   menu        the title screen
##   pause       the pause menu
##   garage      the garage page
##
## A screenshot is evidence, not a test: nothing here asserts. The suite is what says a screen is
## right; this is what says it looks right.

const SETTLE := 18
const AFTER := 10


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var scenarios := String(args[0]).split(",") if args.size() > 0 else PackedStringArray(["drive"])
	var dir := String(args[1]) if args.size() > 1 else "/tmp"
	var language := String(args[2]) if args.size() > 2 else "ar"
	var width := int(args[3]) if args.size() > 3 else 2400
	var height := int(args[4]) if args.size() > 4 else 1080
	root.size = Vector2i(width, height)
	DisplayServer.window_set_size(Vector2i(width, height))
	Locale.shared().set_language(language)
	OS.set_environment("MASHWAR_SKIP_MENU", "1")
	OS.set_environment("MASHWAR_FORCE_TOUCH", "1")

	var packed: PackedScene = load("res://scenes/main.tscn")
	var game: Node = packed.instantiate()
	root.add_child(game)
	for i in SETTLE:
		await process_frame
	# The game sets the language from its own settings at boot; the capture asks for the one it
	# was told to draw in.
	Locale.shared().set_language(language)

	for scenario in scenarios:
		await _open(game, scenario)
		for i in AFTER:
			await process_frame
		var image := root.get_texture().get_image()
		var out := "%s/%s-%s.png" % [dir, scenario, language]
		var error := image.save_png(out)
		print("[ui_shot] %s %s -> %s (%dx%d, %s)" % [scenario, language, out, image.get_width(), image.get_height(), "saved" if error == OK else "error %d" % error])
		_reset(game)
		for i in 4:
			await process_frame
	quit(0)


func _open(game: Node, scenario: String) -> void:
	match scenario:
		"menu":
			game.call("_open_front_door", false)
		"pause":
			game.get("pause_menu").call("open")
		"board":
			game.call("_open_board")
		"map":
			game.call("_open_map", "hud")
		"network":
			game.call("_open_network", "hud")
		"planner":
			game.call("_open_planner", "hud")
		"settings":
			game.call("_open_settings", "pause")
			for i in 6:
				await process_frame
			var page: Node = game.get("settings_screen")
			if page != null and page.has_method("scroll_to_access"):
				page.call("scroll_to_access")
		"credits":
			game.call("_open_credits", "hud")
		"garage":
			game.call("_open_garage")
		_:
			pass


## Back to the road with nothing open, so the next page is captured on its own.
func _reset(game: Node) -> void:
	var screens: ScreenRouter = game.get("screens")
	if screens != null:
		screens.clear()
	var settings: Node = game.get("settings_screen")
	if settings != null:
		settings.call("close")
	var menu: Node = game.get("main_menu")
	if menu != null:
		menu.call("close")
		game.set("main_menu", null)
	var pause: PauseMenu = game.get("pause_menu")
	if pause != null:
		pause.close()
	var garage: Node = game.get("garage_screen")
	if garage != null:
		garage.call("close")
	self.paused = false
