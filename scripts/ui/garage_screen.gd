class_name GarageScreen
extends Control
## The garage: the player's vehicles down the left, the upgrades for the one he is looking at down
## the right.
##
## It holds no arithmetic of its own. Every number on it comes from UpgradeLevels and Upgrades:
## the level he has, the price of the next one, whether he can pay, and what the next level
## changes are all read from `spec_for`, so the screen cannot show a number the game does not
## drive with. The refusal sentence is the one the API returns, not a second wording written here.
##
## Pressing a buy button calls UpgradeLevels.buy with the level that row was drawn for, so a
## press that arrives after the level was already bought is refused by the owner of the levels
## and shown in the status line, rather than selling a second level.

signal closed

const SCENE_PATH := "res://scripts/ui/garage_screen.tscn"

const BACKGROUND := Color(0.09, 0.10, 0.12)
const PANEL := Color(0.14, 0.15, 0.18)
const PANEL_SELECTED := Color(0.18, 0.22, 0.27)
const INK := Color(0.92, 0.93, 0.95)
const MUTED := Color(0.66, 0.68, 0.72)
const GOOD := Color(0.55, 0.82, 0.60)
const BAD := Color(0.90, 0.52, 0.46)
const ACCENT := Color(0.95, 0.60, 0.12)

var state: GameState
var levels: UpgradeLevels
var shift: Shift

var _ids: Array = []
var _selected := ""
var _status := ""
var _built := false
var _cards: Dictionary = {}
var _rows: Dictionary = {}
var _vehicle_box: VBoxContainer
var _upgrade_box: VBoxContainer
var _title: Label
var _status_label: Label
var _money_label: Label
var _footer: Label
var _price_texts: PackedStringArray = []
var _head: BoxContainer
var _body: BoxContainer


## Put the garage on screen under `parent` and hand it back. Nothing is wired into the game: the
## caller hands it the wallet, the levels and, when there is one, the day's ledger so a purchase
## lands in the summary.
static func open(parent: Node, the_state: GameState, the_levels: UpgradeLevels,
		vehicle_ids: Array = [], the_shift: Shift = null) -> GarageScreen:
	var packed: PackedScene = load(SCENE_PATH)
	if packed == null:
		push_error("GarageScreen: cannot load %s" % SCENE_PATH)
		return null
	var node: GarageScreen = packed.instantiate()
	parent.add_child(node)
	node.setup(the_state, the_levels, vehicle_ids, the_shift)
	return node


func setup(the_state: GameState, the_levels: UpgradeLevels, vehicle_ids: Array = [], the_shift: Shift = null) -> void:
	state = the_state
	levels = the_levels
	shift = the_shift
	_ids = vehicle_ids.duplicate()
	# The garage sells what data/vehicle_specs.json has, so a vehicle added to the table appears
	# here without a second list to keep in step.
	if _ids.is_empty():
		_ids = VehicleSpec.ids()
	if _ids.is_empty():
		_ids = ["tuk_tuk"]
	if _selected.is_empty() or not _ids.has(_selected):
		_selected = String(state.vehicle_id) if state != null and _ids.has(state.vehicle_id) else String(_ids[0])
	if not _built:
		_build()
	_refresh()


func _ready() -> void:
	Locale.shared().mirror(self)
	if not _built:
		_build()
		_refresh()


## A vehicle the player wants to drive: bought on this screen or already in the yard.
signal chosen(vehicle_id: String)


func selected_vehicle() -> String:
	return _selected


func select(vehicle_id: String) -> void:
	if not _ids.has(vehicle_id):
		return
	_selected = vehicle_id
	_status = ""
	_refresh()


## One card per vehicle: its name and the three numbers a player chooses on.
func cards() -> Array:
	var out: Array = []
	for id in _ids:
		var vehicle_id := String(id)
		var spec := _spec(vehicle_id)
		out.append({
			"id": vehicle_id,
			"name": Locale.shared().named("vehicle", vehicle_id, String(spec.get("name", vehicle_id))),
			"top_speed_kmh": float(spec.get("top_speed_kmh", 0.0)),
			"accel_0_40_s": float(spec.get("accel_0_40_s", 0.0)),
			"cargo_slots": int(spec.get("cargo_slots", 0)),
			"selected": vehicle_id == _selected,
			"price": VehicleShop.price(vehicle_id),
			"owned": VehicleShop.owned(state, vehicle_id),
			"affordable": state != null and state.money >= VehicleShop.price(vehicle_id),
			"short_by": VehicleShop.short_by(state, vehicle_id),
		})
	return out


## The rows for the vehicle he is looking at: what he has, what the next level costs, whether he
## can pay for it, and what it changes, every number read from the spec the game would drive.
func rows() -> Dictionary:
	var out: Dictionary = {}
	var vehicle_id := _selected
	var base := _spec(vehicle_id)
	for upgrade_id in Upgrades.ids():
		var id := String(upgrade_id)
		var entry: Dictionary = Upgrades.all().get(id, {})
		var level := levels.level_of(vehicle_id, id)
		var price := levels.next_price(vehicle_id, id)
		var top := levels.at_top(vehicle_id, id)
		var row := {
			"name": Locale.shared().named("upgrade", id, String(entry.get("name", id))),
			"level": level,
			"levels": Upgrades.levels(id).size(),
			"price": price,
			"top": top,
			"affordable": levels.can_afford(state, vehicle_id, id),
			"locked": not VehicleShop.owned(state, vehicle_id),
			"change": _change_text(vehicle_id, id, level),
		}
		out[id] = row
	return out


func status_text() -> String:
	return _status


## The buy button. `expected_level` is the level the row was drawn for, so a press that arrives
## after that level was bought is refused by the levels themselves and its sentence is shown.
func press(upgrade_id: String, expected_level: int = -1) -> Dictionary:
	if not VehicleShop.owned(state, _selected):
		# Fitting parts to a vehicle that is not his would be paying for somebody else's car.
		_status = Locale.shared().t("garage.buy_first")
		var refused := {"ok": false, "level": 0, "price": 0.0, "charged": 0.0, "money": state.money, "reason": _status}
		var beep := UiAudio.shared()
		if beep != null:
			beep.play("error")
		return refused
	var drawn := expected_level
	if drawn <= 0 and _rows.has(upgrade_id):
		drawn = int((_rows[upgrade_id] as Dictionary).get("level", 0)) + 1
	var result := levels.buy(state, _selected, upgrade_id, shift, drawn)
	_status = String(result.get("reason", ""))
	# A refused press says why in the status line, so it is heard as a refusal too: one sound for
	# the money leaving, another for the press that changed nothing.
	var audio := UiAudio.shared()
	if audio != null:
		audio.play("purchase" if bool(result.get("ok", false)) else "error")
	_refresh()
	return result


## The vehicle's own buy button, the same shape as an upgrade's: the price is spent at the press,
## a refusal says why in the status line, and a purchase puts the player in the vehicle.
func press_vehicle(vehicle_id: String) -> Dictionary:
	var result := VehicleShop.buy(state, vehicle_id, shift)
	_status = String(result.get("reason", ""))
	var audio := UiAudio.shared()
	if audio != null:
		audio.play("purchase" if bool(result.get("ok", false)) else "error")
	if bool(result.get("ok", false)):
		select(vehicle_id)
		chosen.emit(vehicle_id)
	else:
		_refresh()
	return result


## Drive a vehicle that is already in the yard. The world does the swapping, so this only says
## which one.
func drive(vehicle_id: String) -> bool:
	if not VehicleShop.owned(state, vehicle_id):
		_status = Locale.shared().t("garage.buy_first")
		return false
	chosen.emit(vehicle_id)
	return true


## What the next level changes, in the vehicle's own numbers. The only arithmetic on this screen
## is the difference between two specs that Upgrades.apply produced.
func _change_text(vehicle_id: String, upgrade_id: String, level: int) -> String:
	if level >= Upgrades.levels(upgrade_id).size():
		return Locale.shared().t("garage.change.top")
	# Both sides start from the vehicle's own spec: a level is a state, so applying it to an
	# already upgraded spec would multiply the upgrade by itself.
	var plain := VehicleSpec.load_one(vehicle_id)
	var base := Upgrades.apply(plain, levels.purchased(vehicle_id))
	var next := levels.purchased(vehicle_id)
	next[upgrade_id] = level + 1
	var upgraded := Upgrades.apply(plain, next)
	var parts: Array = []
	if absf(float(upgraded["accel_0_40_s"]) - float(base["accel_0_40_s"])) > 0.0005:
		parts.append(Locale.shared().tf("garage.change.accel", [float(base["accel_0_40_s"]), float(upgraded["accel_0_40_s"])]))
	if absf(float(upgraded["top_speed_kmh"]) - float(base["top_speed_kmh"])) > 0.0005:
		parts.append(Locale.shared().tf("garage.change.speed", [float(base["top_speed_kmh"]), float(upgraded["top_speed_kmh"])]))
	if absf(float(upgraded["grip"]) - float(base["grip"])) > 0.0005:
		parts.append(Locale.shared().tf("garage.change.grip", [float(base["grip"]), float(upgraded["grip"])]))
	if absf(float(upgraded["braking_mps2"]) - float(base["braking_mps2"])) > 0.0005:
		parts.append(Locale.shared().tf("garage.change.brakes", [float(base["braking_mps2"]), float(upgraded["braking_mps2"])]))
	if int(upgraded["cargo_slots"]) != int(base["cargo_slots"]):
		parts.append(Locale.shared().tf("garage.change.slots", [int(base["cargo_slots"]), int(upgraded["cargo_slots"])]))
	if absf(float(upgraded["body_strength"]) - float(base["body_strength"])) > 0.0005:
		parts.append(Locale.shared().tf("garage.change.body", [float(base["body_strength"]), float(upgraded["body_strength"])]))
	if parts.is_empty():
		return Locale.shared().t("garage.change.none")
	return Locale.shared().t("board.list_sep").join(parts)


## The order PLAN 8 lists the four in, with anything the data file adds after them.
func _upgrade_order() -> Array:
	var out: Array = []
	for id in ["engine", "tyres", "rack", "suspension"]:
		if Upgrades.all().has(id):
			out.append(id)
	for id in Upgrades.ids():
		if not out.has(String(id)):
			out.append(String(id))
	return out


## The cheapest next level he can pay for, in one line, on the card of the vehicle he picked: it
## is what ties the two columns together without repeating the whole right-hand list.
func _next_hint() -> String:
	var best_id := ""
	var best_price := -1.0
	for upgrade_id in _upgrade_order():
		var id := String(upgrade_id)
		var price := levels.next_price(_selected, id)
		if price < 0.0 or not levels.can_afford(state, _selected, id):
			continue
		if best_price < 0.0 or price < best_price:
			best_price = price
			best_id = id
	if best_id.is_empty():
		return Locale.shared().t("garage.next_none")
	var row := rows().get(best_id, {}) as Dictionary
	return Locale.shared().tf("garage.next", [String(row.get("name", best_id)), String(row.get("change", "")), best_price])


## Whether the two columns are stacked, which is what the largest text step does to them.
func is_stacked() -> bool:
	return _body != null and _body.vertical


## Re-decide the layout after the text step or the screen size changed.
func fit() -> void:
	_stack_if_needed()


## Two columns side by side, unless they no longer fit: at the largest text step the garage stacks
## them, because a column pushed off the edge is a column the player cannot use.
func _stack_if_needed() -> void:
	var room := get_viewport_rect().size.x - 56.0
	for box in [_head, _body]:
		if box == null:
			continue
		box.vertical = would_stack(room)


## Whether the two columns need stacking in `room` pixels of width. Split out from the layout so a
## test can ask the question at a phone's width without needing a phone.
func would_stack(room: float) -> bool:
	if _body == null:
		return false
	var wide: float = _body.get_combined_minimum_size().x
	return wide > room


func _spec(vehicle_id: String) -> Dictionary:
	return levels.spec_for(VehicleSpec.load_one(vehicle_id))


# --- the nodes --------------------------------------------------------------------------

func _build() -> void:
	_built = true
	for child in get_children():
		child.queue_free()
	var background := ColorRect.new()
	background.color = BACKGROUND
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_%s" % side, 28)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)
	_head = BoxContainer.new()
	var head := _head
	head.add_theme_constant_override("separation", 18)
	column.add_child(head)
	_title = Label.new()
	_title.text = Locale.shared().t("garage.title")
	_title.add_theme_font_size_override("font_size", 30)
	_title.add_theme_color_override("font_color", INK)
	# The title gives up its width before the wallet or the close button leaves the screen: at the
	# largest text step there is not room for all three at their own size.
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(_title)
	_money_label = Label.new()
	_money_label.add_theme_font_size_override("font_size", 20)
	_money_label.add_theme_color_override("font_color", ACCENT)
	head.add_child(_money_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	var close := Button.new()
	close.text = Locale.shared().t("garage.close")
	close.custom_minimum_size = Vector2(110, 40)
	close.add_theme_font_size_override("font_size", 16)
	close.add_theme_stylebox_override("normal", _panel_style(PANEL, Color(0, 0, 0, 0)))
	close.add_theme_stylebox_override("hover", _panel_style(PANEL_SELECTED, ACCENT))
	close.add_theme_stylebox_override("pressed", _panel_style(PANEL_SELECTED, ACCENT))
	close.pressed.connect(func() -> void: close())
	head.add_child(close)
	# The two columns scroll together: at the largest text step the list is taller than a phone
	# screen, and a list that runs off the bottom is a list the player cannot reach.
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_body = BoxContainer.new()
	var body := _body
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 20)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	_vehicle_box = VBoxContainer.new()
	_vehicle_box.custom_minimum_size = Vector2(280, 0)
	_vehicle_box.add_theme_constant_override("separation", 10)
	body.add_child(_vehicle_box)
	_footer = Label.new()
	_footer.add_theme_font_size_override("font_size", 14)
	_footer.add_theme_color_override("font_color", MUTED)
	_footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_vehicle_box.add_child(_footer)
	_upgrade_box = VBoxContainer.new()
	_upgrade_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_upgrade_box.add_theme_constant_override("separation", 10)
	body.add_child(_upgrade_box)
	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 16)
	_status_label.add_theme_color_override("font_color", BAD)
	column.add_child(_status_label)


func _mirror_later() -> void:
	await get_tree().process_frame
	if is_instance_valid(self):
		Locale.shared().mirror(self)


func _refresh() -> void:
	if not _built or _vehicle_box == null or levels == null or state == null:
		return
	_cards.clear()
	_rows.clear()
	for child in _vehicle_box.get_children():
		if child == _footer:
			continue
		child.queue_free()
	for child in _upgrade_box.get_children():
		child.queue_free()
	_title.text = Locale.shared().t("garage.title")
	_money_label.text = Locale.shared().tf("garage.money", [state.money if state != null else 0.0])
	if _footer != null:
		_footer.text = Locale.shared().tf("garage.spent", [levels.spent])
	_status_label.text = _status
	# The cards and the upgrade rows are rebuilt here on every change, so the mirror is applied
	# after them rather than once when the page was first built. Deferred, because a row added in
	# this same call is not in the tree until the frame ends.
	_mirror_later()
	_status_label.add_theme_color_override("font_color", GOOD if _status.is_empty() else BAD)
	for card in cards():
		var id := String(card["id"])
		var panel := PanelContainer.new()
		panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		panel.add_theme_stylebox_override("panel", _panel_style(PANEL_SELECTED if bool(card["selected"]) else PANEL, ACCENT if bool(card["selected"]) else Color(0, 0, 0, 0)))
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		panel.add_child(box)
		var name_button := Button.new()
		name_button.text = String(card["name"])
		name_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_button.add_theme_font_size_override("font_size", 20)
		name_button.add_theme_stylebox_override("normal", _panel_style(Color(0, 0, 0, 0), Color(0, 0, 0, 0)))
		name_button.pressed.connect(func() -> void: select(id))
		box.add_child(name_button)
		var stats := Label.new()
		var slots := int(card["cargo_slots"])
		stats.text = Locale.shared().tf("garage.stats", [float(card["top_speed_kmh"]), float(card["accel_0_40_s"]), Locale.shared().slots(slots)])
		stats.add_theme_font_size_override("font_size", 14)
		stats.add_theme_color_override("font_color", MUTED)
		# A card is a narrow column and these lines are sentences in Arabic: they wrap inside it
		# rather than run out of it.
		stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(stats)
		var owned := bool(card["owned"])
		var price_line := Label.new()
		if owned:
			price_line.text = Locale.shared().t("garage.yours" if id != state.vehicle_id else "garage.yours_driving")
		elif bool(card["affordable"]):
			price_line.text = Locale.shared().tf("garage.price", [float(card["price"])])
		else:
			price_line.text = Locale.shared().tf("garage.price_short", [float(card["price"]), float(card["short_by"])])
		price_line.add_theme_font_size_override("font_size", 15)
		price_line.add_theme_color_override("font_color", MUTED if owned else (GOOD if bool(card["affordable"]) else BAD))
		price_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(price_line)
		if owned and id != state.vehicle_id:
			var drive_button := Button.new()
			drive_button.text = Locale.shared().t("garage.drive")
			drive_button.custom_minimum_size = Vector2(90, 34)
			drive_button.pressed.connect(func() -> void: drive(id))
			box.add_child(drive_button)
		if not owned:
			var buy_vehicle := Button.new()
			buy_vehicle.text = Locale.shared().t("garage.buy")
			buy_vehicle.custom_minimum_size = Vector2(90, 34)
			buy_vehicle.pressed.connect(func() -> void: press_vehicle(id))
			box.add_child(buy_vehicle)
		if bool(card["selected"]):
			var hint := Label.new()
			hint.text = _next_hint()
			# 14 px is the floor the layout test holds every screen to: below it the text is a
			# size the player has to lean in for.
			hint.add_theme_font_size_override("font_size", 14)
			hint.add_theme_color_override("font_color", ACCENT)
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(hint)
		_vehicle_box.add_child(panel)
		_cards[id] = card
	if _footer != null:
		_vehicle_box.move_child(_footer, -1)
	Locale.shared().mirror(self)
	_stack_if_needed()
	_price_texts.clear()
	var listing := rows()
	for upgrade_id in listing.keys():
		var row: Dictionary = listing[upgrade_id]
		_rows[String(upgrade_id)] = row
		_upgrade_box.add_child(_row_panel(String(upgrade_id), row))


## The price each upgrade row is showing, in the order the rows are drawn. Read-only, for tests.
func price_texts() -> PackedStringArray:
	return _price_texts


func _row_panel(upgrade_id: String, row: Dictionary) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _panel_style(PANEL, Color(0, 0, 0, 0)))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 16)
	panel.add_child(line)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(240, 0)
	line.add_child(left)
	var name_label := Label.new()
	name_label.text = String(row["name"])
	name_label.add_theme_font_size_override("font_size", 19)
	name_label.add_theme_color_override("font_color", INK)
	left.add_child(name_label)
	var level_label := Label.new()
	var level := int(row["level"])
	var top := bool(row["top"])
	level_label.text = Locale.shared().tf("garage.level", [level, int(row["levels"])]) if level > 0 else Locale.shared().t("garage.unbought")
	level_label.add_theme_font_size_override("font_size", 14)
	level_label.add_theme_color_override("font_color", MUTED)
	left.add_child(level_label)
	var change := Label.new()
	change.text = String(row["change"])
	change.add_theme_font_size_override("font_size", 15)
	change.add_theme_color_override("font_color", INK)
	change.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	change.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	change.custom_minimum_size = Vector2(200, 0)
	line.add_child(change)
	var price := Label.new()
	var can_pay := bool(row["affordable"])
	var locked := bool(row.get("locked", false))
	# The number beside "level 1 of 3" is the price of the level he would buy next, so it says so:
	# a bare price next to a level number reads as that level's price.
	price.text = Locale.shared().t("garage.price_lock") if locked else (Locale.shared().t("garage.price_top") if top else Locale.shared().tf("garage.price_next", [float(row["price"])]))
	_price_texts.append(price.text)
	price.add_theme_font_size_override("font_size", 17)
	price.add_theme_color_override("font_color", MUTED if (top or locked) else (GOOD if can_pay else BAD))
	price.custom_minimum_size = Vector2(170, 0)
	line.add_child(price)
	var buy := Button.new()
	buy.text = Locale.shared().t("garage.bought" if top else "garage.buy")
	buy.disabled = top or locked
	buy.custom_minimum_size = Vector2(110, 40)
	buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var drawn := level + 1
	buy.pressed.connect(func() -> void: press(upgrade_id, drawn))
	line.add_child(buy)
	return panel


func _panel_style(colour: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = colour
	style.border_color = border
	style.set_border_width_all(2 if border.a > 0.0 else 0)
	style.set_corner_radius_all(6)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style


func close() -> void:
	closed.emit()
	queue_free()
