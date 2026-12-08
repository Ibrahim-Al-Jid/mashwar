class_name Home
extends RefCounted
## The player's address: the door he parks outside, walks in at, sleeps behind and wakes in.
##
## PLAN 5.8 owns four things here and nothing more:
##   the address, which is one of the world's own home nodes in a district, so the house on it,
##   the door and the parking spot stay world work and this record never invents a street name;
##   the rent tie, so the day's rent is charged for an address and not for nothing;
##   the parked vehicle, so the vehicle is at the same kerb when the next day starts;
##   and the night itself, one call that runs the rest sequence Shift owns.
##
## The address is the load-bearing part. A save with no home section has no address, which is
## what "nothing bought" means on disk, and a player with no address pays no rent, parks nowhere
## and cannot rest: a v1 save loads with none and the game gives him one when it starts.
##
## Positions are plain numbers rather than Vector2 because the save is JSON, and a record that
## comes back out of a save has to be the same record that went in.

const SAVE_VERSION := 1

## Whether the player has an address at all. A version 1 save has none.
var owned := false
var district := ""
## The world's own home node the door stands on, and where that door is in the plane the world
## is laid out in.
var node_id := -1
var door_x := 0.0
var door_z := 0.0
## What the day's rent is charged for. Read from data/economy.json, never typed here.
var rent_per_day := 0.0
## The vehicle at the kerb: its id, where it stands and which way it points. Empty means the
## record was never written, and then nothing is put back on the next day.
var parked: Dictionary = {}


## Move in at one of the world's own home nodes. Nothing is charged: this is the address the
## player has, and the rent is the daily cost of it.
func move_in(district_id: String, home_node: int, door: Vector2) -> void:
	owned = true
	district = district_id
	node_id = home_node
	door_x = door.x
	door_z = door.y
	rent_per_day = Payout.garage_rent()


func has_address() -> bool:
	return owned and not district.is_empty() and node_id >= 0


func door_position() -> Vector2:
	return Vector2(door_x, door_z)


func address() -> Dictionary:
	return {"district": district, "node": node_id, "door": [door_x, door_z]}


## What the day's rent is charged for: the address. Zero when there is no address, because a
## player with nowhere to sleep is not paying for one.
func rent_for_the_day() -> float:
	if not has_address():
		return 0.0
	return Payout.money(rent_per_day)


## Leave the vehicle at the kerb. `position` is where it stands in the plane the world is laid
## out in, so the next day starts with it exactly there.
func park(vehicle_id: String, position: Vector2, heading: float) -> void:
	parked = {
		"vehicle_id": vehicle_id,
		"position": [position.x, position.y],
		"heading": heading,
	}


func has_parked_vehicle() -> bool:
	return not parked.is_empty()


func parked_vehicle_id() -> String:
	return String(parked.get("vehicle_id", ""))


func parked_position() -> Vector2:
	var at: Array = parked.get("position", [])
	if at.size() < 2:
		return Vector2.ZERO
	return Vector2(float(at[0]), float(at[1]))


func parked_heading() -> float:
	return float(parked.get("heading", 0.0))


## The night: one call for the door. It runs the rest sequence the plan fixes
## (Shift.rest_at_home) with this address's rent, and takes that rent out of the wallet for the
## day that actually ended, so the summary's rent line and the change in the wallet are the same
## number. A rest that ends no day charges nothing. The vehicle stays where it was parked:
## nothing here moves it, which is what keeps it at the same kerb in the morning.
##
## The summary comes back for the caller to show, and `ended` says whether there was a day to end.
##
## Decision (the plan has no rule for it): the rent is charged whether or not the wallet covers
## it, so a wallet under the day's rent goes negative. Clamping it at zero would break the one
## rule the summary has to keep, that earned less spent is the change in the player's money, and
## a debt or an eviction would be a rule the plan does not have. Arrears handling is deliberately
## out of scope until PLAN has a rule for it.
func rest(state: GameState, shift: Shift, lifetime: Lifetime, clock_minutes: float, clock_day: int) -> Dictionary:
	var wake := Shift.next_wake(clock_minutes, clock_day)
	if not has_address():
		return {
			"ended": false,
			"folded": false,
			"day": shift.day,
			"rent": 0.0,
			"summary": {},
			"wake_minutes": float(wake["minutes"]),
			"wake_day": int(wake["day"]),
			"reason": "no_address",
		}
	var night := shift.rest_at_home(clock_minutes, clock_day, lifetime, rent_for_the_day())
	if bool(night.get("ended", false)) and state != null:
		state.money = Payout.money(state.money - float(night.get("rent", 0.0)))
	return night


func to_dict() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"owned": owned,
		"district": district,
		"node_id": node_id,
		"door": [door_x, door_z],
		"rent_per_day": rent_per_day,
		"parked": parked.duplicate(true),
	}


## Read an address back. A section that is not there, or a shorter one, reads as no address at
## all rather than as an invented one: a save that never wrote a home never bought one.
func from_dict(data: Dictionary) -> void:
	owned = bool(data.get("owned", false))
	district = String(data.get("district", ""))
	node_id = int(data.get("node_id", -1))
	var door: Array = data.get("door", [])
	door_x = float(door[0]) if door.size() > 0 else 0.0
	door_z = float(door[1]) if door.size() > 1 else 0.0
	rent_per_day = Payout.money(float(data.get("rent_per_day", 0.0)))
	if rent_per_day <= 0.0 and owned:
		rent_per_day = Payout.garage_rent()
	parked = {}
	var at: Variant = data.get("parked", {})
	if typeof(at) == TYPE_DICTIONARY:
		var record: Dictionary = (at as Dictionary).duplicate(true)
		var pos: Variant = record.get("position", [])
		if typeof(pos) == TYPE_ARRAY and (pos as Array).size() >= 2:
			record["position"] = [float((pos as Array)[0]), float((pos as Array)[1])]
			parked = record
