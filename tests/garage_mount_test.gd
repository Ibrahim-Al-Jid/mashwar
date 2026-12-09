extends SceneTree
## The garage the player sees is the phase 5 screen, mounted the way main.gd mounts it: state,
## levels, the vehicle ids from VehicleSpec, and the chosen() signal the picker also emits. This
## checks that mounting it that way produces a screen with cards and a status line, and that a
## vehicle starts with nothing bought.
##   godot --headless --path . --script res://tests/garage_mount_test.gd

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	# The game opens in Arabic; this file checks the English words, so it asks for them.
	Locale.shared().set_language("en")
	print("== garage mount test")
	var host := Node.new()
	root.add_child(host)
	var state := GameState.new()
	var levels := UpgradeLevels.new()
	var ids := VehicleSpec.ids()
	check(ids.size() >= 3, "the vehicle ids come from the spec table (%d)" % ids.size())
	var screen := GarageScreen.open(host, state, levels, ids)
	check(screen != null, "the garage screen mounts from the static call main.gd uses")
	if screen == null:
		print("== garage mount test: %d failures" % _failures)
		quit(1)
		return
	check(not screen.cards().is_empty(), "the screen lists a card per vehicle (%d)" % screen.cards().size())
	check(screen.status_text() == "", "the status line is empty until the first action")
	check(screen.selected_vehicle() != "", "a vehicle is selected when it opens (%s)" % screen.selected_vehicle())
	var upgrade_ids := Upgrades.ids()
	check(not upgrade_ids.is_empty(), "the upgrade table has entries (%d)" % upgrade_ids.size())
	if not upgrade_ids.is_empty():
		var upgrade_id := String(upgrade_ids[0])
		var level := levels.level_of(String(ids[0]), upgrade_id)
		check(level == 0, "nothing is bought to begin with (%s level %d)" % [upgrade_id, level])
		var purchased := levels.purchased(String(ids[0]))
		check(purchased is Dictionary, "the levels answer for a vehicle with nothing bought")
		# The wallet is empty, so the first press has to be refused with a sentence on the screen
		# rather than a silent no-op.
		screen.press(upgrade_id)
		check(screen.status_text() != "", "a refused purchase says why (%s)" % screen.status_text())
	print("== garage mount test: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)
