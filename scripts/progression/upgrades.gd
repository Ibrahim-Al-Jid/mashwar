class_name Upgrades
extends RefCounted
## What money buys for the vehicle, as data: four upgrades, three levels each, and what each
## level does to the numbers in data/vehicle_specs.json.
##
## PLAN 8 puts engine, tyres, cargo rack and suspension behind money. The effect of a level is
## a multiplier or an addition to a field the vehicle already has, so an upgraded vehicle is
## still one plain spec dictionary and nothing in the driving code learns about upgrades.
##
## `purchased` is the level bought per upgrade for one vehicle: {"engine": 2, "tyres": 1}. The
## save keeps one of those per vehicle id (5.7).

const PATH := "res://data/upgrades.json"

static var _data: Dictionary = {}
static var _loaded := false


static func data() -> Dictionary:
	if _loaded:
		return _data
	_loaded = true
	if not FileAccess.file_exists(PATH):
		push_error("Upgrades: missing %s" % PATH)
		return _data
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Upgrades: %s is not a JSON object" % PATH)
		return _data
	_data = parsed
	return _data


static func all() -> Dictionary:
	var found: Variant = data().get("upgrades", {})
	return found if typeof(found) == TYPE_DICTIONARY else {}


static func ids() -> Array:
	var out := all().keys()
	out.sort()
	return out


static func levels(upgrade_id: String) -> Array:
	var entry: Dictionary = all().get(upgrade_id, {})
	var found: Variant = entry.get("levels", [])
	return found if typeof(found) == TYPE_ARRAY else []


static func level_entry(upgrade_id: String, level: int) -> Dictionary:
	for row in levels(upgrade_id):
		if typeof(row) == TYPE_DICTIONARY and int((row as Dictionary).get("level", 0)) == level:
			return row
	return {}


static func price(upgrade_id: String, level: int) -> float:
	return Payout.money(float(level_entry(upgrade_id, level).get("price_egp", 0.0)))


## The price of the next level for one upgrade, or -1 when it is already at the top.
static func next_price(upgrade_id: String, bought: int) -> float:
	if bought >= levels(upgrade_id).size():
		return -1.0
	return price(upgrade_id, bought + 1)


## What a whole shopping list costs, which is what the garage screen shows before a purchase.
static func total_price(purchased: Dictionary) -> float:
	var sum := 0.0
	for key in purchased.keys():
		var id := String(key)
		var bought := int(purchased[key])
		for level in range(1, bought + 1):
			sum += price(id, level)
	return Payout.money(sum)


## The spec a vehicle drives with once its upgrades are on it. The original dictionary is not
## touched: the caller gets a new one.
##
## A level is a state, not an increment: level 3's effect is the whole upgrade, so the numbers
## in the file are what the vehicle ends up with and not three multipliers stacked on top of
## each other. Stacking them would make a level 3 engine a 39 percent quicker vehicle, which is
## a different game from the one the plan describes.
static func apply(spec: Dictionary, purchased: Dictionary) -> Dictionary:
	var out := spec.duplicate(true)
	for key in purchased.keys():
		var id := String(key)
		var bought := clampi(int(purchased[key]), 0, levels(id).size())
		if bought <= 0:
			continue
		_apply_level(out, id, bought)
	return out


static func _apply_level(spec: Dictionary, upgrade_id: String, level: int) -> void:
	var entry := level_entry(upgrade_id, level)
	var effect: Variant = entry.get("effect", {})
	if typeof(effect) != TYPE_DICTIONARY:
		return
	var rules: Dictionary = effect
	if rules.has("accel_0_40_s_mult"):
		spec["accel_0_40_s"] = float(spec.get("accel_0_40_s", 6.0)) * float(rules["accel_0_40_s_mult"])
	if rules.has("top_speed_kmh_mult"):
		spec["top_speed_kmh"] = float(spec.get("top_speed_kmh", 55.0)) * float(rules["top_speed_kmh_mult"])
	if rules.has("grip_mult"):
		spec["grip"] = clampf(float(spec.get("grip", 0.8)) * float(rules["grip_mult"]), 0.0, 1.6)
	if rules.has("braking_mps2_mult"):
		spec["braking_mps2"] = float(spec.get("braking_mps2", 7.0)) * float(rules["braking_mps2_mult"])
	if rules.has("load_brake_distance_penalty_mult"):
		spec["load_brake_distance_penalty"] = float(spec.get("load_brake_distance_penalty", 0.05)) \
			* float(rules["load_brake_distance_penalty_mult"])
	if rules.has("body_strength_mult"):
		spec["body_strength"] = float(spec.get("body_strength", 80.0)) * float(rules["body_strength_mult"])
	if rules.has("slots_add"):
		var caps: Dictionary = data().get("rack_slots_cap", {})
		var cap := int(caps.get(String(spec.get("id", "")), 99))
		var slots := int(spec.get("cargo_slots", 1)) + int(rules["slots_add"])
		spec["cargo_slots"] = mini(slots, cap)
