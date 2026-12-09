extends SceneTree
## The lifetime ledger and the stats screen: the whole game has to be the sum of the days it was
## made of, and the screen has to show the ledgers rather than its own arithmetic.
##	 godot --headless --path . --script res://tests/stats_test.gd

const SCENE_PATH := "res://scripts/progression/stats_screen.tscn"

var _checks := 0
## MASHWAR_PREVIEW=/tmp/stats.png MASHWAR_LANG=ar renders the screen in that language and exits.
var _preview := false
var _preview_frames := 0
var _failures := 0


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok	 %s" % message)
	else:
		_failures += 1
		print("FAIL	 %s" % message)


func _initialize() -> void:
	# The game opens in Arabic; this file checks the English words, so it asks for them.
	Locale.shared().set_language("en")
	print("== stats test")
	var game := _three_days()
	test_totals(game)
	test_best_day(game)
	test_round_trip(game)
	test_screen(game)
	print("== stats test: %d checks, %d failures" % [_checks, _failures])
	if _preview:
		return
	quit(1 if _failures > 0 else 0)


func _process(_delta: float) -> bool:
	if not _preview:
		return false
	_preview_frames += 1
	if _preview_frames < 6:
		return false
	var image := root.get_texture().get_image()
	image.save_png(OS.get_environment("MASHWAR_PREVIEW"))
	return true


## Three real days folded in the order they were played: a good one, a bad one that costs more
## than it makes, and a better one.
func _three_days() -> Dictionary:
	var tuk := VehicleSpec.load_one("tuk_tuk")
	var rep := Reputation.new()
	var state := GameState.new()
	state.money = 300.0
	var life := Lifetime.new()
	var summaries: Array = []

	var first := Shift.new()
	first.start(420.0, 0)
	for i in 3:
		var clean := Payout.quote(45.0, 900.0, tuk, 60.0, 300.0)
		first.record_delivery(clean, 1400.0, rep.delivered("ain_shams", 1.0, true))
		state.add_delivery(clean)
	var ticket := MetroTicket.new()
	var bought := ticket.buy(6)
	first.record_ticket(float(bought["charged"]))
	summaries.append(first.day_end_summary())

	var second := Shift.new()
	second.start(420.0, 1)
	var wreck := Payout.quote(45.0, 900.0, tuk, 60.0, 300.0, 0.3)
	second.record_delivery(wreck, 1400.0, rep.delivered("ain_shams", 0.3, false))
	state.add_delivery(wreck)
	second.record_repair(800.0)
	second.record_expiry(rep.expired("ain_shams"))
	second.record_crash()
	summaries.append(second.day_end_summary())

	var third := Shift.new()
	third.start(420.0, 2)
	for i in 5:
		var clean := Payout.quote(45.0, 900.0, tuk, 60.0, 300.0)
		third.record_delivery(clean, 1400.0, rep.delivered("ain_shams", 1.0, true))
		state.add_delivery(clean)
	third.record_refuel(3.0)
	third.record_purchase(1200.0)
	summaries.append(third.day_end_summary())

	for summary in summaries:
		life.fold(summary)
	return {"life": life, "summaries": summaries, "rep": rep, "state": state}


func test_totals(game: Dictionary) -> void:
	var life: Lifetime = game["life"]
	var summaries: Array = game["summaries"]
	var earned := 0.0
	var spent := 0.0
	var nets := 0.0
	var distance := 0.0
	var minutes := 0.0
	var deliveries := 0
	var expired := 0
	var crashes := 0
	for summary in summaries:
		var row: Dictionary = summary
		earned += float(row["earned"])
		spent += float(row["spent"])
		nets += float(row["net"])
		distance += float(row["distance_km"]) * 1000.0
		minutes += float(row["game_hours"]) * 60.0
		deliveries += int(row["deliveries"])
		expired += int(row["jobs_expired"])
		crashes += int(row["crashes"])
	print("		 three days: earned %.2f, spent %.2f, kept %.2f over %.0f game minutes" % [life.earned, life.spent, life.kept(), life.game_minutes])
	check(life.days == 3, "three days folded (%d)" % life.days)
	check(absf(life.earned - earned) < 0.005, "the lifetime takings are the sum of the days' (%.2f against %.2f)" % [life.earned, earned])
	check(absf(life.spent - spent) < 0.005, "and the spending (%.2f against %.2f)" % [life.spent, spent])
	check(absf(life.kept() - nets) < 0.05, "so what the game kept is the sum of what the days kept (%.2f against %.2f)" % [life.kept(), nets])
	check(absf(life.kept() - (life.earned - life.spent)) < 0.005, "and it is the takings less the spending, to the pound (%.2f)" % life.kept())
	var sinks := life.fuel + life.damage + life.tickets + life.repairs + life.purchases + life.rent
	check(absf(sinks - life.spent) < 0.02, "the sink lines add up to the spending (%.2f against %.2f)" % [sinks, life.spent])
	check(absf(life.distance_m - distance) < 1.0, "the distance is the sum of the days' (%.0f m against %.0f m)" % [life.distance_m, distance])
	check(absf(life.game_minutes - minutes) < 0.005, "and the time played (%.0f game minutes against %.0f)" % [life.game_minutes, minutes])
	check(absf(life.real_hours() - minutes / 60.0 / 24.0) < 0.0001, "which is %.3f real hours at one game day an hour" % life.real_hours())
	check(life.expired == expired and life.expired == 1, "one abandoned job (%d)" % life.expired)
	check(life.crashes == crashes and life.crashes == 1, "and one crash (%d)" % life.crashes)
	check(absf(life.kept_per_day() - life.kept() / 3.0) < 0.02, "the daily rate is the total over the days (%.2f)" % life.kept_per_day())
	# The delivery count is the state's, not a second counter in here.
	var state: GameState = game["state"]
	check(state.deliveries == deliveries, "the delivery count the HUD shows is the days' deliveries (%d)" % state.deliveries)


## A bad day must not become the best day, and the best day carries the deliveries it was made of.
func test_best_day(game: Dictionary) -> void:
	var life: Lifetime = game["life"]
	var summaries: Array = game["summaries"]
	var best := -100000.0
	var best_deliveries := 0
	for summary in summaries:
		var row: Dictionary = summary
		if float(row["net"]) > best:
			best = float(row["net"])
			best_deliveries = int(row["deliveries"])
	check(absf(life.best_day_net - best) < 0.005, "the best day is the best of the days (%.2f against %.2f)" % [life.best_day_net, best])
	check(life.best_day_deliveries == best_deliveries, "with the deliveries that day was made of (%d)" % life.best_day_deliveries)
	check(float((summaries[1] as Dictionary)["net"]) < life.best_day_net, "and the day that lost money is not it")


func test_round_trip(game: Dictionary) -> void:
	var life: Lifetime = game["life"]
	var text := JSON.stringify(life.to_dict())
	var parsed: Variant = JSON.parse_string(text)
	check(typeof(parsed) == TYPE_DICTIONARY, "the lifetime ledger goes into a save as JSON")
	var back := Lifetime.new()
	back.from_dict(parsed)
	check(back.days == life.days, "and comes back with the same days (%d)" % back.days)
	check(absf(back.earned - life.earned) < 0.005 and absf(back.spent - life.spent) < 0.005, "the same takings and spending (%.2f, %.2f)" % [back.earned, back.spent])
	check(absf(back.kept() - life.kept()) < 0.005, "so the same kept (%.2f)" % back.kept())
	check(back.expired == life.expired and back.crashes == life.crashes, "and the same outcomes (%d, %d)" % [back.expired, back.crashes])
	check(absf(back.best_day_net - life.best_day_net) < 0.005, "and the same best day (%.2f)" % back.best_day_net)
	check(absf(back.game_minutes - life.game_minutes) < 0.005, "and the same time played (%.0f game minutes)" % back.game_minutes)


func test_screen(game: Dictionary) -> void:
	var life: Lifetime = game["life"]
	var rep: Reputation = game["rep"]
	var state: GameState = game["state"]
	var packed: PackedScene = load(SCENE_PATH)
	check(packed != null, "the stats scene loads")
	if packed == null:
		return
	var node: StatsScreen = packed.instantiate()
	root.add_child(node)
	var closed := {"value": false}
	node.closed.connect(func() -> void: closed["value"] = true)
	node.show_stats(life, rep, state)
	check(node.visible, "the screen is on screen")
	check(node.header() == "Across 3 days", "the header says how many days it covers (%s)" % node.header())
	check(node.row_text("days") == "3", "the days row (%s)" % node.row_text("days"))
	check(node.row_text("deliveries") == "%d" % state.deliveries, "the deliveries row is the state's count (%s)" % node.row_text("deliveries"))
	check(node.row_text("kept") == _money(life.kept()), "the kept row is the ledger's kept (%s)" % node.row_text("kept"))
	check(node.row_text("earned") == _money(life.earned), "the earned row is the ledger's (%s)" % node.row_text("earned"))
	check(node.row_text("expired") == "1" and node.row_text("crashes") == "1", "the outcomes rows (%s, %s)" % [node.row_text("expired"), node.row_text("crashes")])
	check(node.row_text("reputation") == "%d" % rep.total(), "the reputation row is the ledger's total (%s)" % node.row_text("reputation"))

	# The money on screen has to add up, the same way the day summary does.
	var earned := _money_of(node.row_text("earned"))
	var spent := _money_of(node.row_text("spent"))
	var kept := _money_of(node.row_text("kept"))
	check(absf((earned - spent) - kept) < 0.011, "the money on screen adds up (%.2f less %.2f is %.2f)" % [earned, spent, kept])
	var sinks := 0.0
	for key in ["fuel", "damage", "tickets", "repairs", "purchases", "rent"]:
		sinks += _money_of(node.row_text(String(key)))
	check(absf(sinks - spent) < 0.02, "and the sink lines add up to the spending (%.2f against %.2f)" % [sinks, spent])
	check(node.lines().size() == StatsScreen.ROW_ORDER.size(), "every row has a line (%d)" % node.lines().size())
	var blank: Array[String] = []
	for line in node.lines():
		if String(line).strip_edges().ends_with(" ") or String(line).split(" ").size() < 2:
			blank.append(String(line))
	check(blank.is_empty(), "and none of them is empty%s" % ("" if blank.is_empty() else " (%s)" % ", ".join(blank)))

	node.close()
	check(closed["value"] and not node.visible, "the button closes the screen")
	var again := StatsScreen.open(root, life, rep, state)
	check(again != null and again.visible, "and it opens in one call")
	check(again.row_text("kept") == node.row_text("kept"), "showing the same game")
	again.queue_free()
	node.queue_free()
	if OS.has_environment("MASHWAR_PREVIEW"):
		_preview = true
		Locale.shared().set_language(OS.get_environment("MASHWAR_LANG") if OS.get_environment("MASHWAR_LANG") != "" else "ar")
		StatsScreen.open(root, life, rep, state)


## "EGP 930.04", the way the screen prints money, so a row can be compared with a ledger.
func _money(value: float) -> String:
	var whole := int(floor(absf(value)))
	var cents := int(round((absf(value) - float(whole)) * 100.0))
	if cents >= 100:
		whole += 1
		cents -= 100
	return "EGP %s%d.%02d" % ["-" if value < 0.0 else "", whole, cents]


func _money_of(text: String) -> float:
	return float(String(text).replace("EGP", "").strip_edges())
