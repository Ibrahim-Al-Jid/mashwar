class_name Balance
extends RefCounted
## The payout formula, in one place, so a number in the HUD can be traced to a line here.

## The live payout: the plan's formula, in one place, so a number in the HUD can be traced to a
## line in Payout and a rate in data/economy.json. Same arguments, same order as before, so every
## caller reads money the plan agrees with.
static func quote(base_fee: float, distance_m: float, vehicle: Dictionary, elapsed_s: float, time_limit_s: float, cargo_condition: float = 1.0) -> Dictionary:
	return Payout.quote(base_fee, distance_m, vehicle, elapsed_s, time_limit_s, cargo_condition)


## What a panel shop would charge to put the body right.
## Design numbers until phase 5 balances the economy: what a full panel and paint job costs
## on each vehicle, straight from its spec.
static func repair_cost(body_health: float, vehicle: Dictionary) -> float:
	var full := float(vehicle.get("repair_full_egp", 6000.0))
	return round((1.0 - clampf(body_health, 0.0, 1.0)) * full)
