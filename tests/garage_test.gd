extends SceneTree
## The garage the player actually opens (PLAN 5.4): a vehicle that is not in the yard has to be
## bought, a purchase that cannot be paid for changes nothing and says what is missing, and a
## vehicle that is in the yard is driven by pressing it. The old call that passes only the current
## vehicle id still switches freely, so a world that has not been updated keeps working.
##   godot --headless --path . --script res://tests/garage_test.gd

var _checks := 0
var _failures := 0
var _frames := 0
var _done := false


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	Locale.shared().set_language("en")
	if OS.has_environment("MASHWAR_PREVIEW"):
		_preview()
		return
	print("== garage test")


## A node added in _initialize is not ready until the tree has processed a frame, and the garage
## builds itself in _ready, so the checks wait for that frame rather than reaching into a null panel.
func _process(_delta: float) -> bool:
	_frames += 1
	if OS.has_environment("MASHWAR_PREVIEW"):
		# The garage builds itself in _ready, which has not run on the frame _initialize ends in.
		if _frames == 2:
			_preview_open()
		if _frames >= 8:
			_preview_save()
		return false
	if _frames < 2 or _done:
		return false
	_done = true
	_free_mode()
	_with_a_wallet()
	print("== garage test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
	return false


func _garage() -> Array:
	var garage := Garage.new()
	root.add_child(garage)
	var chosen: Array = []
	garage.chosen.connect(func(id: String) -> void: chosen.append(id))
	return [garage, chosen]


## The call main.gd makes today: no wallet, so every vehicle is still free to sit in.
func _free_mode() -> void:
	var pair := _garage()
	var garage: Garage = pair[0]
	var chosen: Array = pair[1]
	garage.open("tuk_tuk")
	check(garage.visible, "the garage opens")
	garage.press("microbus")
	check(chosen == ["microbus"], "with no wallet behind it, a vehicle is still chosen freely (%s)" % str(chosen))
	check(not garage.visible, "and the garage closes on the choice")
	garage.queue_free()


func _with_a_wallet() -> void:
	var state := GameState.new()
	state.money = 5000.0
	var shift := Shift.new()
	shift.start(Shift.WAKE_MINUTES, 0)
	var pair := _garage()
	var garage: Garage = pair[0]
	var chosen: Array = pair[1]
	garage.open_for(state, shift)
	check(garage.status_text().is_empty(), "the garage opens with nothing to say")
	garage.press("microbus")
	check(chosen.is_empty(), "a vehicle he cannot pay for is not chosen")
	check(garage.visible, "and the garage stays open")
	check(garage.status_text() == "You need 21000.00 more for that.", "and says what is missing (%s)" % garage.status_text())
	check(is_equal_approx(state.money, 5000.0), "and takes nothing from the wallet")
	check(not state.owned.has("microbus"), "and buys nothing")
	garage.press("tuk_tuk")
	check(chosen == ["tuk_tuk"], "the vehicle he owns is chosen (%s)" % str(chosen))
	check(not garage.visible, "and the garage closes on it")
	# A purchase he can afford: bought, kept, and not driven until he presses it again.
	state.money = 7000.0
	chosen.clear()
	garage.open_for(state, shift)
	garage.press("motorcycle")
	check(state.owned.has("motorcycle"), "7000 EGP buys the motorcycle")
	check(is_equal_approx(state.money, 1000.0), "the wallet drops by the price (%.2f)" % state.money)
	check(is_equal_approx(shift.purchases, 6000.0), "and the day's ledger has it (%.2f)" % shift.purchases)
	check(chosen.is_empty(), "buying it does not drive it")
	check(garage.visible, "the garage stays open after a purchase")
	check(garage.status_text() == "Bought for 6000 EGP. Press it again to drive it.", "and says what to do next (%s)" % garage.status_text())
	garage.press("motorcycle")
	check(chosen == ["motorcycle"], "pressing it again drives it (%s)" % str(chosen))
	check(not garage.visible, "and closes the garage")
	check(state.vehicle_id == "tuk_tuk", "the swap itself is the world's, not the garage's (%s)" % state.vehicle_id)
	garage.queue_free()


## Rendering, not part of the suite (needs a display):
##   MASHWAR_PREVIEW=/tmp/garage_picker.png xvfb-run -a godot --path . --script res://tests/garage_test.gd --resolution 1280x720
var _preview_garage: Garage = null


func _preview() -> void:
	pass


func _preview_open() -> void:
	var state := GameState.new()
	state.money = 5000.0
	var shift := Shift.new()
	shift.start(Shift.WAKE_MINUTES, 0)
	var garage := Garage.new()
	root.add_child(garage)
	_preview_garage = garage
	garage.open_for(state, shift)
	garage.press("microbus")


func _preview_save() -> void:
	var image := root.get_texture().get_image()
	var path := OS.get_environment("MASHWAR_PREVIEW")
	if path.is_empty():
		path = "user://garage_picker_preview.png"
	var error := image.save_png(path)
	print("saved %dx%d, error %d" % [image.get_width(), image.get_height(), error])
	quit(0)
