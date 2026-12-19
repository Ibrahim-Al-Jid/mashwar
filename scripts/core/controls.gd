class_name Controls
extends RefCounted
## One place where a keyboard, a gamepad and the touch pad become the same four numbers.
##
## The game used to read raw keys from wherever it needed them, which is why a gamepad could not
## drive it at all: there was nothing to bind a pad to. Every control is an InputMap action now,
## installed once at boot, and the reading side asks this file rather than the keyboard. Touch
## stays where it is (the on-screen pad already produces these numbers) and is mixed in by the
## caller, because only the caller knows whether the pad is on screen.
##
## The steering sensitivity and the invert toggle are applied here, once, so the driving code never
## has to remember them.

const DEADZONE := 0.18
const DEFAULT_SENSITIVITY := 1.0
const MIN_SENSITIVITY := 0.4
const MAX_SENSITIVITY := 1.2

## The actions the game plays with, and the pad button each one answers to where a pad has a
## button for it. The sticks are bound as axes below.
const ACTIONS := {
	"drive_accelerate": [KEY_W, KEY_UP],
	"drive_brake": [KEY_S, KEY_DOWN],
	"steer_left": [KEY_A, KEY_LEFT],
	"steer_right": [KEY_D, KEY_RIGHT],
	"handbrake": [KEY_SPACE],
	"interact": [KEY_E],
	"enter_exit": [KEY_F],
	"reset_vehicle": [KEY_R],
	"horn": [KEY_H],
}

const PAD_BUTTONS := {
	"handbrake": JOY_BUTTON_B,
	"interact": JOY_BUTTON_A,
	"enter_exit": JOY_BUTTON_LEFT_SHOULDER,
	"reset_vehicle": JOY_BUTTON_Y,
	"horn": JOY_BUTTON_X,
}

## The stick axes, in Godot's numbering: 0 is the left stick across, 1 is the left stick down, and
## 4 and 5 are the triggers. A trigger reads 0 to 1, which is why it is used as a strength and the
## stick as a direction.
const AXIS_STEER := 0
const AXIS_THROTTLE := 1
const AXIS_LEFT_TRIGGER := 4
const AXIS_RIGHT_TRIGGER := 5

static var _installed := false
## Where a stick's position comes from. A pad in a hand is `Input.get_joy_axis`; a test has no pad,
## so it sets this to a function of its own and the composition below - deadzone, sensitivity,
## invert, trigger as strength - is exercised on the numbers a pad would give it.
static var axis_source: Callable = Callable()


## Put every action in the InputMap once. Adding an action that already exists would drop whatever
## a player has rebound, so this only ever fills in what is missing.
static func install() -> void:
	if _installed:
		return
	for action in ACTIONS.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key in ACTIONS[action]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			if not _has_key(action, key):
				InputMap.action_add_event(action, event)
		if PAD_BUTTONS.has(action):
			if not _has_button(action, PAD_BUTTONS[action]):
				var button := InputEventJoypadButton.new()
				button.button_index = PAD_BUTTONS[action]
				InputMap.action_add_event(action, button)
	# The interface's own actions. Godot ships them bound to a keyboard and, on most builds, to a
	# pad; the menus rely on them for every page, so the pad's side is guaranteed here rather than
	# assumed - a build whose defaults left B out is a game a pad cannot close a page in.
	_ensure_action("ui_cancel", JOY_BUTTON_B)
	_ensure_action("ui_accept", JOY_BUTTON_A)
	_ensure_action("ui_up", JOY_BUTTON_DPAD_UP)
	_ensure_action("ui_down", JOY_BUTTON_DPAD_DOWN)
	_ensure_action("ui_left", JOY_BUTTON_DPAD_LEFT)
	_ensure_action("ui_right", JOY_BUTTON_DPAD_RIGHT)
	# The sticks and the triggers are axes, so they are read as strengths rather than bound as
	# separate events: a direction and a strength is what the driving code wants.
	for action in ["steer_left", "steer_right", "drive_accelerate", "drive_brake"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	_installed = true


## Make sure an interface action answers to a pad button, adding the button if the action does not
## already carry it.
static func _ensure_action(action: String, button_index: int) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	if _has_button(action, button_index):
		return
	var event := InputEventJoypadButton.new()
	event.button_index = button_index
	InputMap.action_add_event(action, event)


static func _has_key(action: String, key: int) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey and (event as InputEventKey).physical_keycode == key:
			return true
	return false


static func _has_button(action: String, index: int) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == index:
			return true
	return false


## What the controls are asking for this frame, in the same shape the touch pad already produces.
## `sensitivity` and `invert` come from the player's settings; passing nothing uses the defaults.
static func state(sensitivity: float = DEFAULT_SENSITIVITY, invert: bool = false) -> Dictionary:
	install()
	var forward := maxf(Input.get_action_strength("drive_accelerate"), _trigger(AXIS_RIGHT_TRIGGER))
	var back := maxf(Input.get_action_strength("drive_brake"), _trigger(AXIS_LEFT_TRIGGER))
	var across := Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
	var stick := _axis(AXIS_STEER)
	if absf(stick) > absf(across):
		across = stick
	var steer := clampf(across * clampf(sensitivity, MIN_SENSITIVITY, MAX_SENSITIVITY), -1.0, 1.0)
	if invert:
		steer = -steer
	return {
		"throttle": clampf(forward, 0.0, 1.0),
		"brake": clampf(back, 0.0, 1.0),
		"steer": steer,
		"braking": back > 0.5 or Input.is_action_pressed("handbrake"),
		"interact": Input.is_action_pressed("interact"),
		"handbrake": Input.is_action_pressed("handbrake"),
		"reset": Input.is_action_pressed("reset_vehicle"),
	}


## A stick's position on one axis, with the deadzone applied so a worn stick at rest does not
## steer the vehicle.
static func _axis(axis: int) -> float:
	var value: float = Input.get_joy_axis(0, axis) if not axis_source.is_valid() else float(axis_source.call(axis))
	return 0.0 if absf(value) < DEADZONE else value


## A trigger's pull as a 0 to 1 strength. Godot reports a trigger as 0 when it is released and 1
## when it is held, and a pad that reports its rest as -1 lands on the same zero through the clamp.
static func _trigger(axis: int) -> float:
	var raw: float = Input.get_joy_axis(0, axis) if not axis_source.is_valid() else float(axis_source.call(axis))
	var value := clampf(raw, 0.0, 1.0)
	return 0.0 if value < DEADZONE else value


## Rumble, gated by the player's toggle. A pad that is not there is not an error: the call is
## allowed to do nothing.
static func rumble(strength: float, seconds: float, enabled: bool = true) -> void:
	if not enabled:
		return
	var weak := clampf(strength, 0.0, 1.0)
	Input.start_joy_vibration(0, weak * 0.6, weak, maxf(seconds, 0.0))


## Whether the on-screen pad should be on screen at all: always on touch, never on gamepad, and on
## auto only when no pad is plugged in, because a phone with a pad in it does not need one drawn
## over the road.
static func wants_touch_pad(mode: String) -> bool:
	if mode == "touch":
		return true
	if mode == "gamepad":
		return false
	return Input.get_connected_joypads().is_empty()


## Which actions a pad can reach, for the settings screen and for the test that says a pad can
## play the whole game.
static func pad_reachable() -> Array:
	var out: Array = []
	for action in ACTIONS.keys():
		var reachable := PAD_BUTTONS.has(action)
		if not reachable:
			reachable = action in ["steer_left", "steer_right", "drive_accelerate", "drive_brake"]
		if reachable:
			out.append(action)
	return out


static func keyboard_reachable() -> Array:
	return ACTIONS.keys()
