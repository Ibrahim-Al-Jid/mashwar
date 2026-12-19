class_name Job
extends RefCounted
## One delivery: two nodes on the city graph, a cargo, a distance and a clock.

var id: int = 0
var cargo: Dictionary = {}
var pickup: int = -1
var drop: int = -1
var distance_m: float = 0.0
var time_limit_s: float = 120.0
var base_fee: float = 0.0
var accepted_at: float = -1.0
## A job whose second leg is a metro ride. Nothing generates one before phase 5, but the flag
## exists so the timetable's shutdown is a rule the job system already obeys.
var metro_leg := false
## What a two-leg job's ride is: the two stations, the line, the hops, the fare and the figures
## the card shows. Empty on a job that is driven end to end.
var metro: Dictionary = {}
## Every drop of the order, in the order they are handed over. A one-drop job has a single
## entry, which is the plain delivery the earlier phases do.
var drops: Array[int] = []
## How many of those drops have been handed over.
var drops_done := 0
## Who is waiting for it. The card says a name rather than "a customer", and the same order keeps
## the same name from the offer to the hand-over because it is chosen from the job's own id.
var customer := ""
## The customer's own line about the order, in the language it is read in: the row is kept, not
## the words, so a language switch re-reads it.
var flavour_cargo := ""


func cargo_name() -> String:
	var locale := Locale.shared()
	match str(cargo.get("id", "")):
		"parcel": return locale.t("cargo.parcel")
		"food": return locale.t("cargo.food")
		"water_crates": return locale.t("cargo.water_crates")
		"gas_cylinder": return locale.t("cargo.gas_cylinder")
		"furniture": return locale.t("cargo.furniture")
		"electronics": return locale.t("cargo.electronics")
		_: return str(cargo.get("name", locale.t("cargo.generic")))


## The customer's line about this order, in the language in force.
func flavour() -> String:
	return Content.shared().flavour_for(flavour_cargo, id)


func is_fragile() -> bool:
	return bool(cargo.get("fragile", false))


func to_dict() -> Dictionary:
	return {
		"id": id, "cargo": cargo, "pickup": pickup, "drop": drop,
		"distance_m": distance_m, "time_limit_s": time_limit_s, "base_fee": base_fee,
		"metro_leg": metro_leg, "metro": metro, "drops": drops, "drops_done": drops_done,
		"flavour_cargo": flavour_cargo,
	}


static func from_dict(data: Dictionary) -> Job:
	var job := Job.new()
	job.id = int(data.get("id", 0))
	job.cargo = data.get("cargo", {})
	job.pickup = int(data.get("pickup", -1))
	job.drop = int(data.get("drop", -1))
	job.distance_m = float(data.get("distance_m", 0.0))
	job.time_limit_s = float(data.get("time_limit_s", 120.0))
	job.base_fee = float(data.get("base_fee", 0.0))
	job.metro_leg = bool(data.get("metro_leg", false))
	job.metro = data.get("metro", {})
	job.drops.clear()
	for node in data.get("drops", []):
		job.drops.append(int(node))
	if job.drops.is_empty() and job.drop >= 0:
		job.drops.append(job.drop)
	job.drops_done = int(data.get("drops_done", 0))
	job.flavour_cargo = str(data.get("flavour_cargo", ""))
	# The name is not stored: it is a function of the id, so a save written before the names
	# existed still reads with one, and a name rewritten in the table reaches an old save.
	job.customer = Content.shared().customer_for(job.id)
	return job
