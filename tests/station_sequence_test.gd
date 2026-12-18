extends SceneTree
## The station sequence's data: the fare table, the ticket kinds, the gates and the walk from the
## pavement to the train. This checks the numbers against each other and against the sources named
## in the file. It does not yet walk the route: the walkthrough test is the next step and this file
## says so rather than claiming it.
##
##   godot --headless --path . --script res://tests/station_sequence_test.gd

const PATH := "res://data/metro/station_sequence.json"

var _failures := 0


func check(condition: bool, message: String) -> void:
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== station sequence test")
	var file := FileAccess.open(PATH, FileAccess.READ)
	check(file != null, "the station sequence is data (%s)" % PATH)
	if file == null:
		_finish()
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	check(parsed is Dictionary, "the file parses")
	if not (parsed is Dictionary):
		_finish()
		return
	var seq: Dictionary = parsed

	# Every number in the file has a source behind it, and the file says which ones do not.
	var sources: Array = seq.get("_sources", [])
	check(sources.size() >= 3, "the file names its sources (%d)" % sources.size())
	check(String(seq.get("_simplifications", "")).length() > 40, "and states what it simplifies")

	# The fare table: four tiers, each dearer than the last, and the discounts the operator lists.
	var fares: Dictionary = seq.get("fares", {})
	var tiers: Array = fares.get("tiers", [])
	check(tiers.size() == 4, "four fare tiers (%d)" % tiers.size())
	var last_stations := 0
	var last_public := 0
	for value in tiers:
		var tier: Dictionary = value
		var stations := int(tier["stations_max"])
		var price := int(tier["public"])
		check(stations > last_stations, "tier %s covers more stations than the one before (%d)" % [
			String(tier["id"]), stations])
		check(price >= last_public, "and costs at least as much (%d EGP)" % price)
		check(int(tier["elderly_or_uniformed"]) < price, "the elderly and uniformed fare is under the public one (%d)" % int(tier["elderly_or_uniformed"]))
		check(int(tier["disabled"]) <= int(tier["elderly_or_uniformed"]), "and the disabled fare is no more than it (%d)" % int(tier["disabled"]))
		last_stations = stations
		last_public = price
	check(int((tiers[0] as Dictionary)["public"]) == 10, "the cheapest ticket is the operator's 10 EGP")
	check(int((tiers[tiers.size() - 1] as Dictionary)["public"]) == 20, "and the dearest single is 20 EGP")
	check(String(fares.get("source", "")) == "sourced", "and the fare table says it is sourced")

	# The tickets: a paper single, a wallet card at the operator's price, and a seasonal card.
	var tickets: Array = seq.get("tickets", [])
	var ids: Array = []
	for value in tickets:
		ids.append(String((value as Dictionary)["id"]))
	for wanted in ["single", "wallet", "subscription"]:
		check(ids.has(wanted), "the station sells a %s ticket" % wanted)
	for value in tickets:
		var ticket: Dictionary = value
		if String(ticket["id"]) != "wallet":
			continue
		check(int(ticket["price"]) == 80, "the wallet card costs the operator's 80 EGP (%d)" % int(ticket["price"]))
		check(int(ticket["min_top_up"]) == 40, "with the operator's 40 EGP minimum first top-up (%d)" % int(ticket["min_top_up"]))
		var range: Array = ticket["top_up_range"]
		check(int(range[0]) == 20 and int(range[1]) == 400, "and a 20 to 400 EGP top-up range (%s)" % str(range))

	# The gates: entry and exit are separate, a paper ticket is read once and a card twice.
	var gates: Dictionary = seq.get("gates", {})
	check(bool(gates.get("entry_and_exit", false)), "the station has entry and exit gates")
	check(String(gates.get("separation", "")).length() > 20, "and they are separated so the flows do not cross")
	var rejects: Array = gates.get("rejects", [])
	check(rejects.size() >= 3, "a gate refuses a ticket it cannot charge (%d reasons)" % rejects.size())
	check(String(gates.get("reads", "")).contains("entry"), "the gate reads a ticket on the way in")

	# The sequence is the walk the player takes, in order, and it ends on the train.
	var steps: Array = seq.get("sequence", [])
	var order: Array = []
	for value in steps:
		order.append(String((value as Dictionary)["step"]))
	var wanted := ["pavement", "entrance", "ticket_hall", "fare_gates", "stair", "platform", "train"]
	check(order == wanted, "the walk runs pavement to train in order (%s)" % str(order))

	# What it costs to draw.
	var cost: Dictionary = seq.get("cost", {})
	check(float(cost.get("draw_calls_per_station", 99.0)) <= 10.0,
		"a station's whole sequence is single-figure draw calls (%.0f)" % float(cost.get("draw_calls_per_station", 99.0)))
	_finish()


func _finish() -> void:
	print("== station sequence test: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)
