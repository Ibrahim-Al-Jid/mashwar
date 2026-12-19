class_name Settings
extends RefCounted
## The player's settings, in a file of their own beside the save: the clock mode and the night
## brightness today, the rest as they are built.
##
## A setting is written the moment it changes, so a player who closes the app without saving a
## game still finds the settings screen the way he left it. The day itself is not stored here:
## the clock's mode is part of the save (D-024), and the two are kept in step at boot rather than
## left to drift.
##
## The brightness multiplies the sun, the moon and the ambient light, which is the number
## SkyLight already carries; nothing in here decides what a dark street looks like.

const PATH := "user://mashwar_settings.cfg"
const SECTION := "settings"

## 0.6 is a dim screen at night and 1.6 is a street read in daylight; a player who wants either
## extreme gets it, and nothing in between is refused.
const MIN_BRIGHTNESS := 0.6
const MAX_BRIGHTNESS := 1.6
const DEFAULT_BRIGHTNESS := 1.0

const QUALITY_LOW := 0
const QUALITY_MEDIUM := 1
const QUALITY_HIGH := 2
const QUALITY_AUTO := 3
const QUALITY_NAMES := ["Low", "Medium", "High", "Auto"]
const INPUT_MODES := ["auto", "touch", "gamepad"]

var clock_mode := GameClock.Mode.GAME
var brightness := DEFAULT_BRIGHTNESS
## The quality tier: 0 low, 1 medium, 2 high, 3 auto. Auto is the default because the first run
## on an unknown phone should choose for itself; phase 9 reads this to pick the tier.
var quality := QUALITY_AUTO
## Which controls are offered: "auto" shows the touch pad unless a gamepad is connected, "touch"
## always shows it, "gamepad" never does.
var input_mode := "auto"
var steer_sensitivity := Controls.DEFAULT_SENSITIVITY
var invert_steering := false
var vibration := true
## The language every screen draws in. Arabic on a fresh install; English is the other choice.
var language := Locale.DEFAULT
## The radio is off until a player turns it on, and the station he left it on is remembered.
var radio_on := false
var radio_station := 0
## The city's own sound, on unless a player turns it off: 7.2's five calls and the street beds.
var ambience_on := true
## The first-shift guide runs until the player says he does not need it, or until he has finished a
## first shift; either way it is not shown again.
var guide_on := true
var path := PATH


## Read the settings file, or keep the defaults when there is none. A file that cannot be read is
## the first run, not an error a player should see.
func read(file_path: String = PATH) -> void:
	path = file_path
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return
	set_clock_mode(GameClock.Mode.DEVICE if String(config.get_value(SECTION, "clock_mode", "game")) == "device" else GameClock.Mode.GAME)
	set_brightness(float(config.get_value(SECTION, "brightness", DEFAULT_BRIGHTNESS)))
	radio_on = bool(config.get_value(SECTION, "radio_on", false))
	radio_station = maxi(int(config.get_value(SECTION, "radio_station", 0)), 0)
	ambience_on = bool(config.get_value(SECTION, "ambience_on", true))
	guide_on = bool(config.get_value(SECTION, "guide_on", true))
	set_quality(int(config.get_value(SECTION, "quality", QUALITY_AUTO)))
	set_input_mode(String(config.get_value(SECTION, "input_mode", "auto")))
	set_steer_sensitivity(float(config.get_value(SECTION, "steer_sensitivity", Controls.DEFAULT_SENSITIVITY)))
	set_invert_steering(bool(config.get_value(SECTION, "invert_steering", false)))
	set_vibration(bool(config.get_value(SECTION, "vibration", true)))
	set_language(String(config.get_value(SECTION, "language", Locale.DEFAULT)))


## Write every setting back. Called on each change, so there is no separate "apply" step a player
## can leave undone, and no half-written file: the values are set on a fresh ConfigFile each time.
func write(file_path: String = "") -> void:
	if file_path != "":
		path = file_path
	var config := ConfigFile.new()
	config.set_value(SECTION, "clock_mode", "device" if clock_mode == GameClock.Mode.DEVICE else "game")
	config.set_value(SECTION, "brightness", brightness)
	config.set_value(SECTION, "radio_on", radio_on)
	config.set_value(SECTION, "radio_station", radio_station)
	config.set_value(SECTION, "ambience_on", ambience_on)
	config.set_value(SECTION, "guide_on", guide_on)
	config.set_value(SECTION, "quality", quality)
	config.set_value(SECTION, "input_mode", input_mode)
	config.set_value(SECTION, "steer_sensitivity", steer_sensitivity)
	config.set_value(SECTION, "invert_steering", invert_steering)
	config.set_value(SECTION, "vibration", vibration)
	config.set_value(SECTION, "language", language)
	config.save(path)


## What the radio is doing, kept the way the clock's mode is kept: set and written at once.
func set_radio(on: bool, station: int) -> void:
	radio_on = on
	radio_station = maxi(station, 0)


## The radio's two keys on their own: the file is read back first, so a radio that saves while the
## clock or the brightness has moved on does not put the old values back.
func write_radio(file_path: String = "") -> void:
	if file_path != "":
		path = file_path
	var config := ConfigFile.new()
	config.load(path)
	config.set_value(SECTION, "radio_on", radio_on)
	config.set_value(SECTION, "radio_station", radio_station)
	config.save(path)


## The city's sound on or off, kept with the rest: a player who turns the street off does not want
## to turn it off again on the next drive.
func set_ambience(on: bool) -> void:
	ambience_on = on


## Whether the first-shift guide is still wanted. Kept in the settings file rather than the save so
## a player who starts a new game is not taught the same three lines again.
func set_guide_on(on: bool) -> void:
	guide_on = on


func set_clock_mode(value: int) -> void:
	clock_mode = GameClock.Mode.DEVICE if value == GameClock.Mode.DEVICE else GameClock.Mode.GAME


## The brightness a player asked for, held inside the range the screen offers.
func set_brightness(value: float) -> float:
	brightness = clampf(value, MIN_BRIGHTNESS, MAX_BRIGHTNESS)
	return brightness


## "game" or "device", the way the clock names its own modes.
func clock_mode_name() -> String:
	return "device" if clock_mode == GameClock.Mode.DEVICE else "game"


## The quality tier, held inside the four the game has. An unknown number is not a tier: it reads
## as auto rather than as a fifth thing nobody draws.
func set_quality(value: int) -> int:
	quality = clampi(value, QUALITY_LOW, QUALITY_AUTO)
	return quality


func quality_name() -> String:
	return String(QUALITY_NAMES[clampi(quality, QUALITY_LOW, QUALITY_AUTO)])


## Which controls are offered. An unknown word is not a mode, so it lands on auto.
func set_input_mode(value: String) -> String:
	input_mode = value if INPUT_MODES.has(value) else "auto"
	return input_mode


func set_steer_sensitivity(value: float) -> float:
	steer_sensitivity = clampf(value, Controls.MIN_SENSITIVITY, Controls.MAX_SENSITIVITY)
	return steer_sensitivity


func set_invert_steering(value: bool) -> void:
	invert_steering = value


func set_vibration(value: bool) -> void:
	vibration = value


## The language, held to the two the game is written in. An unknown code is not a language, so it
## lands on the one the game opens in rather than on a third nobody draws.
func set_language(code: String) -> String:
	language = code if Locale.LANGUAGES.has(code) else Locale.DEFAULT
	return language


## What the controls are asking for this frame with the player's sensitivity and invert applied,
## so a caller never has to remember to pass them.
func controls() -> Dictionary:
	return Controls.state(steer_sensitivity, invert_steering)


## "100%", what the slider reads out.
func brightness_text() -> String:
	return "%d%%" % int(round(brightness * 100.0))


func clear() -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
