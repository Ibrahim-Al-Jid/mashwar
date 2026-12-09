class_name Reputation
extends RefCounted
## Standing with each district, in both directions, and the order the city opens in.
##
## PLAN 8 keeps reputation per district: a clean delivery raises it, a wreck or an abandoned
## job lowers it, and the districts unlock as the player earns. D-013 fixes the order and the
## thresholds: the order the metro reaches them, at 20, 30, 50, 70, 85 and 100.
##
## The gate counts the total across districts (data/economy.json, progression.gate_counts),
## while the number itself stays per district, because a district's own standing is what the
## end of day summary shows and what a district could later use for its job quality. Counting
## the total is what keeps a player who likes one neighbourhood from being stuck: they can
## open the next district by working the one they are in.
##
## Nothing here touches the save, the clock or the screen: it is a ledger, and the caller
## decides when to write it down.

var by_district: Dictionary = {}
## The districts with no gate of their own and no station either: held at the highest authored gate
## rather than let in, and named here the way the other tables name theirs.
var unlisted_districts: Array[String] = []

const STATIONS_PATH := "res://data/metro/station_positions.json"
static var _sequence: Array = []


static func rules() -> Dictionary:
	return Payout.section("reputation")


static func progression() -> Dictionary:
	return Payout.section("progression")


## The order the city opens in. The seven authored districts are the spine, in their authored
## order and with their authored numbers, because that ladder is the opening hours of the game as it
## exists: Ain Shams at 0 is the first shift, Matariya at 20 the second. The districts the metro
## brings are slotted in around them, each one joining the group of the furthest-along anchor the
## line has already reached, so the ladder stays monotonic and fills in as the districts are built.
##
## The cost, written down so nobody has to rediscover it: this ladder is not strictly the metro's
## own order. El Marg is the first district on Line 1 and it opens at 30, while the districts that
## join its group open at 30 and above rather than at 0. Reordering the ladder to the line would
## mean reassigning the authored numbers, which would move the player's first shift out of the only
## district that is finished and put it behind twenty reputation.
static func unlock_order() -> Array:
	var authored: Array = progression().get("unlock_order", [])
	var groups := _groups(authored)
	var out: Array = []
	for id in groups.get("pre", []):
		out.append(String(id))
	for id in authored:
		out.append(String(id))
		for extra in groups.get(String(id), []):
			out.append(String(extra))
	return out


## Every district a station stands in, in line order: Line 1, then Line 2, then Line 3. A station
## whose district is null has no ground yet and is skipped, so the order grows as they are built.
static func station_sequence() -> Array:
	if not _sequence.is_empty():
		return _sequence.duplicate()
	var out: Array = []
	var file := FileAccess.open(STATIONS_PATH, FileAccess.READ)
	if file == null:
		return out
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return out
	var lines: Dictionary = (parsed as Dictionary).get("lines", {})
	var keys := lines.keys()
	keys.sort()
	for key in keys:
		var stations: Array = (lines[key] as Dictionary).get("stations", [])
		var ordered := stations.duplicate()
		ordered.sort_custom(func(a: Variant, b: Variant) -> bool:
			return int((a as Dictionary).get("index", 0)) < int((b as Dictionary).get("index", 0)))
		for entry in ordered:
			var district: Variant = (entry as Dictionary).get("district", null)
			if typeof(district) != TYPE_STRING:
				continue
			var id := String(district)
			if id.is_empty() or out.has(id):
				continue
			out.append(id)
	_sequence = out.duplicate()
	return out


## The station districts grouped by the anchor the line has reached when it gets to them. Anything
## before the first anchor goes in "pre" and opens at nothing, which is what a district the player
## starts next to should cost.
static func _groups(authored: Array) -> Dictionary:
	var ladder := {}
	for i in authored.size():
		ladder[String(authored[i])] = i
	var groups := {"pre": []}
	var reached := -1
	for id in station_sequence():
		var key := String(id)
		if ladder.has(key):
			reached = maxi(reached, int(ladder[key]))
			continue
		if reached < 0:
			(groups["pre"] as Array).append(key)
			continue
		var owner := String(authored[reached])
		if not groups.has(owner):
			groups[owner] = []
		(groups[owner] as Array).append(key)
	return groups


## The authored districts as anchors along the order: their position and their authored number.
static func anchors() -> Array:
	var order := unlock_order()
	var table: Dictionary = progression().get("unlock_threshold", {})
	var out: Array = []
	for i in order.size():
		var id := String(order[i])
		if table.has(id):
			out.append({"index": i, "threshold": int(table[id])})
	return out


## The gate a district opens at. An authored district keeps its authored number exactly; a district
## the line brought gets the curve between the anchors either side of it, so the shape of the ladder
## is the one the design fixed and the new districts fill it in rather than inventing a new one.
static func threshold(district: String) -> int:
	var table: Dictionary = progression().get("unlock_threshold", {})
	if table.has(district):
		return int(table[district])
	var found := anchors()
	if found.is_empty():
		return 0
	var index := unlock_order().find(district)
	var last: Dictionary = found[found.size() - 1]
	if index < 0:
		return int(last["threshold"])
	var first: Dictionary = found[0]
	if index <= int(first["index"]):
		return int(first["threshold"])
	for a in found.size() - 1:
		var left: Dictionary = found[a]
		var right: Dictionary = found[a + 1]
		var left_at := int(left["index"])
		var right_at := int(right["index"])
		if index >= left_at and index <= right_at:
			var span := right_at - left_at
			var share := 0.0 if span <= 0 else float(index - left_at) / float(span)
			return int(round(lerpf(float(left["threshold"]), float(right["threshold"]), share)))
	return int(last["threshold"])


## The highest authored gate: what a district with no gate of its own is held at.
static func last_threshold() -> int:
	var found := anchors()
	if found.is_empty():
		return 0
	return int((found[found.size() - 1] as Dictionary)["threshold"])


## Whether this district has a gate at all: authored, or standing on a station of a line.
static func gated(district: String) -> bool:
	return listed(district) or station_sequence().has(district)


## Whether the progression table names this district at all. A district it does not name has no
## threshold, and a threshold of zero is the same number the first district has, so a caller that
## needs to tell "open from the start" from "nobody has authored this district yet" asks here.
static func listed(district: String) -> bool:
	var table: Dictionary = progression().get("unlock_threshold", {})
	return table.has(district)


static func cap() -> int:
	return int(rules().get("max", 100))


static func floor_value() -> int:
	return int(rules().get("min", 0))


func get_rep(district: String) -> int:
	return int(by_district.get(district, 0))


func total() -> int:
	var sum := 0
	for value in by_district.values():
		sum += int(value)
	return sum


## The reputation a gate compares against: the total across districts, per the data.
func gate_value() -> int:
	return total()


func set_rep(district: String, value: int) -> int:
	var clamped := clampi(value, floor_value(), cap())
	by_district[district] = clamped
	return clamped


func add(district: String, delta: int) -> int:
	return set_rep(district, get_rep(district) + delta)


## A delivery that arrived. The drop-off district is the one whose customer it was, so that is
## where the standing moves. A clean run earns a point; a damaged one earns nothing; a wrecked
## one costs two, because the customer got scrap.
func delivered(drop_district: String, cargo_condition: float, on_time: bool) -> Dictionary:
	var clean_line := float(rules().get("clean_condition", 0.9))
	var wrecked_line := float(rules().get("wrecked_condition", 0.4))
	var delta := 0
	var reason := "damaged"
	if cargo_condition < wrecked_line:
		delta = int(rules().get("wrecked_delivery", -2))
		reason = "wrecked"
	elif cargo_condition >= clean_line and on_time:
		delta = int(rules().get("clean_delivery", 1))
		reason = "clean"
	else:
		delta = int(rules().get("damaged_delivery", 0))
	var before := get_rep(drop_district)
	var after := add(drop_district, delta)
	return {
		"district": drop_district,
		"delta": after - before,
		"asked": delta,
		"before": before,
		"after": after,
		"reason": reason,
	}


## A job that ran out of time. The shop that was waiting is in the pickup district, so the
## cost lands there.
func expired(pickup_district: String) -> Dictionary:
	var before := get_rep(pickup_district)
	var after := add(pickup_district, int(rules().get("expired_job", -1)))
	return {
		"district": pickup_district,
		"delta": after - before,
		"asked": int(rules().get("expired_job", -1)),
		"before": before,
		"after": after,
		"reason": "expired",
	}


## Whether the player may take work in a district. A district with no gate of its own is held at the
## highest authored gate rather than let in: an unreachable district is a bug somebody reports, while
## an open one is a progression that quietly stops existing the moment the districts land.
func is_unlocked(district: String) -> bool:
	if not Reputation.gated(district):
		if not unlisted_districts.has(district):
			unlisted_districts.append(district)
		return gate_value() >= Reputation.last_threshold()
	return gate_value() >= threshold(district)


func unlocked() -> Array:
	var out: Array = []
	for district in unlock_order():
		if is_unlocked(String(district)):
			out.append(String(district))
	return out


## The next district the player is working towards, and how far along they are. Empty when
## everything is open, which is what the summary screen shows as "the whole city".
func next_locked() -> String:
	for district in unlock_order():
		var id := String(district)
		if not is_unlocked(id):
			return id
	return ""


func progress() -> Dictionary:
	var next := next_locked()
	if next.is_empty():
		return {"next": "", "threshold": 0, "value": gate_value(), "remaining": 0, "share": 1.0}
	var need := threshold(next)
	var have := gate_value()
	return {
		"next": next,
		"threshold": need,
		"value": have,
		"remaining": maxi(need - have, 0),
		"share": clampf(float(have) / float(maxi(need, 1)), 0.0, 1.0),
	}


func to_dict() -> Dictionary:
	var out := {}
	for key in by_district.keys():
		out[String(key)] = int(by_district[key])
	return out


func from_dict(data: Dictionary) -> void:
	by_district.clear()
	for key in data.keys():
		set_rep(String(key), int(data[key]))
