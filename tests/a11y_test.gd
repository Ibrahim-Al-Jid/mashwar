extends SceneTree
## The accessibility settings: three text steps, a night slider that never blacks the screen out,
## and a handed pad. The screens apply these; this file checks the numbers they are given.

var _checks := 0
var _failures := 0


func check(ok: bool, message: String) -> void:
	_checks += 1
	if ok:
		print("ok    %s" % message)
	else:
		_failures += 1
		print("FAIL	 %s" % message)


func _initialize() -> void:
	print("== a11y test")
	var a := A11y.new()
	test_text(a)
	test_night(a)
	test_pad(a)
	test_dim(a)
	test_restyle(a)
	test_garage_stacks(a)
	test_round_trip(a)
	test_defaults()
	print("== a11y test: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func test_text(a: A11y) -> void:
	check(A11y.TEXT_STEPS.size() == 3, "there are three text steps (%d)" % A11y.TEXT_STEPS.size())
	var sizes: Array[int] = []
	for step in 3:
		a.text_step = step
		sizes.append(a.text_size(20))
	check(sizes[0] < sizes[1] and sizes[1] < sizes[2], "each step is larger than the one before (%s)" % str(sizes))
	check(sizes[0] == 20, "the first step leaves the size alone (%d)" % sizes[0])
	a.text_step = 2
	check(a.text_size(1) >= 1, "a size of one still draws (%d)" % a.text_size(1))
	a.text_step = 0
	a.cycle_text()
	check(a.text_step == 1, "one press walks to the next step (%d)" % a.text_step)
	a.text_step = 2
	a.cycle_text()
	check(a.text_step == 0, "and the last step comes back round (%d)" % a.text_step)


func test_night(a: A11y) -> void:
	a.night = 1.0
	check(is_zero_approx(a.night_alpha()), "a bright screen has no dim on it (%.2f)" % a.night_alpha())
	a.night = 0.0
	var dark := a.night_alpha()
	check(dark > 0.0 and dark <= A11y.NIGHT_FLOOR, "the darkest setting dims without hiding (%.2f)" % dark)
	a.night = 0.5
	check(a.night_alpha() > 0.0 and a.night_alpha() < dark, "and half way is half as dark (%.2f)" % a.night_alpha())
	a.night = -1.0
	check(a.night_alpha() <= A11y.NIGHT_FLOOR, "a value below the range is clamped (%.2f)" % a.night_alpha())
	a.night = 1.0


func test_pad(a: A11y) -> void:
	a.left_handed = false
	var right := a.pad_offset(Vector2(28, 0), 1280.0)
	a.left_handed = true
	var left := a.pad_offset(Vector2(28, 0), 1280.0)
	check(right != left, "the left-handed pad sits on the other side (%s against %s)" % [left, right])
	check(is_equal_approx(right.x + left.x, 1280.0), "and it is the same distance from the other edge (%.1f)" % (right.x + left.x))
	var corner := a.pad_offset(Vector2.ZERO, 1280.0)
	check(is_zero_approx(corner.x), "a button with no offset stays where it is")
	a.left_handed = false


func test_restyle(a: A11y) -> void:
	var screen := Control.new()
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 20)
	screen.add_child(label)
	var nested := VBoxContainer.new()
	screen.add_child(nested)
	var deep := Label.new()
	deep.add_theme_font_size_override("font_size", 10)
	nested.add_child(deep)
	a.text_step = 0
	a.restyle(screen)
	check(label.get_theme_font_size("font_size") == 20, "the normal step leaves a screen's sizes alone (%d)" % label.get_theme_font_size("font_size"))
	a.text_step = 2
	a.restyle(screen)
	check(label.get_theme_font_size("font_size") == 30, "the largest step grows every label, near or deep (%d)" % label.get_theme_font_size("font_size"))
	check(deep.get_theme_font_size("font_size") == 15, "and the one nested inside a container too (%d)" % deep.get_theme_font_size("font_size"))
	a.restyle(screen)
	check(label.get_theme_font_size("font_size") == 30, "a second pass at the same step does not grow it again (%d)" % label.get_theme_font_size("font_size"))
	a.text_step = 0
	a.restyle(screen)
	check(label.get_theme_font_size("font_size") == 20, "and going back restores the size it asked for (%d)" % label.get_theme_font_size("font_size"))
	screen.queue_free()


## The garage at the largest step: the two columns stack rather than push each other off the edge.
func test_garage_stacks(a: A11y) -> void:
	root.size = Vector2i(1280, 720)
	var state := GameState.new()
	state.money = 5000.0
	var garage := GarageScreen.open(root, state, UpgradeLevels.new(), ["tuk_tuk", "microbus"])
	a.text_step = 0
	a.restyle(garage)
	check(not garage.would_stack(1224.0), "the garage keeps its two columns at normal text on a wide screen")
	var wide: float = garage._body.get_combined_minimum_size().x
	a.text_step = 2
	a.restyle(garage)
	check(garage.would_stack(wide - 1.0), "and stacks them when the room is narrower than they need (%.0f px)" % wide)
	garage.queue_free()
	a.text_step = 0


func test_dim(a: A11y) -> void:
	a.night = 0.5
	var layer := a.dim_overlay()
	var dim := layer.get_child(0) as ColorRect
	check(is_equal_approx(dim.color.a, a.night_alpha()), "the dim layer carries the night alpha (%.2f)" % dim.color.a)
	check(dim.mouse_filter == Control.MOUSE_FILTER_IGNORE, "and it does not eat the player's presses")
	a.night = 1.0
	var bright := a.dim_overlay().get_child(0) as ColorRect
	check(is_zero_approx(bright.color.a), "a bright screen's layer is invisible (%.2f)" % bright.color.a)
	layer.queue_free()


func test_round_trip(a: A11y) -> void:
	a.text_step = 2
	a.night = 0.25
	a.haptics = false
	a.reduced_motion = true
	a.hold_to_interact = true
	a.left_handed = true
	a.flash_limit = false
	var copy := A11y.new()
	copy.from_dict(a.to_dict())
	check(copy.to_dict() == a.to_dict(), "every setting survives being written and read back")
	var broken := A11y.new()
	broken.from_dict({"text_step": 99, "night": 5.0})
	check(broken.text_step == A11y.TEXT_STEPS.size() - 1 and broken.night == 1.0, "a file with impossible values is clamped rather than trusted (%d, %.2f)" % [broken.text_step, broken.night])


func test_defaults() -> void:
	var fresh := A11y.new()
	check(fresh.haptics and fresh.flash_limit, "a new player gets haptics and the flash limit on")
	check(not fresh.reduced_motion and not fresh.hold_to_interact and not fresh.left_handed, "and the other switches off")
	check(fresh.text_step == 0 and is_equal_approx(fresh.night, 1.0), "with normal text and a bright screen")
