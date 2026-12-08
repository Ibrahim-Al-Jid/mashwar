class_name Lifetime
extends RefCounted
## Everything the game has come to, added up from the ledgers that already exist.
##
## A shift's ledger is one day; this is the sum of the days. It never recomputes money from the
## rates: fold() takes a finished Shift.summary() and adds that summary's own lines, so the stats
## screen cannot disagree with the summaries the player already saw, and the lifetime total
## cannot drift from the wallet by the same arithmetic being done twice in two places.
##
## Two figures deliberately live elsewhere. The delivery count is GameState.deliveries, which the
## HUD already shows and which main.gd increments on every delivery, and the reputation is the
## Reputation ledger. Counting either of them here as well would give the game two numbers for
## one thing, and the screen would have to choose which one to believe.

var days := 0
var game_minutes := 0.0
var distance_m := 0.0
var earned := 0.0
var spent := 0.0
## The sink breakdown, in the same lines a day's summary shows. They add up to spent.
var fuel := 0.0
var damage := 0.0
var tickets := 0.0
var repairs := 0.0
var purchases := 0.0
var rent := 0.0
var expired := 0
var crashes := 0
var reputation_change := 0
## The best day the player has had, by what he kept.
var best_day_net := 0.0
var best_day_deliveries := 0


## Add one finished day. `summary` is a Shift.summary(), which is the only shape that gets
## folded: a day that was never summarised was never played to its end.
func fold(summary: Dictionary) -> void:
	days += 1
	game_minutes += float(summary.get("game_hours", 0.0)) * 60.0
	distance_m += float(summary.get("distance_km", 0.0)) * 1000.0
	earned = Payout.money(earned + float(summary.get("earned", 0.0)))
	spent = Payout.money(spent + float(summary.get("spent", 0.0)))
	fuel = Payout.money(fuel + float(summary.get("fuel", 0.0)))
	damage = Payout.money(damage + float(summary.get("damage", 0.0)))
	tickets = Payout.money(tickets + float(summary.get("tickets", 0.0)))
	repairs = Payout.money(repairs + float(summary.get("repairs", 0.0)))
	purchases = Payout.money(purchases + float(summary.get("purchases", 0.0)))
	rent = Payout.money(rent + float(summary.get("rent", 0.0)))
	expired += int(summary.get("jobs_expired", 0))
	crashes += int(summary.get("crashes", 0))
	reputation_change += int(summary.get("reputation_change", 0))
	var net := float(summary.get("net", 0.0))
	if net > best_day_net:
		best_day_net = Payout.money(net)
		best_day_deliveries = int(summary.get("deliveries", 0))


## What the whole game has kept: what came in less what went out, to the pound.
func kept() -> float:
	return Payout.money(earned - spent)


func hours() -> float:
	return game_minutes / 60.0


## One game day is one real hour (D-024), so this is the hours a player sat and played.
func real_hours() -> float:
	return game_minutes / 60.0 / 24.0


func kept_per_day() -> float:
	return Payout.money(kept() / maxf(float(days), 1.0))


func kept_per_real_hour() -> float:
	return kept() / maxf(real_hours(), 0.0001)


func to_dict() -> Dictionary:
	return {
		"days": days,
		"game_minutes": game_minutes,
		"distance_m": distance_m,
		"earned": earned,
		"spent": spent,
		"fuel": fuel,
		"damage": damage,
		"tickets": tickets,
		"repairs": repairs,
		"purchases": purchases,
		"rent": rent,
		"expired": expired,
		"crashes": crashes,
		"reputation_change": reputation_change,
		"best_day_net": best_day_net,
		"best_day_deliveries": best_day_deliveries,
	}


func from_dict(data: Dictionary) -> void:
	days = maxi(int(data.get("days", 0)), 0)
	game_minutes = maxf(float(data.get("game_minutes", 0.0)), 0.0)
	distance_m = maxf(float(data.get("distance_m", 0.0)), 0.0)
	earned = Payout.money(float(data.get("earned", 0.0)))
	spent = Payout.money(float(data.get("spent", 0.0)))
	fuel = Payout.money(float(data.get("fuel", 0.0)))
	damage = Payout.money(float(data.get("damage", 0.0)))
	tickets = Payout.money(float(data.get("tickets", 0.0)))
	repairs = Payout.money(float(data.get("repairs", 0.0)))
	purchases = Payout.money(float(data.get("purchases", 0.0)))
	rent = Payout.money(float(data.get("rent", 0.0)))
	expired = maxi(int(data.get("expired", 0)), 0)
	crashes = maxi(int(data.get("crashes", 0)), 0)
	reputation_change = int(data.get("reputation_change", 0))
	best_day_net = Payout.money(float(data.get("best_day_net", 0.0)))
	best_day_deliveries = maxi(int(data.get("best_day_deliveries", 0)), 0)
