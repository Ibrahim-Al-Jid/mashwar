class_name SaveV2
extends RefCounted
## Save version 2: the wallet, the metro ticket, the reputation ledger, the day's ledger and the
## lifetime ledger, and the migration from a version 1 save that had none of the last three.
##
## The file is still SaveSystem's: it writes atomically, keeps a backup and refuses a file that
## does not read back. What it stores is this payload, and what comes back out is this reading.
## Keeping the payload and the migration in one place means a version 1 save has one place to be
## migrated and one test that says what it migrates into.
##
## The rule the migration follows: a version 1 save had no ticket and no day, so it loads with
## no ticket in hand and a ledger that starts at the hour the player resumes. It never loads with
## a ticket already bought, and it never loads with a day that was not played.
##
## Nothing here touches the clock, the wallet or the card: read() hands back the objects and the
## caller applies them, which is the same shape as every other call in this lane.
##
## Who writes what, in the running game: scripts/main.gd builds the payload by hand and writes
## shift, lifetime and home under the keys below. It deliberately does not write the reputation or
## the ticket, because a Reputation.new() built there would wipe the ledger it does not hold. The
## consequence is that neither survives a session today, which costs nothing while nothing in
## main.gd constructs them. When 5.5 or 5.6 is wired: whoever holds the live Reputation writes
## KEY_REPUTATION and whoever holds the ticket writes KEY_TICKET. read() already restores both when
## they are there and migrates both when they are not, so the writer is the only missing piece.

const VERSION := 2

const KEY_STATE := "state"
const KEY_TICKET := "ticket"
const KEY_SHIFT := "shift"
const KEY_REPUTATION := "reputation"
const KEY_LIFETIME := "lifetime"
const KEY_HOME := "home"
const KEY_UPGRADES := "upgrades"
## Version 1's clock section. Only the migration reads it, to start the day where the player
## left off; the running game keeps its own clock.
const KEY_DAY_CLOCK := "day_clock"

## The hour a new game starts at (D-028), for a save that does not say where the clock stood.
const DEFAULT_START_MINUTES := 420.0


## The whole save, built from the caller's own payload plus what this lane owns. The caller keeps
## its sections (the clock, the job, the vehicle) and hands its state over unchanged.
## `lifetime` is optional only so a caller that has never finished a day, which is a fresh game
## or a test, does not have to invent one. The section is written either way, so a save always has
## the same shape and a reader never has to guess whether a missing section means zero.
static func payload(base: Dictionary, ticket: MetroTicket, shift: Shift, reputation: Reputation,
		lifetime: Lifetime = null, home: Home = null, upgrades: UpgradeLevels = null) -> Dictionary:
	var out := base.duplicate(true)
	out["version"] = VERSION
	out[KEY_TICKET] = ticket.to_dict()
	out[KEY_SHIFT] = shift.to_dict()
	out[KEY_REPUTATION] = reputation.to_dict()
	out[KEY_LIFETIME] = (lifetime if lifetime != null else Lifetime.new()).to_dict()
	out[KEY_HOME] = (home if home != null else Home.new()).to_dict()
	out[KEY_UPGRADES] = (upgrades if upgrades != null else UpgradeLevels.new()).to_dict()
	return out


## Read a save of any version into the objects the game runs on. The result carries the version
## that was read, the version it was read as, and whether that took a migration, so a caller can
## log it without guessing.
static func read(data: Dictionary) -> Dictionary:
	var version := int(data.get("version", 1))
	var out := data.duplicate(true)
	out["version"] = version
	out["read_as"] = VERSION
	out["migrated"] = version < VERSION
	var state: Dictionary = out.get(KEY_STATE, {})
	if state.has("money"):
		state["money"] = Payout.money(float(state["money"]))
	out[KEY_STATE] = state
	out[KEY_TICKET] = _ticket_from(data.get(KEY_TICKET, {}))
	out[KEY_REPUTATION] = _reputation_from(data.get(KEY_REPUTATION, {}), state)
	out[KEY_SHIFT] = _shift_from(data)
	out[KEY_LIFETIME] = _lifetime_from(data.get(KEY_LIFETIME, {}))
	out[KEY_HOME] = _home_from(data.get(KEY_HOME, {}))
	out[KEY_UPGRADES] = _upgrades_from(data.get(KEY_UPGRADES, {}))
	return out


static func is_current(data: Dictionary) -> bool:
	return int(data.get("version", 0)) >= VERSION


## No ticket section means a save from before tickets existed, and the player has none in hand.
## A new MetroTicket holds nothing, so that is the whole migration: there is no path here that
## produces a ticket somebody did not buy.
static func _ticket_from(value: Variant) -> MetroTicket:
	var ticket := MetroTicket.new()
	if typeof(value) == TYPE_DICTIONARY and not (value as Dictionary).is_empty():
		ticket.from_dict(value)
	return ticket


## A version 1 save kept one reputation number, not a ledger per district. It lands in the
## district the player is standing in: the total is what the unlock gate counts, so this keeps
## every district the player had opened, and a version 1 save cannot say where the points were
## earned. A save with no reputation at all starts the ledger empty.
static func _reputation_from(value: Variant, state: Dictionary) -> Reputation:
	var rep := Reputation.new()
	if typeof(value) == TYPE_DICTIONARY and not (value as Dictionary).is_empty():
		rep.from_dict(value)
		return rep
	var total := int(state.get("reputation", 0))
	var district := String(state.get("district", ""))
	if total > 0 and not district.is_empty():
		rep.set_rep(district, total)
	return rep


## A save from before the lifetime was kept reads as a game with no finished day in it. The
## lifetime is the sum of the days, and a version 1 save never wrote one down, so inventing one
## from the wallet would be inventing days that were never played.
static func _lifetime_from(value: Variant) -> Lifetime:
	var life := Lifetime.new()
	if typeof(value) == TYPE_DICTIONARY and not (value as Dictionary).is_empty():
		life.from_dict(value)
	return life


## A save from before the home was kept has no address in it. The home is not invented from the
## wallet or from the district the player happens to be standing in: a version 1 save never paid
## rent for an address, so it loads with none and the game gives him one when it starts.
static func _home_from(value: Variant) -> Home:
	var home := Home.new()
	if typeof(value) == TYPE_DICTIONARY and not (value as Dictionary).is_empty():
		home.from_dict(value)
	return home


## A save from before upgrades were kept has nothing bought, and that is how it loads: the
## levels are the player's own purchases, and inventing one from the money in the wallet would
## give him an upgrade he never paid for.
static func _upgrades_from(value: Variant) -> UpgradeLevels:
	var found := UpgradeLevels.new()
	if typeof(value) == TYPE_DICTIONARY and not (value as Dictionary).is_empty():
		found.from_dict(value)
	return found


## A save from before the day was kept starts its ledger at the hour the player resumes, so the
## first summary counts the day that is actually played instead of inventing one.
static func _shift_from(data: Dictionary) -> Shift:
	var shift := Shift.new()
	var saved: Variant = data.get(KEY_SHIFT, {})
	if typeof(saved) == TYPE_DICTIONARY and not (saved as Dictionary).is_empty():
		shift.from_dict(saved)
		return shift
	var minutes := DEFAULT_START_MINUTES
	var on_day := 0
	var clock: Variant = data.get(KEY_DAY_CLOCK, {})
	if typeof(clock) == TYPE_DICTIONARY and not (clock as Dictionary).is_empty():
		minutes = float((clock as Dictionary).get("minutes", DEFAULT_START_MINUTES))
		on_day = int((clock as Dictionary).get("day", 0))
	shift.start(minutes, on_day)
	return shift
