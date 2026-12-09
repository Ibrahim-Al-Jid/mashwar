class_name UpgradeLevels
extends RefCounted
## The levels a player has bought, per vehicle, and the only place an upgrade is paid for.
##
## PLAN 5.4 and 5.7: an upgrade belongs to one vehicle, the levels are bought in order, and the
## save keeps a level per upgrade per vehicle id. Upgrades owns what a level does; this owns who
## has which one and what it cost.
##
## The money leaves the wallet here and nowhere else: buy() charges the next level's price
## through GameState.money, records it on the day's ledger, and hands back what it took. Nothing
## here touches the vehicle controller: spec_for() is the vehicle's own spec with the levels it
## has bought applied through Upgrades.apply, so the game keeps driving one plain dictionary and
## never learns that upgrades exist.
##
## A level is charged once. buy() only ever sells the next level, and a caller that passes the
## level its button was showing has a stale press refused rather than a second level sold, which
## is what keeps a double tap on a garage screen from buying two.

const SAVE_VERSION := 1

## vehicle id -> {upgrade id -> level}
var levels: Dictionary = {}
## What has left the wallet for upgrades this game.
var spent := 0.0


func level_of(vehicle_id: String, upgrade_id: String) -> int:
	var per_vehicle: Dictionary = levels.get(vehicle_id, {})
	return int(per_vehicle.get(upgrade_id, 0))


## What one vehicle has bought, as the map Upgrades.apply takes. A copy: a caller that changes
## it does not change the levels.
func purchased(vehicle_id: String) -> Dictionary:
	var per_vehicle: Variant = levels.get(vehicle_id, {})
	if typeof(per_vehicle) != TYPE_DICTIONARY:
		return {}
	return (per_vehicle as Dictionary).duplicate()


## The price of the next level of one upgrade, or -1 when it is already at the top.
func next_price(vehicle_id: String, upgrade_id: String) -> float:
	return Upgrades.next_price(upgrade_id, level_of(vehicle_id, upgrade_id))


func at_top(vehicle_id: String, upgrade_id: String) -> bool:
	return level_of(vehicle_id, upgrade_id) >= Upgrades.levels(upgrade_id).size()


func can_afford(state: GameState, vehicle_id: String, upgrade_id: String) -> bool:
	var price := next_price(vehicle_id, upgrade_id)
	return price >= 0.0 and state != null and state.money >= price


## Buy the next level of one upgrade for one vehicle. The price is charged through the wallet
## once, and recorded on the day's ledger when a shift is passed, so the summary's own rule
## holds: what came in less what went out is the change in the player's money.
##
## `expected_level` is the level the caller's button was showing. A press that arrives after the
## level was already bought is refused and charged nothing, so a level is never paid for twice.
func buy(state: GameState, vehicle_id: String, upgrade_id: String, shift: Shift = null, expected_level: int = -1) -> Dictionary:
	var bought := level_of(vehicle_id, upgrade_id)
	var out := {
		"ok": false, "level": bought, "price": 0.0, "charged": 0.0,
		"money": state.money if state != null else 0.0, "reason": "",
	}
	if not Upgrades.all().has(upgrade_id):
		out["reason"] = Locale.shared().t("upgrade.reason.not_sold")
		return out
	if expected_level > 0 and bought >= expected_level:
		out["reason"] = Locale.shared().t("upgrade.reason.owned")
		return out
	if at_top(vehicle_id, upgrade_id):
		out["reason"] = Locale.shared().t("upgrade.reason.top")
		return out
	var price := next_price(vehicle_id, upgrade_id)
	out["price"] = price
	if state == null:
		out["reason"] = Locale.shared().t("shop.reason.nobody")
		return out
	if state.money < price:
		out["reason"] = Locale.shared().tf("shop.reason.short", [Payout.money(price - state.money)])
		return out
	state.money = Payout.money(state.money - price)
	spent = Payout.money(spent + price)
	var per_vehicle: Dictionary = levels.get(vehicle_id, {})
	per_vehicle[upgrade_id] = bought + 1
	levels[vehicle_id] = per_vehicle
	if shift != null:
		shift.record_purchase(price)
	out["ok"] = true
	out["level"] = bought + 1
	out["charged"] = price
	out["money"] = state.money
	return out


## The spec the game drives: the vehicle's own numbers with the levels it has bought applied.
## The dictionary handed in is not touched, and applying the same levels twice gives the same
## spec, because a level is a state and not an increment.
func spec_for(spec: Dictionary) -> Dictionary:
	return Upgrades.apply(spec, purchased(String(spec.get("id", ""))))


## What every vehicle's levels are worth, for the garage screen's list.
func summary(vehicle_ids: Array) -> Array:
	var out: Array = []
	for id in vehicle_ids:
		var vehicle_id := String(id)
		var rows: Array = []
		for upgrade_id in Upgrades.ids():
			var level := level_of(vehicle_id, String(upgrade_id))
			if level <= 0:
				continue
			rows.append({"id": String(upgrade_id), "level": level, "price": next_price(vehicle_id, String(upgrade_id))})
		out.append({"vehicle": vehicle_id, "upgrades": rows})
	return out


func to_dict() -> Dictionary:
	var copy: Dictionary = {}
	for vehicle_id in levels.keys():
		copy[String(vehicle_id)] = (levels[vehicle_id] as Dictionary).duplicate()
	return {"version": SAVE_VERSION, "levels": copy, "spent": spent}


## Read the levels back. A save from before upgrades has none, which is what nothing bought
## means on disk, and a shorter section reads as the levels it does have rather than as a crash.
func from_dict(data: Dictionary) -> void:
	levels.clear()
	var saved: Variant = data.get("levels", {})
	if typeof(saved) == TYPE_DICTIONARY:
		for vehicle_id in (saved as Dictionary).keys():
			var per_vehicle: Variant = (saved as Dictionary)[vehicle_id]
			if typeof(per_vehicle) != TYPE_DICTIONARY:
				continue
			var kept: Dictionary = {}
			for upgrade_id in (per_vehicle as Dictionary).keys():
				var level := clampi(int((per_vehicle as Dictionary)[upgrade_id]), 0, Upgrades.levels(String(upgrade_id)).size())
				if level > 0:
					kept[String(upgrade_id)] = level
			if not kept.is_empty():
				levels[String(vehicle_id)] = kept
	spent = Payout.money(float(data.get("spent", 0.0)))
