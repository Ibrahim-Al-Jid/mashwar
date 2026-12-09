class_name VehicleShop
extends RefCounted
## Buying a vehicle. Upgrades owns what a vehicle can be fitted with; this owns which ones are in
## the yard and what it costs to add one.
##
## The decision the plan leaves open, written here: the price is spent at the moment of purchase,
## the balance is checked first, and a purchase that cannot be paid for changes nothing and says
## what is missing. No credit, no deposit, no confirmation step. A purchase adds the vehicle to
## the yard and nothing else: putting the player in it is the garage panel's job, because the swap
## has to move the camera, the streamer and the job's idea of the vehicle with it.

static func ids() -> Array:
	return VehicleSpec.ids()


static func price(vehicle_id: String) -> float:
	return Payout.money(float(VehicleSpec.load_one(vehicle_id).get("price", 0.0)))


static func owned(state: GameState, vehicle_id: String) -> bool:
	return state != null and state.owned.has(vehicle_id)


## What is missing from the wallet, for a screen that has to say why it will not sell.
static func short_by(state: GameState, vehicle_id: String) -> float:
	if owned(state, vehicle_id):
		return 0.0
	var money := state.money if state != null else 0.0
	return Payout.money(maxf(price(vehicle_id) - money, 0.0))


static func buy(state: GameState, vehicle_id: String, shift: Shift = null) -> Dictionary:
	var out := {
		"ok": false, "vehicle_id": vehicle_id, "price": 0.0, "charged": 0.0,
		"money": state.money if state != null else 0.0, "reason": "",
	}
	if not VehicleSpec.ids().has(vehicle_id):
		out["reason"] = Locale.shared().t("shop.reason.not_sold")
		return out
	var cost := price(vehicle_id)
	out["price"] = cost
	if state == null:
		out["reason"] = Locale.shared().t("shop.reason.nobody")
		return out
	if state.owned.has(vehicle_id):
		out["reason"] = Locale.shared().t("shop.reason.owned")
		return out
	if state.money < cost:
		out["reason"] = Locale.shared().tf("shop.reason.short", [Payout.money(cost - state.money)])
		return out
	state.money = Payout.money(state.money - cost)
	state.owned.append(vehicle_id)
	if shift != null:
		shift.record_purchase(cost)
	out["ok"] = true
	out["charged"] = cost
	out["money"] = state.money
	return out
