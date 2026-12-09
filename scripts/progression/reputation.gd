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


static func rules() -> Dictionary:
	return Payout.section("reputation")


static func progression() -> Dictionary:
	return Payout.section("progression")


static func unlock_order() -> Array:
	var order: Array = progression().get("unlock_order", [])
	return order.duplicate()


static func threshold(district: String) -> int:
	var table: Dictionary = progression().get("unlock_threshold", {})
	return int(table.get(district, 0))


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


## Whether the player may take work in a district. A district with no threshold in the data is
## open: the gate only ever closes what the plan says is closed.
func is_unlocked(district: String) -> bool:
	if not (progression().get("unlock_threshold", {}) as Dictionary).has(district):
		return true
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
