extends Node
## Autoload "Run": everything that persists across sectors within one run,
## plus the saved record and debug flags.

const W = preload("res://scripts/weapons.gd")
const LevelGen = preload("res://scripts/level_gen.gd")

const MAX_SECTORS := 6
const SAVE_PATH := "user://record.cfg"
const SETTINGS_PATH := "user://settings.cfg"
## 3D resolutions on offer, as lines, and what they are called.
const RES := [720, 1080, 1440, 2160, 2880]
const RES_NAMES := {720: "720p", 1080: "1080p", 1440: "1440p", 2160: "4K", 2880: "5K"}

## Graphics settings, changed in the options panel. `gfx_lines` is the
## height the 3D scene is drawn at; text and menus always use the window's
## own resolution. `gfx_low` drops the ambient shading and lightens the
## shadows.
var gfx_lines: int = 1080
var gfx_low: bool = false
var fullscreen: bool = false

var seed_value: int = 0
var rng := RandomNumberGenerator.new()
var biome_order: Array = []
var sector: int = 0
var cogs: int = 0
var score: int = 0
var kills: int = 0
var max_hull: float = 100.0
var hull: float = 100.0
var max_shield: float = 50.0
var shield_regen: float = 5.0
var speed: float = 16.0
var fire_rate_mult: float = 1.0
var damage_mult: float = 1.0
var cog_mult: float = 1.0
var magnet: float = 4.5
## Runs won in a row. Each win makes the next run harder: see `hp_mult()`
## and the functions after it. A loss, or leaving for the title, resets it.
var streak: int = 0
var best_streak: int = 0
## Cogs paid for a bomb picked up with a full rack.
const BOMB_COGS := 25
var bombs: int = 2
var weapons: Dictionary = {}
var passives: Dictionary = {}
var reroll_cost: int = 15

var best_sector: int = 0
var best_score: int = 0

# Debug / test flags, set with: godot --path . -- --autoplay --god --fast=4 ...
var autoplay: bool = false
var god: bool = false
var boss_only: bool = false
var music_log: bool = false
## Shots that reached the player, counted even in god mode; used to compare bosses.
var hits_taken: int = 0
var start_sector: int = 0
## Print frame rate and shader compile counts every second.
var perf: bool = false
var _perf_t: float = 0.0
var _perf_frames: int = 0
var _perf_worst: float = 0.0
var _perf_last: int = 0
var _perf_clock: int = 0
var start_streak: int = 0
var start_screen: String = ""
var forced_seed: int = 0
var shot_prefix: String = ""
var shot_times: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()
	_load_record()
	for a in OS.get_cmdline_user_args():
		if a == "--autoplay":
			autoplay = true
		elif a == "--god":
			god = true
		elif a == "--low":
			_flag_low = true
		elif a.begins_with("--res="):
			_flag_res = int(a.get_slice("=", 1))
		elif a == "--perf":
			perf = true
		elif a == "--boss":
			boss_only = true
		elif a == "--music":
			music_log = true
		elif a.begins_with("--fast="):
			Engine.time_scale = float(a.get_slice("=", 1))
		elif a.begins_with("--sector="):
			start_sector = int(a.get_slice("=", 1))
		elif a.begins_with("--streak="):
			start_streak = int(a.get_slice("=", 1))
			streak = start_streak
		elif a.begins_with("--start="):
			start_screen = a.get_slice("=", 1)
		elif a.begins_with("--seed="):
			forced_seed = int(a.get_slice("=", 1))
		elif a.begins_with("--shot="):
			shot_prefix = a.get_slice("=", 1)
		elif a.begins_with("--shot-at="):
			for s in a.get_slice("=", 1).split(","):
				shot_times.append(float(s))
	_load_settings()


var _flag_low: bool = false
var _flag_res: int = 0


## The 3D resolutions this screen can show, lowest first.
func res_choices() -> Array:
	var screen_h: int = DisplayServer.screen_get_size(DisplayServer.window_get_current_screen()).y
	var out: Array = []
	for r: int in RES:
		if r <= screen_h or out.size() < 2:
			out.append(r)
	return out


func res_name(lines: int) -> String:
	return RES_NAMES.get(lines, "%dp" % lines)


## Puts the graphics settings to work. Safe to call at any time.
func apply_gfx() -> void:
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	var now := DisplayServer.window_get_mode()
	var is_full := now == DisplayServer.WINDOW_MODE_FULLSCREEN or now == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	if is_full != fullscreen:
		DisplayServer.window_set_mode(want)
	RenderingServer.directional_shadow_atlas_set_size(2048 if gfx_low else 4096, true)
	_rescale()
	for n in get_tree().get_nodes_in_group("gfx_env"):
		(n as WorldEnvironment).environment.ssao_enabled = not gfx_low
	for n in get_tree().get_nodes_in_group("gfx_sun"):
		(n as DirectionalLight3D).directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if gfx_low else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS


## The 3D scene is drawn at `gfx_lines` high, or at the window's height if
## that is lower, and scaled up to the window.
func _rescale() -> void:
	var root := get_tree().root
	var h: int = maxi(1, root.size.y)
	root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	root.scaling_3d_scale = clampf(float(gfx_lines) / h, 0.25, 1.0)


func save_settings() -> void:
	if autoplay or shot_prefix != "":
		return
	var cf := ConfigFile.new()
	cf.set_value("graphics", "lines", gfx_lines)
	cf.set_value("graphics", "low", gfx_low)
	cf.set_value("graphics", "fullscreen", fullscreen)
	cf.save(SETTINGS_PATH)


## Saved settings are left alone in bot runs and screenshot runs, so those
## come out the same on every machine. `--res=N` and `--low` override.
func _load_settings() -> void:
	var cf := ConfigFile.new()
	if not autoplay and shot_prefix == "" and cf.load(SETTINGS_PATH) == OK:
		gfx_lines = int(cf.get_value("graphics", "lines", gfx_lines))
		gfx_low = bool(cf.get_value("graphics", "low", gfx_low))
		fullscreen = bool(cf.get_value("graphics", "fullscreen", fullscreen))
	if _flag_res > 0:
		gfx_lines = _flag_res
	if _flag_low:
		gfx_low = true
	get_tree().root.size_changed.connect(_rescale)
	apply_gfx()


func _process(_delta: float) -> void:
	if not perf:
		return
	# Real time, so the numbers hold under --fast as well.
	var now := Time.get_ticks_usec()
	if _perf_clock == 0:
		_perf_clock = now
		return
	var dt := (now - _perf_clock) / 1000000.0
	_perf_clock = now
	_perf_t += dt
	_perf_frames += 1
	_perf_worst = maxf(_perf_worst, dt)
	if _perf_t >= 1.0:
		var n := compiled()
		var root := get_tree().root
		print("PERF t=%.0f fps=%d worst_ms=%.0f 3d=%dx%d compiled=%d (+%d) %s" % [now / 1000000.0, int(round(_perf_frames / _perf_t)), _perf_worst * 1000.0, int(root.size.x * root.scaling_3d_scale), int(root.size.y * root.scaling_3d_scale), n, n - _perf_last, compiled_by_kind()])
		_perf_last = n
		_perf_t = 0.0
		_perf_frames = 0
		_perf_worst = 0.0


## Shader pipelines the renderer has compiled since the start.
func compiled() -> int:
	var n := 0
	for what in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		n += RenderingServer.get_rendering_info(what)
	return n


## The same count split by why the pipeline was compiled. "draw" is the
## kind that makes the game wait: the shader was first needed mid-frame.
func compiled_by_kind() -> String:
	var names := ["canvas", "mesh", "surface", "draw", "special"]
	var kinds := [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]
	var out: Array = []
	for i in kinds.size():
		out.append("%s=%d" % [names[i], RenderingServer.get_rendering_info(kinds[i])])
	return " ".join(out)


func new_run() -> void:
	seed_value = forced_seed if forced_seed != 0 else int(randi())
	rng.seed = seed_value
	sector = start_sector
	cogs = 0
	score = 0
	kills = 0
	max_hull = 100.0
	hull = 100.0
	max_shield = 50.0
	shield_regen = 5.0
	speed = 16.0
	fire_rate_mult = 1.0
	damage_mult = 1.0
	cog_mult = 1.0
	magnet = 4.5
	bombs = mini(2, max_bombs())
	weapons = {"rivet": 1}
	passives = {}
	reroll_cost = 15
	biome_order = LevelGen.ORDER.duplicate()


func biome_for(s: int) -> String:
	return biome_order[s % biome_order.size()]


func sector_rng() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([seed_value, sector])
	return r


func level_of(id: String) -> int:
	if W.is_weapon(id):
		return int(weapons.get(id, 0))
	return int(passives.get(id, 0))


func price(id: String) -> int:
	var base: float = float(W.info(id)["cost"])
	var lvl := level_of(id)
	if id == "bomb":
		lvl = 0
	var p := base * (1.0 + 0.55 * lvl) * (1.0 + 0.08 * sector)
	return int(round(p / 5.0)) * 5


func buy(id: String) -> bool:
	if id == "bomb" and bombs >= max_bombs():
		return false
	var p := price(id)
	if cogs < p:
		return false
	cogs -= p
	if W.is_weapon(id):
		weapons[id] = level_of(id) + 1
		return true
	passives[id] = level_of(id) + 1
	match id:
		"plating":
			max_hull += 25.0
			hull = minf(max_hull, hull + 25.0)
		"capacitor":
			max_shield += 20.0
		"coil":
			shield_regen *= 1.4
		"turbine":
			speed *= 1.1
		"governor":
			fire_rate_mult *= 1.12
		"powder":
			damage_mult *= 1.15
		"magnet":
			magnet += 3.5
		"ledger":
			cog_mult += 0.2
		"bomb":
			bombs += 1
	return true


## Most bombs the ship can carry: 5, one fewer per run won in a row, never
## below 1. At the limit, bomb drops turn into cogs and the shop does not
## sell them.
func max_bombs() -> int:
	return maxi(1, 5 - streak)


## Health of everything hostile, per run won in a row. This is the only
## number that keeps growing, so later runs get longer, not undodgeable.
func hp_mult() -> float:
	return 1.0 + 0.18 * streak


## Enemy shot damage, levelling off after five wins.
func streak_dmg_mult() -> float:
	return 1.0 + 0.08 * mini(streak, 5)


## Enemy shot speed, levelling off after five wins.
func streak_speed_mult() -> float:
	return 1.0 + 0.03 * mini(streak, 5)


func add_cogs(n: int) -> void:
	cogs += n


func finish_run(sectors_cleared: int, won: bool) -> void:
	streak = streak + 1 if won else 0
	if autoplay or god:
		return
	best_streak = maxi(best_streak, streak)
	if sectors_cleared > best_sector:
		best_sector = sectors_cleared
	if score > best_score:
		best_score = score
	var cf := ConfigFile.new()
	cf.set_value("record", "best_sector", best_sector)
	cf.set_value("record", "best_score", best_score)
	cf.set_value("record", "best_streak", best_streak)
	cf.save(SAVE_PATH)


func _load_record() -> void:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) == OK:
		best_sector = int(cf.get_value("record", "best_sector", 0))
		best_score = int(cf.get_value("record", "best_score", 0))
		best_streak = int(cf.get_value("record", "best_streak", 0))


func _setup_input() -> void:
	_key_action("move_left", [KEY_A, KEY_LEFT])
	_key_action("move_right", [KEY_D, KEY_RIGHT])
	_key_action("move_up", [KEY_W, KEY_UP])
	_key_action("move_down", [KEY_S, KEY_DOWN])
	_key_action("fire", [KEY_SPACE, KEY_Z])
	_key_action("bomb", [KEY_SHIFT, KEY_X, KEY_B])
	_key_action("pause", [KEY_ESCAPE, KEY_P])
	_mouse_action("fire", MOUSE_BUTTON_LEFT)
	_mouse_action("bomb", MOUSE_BUTTON_RIGHT)
	_pad_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_pad_axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_pad_axis("move_up", JOY_AXIS_LEFT_Y, -1.0)
	_pad_axis("move_down", JOY_AXIS_LEFT_Y, 1.0)
	_pad_button("fire", JOY_BUTTON_A)
	_pad_button("bomb", JOY_BUTTON_B)
	_pad_button("pause", JOY_BUTTON_START)


func _ensure(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.3)


func _key_action(action: String, keys: Array) -> void:
	_ensure(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


func _mouse_action(action: String, button: int) -> void:
	_ensure(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)


func _pad_axis(action: String, axis: int, value: float) -> void:
	_ensure(action)
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	InputMap.action_add_event(action, ev)


func _pad_button(action: String, button: int) -> void:
	_ensure(action)
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)
