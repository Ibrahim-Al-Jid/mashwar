class_name GameClock
extends RefCounted
## The game day: one real hour long, or the device's own clock, and the mode is saved.
##
## D-024. A game hour is two and a half real minutes and a game minute is two and a half
## real seconds, so a day is 3600 real seconds. The device mode makes the city keep the hour
## the phone keeps: the clock is read from the device instead of integrated, which is why the
## mode is part of the save rather than a session setting.
##
## The clock is a plain object with `advance(delta)`, not a node, so a test can run a whole
## day in milliseconds and get the same answer every time.

signal hour_changed(hour: int)
signal half_hour_changed(index: int)
signal minute_changed(minute_of_day: int)

enum Mode { GAME, DEVICE }

const MINUTES_PER_DAY := 1440.0
const REAL_SECONDS_PER_DAY := 3600.0
const REAL_SECONDS_PER_HOUR := 150.0
const MINUTES_PER_REAL_SECOND := MINUTES_PER_DAY / REAL_SECONDS_PER_DAY

var minutes := 420.0
var day := 0
var mode := Mode.GAME
var paused := false
## Set by a test to stand in for the device's clock; negative means read the real one.
var device_minutes_override := -1.0
## How many times the clock has been advanced. The work the clock costs is what the battery
## budget is measured against, so it is counted rather than assumed.
var ticks := 0


## Advance the day. `delta_real` is real seconds, which is what the engine hands a node.
func advance(delta_real: float) -> void:
	if paused:
		return
	ticks += 1
	if mode == Mode.DEVICE:
		_commit(_device_minutes(), true)
	else:
		_commit(minutes + delta_real * MINUTES_PER_REAL_SECOND, true)


func _commit(new_minutes: float, count_rollover: bool) -> void:
	var old_hour := hour()
	var old_half := half_hour_index()
	var old_minute := minute_of_day()
	var wrapped := fposmod(new_minutes, MINUTES_PER_DAY)
	if count_rollover and wrapped < minutes - 1.0:
		day += 1
	minutes = wrapped
	if hour() != old_hour:
		hour_changed.emit(hour())
	if half_hour_index() != old_half:
		half_hour_changed.emit(half_hour_index())
	if minute_of_day() != old_minute:
		minute_changed.emit(minute_of_day())


func _device_minutes() -> float:
	if device_minutes_override >= 0.0:
		return device_minutes_override
	var now := Time.get_time_dict_from_system()
	return float(int(now["hour"]) * 60 + int(now["minute"])) + float(now["second"]) / 60.0


func set_minutes(value: float) -> void:
	_commit(value, false)


## Jump the clock forward without counting a day: what a test and a dev hook use.
func advance_minutes(value: float) -> void:
	_commit(minutes + value, true)


func set_mode(value: int) -> void:
	mode = value
	if mode == Mode.DEVICE:
		_commit(_device_minutes(), false)


func toggle_mode() -> int:
	set_mode(Mode.DEVICE if mode == Mode.GAME else Mode.GAME)
	return mode


func mode_name() -> String:
	return "device" if mode == Mode.DEVICE else "game"


func hour() -> int:
	return int(floor(minutes / 60.0)) % 24


func minute() -> int:
	return int(floor(minutes)) % 60


func minute_of_day() -> int:
	return int(floor(minutes)) % 1440


func hour_fraction() -> float:
	return fposmod(minutes, 60.0) / 60.0


## The index of the half hour we are in, 0 to 47. Everything that reads the density table
## keys off this, so it only changes 48 times a day.
func half_hour_index() -> int:
	return int(floor(minutes / 30.0)) % 48


func clock_text() -> String:
	return "%02d:%02d" % [hour(), minute()]


func is_after(threshold_minutes: float) -> bool:
	return minutes >= threshold_minutes


## Real seconds the game takes to cover a span of game minutes. The inverse of the clock
## rate, so a caller that needs a real deadline does not hard-code 2.5 anywhere.
static func real_seconds_for(game_minutes: float) -> float:
	return game_minutes / MINUTES_PER_REAL_SECOND


func to_dict() -> Dictionary:
	return {"minutes": minutes, "day": day, "mode": mode_name()}


func from_dict(data: Dictionary) -> void:
	if data.is_empty():
		return
	day = int(data.get("day", day))
	mode = Mode.DEVICE if String(data.get("mode", "game")) == "device" else Mode.GAME
	var saved := float(data.get("minutes", minutes))
	if mode == Mode.DEVICE:
		_commit(_device_minutes(), false)
	else:
		_commit(saved, false)
