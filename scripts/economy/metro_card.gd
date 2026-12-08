class_name MetroCard
extends RefCounted
## The metro card: what it costs, what is on it, and what a ride takes off it.
##
## The card holds money the player has already handed over at a ticket window, and a ride is
## charged once, at the gate, out of that balance. The fare itself comes from MetroFares, so
## there is one fare table in the game and the card does not keep a second copy of it.
##
## The card never goes below zero: a ride it cannot pay for is refused and says why. And it
## never touches the wallet itself. Every call returns the cash movement and the caller applies
## it, which is what lets a test, the payout screen and the save all see the same arithmetic.
##
## Because the ride is charged here, the fare is not taken off the payout as well: the payout
## shows the fare as a line the card paid. data/economy.json says so under metro_card.

const PATH := "res://data/economy.json"

var owned := false
var balance := 0.0
## Fares taken off the card, for the day summary. Not a second wallet outflow: the money left
## the wallet when it was put on the card.
var spent := 0.0
var rides := 0
var topped_up := 0.0


static func rules() -> Dictionary:
	var found: Variant = Payout.data().get("metro_card", {})
	return found if typeof(found) == TYPE_DICTIONARY else {}


static func price() -> float:
	return Payout.money(float(rules().get("price_egp", 20.0)))


static func low_balance() -> float:
	return Payout.money(float(rules().get("low_balance_egp", 10.0)))


## Buying the card: the plastic, once. It starts empty, so the first ride needs a top-up too.
func buy() -> Dictionary:
	if owned:
		return {"ok": false, "charged": 0.0, "balance": balance, "reason": "You already have a metro card."}
	owned = true
	return {"ok": true, "charged": price(), "balance": balance, "reason": ""}


## Putting money on the card. The amount is what leaves the wallet.
func top_up(amount: float) -> Dictionary:
	if not owned:
		return {"ok": false, "charged": 0.0, "balance": balance, "reason": "Buy a card at the window first."}
	var step := maxf(float(rules().get("top_up_step_egp", 5.0)), 1.0)
	var least := maxf(float(rules().get("top_up_min_egp", 10.0)), step)
	var most := float(rules().get("max_balance_egp", 200.0))
	var wanted := Payout.money(amount)
	if wanted < least:
		return {"ok": false, "charged": 0.0, "balance": balance, "reason": "Top-ups start at %d EGP." % int(least)}
	if absf(fmod(wanted, step)) > 0.001:
		return {"ok": false, "charged": 0.0, "balance": balance, "reason": "Top-ups go on in %d EGP steps." % int(step)}
	if balance + wanted > most + 0.001:
		return {"ok": false, "charged": 0.0, "balance": balance, "reason": "A card holds at most %d EGP." % int(most)}
	balance = Payout.money(balance + wanted)
	topped_up = Payout.money(topped_up + wanted)
	return {"ok": true, "charged": wanted, "balance": balance, "reason": ""}


## The fare for a ride, from the one fare table there is.
func fare_for(jumps: int, interchanges: int = 0) -> float:
	return MetroFares.fare(jumps, interchanges)


func can_ride(jumps: int, interchanges: int = 0) -> bool:
	if not owned:
		return false
	return balance + 0.001 >= fare_for(jumps, interchanges)


func is_low() -> bool:
	return owned and balance < low_balance()


## Taking a ride. Returns what the gate took and what is left, or the reason it would not open.
func charge(jumps: int, interchanges: int = 0) -> Dictionary:
	var fare := fare_for(jumps, interchanges)
	if not owned:
		return {"ok": false, "fare": fare, "before": balance, "after": balance, "reason": "You need a metro card."}
	if fare <= 0.0:
		return {"ok": true, "fare": 0.0, "before": balance, "after": balance, "reason": ""}
	if balance + 0.001 < fare:
		return {
			"ok": false, "fare": fare, "before": balance, "after": balance,
			"reason": "Top up first: the ride is %d EGP and the card has %d." % [int(fare), int(balance)],
		}
	var before := balance
	balance = Payout.money(balance - fare)
	spent = Payout.money(spent + fare)
	rides += 1
	return {"ok": true, "fare": fare, "before": before, "after": balance, "reason": ""}


## The same charge, priced from a journey MetroFares has already worked out, so a planner that
## showed the fare and a gate that takes it cannot disagree.
func charge_journey(journey: Dictionary) -> Dictionary:
	return charge(int(journey.get("jumps", 0)), int(journey.get("interchanges", 0)))


func to_dict() -> Dictionary:
	return {
		"owned": owned,
		"balance": balance,
		"spent": spent,
		"rides": rides,
		"topped_up": topped_up,
	}


func from_dict(data: Dictionary) -> void:
	owned = bool(data.get("owned", owned))
	balance = Payout.money(float(data.get("balance", balance)))
	spent = Payout.money(float(data.get("spent", spent)))
	rides = int(data.get("rides", rides))
	topped_up = Payout.money(float(data.get("topped_up", topped_up)))
