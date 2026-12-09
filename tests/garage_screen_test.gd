extends SceneTree
## The garage screen (PLAN 5.4, 5.7): every number it shows comes from UpgradeLevels, a purchase
## made through the screen moves the wallet, the day's ledger and the spec together, and the
## refusal it shows is the one the API returns.
##   godot --headless --path . --script res://tests/garage_screen_test.gd
## Rendering (not part of the suite, needs a display):
##   MASHWAR_PREVIEW=/tmp/garage.png xvfb-run -a godot --path . --script res://tests/garage_screen_test.gd --resolution 1280x720

var _checks := 0
var _failures := 0
var _frames := 0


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
		_preview()
		return
	print("== garage screen test")
	var state := GameState.new()
	state.money = 5000.0
	var levels := UpgradeLevels.new()
	var shift := Shift.new()
	shift.start(Shift.WAKE_MINUTES, 0)
	var screen := GarageScreen.open(root, state, levels, ["motorcycle", "tuk_tuk", "microbus"], shift)
	check(screen != null, "the screen opens")
	test_cards(screen)
	test_rows(screen, levels)
	test_a_purchase_through_the_screen(screen, state, levels, shift)
	test_a_stale_press(screen, state, levels)
	test_what_he_cannot_afford(screen, state, levels)
	test_the_top_level(screen, state, levels)
	test_another_vehicle(screen, levels)
	test_buying_a_vehicle()
	print("== garage screen test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## One card per vehicle, with the numbers the game would actually drive.
func test_cards(screen: GarageScreen) -> void:
	var cards := screen.cards()
	check(cards.size() == 3, "three vehicles on the left (%d)" % cards.size())
	var on_screen := {}
	for card in cards:
		on_screen[String(card["id"])] = true
	var missing_from_screen: Array = []
	for id in VehicleSpec.ids():
		if not on_screen.has(String(id)):
			missing_from_screen.append(id)
	check(missing_from_screen.is_empty(), "every vehicle in data/vehicle_specs.json is on the screen, not a list kept by hand: %s" % ("all three" if missing_from_screen.is_empty() else str(missing_from_screen)))
	var tuk: Dictionary = {}
	for card in cards:
		if String(card["id"]) == "tuk_tuk":
			tuk = card
	check(not tuk.is_empty(), "the tuk-tuk is one of them")
	check(String(tuk["name"]) == "Tuk-tuk", "with its own name (%s)" % String(tuk["name"]))
	check(absf(float(tuk["top_speed_kmh"]) - 55.0) < 0.005, "its top speed from the spec (%.0f)" % float(tuk["top_speed_kmh"]))
	check(absf(float(tuk["accel_0_40_s"]) - 6.0) < 0.005, "its 0-40 from the spec (%.2f)" % float(tuk["accel_0_40_s"]))
	check(int(tuk["cargo_slots"]) == 3, "and its slots (%d)" % int(tuk["cargo_slots"]))
	check(String(screen.selected_vehicle()) == "tuk_tuk", "and the tuk-tuk is the one being looked at (%s)" % screen.selected_vehicle())


## The rows are the API's numbers: the next price, whether he can pay, and what the level changes.
func test_rows(screen: GarageScreen, levels: UpgradeLevels) -> void:
	var rows := screen.rows()
	check(rows.size() == 4, "four upgrades on the right (%d)" % rows.size())
	var engine: Dictionary = rows["engine"]
	check(int(engine["level"]) == 0, "nothing bought yet (%d)" % int(engine["level"]))
	check(absf(float(engine["price"]) - levels.next_price("tuk_tuk", "engine")) < 0.005, "the price shown is the API's next price (%.0f)" % float(engine["price"]))
	check(absf(float(engine["price"]) - 1200.0) < 0.005, "which is 1,200 for the first engine level (%.0f)" % float(engine["price"]))
	var prices: PackedStringArray = screen.price_texts()
	check(prices.size() > 0 and String(prices[0]) == "next level: 1200 EGP", "and the price is labelled as the level it buys, not the level he is on (%s)" % (String(prices[0]) if prices.size() > 0 else "none"))
	check(bool(engine["affordable"]), "and he can afford it with 5,000 in the wallet")
	check(String(engine["change"]).contains("0-40 6.00 to 5.52 s"), "the change it shows is the spec's own (0-40): %s" % String(engine["change"]))
	check(String(engine["change"]).contains("top 55 to 57 km/h"), "and the top speed it brings: %s" % String(engine["change"]))
	var rack: Dictionary = rows["rack"]
	check(String(rack["change"]) == "slots 3 to 4", "the rack shows the slots it adds (%s)" % String(rack["change"]))


## Buying through the screen moves the wallet, the day's ledger and the spec together.
func test_a_purchase_through_the_screen(screen: GarageScreen, state: GameState, levels: UpgradeLevels, shift: Shift) -> void:
	var before := state.money
	var result := screen.press("engine")
	check(bool(result["ok"]), "the engine level is bought from the screen")
	var price := float(result["charged"])
	check(absf(price - 1200.0) < 0.005, "at the price the row showed (%.0f)" % price)
	check(absf((before - state.money) - price) < 0.005, "the wallet moved by it (%.2f)" % state.money)
	check(absf(shift.purchases - price) < 0.005, "the day's ledger records it (%.2f)" % shift.purchases)
	check(levels.level_of("tuk_tuk", "engine") == 1, "the vehicle has the level (%d)" % levels.level_of("tuk_tuk", "engine"))
	var spec := levels.spec_for(VehicleSpec.load_one("tuk_tuk"))
	check(absf(float(spec["accel_0_40_s"]) - 6.0 * 0.92) < 0.0005, "and the spec the game drives is the upgraded one (%.3f to 40)" % float(spec["accel_0_40_s"]))
	check(absf(float(spec["top_speed_kmh"]) - 55.0 * 1.04) < 0.0005, "with the top speed it brings (%.2f km/h)" % float(spec["top_speed_kmh"]))
	var rows := screen.rows()
	check(int((rows["engine"] as Dictionary)["level"]) == 1, "the row shows the level he now has (%d)" % int((rows["engine"] as Dictionary)["level"]))
	check(absf(float((rows["engine"] as Dictionary)["price"]) - 3000.0) < 0.005, "and the next level's price (%.0f)" % float((rows["engine"] as Dictionary)["price"]))
	check(String(screen.status_text()).is_empty(), "with nothing refused")


## A press that arrives for the level already bought is refused and charged nothing.
func test_a_stale_press(screen: GarageScreen, state: GameState, levels: UpgradeLevels) -> void:
	var before := state.money
	var refused := screen.press("engine", 1)
	check(not bool(refused["ok"]), "a stale press for the level already bought is refused")
	check(absf(state.money - before) < 0.005, "and charged nothing (%.2f)" % state.money)
	check(levels.level_of("tuk_tuk", "engine") == 1, "with the level unchanged (%d)" % levels.level_of("tuk_tuk", "engine"))
	check(screen.status_text() == String(refused["reason"]), "the screen shows the API's own sentence (%s)" % screen.status_text())
	check(screen.status_text() == "That level is already on the vehicle.", "which is the refusal the levels return")


## A price he cannot pay is shown as unaffordable before he presses, and refused when he does.
func test_what_he_cannot_afford(screen: GarageScreen, state: GameState, levels: UpgradeLevels) -> void:
	var before := state.money
	state.money = 100.0
	var rows := screen.rows()
	check(not bool((rows["tyres"] as Dictionary)["affordable"]), "with 100 in the wallet the tyres are not affordable")
	check(bool((rows["tyres"] as Dictionary)["level"]) == false, "and nothing is bought yet")
	var refused := screen.press("tyres")
	check(not bool(refused["ok"]), "pressing buy is refused")
	check(absf(state.money - 100.0) < 0.005, "and the wallet is untouched (%.2f)" % state.money)
	check(screen.status_text() == "You need 800.00 more for that.", "with the shortfall named (%s)" % screen.status_text())
	check(levels.level_of("tuk_tuk", "tyres") == 0, "and nothing bought (%d)" % levels.level_of("tuk_tuk", "tyres"))
	state.money = before


## Three levels and the row says so.
func test_the_top_level(screen: GarageScreen, state: GameState, levels: UpgradeLevels) -> void:
	state.money = 20000.0
	screen.press("engine")
	screen.press("engine")
	var rows := screen.rows()
	check(int((rows["engine"] as Dictionary)["level"]) == 3, "the engine is at level 3 (%d)" % int((rows["engine"] as Dictionary)["level"]))
	check(bool((rows["engine"] as Dictionary)["top"]), "the row says it is at the top")
	check(String((rows["engine"] as Dictionary)["change"]) == "as far as it goes", "and shows no next change (%s)" % String((rows["engine"] as Dictionary)["change"]))
	var refused := screen.press("engine")
	check(not bool(refused["ok"]), "a fourth level is refused")
	check(screen.status_text() == "That is as far as this upgrade goes.", "with the top of the ladder named (%s)" % screen.status_text())
	var summary := screen.shift.day_end_summary() if screen.shift != null else {}
	check(absf(float(summary.get("purchases", 0.0)) - 10700.0) < 0.005, "the day's purchases are the three levels' prices (%.2f)" % float(summary.get("purchases", 0.0)))


## The levels belong to the vehicle he is looking at.
func test_another_vehicle(screen: GarageScreen, levels: UpgradeLevels) -> void:
	screen.select("motorcycle")
	check(screen.selected_vehicle() == "motorcycle", "the motorcycle is selected (%s)" % screen.selected_vehicle())
	var rows := screen.rows()
	check(int((rows["engine"] as Dictionary)["level"]) == 0, "and it has no engine tune of its own (%d)" % int((rows["engine"] as Dictionary)["level"]))
	check(absf(float((rows["engine"] as Dictionary)["price"]) - 1200.0) < 0.005, "so its next price is the first level again (%.0f)" % float((rows["engine"] as Dictionary)["price"]))
	var cards := screen.cards()
	var selected := ""
	for card in cards:
		if bool(card["selected"]):
			selected = String(card["id"])
	check(selected == "motorcycle", "and its card is the one marked selected (%s)" % selected)


# --- rendering -------------------------------------------------------------------------

func _preview() -> void:
	root.size = Vector2i(1280, 720)
	var state := GameState.new()
	state.money = 5000.0
	var levels := UpgradeLevels.new()
	var shift := Shift.new()
	shift.start(Shift.WAKE_MINUTES, 0)
	levels.buy(state, "tuk_tuk", "engine", shift)
	levels.buy(state, "tuk_tuk", "tyres", shift)
	GarageScreen.open(root, state, levels, ["motorcycle", "tuk_tuk", "microbus"], shift)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 5:
		return false
	var image := root.get_texture().get_image()
	var path := OS.get_environment("MASHWAR_PREVIEW")
	if path.is_empty():
		path = "user://garage_preview.png"
	var error := image.save_png(path)
	print("saved %dx%d, error %d, draw calls %d" % [image.get_width(), image.get_height(), error, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])
	quit(0)
	return false


## Buying a vehicle on the same screen (PLAN 5.4): the card carries the price, the balance is
## checked at the press, a refusal says what is missing, and an upgrade on a vehicle he does not
## own is refused rather than paid for.
func test_buying_a_vehicle() -> void:
	var state := GameState.new()
	state.money = 5000.0
	var levels := UpgradeLevels.new()
	var shift := Shift.new()
	shift.start(Shift.WAKE_MINUTES, 0)
	var screen := GarageScreen.open(root, state, levels, ["motorcycle", "tuk_tuk", "microbus"], shift)
	var by_id := {}
	for card in screen.cards():
		by_id[String(card["id"])] = card
	check(bool((by_id["tuk_tuk"] as Dictionary)["owned"]), "the tuk-tuk is his from the first frame")
	check(not bool((by_id["motorcycle"] as Dictionary)["owned"]), "the motorcycle is not his yet")
	var microbus: Dictionary = by_id["microbus"]
	check(absf(float(microbus["price"]) - 26000.0) < 0.005, "the microbus card carries its price (%.0f)" % float(microbus["price"]))
	check(not bool(microbus["affordable"]), "and he cannot afford it with 5,000")
	check(absf(float(microbus["short_by"]) - 21000.0) < 0.005, "the card knows what is missing (%.0f)" % float(microbus["short_by"]))
	screen.select("microbus")
	var refused := screen.press("engine")
	check(not bool(refused["ok"]), "an upgrade on a vehicle he does not own is refused")
	check(screen.status_text() == "Buy the vehicle first.", "and the screen says why (%s)" % screen.status_text())
	check(is_equal_approx(state.money, 5000.0), "and takes nothing")
	check(bool((screen.rows()["engine"] as Dictionary)["locked"]), "the row is drawn as locked")
	var short := screen.press_vehicle("microbus")
	check(not bool(short["ok"]), "the microbus is refused at 5,000 in the wallet")
	check(screen.status_text() == "You need 21000.00 more for that.", "and the screen says what is missing (%s)" % screen.status_text())
	check(is_equal_approx(state.money, 5000.0), "and the wallet is untouched")
	check(not state.owned.has("microbus"), "and nothing was added to the yard")
	var bought := screen.press_vehicle("motorcycle")
	check(not bool(bought["ok"]), "the motorcycle is refused at 5,000 too, one thousand short")
	state.money = 6000.0
	bought = screen.press_vehicle("motorcycle")
	check(bool(bought["ok"]), "at exactly 6,000 the motorcycle is bought")
	check(is_equal_approx(state.money, 0.0), "the wallet is empty after the price (%.2f)" % state.money)
	check(state.owned.has("motorcycle"), "the motorcycle is in the yard")
	check(String(screen.selected_vehicle()) == "motorcycle", "and the screen is on it (%s)" % screen.selected_vehicle())
	var after := {}
	for card in screen.cards():
		after[String(card["id"])] = card
	check(bool((after["motorcycle"] as Dictionary)["owned"]), "its card now reads as his")
	check(is_equal_approx(shift.purchases, 6000.0), "and the day's ledger has the purchase (%.2f)" % shift.purchases)
	check(not bool((screen.rows()["engine"] as Dictionary)["locked"]), "and its upgrades can be bought now")
