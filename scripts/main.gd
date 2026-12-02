extends Node
## Top-level flow: title -> sector -> drydock -> ... -> game over / victory.

const Game = preload("res://scripts/game.gd")
const Shop = preload("res://scripts/shop.gd")
const UI = preload("res://scripts/ui.gd")
const F = preload("res://scripts/ship_factory.gd")
const M = preload("res://scripts/mats.gd")
const Spinner = preload("res://scripts/spinner.gd")
const Art = preload("res://scripts/title_art.gd")
const DrydockViewer = preload("res://scripts/drydock_viewer.gd")
const Drydock = preload("res://scripts/drydock.gd")
const Options = preload("res://scripts/options.gd")
const Warmup = preload("res://scripts/warmup.gd")
const Ship = preload("res://scripts/clockwork_ship.gd")
const BossViewer = preload("res://scripts/boss_viewer.gd")
const BiomeViewer = preload("res://scripts/biome_viewer.gd")
const FoeViewer = preload("res://scripts/foe_viewer.gd")
const Viewer = preload("res://scripts/ship_viewer.gd")

enum S { TITLE, PLAY, SHOP, OVER }

## The menu plates, in the hangar camera's space.
const MENU_AT := Vector3(0, -2.2, -9.0)
const MENU_SCALE := 0.62
## Hangar camera: the usual view of the ship, and the wider, flatter one
## that also fits the nameplate on the title screen.
const CAM_EYE := Vector3(0.0, 5.6, 11.5)
const CAM_AT := Vector3(0, -1.6, 0)
const TITLE_EYE := Vector3(0.0, 5.6, 16.0)
const TITLE_AT := Vector3(0, 0.5, 0)

var state: int = S.TITLE
var game: Node3D
var hangar: Node3D
var plates: Node3D
var dock: Node3D
var _launching: bool = false
var ui_layer: CanvasLayer
var screen: Control
var pause_box: Control
var top_layer: CanvasLayer
var options: Control
var _resume_btn: Button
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
	var pc := CenterContainer.new()
	pc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_box.add_child(pc)
	var pcol := VBoxContainer.new()
	pcol.add_theme_constant_override("separation", 14)
	pc.add_child(pcol)
	var pl := UI.label("PAUSED", 44, UI.BRASS)
	pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pcol.add_child(pl)
	_resume_btn = UI.button("RESUME", 22)
	_resume_btn.custom_minimum_size = Vector2(260, 0)
	_resume_btn.pressed.connect(_set_paused.bind(false))
	pcol.add_child(_resume_btn)
	var opt_btn := UI.button("OPTIONS", 22)
	opt_btn.pressed.connect(_open_options)
	pcol.add_child(opt_btn)
	pause_box.visible = false
	top_layer = CanvasLayer.new()
	top_layer.layer = 10
	add_child(top_layer)
	top_layer.add_child(pause_box)

	if Run.start_screen == "drydock":
		_warming = false
		add_child(DrydockViewer.new())
		return
	if Run.start_screen == "biomes":
		_warming = false
		add_child(BiomeViewer.new())
		return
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
	warm.build_hangar = _build_warm_hangar
	warm.build_dock = func() -> Node3D: return Drydock.new()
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
	# Any key or button cuts the landing short.
	if state == S.SHOP and dock != null and dock.state == Drydock.ARRIVE and event.is_pressed() and not event.is_echo() \
			and (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton):
		dock.skip()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause") and state == S.PLAY:
		_set_paused(not get_tree().paused)


func _set_paused(p: bool) -> void:
	get_tree().paused = p
	pause_box.visible = p
	_mouse(not p)
	if p:
		_resume_btn.grab_focus()


## The options panel, over the title screen or the pause screen.
func _open_options() -> void:
	if options != null and is_instance_valid(options):
		return
	options = Options.new()
	options.closed.connect(_options_closed)
	top_layer.add_child(options)


func _options_closed() -> void:
	options = null
	if plates != null and is_instance_valid(plates):
		plates.live = true
	if get_tree().paused:
		_resume_btn.grab_focus()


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


## The drydock is the shop's own scene; it and the hangar never show together.
func _show_dock(on: bool) -> void:
	if dock != null:
		dock.queue_free()
		dock = null
	if on:
		dock = Drydock.new()
		add_child(dock)


func _show_hangar(on: bool) -> void:
	if on:
		_show_dock(false)
	if on and hangar == null:
		hangar = _build_hangar()
		add_child(hangar)
	elif not on and hangar != null:
		hangar.queue_free()
		hangar = null


## Fits the turntable ship with what the run owns and frames it: `lift`
## moves the picture up, to clear the shop's cards.
func _dress_hangar(owned: Dictionary, lift: float = 0.0, announce: bool = false, title: bool = false) -> void:
	if hangar == null:
		return
	hangar.get_meta("ship").set_weapons(owned, announce)
	var cam: Camera3D = hangar.get_meta("cam")
	cam.v_offset = -lift
	# Lifted means the shop: zoom in, since the ship has less room there.
	cam.fov = 30.0 if lift > 0.0 else 40.0
	var eye := TITLE_EYE if title else CAM_EYE
	cam.transform = Transform3D(Basis.looking_at((TITLE_AT if title else CAM_AT) - eye, Vector3.UP), eye)
	(hangar.get_meta("sign") as Node3D).visible = title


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
	cam.transform = Transform3D(Basis.looking_at(CAM_AT - CAM_EYE, Vector3.UP), CAM_EYE)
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
	rim.light_energy = 3.0
	rim.omni_range = 12.0
	root.add_child(rim)

	# Turntable with the ship on it.
	var table := Spinner.new()
	table.speed = 0.45
	root.add_child(table)
	Art.turntable(table)
	Art.atmosphere(root)
	# The nameplate stands behind the turntable and is driven by it. It is
	# only shown on the title screen.
	var sign := Art.logo()
	root.add_child(sign)
	Art.stand_plate(sign, table)
	root.set_meta("sign", sign)
	var ship := Ship.new()
	ship.rotation_degrees = Vector3(8, 0, 12)
	table.add_child(ship)
	root.set_meta("ship", ship)
	root.set_meta("cam", cam)
	return root


## The hangar as the loading screen draws it: with the menu plates too.
func _build_warm_hangar() -> Node3D:
	var h := _build_hangar()
	var m: Node3D = Art.menu(["LAUNCH", "QUIT"])
	m.position = MENU_AT
	m.scale = Vector3.ONE * MENU_SCALE
	(h.get_meta("cam") as Camera3D).add_child(m)
	m.select(0, true)
	return h


## Hangs the brass-plate menu in front of the hangar camera.
func _plates(labels: Array, actions: Array) -> void:
	if plates != null and is_instance_valid(plates):
		plates.queue_free()
	var m = Art.menu(labels, actions)
	m.position = MENU_AT
	m.scale = Vector3.ONE * MENU_SCALE
	m.cam = hangar.get_meta("cam")
	m.cam.add_child(m)
	m.select(0, true)
	plates = m


func _no_plates() -> void:
	if plates != null and is_instance_valid(plates):
		plates.queue_free()
	plates = null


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
	# Leaving for the title ends a winning streak.
	Run.streak = Run.start_streak
	_clear_game()
	_show_hangar(true)
	_dress_hangar({"rivet": 1}, 0.0, false, true)
	_mouse(false)
	Sfx.music("menu")
	Sfx.say("title")
	_plates(["LAUNCH", "OPTIONS", "QUIT"], [_new_run, _open_options, func(): get_tree().quit()])
	# The name is the sign in the hangar; only the small print is text.
	var lines: Array = [["A roguelike sky-shooter of steam and aether", 19, UI.BRASS],
		["Move: WASD / arrows / mouse / stick     Fire: Space or left click     Bomb: Shift or right click     Pause: Esc", 13, UI.CREAM]]
	if Run.best_score > 0:
		var best := "Best run: %d sectors cleared, score %d" % [Run.best_sector, Run.best_score]
		if Run.best_streak > 0:
			best += "      Best streak: %d run%s won in a row" % [Run.best_streak, "" if Run.best_streak == 1 else "s"]
		lines.append([best, 14, UI.AETHER])
	_footer(lines)


## Small print along the bottom of the screen, under the menu plates.
func _footer(lines: Array) -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_set_screen(root)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_bottom = -8
	col.alignment = BoxContainer.ALIGNMENT_END
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(col)
	for line: Array in lines:
		var l := UI.label(line[0], line[1], line[2])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(l)


func _new_run() -> void:
	Run.new_run()
	_start_sector()


func _start_sector() -> void:
	state = S.PLAY
	Sfx.music("level", 0.25, Run.sector + 1)
	_set_screen(null)
	_no_plates()
	_show_hangar(false)
	_show_dock(false)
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
	_launching = false
	Sfx.music("shop")
	_clear_game()
	_no_plates()
	_show_hangar(false)
	_set_screen(null)
	_show_dock(true)
	dock.ship.set_weapons(Run.weapons)
	dock.set_hull(Run.hull / Run.max_hull)
	_mouse(false)
	if Run.autoplay:
		# The bot does not wait for the landing or the take-off.
		dock.skip()
		_open_shop()
	else:
		dock.landed.connect(_open_shop, CONNECT_ONE_SHOT)


## The cards appear once the ship stands on its spot.
func _open_shop() -> void:
	if state != S.SHOP or dock == null:
		return
	var shop := Shop.new()
	shop.launch.connect(_launch_from_dock)
	shop.bought.connect(func() -> void:
		dock.ship.set_weapons(Run.weapons, true)
		dock.fitted()
		dock.set_hull(Run.hull / Run.max_hull))
	shop.repaired.connect(func() -> void: dock.set_hull(Run.hull / Run.max_hull))
	_set_screen(shop)


## The ship takes off before the sector starts.
func _launch_from_dock() -> void:
	if _launching:
		return
	if Run.autoplay or dock == null:
		_start_sector()
		return
	_launching = true
	_set_screen(null)
	dock.departed.connect(_start_sector, CONNECT_ONE_SHOT)
	dock.depart()


func _on_player_dead() -> void:
	_show_over(false)


func _show_over(won: bool) -> void:
	state = S.OVER
	var cleared: int = Run.sector
	Run.finish_run(cleared, won)
	_clear_game()
	_show_hangar(true)
	_dress_hangar(Run.weapons)
	_mouse(false)
	var lines: Array = [
		"Every sector cleared. The fleet is scrap." if won else "Shot down in sector %d of %d." % [cleared + 1, Run.MAX_SECTORS],
		"Score  %d      Wrecks  %d      Seed  %d" % [Run.score, Run.kills, Run.seed_value],
	]
	if won:
		lines.append("Runs in a row: %d      The next run is harder and carries %d bomb%s at most." % [Run.streak, Run.max_bombs(), "" if Run.max_bombs() == 1 else "s"])
	Sfx.music("menu")
	var col := _menu_column("THE SKIES ARE YOURS" if won else "SHIP LOST", 64, lines)
	col.alignment = BoxContainer.ALIGNMENT_BEGIN
	col.offset_top = 28
	(col.get_parent() as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plates(["NEXT RUN" if won else "NEW RUN", "TITLE"], [_new_run, _show_title])
	if Run.autoplay:
		print("AUTOPLAY END won=%s sector=%d score=%d cogs=%d streak=%d weapons=%s" % [won, cleared, Run.score, Run.cogs, Run.streak, Run.weapons])
		get_tree().quit()
