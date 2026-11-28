extends CanvasLayer
## In-flight heads-up display.

const UI = preload("res://scripts/ui.gd")
const W = preload("res://scripts/weapons.gd")

var hull_bar: ProgressBar
var shield_bar: ProgressBar
var hull_text: Label
var cogs_label: Label
var sector_label: Label
var bombs_label: Label
var weapons_label: Label
var banner_title: Label
var banner_sub: Label
var banner_box: VBoxContainer
var boss_box: VBoxContainer
var boss_bar: ProgressBar
var boss_label: Label
var flash: ColorRect
var _banner_tween: Tween


func _ready() -> void:
	flash = ColorRect.new()
	flash.color = Color(1.0, 0.15, 0.05, 0.0)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	add_child(margin)

	# Top-left: hull and shield.
	var tl := VBoxContainer.new()
	tl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tl.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl.add_theme_constant_override("separation", 4)
	margin.add_child(tl)
	hull_text = UI.label("HULL", 15, UI.BRASS)
	tl.add_child(hull_text)
	hull_bar = UI.bar(Color(0.85, 0.35, 0.15), 260, 20)
	tl.add_child(hull_bar)
	tl.add_child(UI.label("SHIELD", 15, UI.AETHER))
	shield_bar = UI.bar(Color(0.25, 0.75, 0.95), 260, 14)
	tl.add_child(shield_bar)

	# Top-right: cogs and sector.
	var tr := VBoxContainer.new()
	tr.size_flags_horizontal = Control.SIZE_SHRINK_END
	tr.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(tr)
	cogs_label = UI.label("0", 30, UI.BRASS)
	cogs_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tr.add_child(cogs_label)
	sector_label = UI.label("", 15)
	sector_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tr.add_child(sector_label)

	# Bottom-left: bombs and loadout.
	var bl := VBoxContainer.new()
	bl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	bl.size_flags_vertical = Control.SIZE_SHRINK_END
	bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(bl)
	weapons_label = UI.label("", 14)
	bl.add_child(weapons_label)
	bombs_label = UI.label("", 20, UI.AETHER)
	bl.add_child(bombs_label)

	# Top-centre: boss bar.
	boss_box = VBoxContainer.new()
	boss_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	boss_box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_box.visible = false
	margin.add_child(boss_box)
	boss_label = UI.label("", 20, UI.RED)
	boss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_box.add_child(boss_label)
	boss_bar = UI.bar(Color(0.9, 0.2, 0.15), 520, 16)
	boss_box.add_child(boss_bar)

	# Centre: banner.
	banner_box = VBoxContainer.new()
	banner_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	banner_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	banner_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_box.modulate.a = 0.0
	margin.add_child(banner_box)
	banner_title = UI.label("", 54, UI.BRASS)
	banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_box.add_child(banner_title)
	banner_sub = UI.label("", 26)
	banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_box.add_child(banner_sub)


func banner(title: String, sub: String = "", dur: float = 2.5) -> void:
	banner_title.text = title
	banner_title.visible = title != ""
	banner_sub.text = sub
	banner_sub.visible = sub != ""
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_tween = create_tween()
	_banner_tween.tween_property(banner_box, "modulate:a", 1.0, 0.3)
	_banner_tween.tween_interval(dur)
	_banner_tween.tween_property(banner_box, "modulate:a", 0.0, 0.5)


func damage_flash() -> void:
	flash.color.a = 0.28
	var tw := create_tween()
	tw.tween_property(flash, "color:a", 0.0, 0.35)


func refresh(shield: float) -> void:
	hull_bar.value = Run.hull / Run.max_hull
	shield_bar.value = shield / Run.max_shield
	hull_text.text = "HULL  %d / %d" % [int(ceil(Run.hull)), int(Run.max_hull)]
	cogs_label.text = "%d cogs" % Run.cogs
	bombs_label.text = "Aether bombs: %d" % Run.bombs
	var parts: Array = []
	for id in Run.weapons:
		parts.append("%s %s" % [W.WEAPONS[id]["name"], "I".repeat(int(Run.weapons[id]))])
	weapons_label.text = "\n".join(parts)


func set_sector(text: String) -> void:
	sector_label.text = text


func show_boss(boss_name: String) -> void:
	boss_label.text = boss_name
	boss_bar.value = 1.0
	boss_box.visible = true


func set_boss(frac: float) -> void:
	boss_bar.value = frac


func hide_boss() -> void:
	boss_box.visible = false
