extends SceneTree
## The upgrade levels (PLAN 5.4, 5.7): the price is charged once through the wallet, a level the
## player cannot afford is refused, a level already bought is never charged again, the spec the
## game drives is the upgraded one, and the levels come back out of a save.
##   godot --headless --path . --script res://tests/upgrade_levels_test.gd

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
	print("== upgrade levels test")
	test_charging()
	test_refusing_what_he_cannot_afford()
	test_a_level_is_charged_once()
	test_per_vehicle()
	test_the_spec_the_game_drives()
	test_the_top_level()
	test_the_rack_cap()
	test_the_day_ledger()
	test_the_save_round_trip()
	test_a_v1_save_has_nothing_bought()
	print("== upgrade levels test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _state(money: float) -> GameState:
	var state := GameState.new()
	state.money = money
	return state


## The price leaves the wallet once and is remembered.
func test_charging() -> void:
	var state := _state(5000.0)
	var bought := UpgradeLevels.new()
	var price := Upgrades.price("engine", 1)
	var result := bought.buy(state, "tuk_tuk", "engine")
	check(bool(result["ok"]), "the first engine level is bought")
	check(absf(price - 1200.0) < 0.005, "at the price in data/upgrades.json (%.2f)" % price)
	check(absf(float(result["charged"]) - price) < 0.005, "and the charge is that price (%.2f)" % float(result["charged"]))
	check(absf(state.money - 3800.0) < 0.005, "the wallet pays for it (%.2f)" % state.money)
	check(absf(bought.spent - price) < 0.005, "and the game remembers what it spent (%.2f)" % bought.spent)
	check(bought.level_of("tuk_tuk", "engine") == 1, "the tuk-tuk is on engine level 1 (%d)" % bought.level_of("tuk_tuk", "engine"))
	check(int(result["level"]) == 1, "and the answer says which level it now has (%d)" % int(result["level"]))


## A level he cannot pay for is refused and costs nothing.
func test_refusing_what_he_cannot_afford() -> void:
	var state := _state(500.0)
	var bought := UpgradeLevels.new()
	var result := bought.buy(state, "tuk_tuk", "engine")
	check(not bool(result["ok"]), "an engine tune he cannot afford is refused")
	check(absf(state.money - 500.0) < 0.005, "and the wallet is untouched (%.2f)" % state.money)
	check(bought.level_of("tuk_tuk", "engine") == 0, "with nothing bought (%d)" % bought.level_of("tuk_tuk", "engine"))
	check(String(result["reason"]) == "You need 700.00 more for that.", "and the sentence names what he is short (%s)" % String(result["reason"]))
	check(not bought.can_afford(state, "tuk_tuk", "engine"), "the owner says he cannot afford it")
	state.money = 1200.0
	check(bought.can_afford(state, "tuk_tuk", "engine"), "and can once he has the price exactly")
	check(bool(bought.buy(state, "tuk_tuk", "engine")["ok"]), "which is enough to buy it")
	check(absf(state.money) < 0.005, "leaving him with nothing (%.2f)" % state.money)


## A level is charged once: a stale press for the level he already has is refused, and applying
## the levels twice changes nothing.
func test_a_level_is_charged_once() -> void:
	var state := _state(9000.0)
	var bought := UpgradeLevels.new()
	var first := bought.buy(state, "tuk_tuk", "engine", null, 1)
	check(bool(first["ok"]), "level 1 is bought for the button showing level 1")
	var again := bought.buy(state, "tuk_tuk", "engine", null, 1)
	check(not bool(again["ok"]), "a second press for the same level is refused")
	check(absf(float(again["charged"])) < 0.005, "and charges nothing (%.2f)" % float(again["charged"]))
	check(bought.level_of("tuk_tuk", "engine") == 1, "the vehicle is still on level 1 (%d)" % bought.level_of("tuk_tuk", "engine"))
	check(absf(bought.spent - 1200.0) < 0.005, "level 1 was paid for once (%.2f)" % bought.spent)
	check(absf(state.money - 7800.0) < 0.005, "and the wallet moved once (%.2f)" % state.money)
	var spec := VehicleSpec.load_one("tuk_tuk")
	var once := bought.spec_for(spec)
	var twice := bought.spec_for(spec)
	check(absf(float(once["accel_0_40_s"]) - float(twice["accel_0_40_s"])) < 0.0005, "the same levels on the same spec give the same numbers (%.4f)" % float(twice["accel_0_40_s"]))
	check(bought.purchased("tuk_tuk") == {"engine": 1}, "and reading them does not change them (%s)" % str(bought.purchased("tuk_tuk")))
	var second := bought.buy(state, "tuk_tuk", "engine")
	check(bool(second["ok"]) and int(second["level"]) == 2, "buying again buys level 2 (%d)" % int(second["level"]))
	check(absf(float(second["charged"]) - 3000.0) < 0.005, "at level 2's price, not level 1's (%.2f)" % float(second["charged"]))


## Upgrades belong to one vehicle.
func test_per_vehicle() -> void:
	var state := _state(20000.0)
	var bought := UpgradeLevels.new()
	bought.buy(state, "tuk_tuk", "tyres")
	check(bought.level_of("tuk_tuk", "tyres") == 1, "the tuk-tuk has the tyres (%d)" % bought.level_of("tuk_tuk", "tyres"))
	check(bought.level_of("motorcycle", "tyres") == 0, "and the motorcycle does not (%d)" % bought.level_of("motorcycle", "tyres"))
	var tuk := bought.spec_for(VehicleSpec.load_one("tuk_tuk"))
	var bike := bought.spec_for(VehicleSpec.load_one("motorcycle"))
	check(float(tuk["grip"]) > float(VehicleSpec.load_one("tuk_tuk")["grip"]), "the tuk-tuk's grip is up (%.3f)" % float(tuk["grip"]))
	check(absf(float(bike["grip"]) - float(VehicleSpec.load_one("motorcycle")["grip"])) < 0.0005, "and the motorcycle's is the spec's own (%.3f)" % float(bike["grip"]))


## The spec the game drives is the upgraded one, and the dictionary it was given is not touched.
func test_the_spec_the_game_drives() -> void:
	var state := _state(20000.0)
	var bought := UpgradeLevels.new()
	var plain := VehicleSpec.load_one("tuk_tuk")
	var before := float(plain["accel_0_40_s"])
	bought.buy(state, "tuk_tuk", "engine")
	var upgraded := bought.spec_for(plain)
	check(absf(float(plain["accel_0_40_s"]) - before) < 0.0005, "the spec handed in is not changed (%.3f)" % float(plain["accel_0_40_s"]))
	check(absf(float(upgraded["accel_0_40_s"]) - before * 0.92) < 0.0005, "and the spec handed back is level 1's (%.3f to 40)" % float(upgraded["accel_0_40_s"]))
	check(absf(float(upgraded["top_speed_kmh"]) - float(plain["top_speed_kmh"]) * 1.04) < 0.0005, "with the top speed it brings (%.2f km/h)" % float(upgraded["top_speed_kmh"]))
	check(String(upgraded["id"]) == "tuk_tuk", "and it is still the same vehicle (%s)" % String(upgraded["id"]))


## Three levels and no more.
func test_the_top_level() -> void:
	var state := _state(50000.0)
	var bought := UpgradeLevels.new()
	for level in 3:
		check(bool(bought.buy(state, "tuk_tuk", "engine")["ok"]), "engine level %d is bought" % (level + 1))
	check(bought.at_top("tuk_tuk", "engine"), "the engine is at the top")
	check(absf(bought.next_price("tuk_tuk", "engine") + 1.0) < 0.005, "with no next price (%.2f)" % bought.next_price("tuk_tuk", "engine"))
	var refused := bought.buy(state, "tuk_tuk", "engine")
	check(not bool(refused["ok"]), "and a fourth level is refused")
	check(absf(bought.spent - 10700.0) < 0.005, "having paid 1,200, 3,000 and 6,500 for the three (%.2f)" % bought.spent)
	check(absf(Upgrades.total_price({"engine": 3}) - 10700.0) < 0.005, "which is what the file's ladder costs (%.2f)" % Upgrades.total_price({"engine": 3}))


## A rack stops at the vehicle's cap, which is what keeps the three vehicles distinct.
func test_the_rack_cap() -> void:
	var state := _state(50000.0)
	var bought := UpgradeLevels.new()
	var plain := VehicleSpec.load_one("tuk_tuk")
	for level in 3:
		bought.buy(state, "tuk_tuk", "rack")
	var spec := bought.spec_for(plain)
	check(int(plain["cargo_slots"]) == 3, "the tuk-tuk starts with three slots (%d)" % int(plain["cargo_slots"]))
	check(int(spec["cargo_slots"]) == 4, "and a level 3 rack leaves it four, the cap (%d)" % int(spec["cargo_slots"]))


## The purchase lands in the day's ledger, so the summary's arithmetic still holds.
func test_the_day_ledger() -> void:
	var state := _state(5000.0)
	var bought := UpgradeLevels.new()
	var shift := Shift.new()
	shift.start(Shift.WAKE_MINUTES, 0)
	var start_money := state.money
	bought.buy(state, "tuk_tuk", "tyres", shift)
	check(absf(shift.purchases - 900.0) < 0.005, "the day records the tyres as a purchase (%.2f)" % shift.purchases)
	var summary := shift.day_end_summary()
	check(absf(float(summary["purchases"]) - 900.0) < 0.005, "the summary carries it (%.2f)" % float(summary["purchases"]))
	var moved := Payout.money(start_money - state.money)
	check(absf(moved - 900.0) < 0.005, "and the wallet moved by the same money (%.2f)" % moved)


## The levels and what they cost come back out of a save.
func test_the_save_round_trip() -> void:
	var state := _state(20000.0)
	var bought := UpgradeLevels.new()
	bought.buy(state, "tuk_tuk", "engine")
	bought.buy(state, "tuk_tuk", "engine")
	bought.buy(state, "motorcycle", "tyres")
	var payload := SaveV2.payload({"state": state.to_dict()}, MetroTicket.new(), Shift.new(), Reputation.new(), Lifetime.new(), Home.new(), bought)
	check(payload.has(SaveV2.KEY_UPGRADES), "the payload carries an upgrades section")
	var back := SaveV2.read(JSON.parse_string(JSON.stringify(payload)))
	var read_back: UpgradeLevels = back[SaveV2.KEY_UPGRADES]
	check(read_back.level_of("tuk_tuk", "engine") == 2, "the tuk-tuk's engine is still level 2 (%d)" % read_back.level_of("tuk_tuk", "engine"))
	check(read_back.level_of("motorcycle", "tyres") == 1, "the motorcycle's tyres are still level 1 (%d)" % read_back.level_of("motorcycle", "tyres"))
	check(read_back.level_of("tuk_tuk", "tyres") == 0, "and nothing was bought that was not bought (%d)" % read_back.level_of("tuk_tuk", "tyres"))
	check(absf(read_back.spent - 5100.0) < 0.005, "with what they cost remembered (%.2f)" % read_back.spent)
	var spec := read_back.spec_for(VehicleSpec.load_one("tuk_tuk"))
	check(absf(float(spec["accel_0_40_s"]) - float(VehicleSpec.load_one("tuk_tuk")["accel_0_40_s"]) * 0.85) < 0.0005, "and the saved levels are the ones the game drives (%.3f to 40)" % float(spec["accel_0_40_s"]))


## A version 1 save has nothing bought in it, and it loads with nothing bought.
func test_a_v1_save_has_nothing_bought() -> void:
	var back := SaveV2.read({"version": 1, "state": {"money": 4000.0}})
	var bought: UpgradeLevels = back[SaveV2.KEY_UPGRADES]
	check(bought.level_of("tuk_tuk", "engine") == 0, "a v1 save loads with no engine tune (%d)" % bought.level_of("tuk_tuk", "engine"))
	check(absf(bought.spent) < 0.005, "and nothing spent on upgrades (%.2f)" % bought.spent)
	var plain := VehicleSpec.load_one("tuk_tuk")
	var spec := bought.spec_for(plain)
	check(absf(float(spec["accel_0_40_s"]) - float(plain["accel_0_40_s"])) < 0.0005, "so the vehicle drives the spec's own numbers (%.3f to 40)" % float(spec["accel_0_40_s"]))
	var written := SaveV2.payload({"state": {}}, MetroTicket.new(), Shift.new(), Reputation.new())
	check(written.has(SaveV2.KEY_UPGRADES), "a payload handed no levels still writes the section")
