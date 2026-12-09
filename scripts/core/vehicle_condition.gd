class_name VehicleCondition
extends RefCounted
## Fuel, body, and the two ways out of trouble: a tow and a repair.
##
## The state itself lives on the vehicle, because the driving code reads it every frame: `fuel_l`,
## `fuel_capacity_l` and `body_health`. What lives here is the rules and the prices, so the quote a
## screen shows, the bill a test asserts and the money a wallet is charged are the same number.
##
## Three decisions this file makes, because the plan leaves them open and a game needs one answer:
##
##   A tow always happens. There is no state the player cannot leave, so a player who cannot afford
##   the fee is towed anyway and the fee is taken up to the balance. Money never goes below zero,
##   and `short` says the balance did not cover it.
##
##   A dry tank is towed to a petrol station and filled there. Fuel is charged from the job's payout
##   rather than at the pump (data/economy.json, fuel.tank_refill_charges_cash is false), so a refill
##   is free by design and a tow costs fifteen game minutes and thirty pounds, not a second bill.
##
##   A wrecked body is towed to the garage and the repair is a separate bill, priced by
##   Payout.repair_cost: the missing share of a rebuild above forty percent health, climbing below
##   it. The tow does not repair, and the repair does not tow. A repair that cannot be paid for in
##   full is done in proportion to what was paid, so a broke player is never handed a free rebuild.

enum Trouble { NONE, DRY, WRECKED }

const GARAGE := "garage"
const PETROL := "petrol"


## What is wrong with the vehicle, in the order that matters: a wrecked body cannot be driven even
## with a full tank, and a dry tank cannot be driven even with a straight body.
static func trouble(vehicle: Vehicle) -> int:
	if vehicle == null:
		return Trouble.NONE
	if float(vehicle.body_health) <= 0.0:
		return Trouble.WRECKED
	if vehicle.is_empty():
		return Trouble.DRY
	return Trouble.NONE


static func is_stranded(vehicle: Vehicle) -> bool:
	return trouble(vehicle) != Trouble.NONE


## Where a vehicle in this state is taken: a dry one to the petrol station, a wrecked one to the
## garage.
static func destination_for(state: int) -> String:
	return GARAGE if state == Trouble.WRECKED else PETROL


## What the tow costs, before it is paid. `fee` is what will actually be charged against this
## balance: the listed fee, or everything the player has, whichever is less.
static func tow_quote(money: float) -> Dictionary:
	var tow := Payout.tow()
	var listed := float(tow.get("fee", 30.0))
	var balance := maxf(money, 0.0)
	return {
		"fee": minf(listed, balance),
		"listed_fee": listed,
		"short": balance < listed,
		"game_minutes": float(tow.get("game_minutes", 15.0)),
	}


## Tow the vehicle to `to`, charge the fee, and give the clock the minutes it took. A dry vehicle
## is filled at the station it lands at; a wrecked one is not repaired by being moved.
static func tow(vehicle: Vehicle, state: GameState, to: Vector2, clock: Variant = null) -> Dictionary:
	var state_before := trouble(vehicle)
	if state_before == Trouble.NONE:
		return {"towed": false, "reason": "not stranded"}
	var quote := tow_quote(state.money)
	state.money = maxf(state.money - float(quote["fee"]), 0.0)
	var moved := 0.0
	var in_tree := vehicle.is_inside_tree()
	var from: Vector3 = vehicle.global_position if in_tree else vehicle.position
	var to_3d := Vector3(to.x, from.y, to.y)
	if in_tree:
		vehicle.global_position = to_3d
	else:
		vehicle.position = to_3d
	moved = Vector2(from.x, from.z).distance_to(to)
	vehicle.speed = 0.0
	vehicle.throttle = 0.0
	if state_before == Trouble.DRY:
		vehicle.refuel()
	if clock != null and clock.has_method("advance_minutes"):
		clock.advance_minutes(float(quote["game_minutes"]))
	return {
		"towed": true,
		"trouble": state_before,
		"to": destination_for(state_before),
		"fee": quote["fee"],
		"listed_fee": quote["listed_fee"],
		"short": quote["short"],
		"game_minutes": quote["game_minutes"],
		"moved_m": moved,
		"refuelled": state_before == Trouble.DRY,
	}


## What the panel shop would charge to put the body right, from the tuned curve.
static func repair_quote(vehicle: Vehicle) -> Dictionary:
	var health := clampf(float(vehicle.body_health), 0.0, 1.0)
	return {
		"health": health,
		"cost": Payout.repair_cost(health, vehicle.spec),
		"full_egp": float(vehicle.spec.get("repair_full_egp", 0.0)),
		"needed": health < 1.0,
	}


## The bill. Paid down to the balance and no further, and the body comes back in proportion to what
## was actually paid.
static func repair(vehicle: Vehicle, state: GameState) -> Dictionary:
	var quote := repair_quote(vehicle)
	if not bool(quote["needed"]):
		return {"repaired": false, "cost": 0.0, "health": float(quote["health"]), "short": false}
	var listed := float(quote["cost"])
	var balance := maxf(state.money, 0.0)
	var charged := minf(listed, balance)
	state.money = maxf(balance - charged, 0.0)
	var share := 1.0 if listed <= 0.0 else charged / listed
	var health := float(quote["health"])
	var after := clampf(health + (1.0 - health) * share, 0.0, 1.0)
	vehicle.body_health = after
	return {
		"repaired": true,
		"cost": charged,
		"listed_cost": listed,
		"short": charged < listed,
		"health": after,
	}


## A clean hour costs body wear, which is what the repair bill is for at the end of it.
static func wear(vehicle: Vehicle, hours: float) -> float:
	var rate := float(Payout.section("repair").get("wear_per_clean_hour", 0.03))
	var before := float(vehicle.body_health)
	var loss := maxf(hours, 0.0) * rate
	vehicle.body_health = clampf(before - loss, 0.0, 1.0)
	return before - float(vehicle.body_health)
