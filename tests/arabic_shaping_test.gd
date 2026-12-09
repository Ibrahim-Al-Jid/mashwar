extends SceneTree
## 3.8: the sign pipeline is proven before a single sign is built.
##
## Arabic on a board is the whole point of the signage box, and its failure mode is silent:
## unshaped text renders as disconnected letters, which look nearly right to anyone who does not
## read the language and are obviously wrong to anyone who does. So this asserts on what the text
## server produced, not on the string that went in: the glyphs that came out, whether the font has
## them, and whether a joined letter shaped to a different glyph than the same letter standing
## alone.
##
##   godot --headless --path . --script res://tests/arabic_shaping_test.gd

const FONT_PATH := "res://assets/fonts/Cairo.ttf"
## A real trade name: a bakery. The letters join, which is what shaping is for.
const TRADE_NAME := "مخبز الحاج"
const POINT_SIZE := 48

var checks := 0
var failures := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("  FAIL %s" % what)


## The glyphs a string shapes to, as the text server reports them.
func _shape(font: Font, text: String) -> Array:
	var server := TextServerManager.get_primary_interface()
	var rid := server.create_shaped_text()
	server.shaped_text_add_string(rid, text, font.get_rids(), POINT_SIZE)
	var glyphs := server.shaped_text_get_glyphs(rid)
	server.free_rid(rid)
	return glyphs


func _initialize() -> void:
	print("== arabic shaping test")
	var server := TextServerManager.get_primary_interface()
	print("  text server: %s" % server.get_name())
	check(server.has_feature(TextServer.FEATURE_SHAPING),
		"the primary text server shapes text (it is %s)" % server.get_name())

	var font: FontFile = null
	if ResourceLoader.exists(FONT_PATH):
		font = load(FONT_PATH) as FontFile
	check(font != null, "the sign font loads from %s" % FONT_PATH)
	if font == null:
		print("arabic_shaping_test: %d checks, %d failed" % [checks, failures])
		quit(1)
		return

	# Coverage: the font carries every letter of the name. A missing one shows up as .notdef, which
	# is a box, and a board of boxes is the other way this goes wrong quietly.
	var missing := ""
	for i in TRADE_NAME.length():
		var code := TRADE_NAME.unicode_at(i)
		if code == 32:
			continue
		if not font.has_char(code):
			missing += "%s(U+%04X) " % [TRADE_NAME[i], code]
	check(missing.is_empty(), "the font carries every letter of the name %s" % missing)

	var glyphs := _shape(font, TRADE_NAME)
	check(not glyphs.is_empty(), "the name shapes to glyphs (%d)" % glyphs.size())
	var notdef := 0
	for glyph in glyphs:
		if int(glyph["index"]) == 0:
			notdef += 1
	check(notdef == 0, "no glyph came back as .notdef (%d did)" % notdef)

	# Shaping itself: a beh joined to a following beh takes a medial form, and that is a different
	# glyph from the isolated beh. If the two indices match, the text server handed back the base
	# forms and the letters would render disconnected.
	var alone := _shape(font, "ب")
	var joined := _shape(font, "بب")
	check(alone.size() == 1 and joined.size() >= 1, "the beh shapes on its own and in a pair")
	if alone.size() == 1 and joined.size() >= 1:
		var isolated_index := int(alone[0]["index"])
		var joined_index := int(joined[0]["index"])
		print("  beh glyph: isolated %d, joined %d" % [isolated_index, joined_index])
		check(isolated_index != joined_index,
			"a joined letter is not the isolated glyph (isolated %d, joined %d)" % [isolated_index, joined_index])

	# And the name as a whole must not be the sum of its isolated letters: at least one letter has to
	# have shaped to something other than what it shapes to alone.
	var base_indices: Array = []
	for i in TRADE_NAME.length():
		if TRADE_NAME.unicode_at(i) == 32:
			continue
		var single := _shape(font, TRADE_NAME[i])
		if single.size() == 1:
			base_indices.append(int(single[0]["index"]))
	var shaped_differently := 0
	for glyph in glyphs:
		if int(glyph["index"]) not in base_indices:
			shaped_differently += 1
	print("  %d of %d glyphs in the name are not the isolated form of their letter" % [shaped_differently, glyphs.size()])
	check(shaped_differently > 0, "the name shapes as joined text, not as isolated letters")

	print("arabic_shaping_test: %d checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)
