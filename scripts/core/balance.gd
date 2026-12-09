class_name Balance
extends RefCounted
## The payout formula, in one place, so a number in the HUD can be traced to a line here.

## The live payout: the plan's formula, in one place, so a number in the HUD can be traced to a
## line in Payout and a rate in data/economy.json. Same arguments, same order as before, so every
## caller reads money the plan agrees with.
static func quote(base_fee: float, distance_m: float, vehicle: Dictionary, elapsed_s: float, time_limit_s: float, cargo_condition: float = 1.0) -> Dictionary:
	return Payout.quote(base_fee, distance_m, vehicle, elapsed_s, time_limit_s, cargo_condition)


## What a panel shop would charge to put the body right. The live price, from the tuned curve in
## Payout and the rates in data/economy.json, so the number the HUD quotes beside the body
## percentage is the number the workshop takes. It used to be a phase 1 copy of the spec's
## rebuild price, which quoted less than the bill.
static func repair_cost(body_health: float, vehicle: Dictionary) -> float:
	return Payout.repair_cost(body_health, vehicle)
