class_name Shift
extends RefCounted
## One shift: what came in, what went out, and the summary the day ends with.
##
## PLAN 8: a shift is one game day, and it ends with a summary that shows deliveries,
## distance, earned, spent, the reputation change and the hour it ended at. One game day is
## one real hour (D-024), so a shift is a sitting.
##
## The summary's arithmetic has one rule that keeps it honest: earned minus spent has to equal
## the change in the player's money, to the pound. That is why the fuel a delivery burned is
## counted here as spent rather than again at the pump (data/economy.json, fuel), and why the
## damage a load took is counted as lost rather than as spent.

const MINUTES_PER_DAY := 1440.0

var started_minutes := 420.0
var day := 0
var deliveries := 0
var distance_m := 0.0
## What customers paid: the base fee, the distance and the time bonus.
var earned := 0.0
## What it cost: the fuel the deliveries burned, the fares, the parking, the damage.
var fuel := 0.0
var fares := 0.0
var damage := 0.0
## What was paid out at a counter: repairs, purchases, the day's rent.
var repairs := 0.0
var purchases := 0.0
var rent := 0.0
## Litres put in at a station. Recorded so the summary can say it; not charged again, because
## the payout already took the fuel money delivery by delivery.
var litres := 0.0
## Cash handed over at the metro window for a ticket. That is when the money leaves the wallet,
## so it is what the summary counts. The fare the ticket covers is kept in fares_on_ticket for
## the screen and is not a second outflow.
var tickets := 0.0
var fares_on_ticket := 0.0
var reputation_change := 0
var reputation_by_district: Dictionary = {}
var jobs_expired := 0
var crashes := 0


## A shift starts at the hour the player starts, which is 07:00 on a new game (D-028).
func start(at_minutes: float, on_day: int) -> void:
	started_minutes = fposmod(at_minutes, MINUTES_PER_DAY)
	day = on_day
	deliveries = 0
	distance_m = 0.0
	earned = 0.0
	fuel = 0.0
	fares = 0.0
	damage = 0.0
	repairs = 0.0
	purchases = 0.0
	rent = 0.0
	litres = 0.0
	tickets = 0.0
	fares_on_ticket = 0.0
	reputation_change = 0
	reputation_by_district.clear()
	jobs_expired = 0
	crashes = 0


## The clock rolls the day over at midnight, so a shift ends when the day number moves.
func has_ended(clock_day: int) -> bool:
	return clock_day > day


## The ledger as it goes into a save. Every field is a number or a map of numbers, so the
## payload comes back out of JSON as the same ledger.
func to_dict() -> Dictionary:
	return {
		"started_minutes": started_minutes,
		"day": day,
		"deliveries": deliveries,
		"distance_m": distance_m,
		"earned": earned,
		"fuel": fuel,
		"fares": fares,
		"damage": damage,
		"repairs": repairs,
		"purchases": purchases,
		"rent": rent,
		"litres": litres,
		"tickets": tickets,
		"fares_on_ticket": fares_on_ticket,
		"reputation_change": reputation_change,
		"reputation_by_district": reputation_by_district.duplicate(),
		"jobs_expired": jobs_expired,
		"crashes": crashes,
	}


## Read a ledger back. Money returns to two decimals because that is what the ledger carries and
## what the summary shows, and a field a shorter ledger does not have reads as zero, so an older
## or partial ledger loads as a day with nothing in it rather than a crash.
func from_dict(data: Dictionary) -> void:
	start(float(data.get("started_minutes", started_minutes)), int(data.get("day", day)))
	deliveries = int(data.get("deliveries", 0))
	distance_m = maxf(float(data.get("distance_m", 0.0)), 0.0)
	earned = Payout.money(float(data.get("earned", 0.0)))
	fuel = Payout.money(float(data.get("fuel", 0.0)))
	fares = Payout.money(float(data.get("fares", 0.0)))
	damage = Payout.money(float(data.get("damage", 0.0)))
	repairs = Payout.money(float(data.get("repairs", 0.0)))
	purchases = Payout.money(float(data.get("purchases", 0.0)))
	rent = Payout.money(float(data.get("rent", 0.0)))
	litres = maxf(float(data.get("litres", 0.0)), 0.0)
	tickets = Payout.money(float(data.get("tickets", 0.0)))
	fares_on_ticket = Payout.money(float(data.get("fares_on_ticket", 0.0)))
	reputation_change = int(data.get("reputation_change", 0))
	jobs_expired = int(data.get("jobs_expired", 0))
	crashes = int(data.get("crashes", 0))
	var by: Dictionary = data.get("reputation_by_district", {})
	for district in by.keys():
		reputation_by_district[String(district)] = int(by[district])


func record_delivery(quote: Dictionary, driven_m: float, reputation: Dictionary = {}) -> void:
	deliveries += 1
	distance_m += maxf(driven_m, 0.0)
	earned += float(quote.get("gross", 0.0)) + float(quote.get("bonus", 0.0))
	fuel += float(quote.get("fuel", 0.0))
	fares += float(quote.get("fare", 0.0))
	damage += float(quote.get("damage", 0.0))
	_record_reputation(reputation)


func record_expiry(reputation: Dictionary = {}) -> void:
	jobs_expired += 1
	_record_reputation(reputation)


func record_repair(amount: float) -> void:
	repairs += maxf(amount, 0.0)


func record_purchase(amount: float) -> void:
	purchases += maxf(amount, 0.0)


func record_crash() -> void:
	crashes += 1


## A fill at a station: the litres are remembered for the summary, the money was already taken
## out of the payouts.
func record_refuel(litre_count: float) -> void:
	litres += maxf(litre_count, 0.0)


## Money handed over for a metro ticket, at the window. This is the outflow; the ride the ticket
## covers is not, which is what keeps the summary equal to the change in the wallet.
func record_ticket(amount: float) -> void:
	tickets += maxf(amount, 0.0)


## A ride a ticket covered, so the summary can show what the metro cost in fares.
func record_ticket_ride(fare: float) -> void:
	fares_on_ticket += maxf(fare, 0.0)


func _record_reputation(entry: Dictionary) -> void:
	if entry.is_empty():
		return
	var district := String(entry.get("district", ""))
	var delta := int(entry.get("delta", 0))
	if district.is_empty() or delta == 0:
		return
	reputation_change += delta
	reputation_by_district[district] = int(reputation_by_district.get(district, 0)) + delta


func spent() -> float:
	return Payout.money(fuel + fares + damage + repairs + purchases + tickets + rent)


func net() -> float:
	return Payout.money(earned - spent())


## The numbers the end of day screen shows. The rent for the day is charged here, once, so a
## shift that is read twice does not charge it twice: the second reading is the first reading.
##
## `end_minutes` has to be the moment the day rolled, which is midnight. A caller that has
## already moved the clock on to the hour the player woke up wants day_end_summary() instead.
func summary(end_minutes: float) -> Dictionary:
	if rent <= 0.0:
		rent = Payout.garage_rent()
	var ended := fposmod(end_minutes, MINUTES_PER_DAY)
	var elapsed_minutes := fposmod(ended - started_minutes, MINUTES_PER_DAY)
	if elapsed_minutes <= 0.0:
		elapsed_minutes = MINUTES_PER_DAY
	var game_hours := elapsed_minutes / 60.0
	# One game day is one real hour (D-024), so the rate the earnings band is set in is the
	# money per real hour, which is the money per whole game day.
	var real_hours := game_hours / 24.0
	var value := net()
	return {
		"day": day,
		"started_at": clock_text(started_minutes),
		"ended_at": clock_text(ended),
		"game_hours": game_hours,
		"real_hours": real_hours,
		"deliveries": deliveries,
		"distance_km": distance_m / 1000.0,
		"earned": Payout.money(earned),
		"spent": spent(),
		"fuel": Payout.money(fuel),
		"fares": Payout.money(fares),
		"damage": Payout.money(damage),
		"repairs": Payout.money(repairs),
		"purchases": Payout.money(purchases),
		"rent": Payout.money(rent),
		"tickets": Payout.money(tickets),
		"fares_on_ticket": Payout.money(fares_on_ticket),
		"litres": litres,
		"net": value,
		"per_hour": value / maxf(real_hours, 0.0001),
		"reputation_change": reputation_change,
		"reputation_by_district": reputation_by_district.duplicate(),
		"jobs_expired": jobs_expired,
		"crashes": crashes,
	}


## The summary for the day that has just ended, with no argument to get wrong. A shift ends when
## the clock rolls its day at midnight, so the hour it ended at is midnight whatever hour the
## player wakes up, and this is safe to call after the clock has already moved past the roll.
func day_end_summary() -> Dictionary:
	return summary(0.0)


static func clock_text(minutes: float) -> String:
	var wrapped := fposmod(minutes, MINUTES_PER_DAY)
	return "%02d:%02d" % [int(wrapped) / 60, int(wrapped) % 60]


# --- the night's rest ------------------------------------------------------------------
#
# PLAN 5.8: resting at home ends the shift, folds the day into the lifetime totals and opens
# the summary, and the vehicle is at the same kerb when the next day starts. The order is the
# part that matters, so it lives in one function and nowhere else.

## The hour a day starts at: 07:00, the hour a new game starts (D-028). A night's rest ends at
## it, so a rest is one night and never a whole day of nothing.
const WAKE_MINUTES := 420.0


## The hour a rest ends at: the next 07:00 after the hour the clock shows. A rest that starts
## before it lands on the same day, a rest at or after it lands on the next one.
static func next_wake(clock_minutes: float, clock_day: int) -> Dictionary:
	var now := fposmod(clock_minutes, MINUTES_PER_DAY)
	var day := clock_day
	if now >= WAKE_MINUTES:
		day += 1
	return {"minutes": WAKE_MINUTES, "day": day}


## The game minutes between the hour the shift started and the hour the clock shows now, wrapped
## into a day. Zero means the clock is standing at the hour the shift started.
## How old a shift has to be before the door will end it. A chosen number, not a derived one:
## long enough that a day has a shape, short enough that a player who wants to stop is not held at
## the door. Read from data/economy.json so the choice is visible where the other prices are.
static func minimum_rest_hours() -> float:
	return float(Payout.section("rest").get("min_shift_hours", 4.0))


func elapsed_minutes(clock_minutes: float) -> float:
	return fposmod(fposmod(clock_minutes, MINUTES_PER_DAY) - started_minutes, MINUTES_PER_DAY)


## The day's rent, recorded once. The rent is a day's charge and not an accumulating one, so
## recording it twice with the same amount is recording it once.
func record_rent(amount: float) -> void:
	rent = maxf(amount, 0.0)


## Rest at home: the night that ends the day. The order is the point of this function and the
## plan names it (5.8), so it is here and only here:
##   1. the clock moves to the hour the player wakes at (next_wake),
##   2. has_ended(clock_day) decides whether a day ended at all,
##   3. day_end_summary(), with no argument to get wrong,
##   4. Lifetime.fold(that summary),
##   5. start(wake hour, wake day): a fresh ledger for the day he wakes into.
## `rent` is what the address charges for the day, recorded before the summary is taken so the
## summary carries it; a negative value leaves whatever the ledger already says.
##
## The summary comes back for the caller to show, with `ended` and the hour he wakes at. One
## day cannot be folded twice: a rest inside the first `minimum_rest_hours` of a shift is the
## door used too soon, and there is no day behind him to end. The threshold is data, not a
## number in this function, because it is a chosen one (data/economy.json, rest.min_shift_hours).
func rest_at_home(clock_minutes: float, clock_day: int, lifetime: Lifetime, rent: float = -1.0) -> Dictionary:
	var wake := next_wake(clock_minutes, clock_day)
	var out := {
		"ended": false,
		"folded": false,
		"day": day,
		"rent": 0.0,
		"summary": {},
		"wake_minutes": float(wake["minutes"]),
		"wake_day": int(wake["day"]),
	}
	if clock_day == day and elapsed_minutes(clock_minutes) < minimum_rest_hours() * 60.0:
		out["reason"] = "too_early"
		out["min_hours"] = minimum_rest_hours()
		out["message"] = "You have only been out %d minutes. A shift is %d hours: come back when you have driven one." % [
			int(elapsed_minutes(clock_minutes)), int(minimum_rest_hours())]
		return out
	if not has_ended(int(wake["day"])):
		return out
	if rent >= 0.0:
		record_rent(rent)
	var the_day := day
	var summary := day_end_summary()
	if lifetime != null:
		lifetime.fold(summary)
		out["folded"] = true
	out["summary"] = summary
	out["rent"] = float(summary.get("rent", 0.0))
	out["day"] = the_day
	start(float(wake["minutes"]), int(wake["day"]))
	out["ended"] = true
	return out
