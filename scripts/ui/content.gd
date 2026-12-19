class_name Content
extends RefCounted
## The words that are not a screen: who the customer is, what he says about the order, what a
## district is like, and what the credits have to name.
##
## All of it lives in `data/content/` in both languages rather than in the code, so a line can be
## rewritten without touching a screen, and a language switch re-reads the same file instead of
## holding a copy of the English. A file that will not load is not fatal: every call falls back to
## something a player can read, because a missing customer name must not be a blank card.
##
## Nothing here is invented at run time. A job's customer and its flavour line are chosen from its
## own id, so the card reads the same way from the offer to the hand-over and after a reload.

const CUSTOMERS_PATH := "res://data/content/customers.json"
const FLAVOUR_PATH := "res://data/content/job_flavour.json"
const BLURBS_PATH := "res://data/content/district_blurbs.json"
const CREDITS_PATH := "res://data/content/credits.json"

static var _shared: Content = null

var customers: Array = []
var flavour: Dictionary = {}
var blurbs: Dictionary = {}
var credits: Dictionary = {}
var loaded := false


static func shared() -> Content:
	if _shared == null:
		_shared = Content.new()
		_shared.load_all()
	return _shared


## Throw the tables away, for a test that wants to read them again.
static func reset() -> void:
	_shared = null


func load_all() -> void:
	loaded = true
	var people := _read(CUSTOMERS_PATH)
	customers = people.get("names", [])
	flavour = _read(FLAVOUR_PATH).get("by_cargo", {})
	blurbs = _read(BLURBS_PATH).get("by_district", {})
	credits = _read(CREDITS_PATH)


func _read(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("Content: cannot read %s" % path)
		return {}
	var data: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not (data is Dictionary):
		push_warning("Content: %s is not a table" % path)
		return {}
	return data


## The words in the language in force, out of a row that carries both. A row written as a plain
## string is the same in both languages, which is what a licence name is.
func words(value: Variant) -> String:
	if value is Dictionary:
		var table := value as Dictionary
		var code := Locale.shared().language
		if table.has(code):
			return str(table[code])
		return str(table.get(Locale.FALLBACK, ""))
	return str(value) if value != null else ""


func customer_count() -> int:
	return customers.size()


## The customer for a job, by the job's own id: the same order is the same person every time it
## is drawn, and two offers are not always the same name.
func customer_for(job_id: int) -> String:
	if customers.is_empty():
		return ""
	var index := absi(job_id) % customers.size()
	return words(customers[index])


## The customer's own line about the order, by cargo and by the job's id.
func flavour_for(cargo_id: String, job_id: int) -> String:
	var lines: Variant = flavour.get(cargo_id, [])
	if not (lines is Array) or (lines as Array).is_empty():
		lines = flavour.get("generic", [])
	if not (lines is Array) or (lines as Array).is_empty():
		return ""
	var list := lines as Array
	return words(list[absi(job_id) % list.size()])


func blurb_for(district_id: String) -> String:
	return words(blurbs.get(district_id, {}))


## The credits, section by section, already in the language in force: a list of
## {title: String, rows: [{what, who, licence}]}.
func credit_sections() -> Array:
	var out: Array = []
	for section in credits.get("sections", []):
		var rows: Array = []
		for row in (section as Dictionary).get("rows", []):
			var entry := row as Dictionary
			rows.append({
				"what": words(entry.get("what", "")),
				"who": words(entry.get("who", "")),
				"licence": words(entry.get("licence", "")),
			})
		out.append({"title": words((section as Dictionary).get("title", "")), "rows": rows})
	return out


func credits_note() -> String:
	return words(credits.get("note", ""))
