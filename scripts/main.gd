extends Node
## Top-level flow: title -> sector -> drydock -> ... -> game over / victory.

const Game = preload("res://scripts/game.gd")
const Shop = preload("res://scripts/shop.gd")
const UI = preload("res://scripts/ui.gd")
const F = preload("res://scripts/ship_factory.gd")
const M = preload("res://scripts/mats.gd")
const Spinner = preload("res://scripts/spinner.gd")
const Warmup = preload("res://scripts/warmup.gd")
const Ship = preload("res://scripts/clockwork_ship.gd")
const BossViewer = preload("res://scripts/boss_viewer.gd")
const FoeViewer = preload("res://scripts/foe_viewer.gd")
const Viewer = preload("res://scripts/ship_viewer.gd")

enum S { TITLE, PLAY, SHOP, OVER }

var state: int = S.TITLE
var game: Node3D
var hangar: Node3D
var ui_layer: CanvasLayer
var screen: Control
var pause_box: Control
var _clock: float = 0.0
var _shot_i: int = 0
var _warming: bool = true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ui_layer = CanvasLayer.new()
	ui_layer.layer = 5
	add_child(ui_layer)

	pause_box = ColorRect.new()
	(pause_box as ColorRect).color = Color(0, 0, 0, 0.55)
	pause_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var pl := UI.label("PAUSED\n\nEsc to resume", 44, UI.BRASS)
	pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_box.add_child(pl)
	pause_box.visible = false
	var top := CanvasLayer.new()
	top.layer = 10
	add_child(top)
	top.add_child(pause_box)

	if Run.start_screen == "bosses":
		_warming = false
		add_child(BossViewer.new())
		return
	if Run.start_screen == "foes":
		_warming = false
		add_child(FoeViewer.new())
		return
	if Run.start_screen == "ship":
		# Model studio: no game, no warm-up.
		_warming = false
		add_child(Viewer.new())
		return

	# Compile shaders behind a loading cover before anything is playable.
	var warm := Warmup.new()
	warm.build_hangar = _build_hangar
	add_child(warm)
	await warm.finished
	_warming = false

	if Run.start_screen == "shop":
		Run.new_run()
		Run.cogs = 400
		Run.sector = maxi(1, Run.sector)
		_show_shop()
	elif Run.start_screen == "play" or Run.autoplay:
		_new_run()
	else:
		_show_title()


func _process(delta: float) -> void:
	# Screenshot hook for automated checks: --shot=prefix --shot-at=2,8,15
	if not _warming and Run.shot_prefix != "" and _shot_i < Run.shot_times.size():
		_clock += delta
		if _clock >= float(Run.shot_times[_shot_i]):
			var idx := _shot_i
			_shot_i += 1
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s_%d.png" % [Run.shot_prefix, idx])
			if _shot_i >= Run.shot_times.size():
				get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and state == S.PLAY:
		var p := not get_tree().paused
		get_tree().paused = p
		pause_box.visible = p
		_mouse(not p)


func _mouse(hidden: bool) -> void:
	if Run.autoplay:
		return
	Input.mouse_mode = Input.MOUSE_MODE_CONFINED_HIDDEN if hidden else Input.MOUSE_MODE_VISIBLE


# ---------------------------------------------------------------- screens

func _set_screen(c: Control) -> void:
	if screen != null:
		screen.queue_free()
	screen = c
	if c != null:
		ui_layer.add_child(c)


func _clear_game() -> void:
	if game != null:
		game.queue_free()
		game = null
	get_tree().paused = false
	pause_box.visible = false


func _show_hangar(on: bool) -> void:
	if on and hangar == null:
		hangar = _build_hangar()
		add_child(hangar)
	elif not on and hangar != null:
		hangar.queue_free()
		hangar = null


## Fits the turntable ship with what the run owns and frames it: `lift`
## moves the picture up, to clear the shop's cards.
func _dress_hangar(owned: Dictionary, lift: float = 0.0, announce: bool = false) -> void:
	if hangar == null:
		return
	hangar.get_meta("ship").set_weapons(owned, announce)
	var cam: Camera3D = hangar.get_meta("cam")
	cam.v_offset = -lift
	# Lifted means the shop: zoom in, since the ship has less room there.
	cam.fov = 30.0 if lift > 0.0 else 40.0


func _build_hangar() -> Node3D:
	var root := Node3D.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.035, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.4, 0.3)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)

	var cam := Camera3D.new()
	cam.fov = 40.0
	var cam_pos := Vector3(0.0, 5.6, 11.5)
	cam.transform = Transform3D(Basis.looking_at(Vector3(0, -1.6, 0) - cam_pos, Vector3.UP), cam_pos)
	root.add_child(cam)
	cam.make_current()

	var key := SpotLight3D.new()
	key.position = Vector3(3.5, 6.0, 3.0)
	key.light_color = Color(1.0, 0.85, 0.6)
	key.light_energy = 9.0
	key.spot_range = 20.0
	key.spot_angle = 35.0
	key.shadow_enabled = true
	root.add_child(key)
	key.look_at_from_position(key.position, Vector3.ZERO, Vector3.UP)
	var rim := OmniLight3D.new()
	rim.position = Vector3(-4.0, 1.5, -3.0)
	rim.light_color = Color(0.3, 0.8, 1.0)
	rim.light_energy = 5.0
	rim.omni_range = 12.0
	root.add_child(rim)

	# Turntable with the ship on it.
	var table := Spinner.new()
	table.speed = 0.45
	root.add_child(table)
	F.part(table, F.cyl(), M.iron(), Vector3(0, -1.3, 0), Vector3.ZERO, Vector3(7.0, 0.4, 7.0))
	F.part(table, F.torus(), M.brass(), Vector3(0, -1.1, 0), Vector3.ZERO, Vector3(7.2, 1.2, 7.2))
	for i in 12:
		var a: float = TAU * i / 12.0
		F.part(table, F.box(), M.copper(), Vector3(cos(a), 0, sin(a)) * 3.7 + Vector3(0, -1.3, 0), Vector3(0, -rad_to_deg(a), 0), Vector3(0.8, 0.4, 0.7))
	var ship := Ship.new()
	ship.rotation_degrees = Vector3(8, 0, 12)
	table.add_child(ship)
	root.set_meta("ship", ship)
	root.set_meta("cam", cam)
	return root


func _menu_column(title: String, title_size: int, lines: Array) -> VBoxContainer:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_set_screen(root)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 10)
	root.add_child(col)
	var t := UI.label(title, title_size, UI.BRASS)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(t)
	for line in lines:
		var l := UI.label(line, 20)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(l)
	return col


func _menu_button(col: VBoxContainer, text: String, cb: Callable, focus: bool = false) -> void:
	var b := UI.button(text, 26)
	b.custom_minimum_size = Vector2(300, 0)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(cb)
	col.add_child(b)
	if focus:
		b.grab_focus.call_deferred()


func _spacer(col: VBoxContainer, h: float) -> void:
	var s := Control.new()
	s.custom_minimum_size = Vector2(0, h)
	col.add_child(s)


func _show_title() -> void:
	state = S.TITLE
	_clear_game()
	_show_hangar(true)
	_dress_hangar({"rivet": 1})
	_mouse(false)
	var lines: Array = ["A roguelike sky-shooter of steam and aether"]
	var col := _menu_column("BETTER RAPTOR", 84, lines)
	Sfx.music("menu")
	Sfx.say("title")
	_spacer(col, 330)
	_menu_button(col, "LAUNCH", _new_run, true)
	_menu_button(col, "QUIT", func(): get_tree().quit())
	_spacer(col, 6)
	var help := UI.label("Move: WASD / arrows / mouse / stick     Fire: Space or left click     Bomb: Shift or right click     Pause: Esc", 15)
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(help)
	if Run.best_score > 0:
		var rec := UI.label("Best run: %d sectors cleared, score %d" % [Run.best_sector, Run.best_score], 15, UI.AETHER)
		rec.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(rec)


func _new_run() -> void:
	Run.new_run()
	_start_sector()


func _start_sector() -> void:
	state = S.PLAY
	Sfx.music("level", 0.25, Run.sector + 1)
	_set_screen(null)
	_show_hangar(false)
	_clear_game()
	_mouse(true)
	game = Game.new()
	game.process_mode = Node.PROCESS_MODE_PAUSABLE
	game.sector_cleared.connect(_on_sector_cleared)
	game.player_dead.connect(_on_player_dead)
	add_child(game)


func _on_sector_cleared() -> void:
	Run.sector += 1
	if Run.sector >= Run.MAX_SECTORS:
		_show_over(true)
	else:
		_show_shop()


func _show_shop() -> void:
	state = S.SHOP
	Sfx.music("shop")
	_clear_game()
	_show_hangar(true)
	_dress_hangar(Run.weapons, 0.45)
	_mouse(false)
	var shop := Shop.new()
	shop.launch.connect(_start_sector)
	shop.bought.connect(func(): _dress_hangar(Run.weapons, 0.45, true))
	_set_screen(shop)


func _on_player_dead() -> void:
	_show_over(false)


func _show_over(won: bool) -> void:
	state = S.OVER
	var cleared: int = Run.sector
	Run.finish_run(cleared)
	_clear_game()
	_show_hangar(true)
	_dress_hangar(Run.weapons)
	_mouse(false)
	var lines: Array = [
		"Every sector cleared. The fleet is scrap." if won else "Shot down in sector %d of %d." % [cleared + 1, Run.MAX_SECTORS],
		"",
		"Score  %d" % Run.score,
		"Wrecks  %d" % Run.kills,
		"Seed  %d" % Run.seed_value,
	]
	Sfx.music("menu")
	var col := _menu_column("THE SKIES ARE YOURS" if won else "SHIP LOST", 64, lines)
	_spacer(col, 30)
	_menu_button(col, "NEW RUN", _new_run, true)
	_menu_button(col, "TITLE", _show_title)
	if Run.autoplay:
		print("AUTOPLAY END won=%s sector=%d score=%d cogs=%d weapons=%s" % [won, cleared, Run.score, Run.cogs, Run.weapons])
		get_tree().quit()
