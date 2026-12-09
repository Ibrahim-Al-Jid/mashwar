extends SceneTree
## The settings screen and the file behind it: the clock's mode and the night's brightness, and the
## assertion that both are still there after a reload.
##   godot --headless --path . --script res://tests/settings_test.gd
## Rendering (not part of the suite, needs a display):
##   MASHWAR_PREVIEW=/tmp/settings.png xvfb-run -a godot --path . --script res://tests/settings_test.gd --resolution 1280x720

const SKY_PATH := "res://data/time/sky.json"
const TEST_PATH := "user://test_mashwar_settings.cfg"

var _checks := 0
var _failures := 0
var _frames := 0
var preview: Control = null


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	# The game opens in Arabic; this file checks the English words, so it asks for them.
	Locale.shared().set_language("en")
	if OS.has_environment("MASHWAR_PREVIEW"):
		root.size = Vector2i(1280, 720)
		var settings := Settings.new()
		settings.read(TEST_PATH)
		var clock := GameClock.new()
		clock.set_minutes(1140.0)
		preview = SettingsScreen.open(root, settings, clock)
		preview.toggle_clock()
		preview.set_brightness(1.15)
		return
	print("== settings test")
	_clear()
	test_defaults()
	test_write_and_reload()
	test_clamp()
	test_screen_clock()
	test_screen_brightness()
	test_reload_through_a_second_screen()
	test_apply_to_the_light()
	test_ambience_setting()
	test_screen_controls()
	_clear()
	print("== settings test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## The controls page: quality, which controls are offered, steering, invert and vibration. Every one
## of them is written the moment it changes, so the checks are on the store and not only the label.
func test_screen_controls() -> void:
	_clear()
	var settings := Settings.new()
	settings.read(TEST_PATH)
	var clock := GameClock.new()
	clock.set_minutes(1140.0)
	var screen := SettingsScreen.open(root, settings, clock)
	check(screen.quality_text() == "Auto", "a fresh install runs the quality tier on auto (%s)" % screen.quality_text())
	var seen: Array = []
	for i in Settings.QUALITY_NAMES.size():
		seen.append(screen.quality_text())
		screen.cycle_quality()
	check(seen == ["Auto", "Low", "Medium", "High"], "the quality button walks all four and wraps (%s)" % str(seen))
	check(settings.quality == Settings.QUALITY_AUTO, "and lands back on auto (%d)" % settings.quality)
	check(screen.controls_text() == "auto", "the controls start on auto (%s)" % screen.controls_text())
	screen.cycle_controls()
	check(settings.input_mode == "touch", "one press offers touch (%s)" % settings.input_mode)
	screen.cycle_controls()
	check(settings.input_mode == "gamepad", "two presses offer the gamepad (%s)" % settings.input_mode)
	screen.cycle_controls()
	check(settings.input_mode == "auto", "and the third comes back to auto (%s)" % settings.input_mode)
	check(is_equal_approx(screen.set_steer(0.6), 0.6), "the steering slider sets the sensitivity (%.2f)" % settings.steer_sensitivity)
	check(screen.steer_text() == "60%", "and reads back as a percentage (%s)" % screen.steer_text())
	check(screen.toggle_invert(), "the invert toggle turns the steering round")
	check(settings.invert_steering, "and the store has it")
	check(not screen.toggle_vibration(), "the vibration toggle turns the buzz off")
	check(not settings.vibration, "and the store has that too")
	var reread := Settings.new()
	reread.read(TEST_PATH)
	check(reread.input_mode == "auto" and is_equal_approx(reread.steer_sensitivity, 0.6) and reread.invert_steering and not reread.vibration,
		"every one of them survives a restart")
	screen.queue_free()


func _clear() -> void:
	var settings := Settings.new()
	settings.path = TEST_PATH
	settings.clear()


## A first run, with no file yet, is the game's own defaults.
func test_defaults() -> void:
	var settings := Settings.new()
	settings.read(TEST_PATH)
	check(settings.clock_mode == GameClock.Mode.GAME, "a fresh settings file starts on game time (%s)" % settings.clock_mode_name())
	check(is_equal_approx(settings.brightness, 1.0), "and at full brightness (%.2f)" % settings.brightness)
	check(settings.brightness_text() == "100%", "which reads 100 percent (%s)" % settings.brightness_text())


## The gate item: what a player sets is still there when the app is started again.
func test_write_and_reload() -> void:
	var settings := Settings.new()
	settings.read(TEST_PATH)
	settings.set_clock_mode(GameClock.Mode.DEVICE)
	settings.set_brightness(1.35)
	settings.write()
	var again := Settings.new()
	again.read(TEST_PATH)
	check(again.clock_mode == GameClock.Mode.DEVICE, "the clock mode survives a reload (%s)" % again.clock_mode_name())
	check(is_equal_approx(again.brightness, 1.35), "and so does the brightness (%.2f)" % again.brightness)


func test_clamp() -> void:
	var settings := Settings.new()
	settings.read(TEST_PATH)
	check(is_equal_approx(settings.set_brightness(5.0), Settings.MAX_BRIGHTNESS), "a brightness above the range is held at the top (%.2f)" % settings.brightness)
	check(is_equal_approx(settings.set_brightness(0.1), Settings.MIN_BRIGHTNESS), "and one below it at the bottom (%.2f)" % settings.brightness)
	check(settings.brightness_text() == "60%", "which reads 60 percent (%s)" % settings.brightness_text())
	settings.set_brightness(Settings.DEFAULT_BRIGHTNESS)


func test_screen_clock() -> void:
	_clear()
	var settings := Settings.new()
	settings.read(TEST_PATH)
	var clock := GameClock.new()
	clock.set_minutes(1140.0)
	var screen := SettingsScreen.open(root, settings, clock)
	check(screen.clock_mode_text() == "game time", "the toggle reads the mode the clock is in (%s)" % screen.clock_mode_text())
	check(screen.clock_now_text() == "day 1, 19:00", "and the card says which hour it is (%s)" % screen.clock_now_text())
	var mode := screen.toggle_clock()
	check(mode == GameClock.Mode.DEVICE and clock.mode == GameClock.Mode.DEVICE, "pressing the toggle puts the clock on phone time")
	check(screen.clock_mode_text() == "phone time", "and the button says so (%s)" % screen.clock_mode_text())
	check(screen.mode_note_text() == "The city keeps the hour your phone keeps.", "with the note that says what that means (%s)" % screen.mode_note_text())
	var on_disk := Settings.new()
	on_disk.read(TEST_PATH)
	check(on_disk.clock_mode == GameClock.Mode.DEVICE, "and the store wrote it without waiting to be closed (%s)" % on_disk.clock_mode_name())
	screen.close()


func test_screen_brightness() -> void:
	_clear()
	var settings := Settings.new()
	settings.read(TEST_PATH)
	var clock := GameClock.new()
	clock.set_minutes(1140.0)
	var screen := SettingsScreen.open(root, settings, clock)
	check(screen.brightness_text() == "100%", "the slider starts at the default (%s)" % screen.brightness_text())
	var held := screen.set_brightness(1.25)
	check(is_equal_approx(held, 1.25), "the value the screen holds is the one it was given (%.2f)" % held)
	check(screen.brightness_text() == "125%", "and the number beside the slider follows it (%s)" % screen.brightness_text())
	check(is_equal_approx(screen.brightness_value(), 1.25), "the store holds it too (%.2f)" % screen.brightness_value())
	var on_disk := Settings.new()
	on_disk.read(TEST_PATH)
	check(is_equal_approx(on_disk.brightness, 1.25), "and it is on disk at once (%.2f)" % on_disk.brightness)
	screen.close()


## A second run: a new store, a new clock and a new screen, from the file the first one wrote.
func test_reload_through_a_second_screen() -> void:
	_clear()
	var first := Settings.new()
	first.read(TEST_PATH)
	first.set_clock_mode(GameClock.Mode.DEVICE)
	first.set_brightness(1.25)
	first.write()
	var settings := Settings.new()
	settings.read(TEST_PATH)
	var clock := GameClock.new()
	var screen := SettingsScreen.open(root, settings, clock)
	check(screen.clock_mode_text() == "phone time", "a reloaded screen opens on the mode that was set (%s)" % screen.clock_mode_text())
	check(screen.brightness_text() == "125%", "and on the brightness that was set (%s)" % screen.brightness_text())
	var mode := screen.toggle_clock()
	check(mode == GameClock.Mode.GAME and clock.mode == GameClock.Mode.GAME, "and it toggles back to game time")
	var again := Settings.new()
	again.read(TEST_PATH)
	check(again.clock_mode == GameClock.Mode.GAME, "which the store kept as well (%s)" % again.clock_mode_name())
	screen.close()


## The brightness reaches the light: the sun, the moon and the ambient are all multiplied by it.
func test_apply_to_the_light() -> void:
	_clear()
	var settings := Settings.new()
	settings.read(TEST_PATH)
	var clock := GameClock.new()
	clock.set_minutes(720.0)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SKY_PATH))
	var sky := SkyLight.new()
	root.add_child(sky)
	sky.setup(data, clock)
	sky.brightness = 1.0
	sky.refresh(true, 720.0)
	var before := sky.sun.light_energy
	var screen := SettingsScreen.open(root, settings, clock, sky)
	screen.set_brightness(1.4)
	check(is_equal_approx(sky.brightness, 1.4), "the sky carries the brightness the player set (%.2f)" % sky.brightness)
	check(absf(sky.sun.light_energy - before * 1.4) < 0.01, "and the noon sun is that much brighter (%.3f from %.3f)" % [sky.sun.light_energy, before])
	check(absf(sky.world_environment.environment.ambient_light_energy - 1.4) < 0.01, "and so is the ambient light (%.2f)" % sky.world_environment.environment.ambient_light_energy)
	screen.close()
	sky.queue_free()


## The city's sound is on unless a player turns it off, and the answer survives the file: a player
## who turned the street off once does not want to turn it off again on the next drive.
func test_ambience_setting() -> void:
	var settings := Settings.new()
	settings.read(TEST_PATH)
	check(settings.ambience_on, "the city's sound is on by default")
	settings.set_ambience(false)
	settings.write()
	var again := Settings.new()
	again.read(TEST_PATH)
	check(not again.ambience_on, "and stays off across a reload")
	settings.set_ambience(true)
	settings.write()
	var third := Settings.new()
	third.read(TEST_PATH)
	check(third.ambience_on, "and comes back on when the player turns it back on")


func _process(_delta: float) -> bool:
	if not OS.has_environment("MASHWAR_PREVIEW"):
		return false
	_frames += 1
	if _frames < 5:
		return false
	if _frames == 5:
		var image := root.get_texture().get_image()
		var path := OS.get_environment("MASHWAR_PREVIEW")
		var error := image.save_png(path)
		print("saved %dx%d, error %d" % [image.get_width(), image.get_height(), error])
		quit(0)
	return false
