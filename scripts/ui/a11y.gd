class_name A11y
extends RefCounted
## The accessibility settings, in a file of their own beside the save and the settings.
##
## Nothing here decides what a screen looks like: it holds the player's choices and the few
## small sums that turn them into numbers a screen can use, so the same choice reads the same
## way on every screen. A screen asks for `text_size`, `night_alpha` or `pad_offset`, and the
## choice is applied in one place rather than re-decided in each file.
##
## The file is written the moment a setting changes, so a player who closes the app without
## saving a game still finds the screen the way he left it.

## A choice was made, so whatever draws it can redraw: the text on every screen, the dim over the
## road, the pad on the other side. One signal rather than each caller knowing what to refresh.
signal changed

const PATH := "user://accessibility.json"
## Three steps, because a slider is a thing to fiddle with and a step is a thing to choose.
const TEXT_STEPS: Array[float] = [1.0, 1.25, 1.5]
const TEXT_NAMES := ["normal", "large", "largest"]
## The darkest the night slider goes. It dims the screen; it never blacks it out, because a
## player who cannot see the road has not made the game easier to play.
const NIGHT_FLOOR := 0.45

static var _shared: A11y = null

var text_step := 0
## 1.0 is a bright screen, 0.0 is the floor. The overlay's alpha is what a screen draws.
var night := 1.0
var haptics := true
var reduced_motion := false
var hold_to_interact := false
var left_handed := false
var flash_limit := true
## Every sound the player has to act on also has a line of words: a player with the sound off still
## learns that a job was offered, that the cargo took a hit, or that the tank is nearly dry.
var cues := true


static func shared() -> A11y:
	if _shared == null:
		_shared = A11y.new()
		_shared.load_from_disk()
	return _shared


## Which of the three steps is in force, and what it multiplies a font size by.
func text_scale() -> float:
	return TEXT_STEPS[clampi(text_step, 0, TEXT_STEPS.size() - 1)]


func text_name() -> String:
	return TEXT_NAMES[clampi(text_step, 0, TEXT_NAMES.size() - 1)]


## A font size with the player's step applied. Never below 1: a size of 0 is a label nobody can
## read, which is the opposite of what this file is for.
func text_size(base: int) -> int:
	return maxi(1, int(round(float(base) * text_scale())))


## The alpha of the night dim: 0.0 on a bright screen, NIGHT_FLOOR's worth at the darkest.
func night_alpha() -> float:
	return (1.0 - clampf(night, 0.0, 1.0)) * NIGHT_FLOOR


## Where a corner button sits once the player has chosen a hand. A left-handed player gets the
## pad on the other side of the screen, so every offset is measured from the other edge.
func pad_offset(from_left: Vector2, screen_x: float) -> Vector2:
	if not left_handed:
		return from_left
	var mirrored := from_left
	if is_zero_approx(from_left.x):
		return mirrored
	mirrored.x = screen_x - from_left.x
	return mirrored


## Every font size under `root` with the player's step applied. A screen sets its sizes once, in
## the numbers it wants at normal text, and this multiplies them; the size it asked for is kept on
## the control so a second call with a different step does not multiply the first one again.
func restyle(root: Node) -> void:
	if root == null:
		return
	var scale := text_scale()
	for child in root.get_children():
		restyle(child)
	var control := root as Control
	if control == null:
		return
	if not control.has_meta("a11y_base_font_size"):
		var current := control.get_theme_font_size("font_size")
		if current <= 0:
			return
		control.set_meta("a11y_base_font_size", current)
	var base := int(control.get_meta("a11y_base_font_size"))
	control.add_theme_font_size_override("font_size", maxi(1, int(round(float(base) * scale))))


## The dim the night slider draws, as a layer a screen can put over itself. It takes no presses, so
## a dimmed screen still plays.
func dim_overlay() -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.name = "NightDim"
	layer.layer = 120
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.0, 0.0, 0.0, night_alpha())
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	return layer


## The next step, so one button can walk the three of them and say where it is.
func cycle_text() -> void:
	text_step = (text_step + 1) % TEXT_STEPS.size()


## The setters below are the only way a screen changes a choice: each one writes the file at once,
## so a player who closes the app still finds the screen the way he left it, and each one says so
## out loud so the game can apply it without the screen knowing who is listening.
func set_text_step(step: int) -> int:
	text_step = clampi(step, 0, TEXT_STEPS.size() - 1)
	_announce()
	return text_step


func set_night(value: float) -> float:
	night = clampf(value, 0.0, 1.0)
	_announce()
	return night


func set_haptics(on: bool) -> bool:
	haptics = on
	_announce()
	return haptics


func set_reduced_motion(on: bool) -> bool:
	reduced_motion = on
	_announce()
	return reduced_motion


func set_hold_to_interact(on: bool) -> bool:
	hold_to_interact = on
	_announce()
	return hold_to_interact


func set_left_handed(on: bool) -> bool:
	left_handed = on
	_announce()
	return left_handed


func set_flash_limit(on: bool) -> bool:
	flash_limit = on
	_announce()
	return flash_limit


func set_cues(on: bool) -> bool:
	cues = on
	_announce()
	return cues


## A flash is allowed or it is not. The limit is about strobe-like repetition rather than about any
## brightness at all: one payout flash is feedback, ten a second is a hazard.
var _last_flash_ms := -100000


func allow_flash(min_gap_ms: int = 700) -> bool:
	if not flash_limit:
		return true
	var now := Time.get_ticks_msec()
	if now - _last_flash_ms < min_gap_ms:
		return false
	_last_flash_ms = now
	return true


func _announce() -> void:
	save_to_disk()
	changed.emit()


func to_dict() -> Dictionary:
	return {
		"text_step": text_step,
		"night": night,
		"haptics": haptics,
		"reduced_motion": reduced_motion,
		"hold_to_interact": hold_to_interact,
		"left_handed": left_handed,
		"flash_limit": flash_limit,
		"cues": cues,
	}


func from_dict(data: Dictionary) -> void:
	text_step = clampi(int(data.get("text_step", 0)), 0, TEXT_STEPS.size() - 1)
	night = clampf(float(data.get("night", 1.0)), 0.0, 1.0)
	haptics = bool(data.get("haptics", true))
	reduced_motion = bool(data.get("reduced_motion", false))
	hold_to_interact = bool(data.get("hold_to_interact", false))
	left_handed = bool(data.get("left_handed", false))
	flash_limit = bool(data.get("flash_limit", true))
	cues = bool(data.get("cues", true))


func save_to_disk() -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file == null:
		push_warning("A11y: cannot write %s" % PATH)
		return
	file.store_string(JSON.stringify(to_dict(), "\t"))
	file.close()


func load_from_disk() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var file := FileAccess.open(PATH, FileAccess.READ)
	if file == null:
		return
	var data: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if data is Dictionary:
		from_dict(data)
