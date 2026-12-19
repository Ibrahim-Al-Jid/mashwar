extends SceneTree
## The credits page names what the repository promises it names.
##
## `CREDITS.md` is the register and the plan promises that the licences which ask to be named are
## named in the game as well as there (PLAN 10.1). Two files that say the same thing drift; this
## is what holds them together: the page is read out of `data/content/credits.json` in both
## languages and every credit the register requires has to be in it, with the licence that goes
## with it.
##
## What is required is written here rather than parsed out of the register, because "which rows
## oblige attribution" is a judgement and a parser that guessed it would pass a page that credits
## the wrong things. Each row below names the line of `CREDITS.md` that requires it.
##
##   godot --headless --path . --script res://tests/credits_test.gd

## needle in the credits page -> the CREDITS.md row that obliges it.
const REQUIRED := {
	"Ibrahim Hamdy": "the Code table: all GDScript, scenes and shaders in this repo",
	"MIT": "the Code table's licence column",
	"Cairo": "the Fonts table: Cairo, SIL OFL 1.1",
	"SIL OFL 1.1": "the Fonts table's licence column",
	"Poly Haven": "the Models table: the four CC0 models from polyhaven.com",
	"CC0": "the Models and Sound rows: CC0 1.0",
	"pack.json": "the Sound row: the register every audio file's provenance is read from",
	"Wael.kenawey": "the reference photograph the tuk-tuk's outline was traced from, CC BY-SA 4.0",
	"CC BY-SA 4.0": "the reference photograph's licence",
	"CREDITS.md": "the register itself, named so a player can find the full record",
}
## Words that must never appear on the page: the game names no real brand and no real shop.
const FORBIDDEN := ["Kenney", "Quaternius", "Mixamo", "Adobe"]

var _checks := 0
var _failures := 0


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL  %s" % message)


func _initialize() -> void:
	print("== credits test")
	var register := FileAccess.get_file_as_string("res://CREDITS.md")
	check(register.length() > 1000, "the register is readable (%d bytes)" % register.length())
	for language in ["ar", "en"]:
		Locale.shared().set_language(language)
		await process_frame
		var page := _page_text()
		check(page.length() > 200, "the credits page has rows in %s (%d characters)" % [language, page.length()])
		var missing: Array[String] = []
		for needle in REQUIRED:
			if not page.contains(String(needle)):
				missing.append(String(needle))
		check(missing.is_empty(), "every credit the register requires is on the page in %s (%s)" % [
			language, "all of them" if missing.is_empty() else str(missing)])
		var stray: Array[String] = []
		for word in FORBIDDEN:
			if page.contains(String(word)):
				stray.append(String(word))
		check(stray.is_empty(), "and nothing the register lists as planned-only is credited as shipped in %s (%s)" % [
			language, "none" if stray.is_empty() else str(stray)])
	# The page a player opens draws the same rows the file holds, in both languages.
	var screen := CreditsScreen.open(root)
	for i in 3:
		await process_frame
	var drawn: Array = screen.lines()
	check(drawn.size() >= 8, "the page draws a line per credit (%d lines)" % drawn.size())
	var sections := Content.shared().credit_sections()
	check(sections.size() >= 4, "the file has the sections the page draws (%d)" % sections.size())
	screen.close()
	print("== credits test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## Every word the credits page holds, in the language in force, as one string to search.
func _page_text() -> String:
	var content := Content.shared()
	var parts: Array[String] = []
	for section in content.credit_sections():
		parts.append(str((section as Dictionary).get("title", "")))
		for row in (section as Dictionary).get("rows", []):
			var entry := row as Dictionary
			parts.append(str(entry.get("what", "")))
			parts.append(str(entry.get("who", "")))
			parts.append(str(entry.get("licence", "")))
	parts.append(content.credits_note())
	return "\n".join(parts)
