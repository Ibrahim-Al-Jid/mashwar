extends SceneTree
## The announcement and the platform ambience, held to the number that makes them distinguishable:
## the call has to sit clearly above the bed it plays over, and the two have to occupy different
## bands. Both sides are measured out of the pack's own register rather than guessed: a recording's
## A-weighted level and its spectral centre are in data/audio/pack.json, and the tables say what the
## mix does to them.
##
## What this cannot measure is the screen: Godot 4.7 pauses the audio driver when an Android app loses
## focus, and AudioServer has no setting for it, so "with the screen off" is not a property of this
## build at all. That is recorded in docs/PHASES.md rather than claimed here.

const SEPARATION_DB := 6.0

var _checks := 0
var _failures := 0
var _ran := false


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var data: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	return data if typeof(data) == TYPE_DICTIONARY else {}


## A slot's measured facts from the pack register.
func _measured(slot: String) -> Dictionary:
	var pack := _json("res://data/audio/pack.json")
	for entry in pack.get("files", []):
		if String((entry as Dictionary).get("slot", "")) == slot:
			return (entry as Dictionary).get("measured", {})
	return {}


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	print("== station call mix test")
	AudioDirector.ensure()
	var ambience := _json("res://data/audio/ambience.json")
	var metro := _json("res://data/audio/metro.json")
	var call_db := float((ambience.get("calls", {}) as Dictionary).get("db", -12.0))
	var platform_db := float(metro.get("platform_db", -22.0))
	var bus := AudioDirector.trim(AudioDirector.AMBIENCE)
	var call := _measured("call")
	var platform := _measured("platform")
	check(not call.is_empty() and not platform.is_empty(), "both recordings are in the pack register")
	if call.is_empty() or platform.is_empty():
		quit(1)
		return false
	var call_level := float(call.get("a_weighted_rms_dbfs", -40.0)) + call_db + bus
	var platform_level := float(platform.get("a_weighted_rms_dbfs", -40.0)) + platform_db + bus
	var separation := call_level - platform_level
	var call_centre := float(call.get("centroid_hz", 0.0))
	var platform_centre := float(platform.get("centroid_hz", 0.0))
	print("      call %.1f dBFS A-weighted in the mix (table %.1f dB), platform bed %.1f dBFS (table %.1f dB)" % [
		call_level, call_db, platform_level, platform_db])
	print("      separation %.1f dB; spectral centres %.0f Hz and %.0f Hz" % [separation, call_centre, platform_centre])
	check(separation >= SEPARATION_DB, "the call sits at least %.0f dB above the platform bed it plays over (%.1f dB)" % [SEPARATION_DB, separation])
	check(call_centre > platform_centre, "and it is the brighter of the two, so the two are not the same sound (%.0f Hz against %.0f Hz)" % [call_centre, platform_centre])
	check(call_db > platform_db, "the call's own level is set above the platform's in the tables (%.1f against %.1f)" % [call_db, platform_db])
	print("== station call mix test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
	return false
