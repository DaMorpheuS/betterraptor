extends Control
## The drydock between sectors: random stock, repairs, rerolls.

signal launch
## Something was bought: the ship on the turntable may have changed.
signal bought
## The hull was repaired.
signal repaired

const UI = preload("res://scripts/ui.gd")
const W = preload("res://scripts/weapons.gd")

const STOCK := 4
const REPAIR_STEP := 30.0

var offers: Array = []
var cards: HBoxContainer
var status: Label
var loadout: Label
var repair_btn: Button
var reroll_btn: Button
var launch_btn: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.02, 0.02, 0.2)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 50)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	margin.add_child(col)

	var title := UI.label("THE DRYDOCK", 34, UI.BRASS)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	status = UI.label("", 20, UI.BRASS)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(status)

	# The gap here is where the ship on the turntable shows.
	var window := Control.new()
	window.size_flags_vertical = Control.SIZE_EXPAND_FILL
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(window)

	cards = HBoxContainer.new()
	cards.add_theme_constant_override("separation", 16)
	cards.custom_minimum_size = Vector2(0, 205)
	col.add_child(cards)

	loadout = UI.label("", 15)
	loadout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loadout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(loadout)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(row)
	repair_btn = UI.button("", 20)
	repair_btn.pressed.connect(_on_repair)
	row.add_child(repair_btn)
	reroll_btn = UI.button("", 20)
	reroll_btn.pressed.connect(_on_reroll)
	row.add_child(reroll_btn)
	launch_btn = UI.button("   LAUNCH   ", 26)
	launch_btn.pressed.connect(func(): launch.emit())
	row.add_child(launch_btn)

	_roll()
	_refresh()
	launch_btn.grab_focus()

	if Run.autoplay:
		_auto.call_deferred()


func _auto() -> void:
	for i in offers.size():
		if offers[i]["id"] != "bomb" or Run.bombs < Run.max_bombs():
			_on_buy(i)
	_on_repair()
	await get_tree().create_timer(0.5).timeout
	launch.emit()


func _roll() -> void:
	var weapons: Array = []
	var others: Array = []
	for id in W.WEAPONS:
		if Run.level_of(id) < int(W.WEAPONS[id]["max"]):
			weapons.append(id)
	for id in W.PASSIVES:
		if id == "bomb" and Run.bombs >= Run.max_bombs():
			continue
		if Run.level_of(id) < int(W.PASSIVES[id]["max"]):
			others.append(id)
	offers.clear()
	# Always at least one weapon on the shelf, then a free mix.
	if not weapons.is_empty():
		offers.append({"id": _take(weapons), "sold": false})
	var pool: Array = weapons + others
	while offers.size() < STOCK and not pool.is_empty():
		offers.append({"id": _take(pool), "sold": false})


func _take(pool: Array) -> String:
	var i := Run.rng.randi_range(0, pool.size() - 1)
	var id: String = pool[i]
	pool.remove_at(i)
	return id


func _repair_amount() -> float:
	return minf(REPAIR_STEP, Run.max_hull - Run.hull)


func _repair_cost() -> int:
	return int(ceil(_repair_amount() * 1.2))


func _refresh() -> void:
	var run_text := "Run %d      " % (Run.streak + 1) if Run.streak > 0 else ""
	status.text = run_text + "Next: sector %d of %d      %d cogs      Hull %d / %d      Bombs %d / %d" % [Run.sector + 1, Run.MAX_SECTORS, Run.cogs, int(ceil(Run.hull)), int(Run.max_hull), Run.bombs, Run.max_bombs()]
	var parts: Array = []
	for id in Run.weapons:
		parts.append("%s %s" % [W.WEAPONS[id]["name"], "I".repeat(int(Run.weapons[id]))])
	for id in Run.passives:
		if id != "bomb":
			parts.append("%s x%d" % [W.PASSIVES[id]["name"], int(Run.passives[id])])
	loadout.text = "Fitted:  " + ",  ".join(parts)

	for c in cards.get_children():
		c.queue_free()
	for i in offers.size():
		cards.add_child(_card(i))

	var amount := _repair_amount()
	repair_btn.text = "Repair hull +%d   (%d cogs)" % [int(amount), _repair_cost()] if amount > 0.5 else "Hull is sound"
	repair_btn.disabled = amount <= 0.5 or Run.cogs < _repair_cost()
	reroll_btn.text = "Restock shelf   (%d cogs)" % Run.reroll_cost
	reroll_btn.disabled = Run.cogs < Run.reroll_cost


func _card(i: int) -> Control:
	var offer: Dictionary = offers[i]
	var id: String = offer["id"]
	var info: Dictionary = W.info(id)
	var lvl := Run.level_of(id)
	var is_w := W.is_weapon(id)

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", UI.box(UI.DARK, UI.AETHER.darkened(0.3) if is_w else UI.BRASS.darkened(0.2), 3, 10, 16))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)

	var kind := UI.label("WEAPON" if is_w else "UPGRADE", 13, UI.AETHER if is_w else UI.BRASS)
	v.add_child(kind)
	var name_l := UI.label(info["name"], 23)
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(name_l)
	var lvl_text := "New" if lvl == 0 else "Level %d  ->  %d" % [lvl, lvl + 1]
	if id == "bomb":
		lvl_text = "Consumable"
	v.add_child(UI.label(lvl_text, 15, UI.GREEN))
	var desc := UI.label(info["desc"], 15)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(desc)

	var btn := UI.button("", 20)
	if offer["sold"]:
		btn.text = "SOLD"
		btn.disabled = true
	elif id == "bomb" and Run.bombs >= Run.max_bombs():
		btn.text = "Rack full"
		btn.disabled = true
	else:
		var p := Run.price(id)
		btn.text = "Buy   %d cogs" % p
		btn.disabled = Run.cogs < p
		btn.pressed.connect(_on_buy.bind(i))
	v.add_child(btn)
	return panel


func _on_buy(i: int) -> void:
	var offer: Dictionary = offers[i]
	if offer["sold"]:
		return
	if Run.buy(offer["id"]):
		offer["sold"] = true
		Sfx.play("buy", -4.0)
		_refresh()
		launch_btn.grab_focus()
		bought.emit()
	else:
		Sfx.play("deny", -6.0)


func _on_repair() -> void:
	var amount := _repair_amount()
	var cost := _repair_cost()
	if amount > 0.5 and Run.cogs >= cost:
		Run.cogs -= cost
		Run.hull += amount
		Sfx.play("buy", -4.0)
		_refresh()
		repaired.emit()
	else:
		Sfx.play("deny", -6.0)


func _on_reroll() -> void:
	if Run.cogs >= Run.reroll_cost:
		Run.cogs -= Run.reroll_cost
		Run.reroll_cost += 10
		Sfx.play("buy", -4.0)
		_roll()
		_refresh()
