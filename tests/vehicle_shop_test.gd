extends SceneTree
## Buying a vehicle (PLAN 5.4): the price is the spec's, the balance is checked before anything
## moves, a refused purchase changes nothing and says what is missing, a bought vehicle is in the
## yard and is the one being driven, and the yard survives a save from either version.
##   godot --headless --path . --script res://tests/vehicle_shop_test.gd

var _checks := 0
var _failures := 0


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	Locale.shared().set_language("en")
	print("== vehicle shop test")
	_prices()
	_refusals()
	_purchase()
	_boundary()
	_save()
	print("== vehicle shop test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _prices() -> void:
	check(VehicleShop.ids().has("motorcycle") and VehicleShop.ids().has("microbus"), "the garage sells the three vehicles")
	check(is_equal_approx(VehicleShop.price("tuk_tuk"), 0.0), "the tuk-tuk costs nothing, it is the vehicle he starts in")
	check(is_equal_approx(VehicleShop.price("motorcycle"), 6000.0), "the motorcycle is 6000 EGP")
	check(is_equal_approx(VehicleShop.price("microbus"), 26000.0), "the microbus is 26000 EGP")
	var state := GameState.new()
	check(state.owned.size() == 1 and state.owned[0] == "tuk_tuk", "a new player owns exactly the tuk-tuk")
	check(VehicleShop.owned(state, "tuk_tuk"), "and it is his")
	check(not VehicleShop.owned(state, "motorcycle"), "and the motorcycle is not")


func _refusals() -> void:
	var state := GameState.new()
	state.money = 1000.0
	var before := state.money
	var unknown := VehicleShop.buy(state, "helicopter")
	check(not bool(unknown["ok"]), "a vehicle the specs do not have is refused")
	check(String(unknown["reason"]).contains("not a vehicle"), "and the refusal says so")
	var short := VehicleShop.buy(state, "microbus")
	check(not bool(short["ok"]), "a microbus he cannot pay for is refused")
	check(String(short["reason"]) == "You need 25000.00 more for that.", "and the refusal names the shortfall: %s" % String(short["reason"]))
	check(is_equal_approx(state.money, before), "a refused purchase takes nothing")
	check(not state.owned.has("microbus"), "and buys nothing")
	check(is_equal_approx(VehicleShop.short_by(state, "microbus"), 25000.0), "the shortfall the screen shows is the same number")
	check(is_equal_approx(VehicleShop.short_by(state, "motorcycle"), 5000.0), "and it is per vehicle")
	check(is_equal_approx(VehicleShop.short_by(state, "tuk_tuk"), 0.0), "with nothing missing for what he owns")
	var again := VehicleShop.buy(state, "tuk_tuk")
	check(not bool(again["ok"]), "buying what he already owns is refused")
	check(String(again["reason"]) == "That one is already yours.", "and says it is already his")
	check(state.owned.count("tuk_tuk") == 1, "the yard does not gain a second copy")


func _purchase() -> void:
	var state := GameState.new()
	state.money = 7000.0
	var shift := Shift.new()
	shift.start(Shift.WAKE_MINUTES, 0)
	var result := VehicleShop.buy(state, "motorcycle", shift)
	check(bool(result["ok"]), "7000 EGP buys the motorcycle")
	check(is_equal_approx(float(result["charged"]), 6000.0), "the charge is the price")
	check(is_equal_approx(state.money, 1000.0), "the wallet drops by the price: %.2f" % state.money)
	check(is_equal_approx(float(result["money"]), 1000.0), "the result carries the new balance, for the receipt line")
	check(state.owned.has("motorcycle"), "the motorcycle is in the yard")
	check(state.vehicle_id == "tuk_tuk", "and buying it does not move him into it: the world does that")
	check(is_equal_approx(shift.purchases, 6000.0), "the day's ledger has the purchase: %.2f" % shift.purchases)
	check(is_equal_approx(VehicleShop.short_by(state, "motorcycle"), 0.0), "nothing is missing for it any more")
	var twice := VehicleShop.buy(state, "motorcycle", shift)
	check(not bool(twice["ok"]), "buying it a second time is refused")
	check(is_equal_approx(state.money, 1000.0), "and costs nothing")
	check(is_equal_approx(shift.purchases, 6000.0), "and adds nothing to the ledger")
	var microbus := VehicleShop.buy(state, "microbus", shift)
	check(not bool(microbus["ok"]), "the microbus is still out of reach")
	check(state.vehicle_id == "tuk_tuk", "and a refused purchase does not change what he drives")


func _boundary() -> void:
	var state := GameState.new()
	state.money = 6000.0
	var result := VehicleShop.buy(state, "motorcycle")
	check(bool(result["ok"]), "exactly the price is enough")
	check(is_equal_approx(state.money, 0.0), "and leaves nothing: %.2f" % state.money)
	var state2 := GameState.new()
	state2.money = 5999.99
	check(not bool(VehicleShop.buy(state2, "motorcycle")["ok"]), "a piastre short is short")
	check(is_equal_approx(state2.money, 5999.99), "and takes nothing")


func _save() -> void:
	var state := GameState.new()
	state.money = 7000.0
	VehicleShop.buy(state, "motorcycle")
	state.vehicle_id = "motorcycle"
	var ticket := MetroTicket.new()
	var shift := Shift.new()
	shift.start(Shift.WAKE_MINUTES, 0)
	var reputation := Reputation.new()
	var saved := SaveV2.payload({"state": state.to_dict()}, ticket, shift, reputation)
	var read_back: Dictionary = SaveV2.read(saved)
	var loaded := GameState.new()
	loaded.from_dict(read_back[SaveV2.KEY_STATE])
	check(loaded.owned.has("motorcycle") and loaded.owned.has("tuk_tuk"), "a save carries the whole yard")
	check(loaded.vehicle_id == "motorcycle", "and the vehicle he was driving, once the world moved him into it")
	check(is_equal_approx(loaded.money, 1000.0), "and the money the purchase left him")
	# A version 1 save has no yard at all: it had one vehicle, and that one is his.
	var old := GameState.new()
	old.from_dict({"money": 250.0, "vehicle_id": "tuk_tuk"})
	check(old.owned.size() == 1 and old.owned[0] == "tuk_tuk", "an old save loads owning the vehicle it was driving")
	check(old.owned.has(old.vehicle_id), "which is the one it is driving")
