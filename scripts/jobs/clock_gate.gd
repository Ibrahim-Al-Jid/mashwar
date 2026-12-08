class_name JobClockGate
extends RefCounted
## What the clock allows a job to be, which is the one place the job system asks the hour.
##
## Two rules from PLAN 5.7: a job is collected from a shop that is open, and a two-leg job
## needs the metro running, so nothing is offered that the player cannot start at 03:00.

var hours: ShopHours
var timetable: Timetable
var clock: GameClock
var shop_type_of: Callable
var all_night_shops: Dictionary = {}


func setup(hours_data: ShopHours, timetable_data: Timetable, clock_data: GameClock, type_of: Callable) -> void:
	hours = hours_data
	timetable = timetable_data
	clock = clock_data
	shop_type_of = type_of


func can_offer(shop_node: int, metro_leg: bool = false) -> bool:
	if metro_leg and not metro_running():
		return false
	return shop_open(shop_node)


func shop_open(shop_node: int) -> bool:
	if hours == null or clock == null:
		return true
	var shop_type := String(shop_type_of.call(shop_node)) if shop_type_of.is_valid() else ""
	var all_night := bool(all_night_shops.get(shop_node, false))
	return hours.is_open(shop_type, clock.minutes, all_night)


func metro_running() -> bool:
	return timetable != null and clock != null and timetable.is_system_running(clock.minutes)


## The sentence a HUD or a refusal can show, so the player is told why rather than left with an
## offer that never appears.
func explain(shop_node: int, metro_leg: bool = false) -> String:
	if metro_leg and not metro_running():
		return "The metro is shut until the first train."
	if not shop_open(shop_node):
		var shop_type := String(shop_type_of.call(shop_node)) if shop_type_of.is_valid() else ""
		var opens := hours.open_minutes(shop_type) if hours != null else 0.0
		return "Closed until %02d:%02d." % [int(opens) / 60, int(opens) % 60]
	return ""
