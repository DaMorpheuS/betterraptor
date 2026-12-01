extends CanvasLayer
## In-flight heads-up display.

const UI = preload("res://scripts/ui.gd")
const W = preload("res://scripts/weapons.gd")

var hull_bar: ProgressBar
var shield_bar: ProgressBar
var hull_text: Label
var cogs_label: Label
var sector_label: Label
var loadout: HBoxContainer
var bomb_box: HBoxContainer
var _loadout_key: String = ""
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

	# Bottom-left: the weapons carried.
	var bl := VBoxContainer.new()
	bl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	bl.size_flags_vertical = Control.SIZE_SHRINK_END
	bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(bl)
	loadout = HBoxContainer.new()
	loadout.add_theme_constant_override("separation", 6)
	loadout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bl.add_child(loadout)

	# Bottom-right: bombs left.
	bomb_box = HBoxContainer.new()
	bomb_box.size_flags_horizontal = Control.SIZE_SHRINK_END
	bomb_box.size_flags_vertical = Control.SIZE_SHRINK_END
	bomb_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(bomb_box)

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
	# The loadout row is only rebuilt when something in it changes.
	var key := "%s|%d" % [str(Run.weapons), Run.bombs]
	if key != _loadout_key:
		_loadout_key = key
		for c in loadout.get_children() + bomb_box.get_children():
			c.queue_free()
		for id: String in Run.weapons:
			loadout.add_child(_chip(id, int(Run.weapons[id]), UI.BRASS))
		bomb_box.add_child(_chip("bomb", Run.bombs, UI.AETHER))


## One plate of the loadout row: a picture of the shot and a number
## (weapon level, or bombs left).
func _chip(kind: String, amount: int, tint: Color) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.box(Color(0.1, 0.075, 0.055, 0.82), tint.darkened(0.25), 2, 6, 5))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	var icon := ShotIcon.new()
	icon.kind = kind
	row.add_child(icon)
	var n := UI.label(str(amount), 22, tint)
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	n.custom_minimum_size = Vector2(16, 0)
	row.add_child(n)
	return panel


## A small drawing of what a weapon fires, pointing up the screen.
class ShotIcon extends Control:
	var kind: String = "rivet"

	func _init() -> void:
		custom_minimum_size = Vector2(30, 30)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _glow(at: Vector2, r: float, c: Color) -> void:
		draw_circle(at, r * 1.9, Color(c.r, c.g, c.b, 0.16))
		draw_circle(at, r * 1.35, Color(c.r, c.g, c.b, 0.3))
		draw_circle(at, r, c)
		draw_circle(at, r * 0.5, c.lightened(0.6))

	func _slug(a: Vector2, b: Vector2, w: float, c: Color) -> void:
		draw_line(a, b, Color(c.r, c.g, c.b, 0.25), w * 2.2, true)
		draw_line(a, b, c, w, true)
		draw_line(a.lerp(b, 0.15), a.lerp(b, 0.85), c.lightened(0.6), w * 0.4, true)
		draw_circle(a, w * 0.5, c)
		draw_circle(b, w * 0.5, c)

	func _draw() -> void:
		var m := size * 0.5
		match kind:
			"rivet":
				# Two gold rivet slugs side by side.
				for dx: float in [-5.0, 5.0]:
					_slug(m + Vector2(dx, 9), m + Vector2(dx, -9), 4.0, Color(1.0, 0.8, 0.3))
			"scatter":
				# A fan of red-hot shrapnel.
				for a: float in [-0.7, -0.25, 0.25, 0.7]:
					var d := Vector2(sin(a), -cos(a))
					draw_line(m + Vector2(0, 10), m + Vector2(0, 10) + d * 12.0, Color(1.0, 0.5, 0.15, 0.35), 1.5, true)
					_glow(m + Vector2(0, 10) + d * 18.0, 2.6, Color(1.0, 0.5, 0.15))
			"tesla":
				# A forked bolt of lightning.
				var c := Color(0.6, 0.9, 1.0)
				var pts := PackedVector2Array([m + Vector2(-3, 12), m + Vector2(3, 4), m + Vector2(-4, 0), m + Vector2(4, -7), m + Vector2(-1, -13)])
				draw_polyline(pts, Color(c.r, c.g, c.b, 0.3), 6.0, true)
				draw_polyline(pts, c, 2.4, true)
				draw_line(m + Vector2(-4, 0), m + Vector2(-11, -6), c, 1.6, true)
				draw_line(m + Vector2(4, -7), m + Vector2(11, -11), c, 1.6, true)
			"seeker":
				# A rocket with fins and a flame.
				var body := Color(0.8, 0.55, 0.3)
				draw_colored_polygon(PackedVector2Array([m + Vector2(0, -13), m + Vector2(4, -6), m + Vector2(4, 5), m + Vector2(-4, 5), m + Vector2(-4, -6)]), body)
				draw_colored_polygon(PackedVector2Array([m + Vector2(-4, 0), m + Vector2(-9, 7), m + Vector2(-4, 5)]), body.darkened(0.3))
				draw_colored_polygon(PackedVector2Array([m + Vector2(4, 0), m + Vector2(9, 7), m + Vector2(4, 5)]), body.darkened(0.3))
				draw_line(m + Vector2(0, -9), m + Vector2(0, 3), body.lightened(0.5), 1.4, true)
				draw_colored_polygon(PackedVector2Array([m + Vector2(-3, 6), m + Vector2(3, 6), m + Vector2(0, 14)]), Color(1.0, 0.65, 0.2))
				draw_circle(m + Vector2(0, 8), 2.0, Color(1.0, 0.95, 0.7))
			"vents":
				# Steam jets out of both flanks.
				for s: float in [-1.0, 1.0]:
					for k in 3:
						draw_circle(m + Vector2(s * (4.0 + k * 4.5), 1.0 - k), 3.0 + k * 1.3, Color(0.85, 0.95, 1.0, 0.75 - k * 0.2))
				draw_rect(Rect2(m + Vector2(-2, -5), Vector2(4, 12)), Color(0.8, 0.6, 0.3))
			"lance":
				# One long piercing bolt.
				_slug(m + Vector2(0, 13), m + Vector2(0, -13), 5.0, Color(0.4, 0.95, 1.0))
			"bomb":
				# An aether charge with a ring round it.
				draw_arc(m, 11.0, 0.0, TAU, 28, Color(0.45, 0.92, 1.0, 0.7), 1.6, true)
				_glow(m, 5.5, Color(0.45, 0.92, 1.0))
			_:
				_glow(m, 5.0, Color(1.0, 0.8, 0.3))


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
