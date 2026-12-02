extends Control
## The options panel: 3D resolution, effects and fullscreen. Opened from the
## title screen and from the pause screen. Changes apply at once and are
## saved by `Run`.

signal closed

const UI = preload("res://scripts/ui.gd")

var _rows: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.box(Color(0.1, 0.075, 0.055, 0.97), UI.BRASS, 3, 10, 26))
	centre.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)
	var head := UI.label("OPTIONS", 40, UI.BRASS)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(head)

	_row(col, "3D resolution", _res_text, _res_step)
	_row(col, "Effects", func() -> String: return "Low" if Run.gfx_low else "High",
		func(_d: int) -> void: Run.gfx_low = not Run.gfx_low)
	_row(col, "Fullscreen", func() -> String: return "On" if Run.fullscreen else "Off",
		func(_d: int) -> void: Run.fullscreen = not Run.fullscreen)

	var hint := UI.label("Lower the 3D resolution or the effects if the game runs slowly.\nText and menus always stay sharp.", 14)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(hint)
	var back := UI.button("BACK", 22)
	back.pressed.connect(_close)
	col.add_child(back)
	(_rows[0]["button"] as Button).grab_focus()


func _res_text() -> String:
	return Run.res_name(Run.gfx_lines)


func _res_step(d: int) -> void:
	var all: Array = Run.res_choices()
	var i: int = maxi(0, all.find(Run.gfx_lines))
	Run.gfx_lines = all[(i + d + all.size()) % all.size()]


## One setting: a button that shows the value. Pressing it or pushing right
## goes to the next choice, pushing left to the previous one.
func _row(col: VBoxContainer, title: String, text: Callable, step: Callable) -> void:
	var b := UI.button("", 20)
	b.custom_minimum_size = Vector2(460, 0)
	var row := {"button": b, "title": title, "text": text, "step": step}
	_rows.append(row)
	b.pressed.connect(_change.bind(row, 1))
	b.gui_input.connect(func(ev: InputEvent) -> void:
		if ev.is_action_pressed("ui_left"):
			_change(row, -1)
			b.accept_event()
		elif ev.is_action_pressed("ui_right"):
			_change(row, 1)
			b.accept_event())
	col.add_child(b)
	_show(row)


func _show(row: Dictionary) -> void:
	(row["button"] as Button).text = "%s:   <  %s  >" % [row["title"], (row["text"] as Callable).call()]


func _change(row: Dictionary, d: int) -> void:
	(row["step"] as Callable).call(d)
	Run.apply_gfx()
	Run.save_settings()
	Sfx.play("pickup", -16.0, 0.05)
	_show(row)


func _input(ev: InputEvent) -> void:
	# Esc and the pad's back button close the panel, and nothing behind it
	# gets to see them.
	if ev.is_action_pressed("ui_cancel") or ev.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	closed.emit()
	queue_free()
