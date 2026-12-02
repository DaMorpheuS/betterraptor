extends Node3D
## One sector: world setup, spawning, pickups, collisions and flow up to the boss.
## All gameplay happens on the y = 0 plane; -Z is up the screen.

signal sector_cleared
signal player_dead

const M = preload("res://scripts/mats.gd")
const F = preload("res://scripts/ship_factory.gd")
const LevelGen = preload("res://scripts/level_gen.gd")
const Terrain = preload("res://scripts/terrain.gd")
const Bullets = preload("res://scripts/bullets.gd")
const Fx = preload("res://scripts/fx.gd")
const Player = preload("res://scripts/player.gd")
const Enemy = preload("res://scripts/enemy.gd")
const Boss = preload("res://scripts/boss.gd")
const Ground = preload("res://scripts/ground.gd")
const Hud = preload("res://scripts/hud.gd")
const Spinner = preload("res://scripts/spinner.gd")

const CAM_POS := Vector3(0, 35, 8)
const CAM_TARGET := Vector3(0, 0, 0.8)

var rng := RandomNumberGenerator.new()
var depth: int = 0
var level: Dictionary
var cam: Camera3D
var cam_base: Transform3D
var shake: float = 0.0
var top_z: float = -10.0
var bottom_z: float = 10.0
var half_w_top: float = 18.0
var half_w_bottom: float = 16.0

var player
var bullets
var fx
var terrain
var hud
var boss = null
var _boss_t0: float = 0.0
var _boss_hits0: int = 0
var targets: Array = []
var pickups: Array = []
var bullet_speed_mult: float = 1.0
var enemy_dmg_mult: float = 1.0
var can_fire: bool = true

var time: float = 0.0
var ev_i: int = 0
var state: String = "waves"
var state_t: float = 0.0
var magnet_all: bool = false


func _ready() -> void:
	rng.randomize()
	depth = Run.sector
	bullet_speed_mult = (1.05 + 0.06 * depth) * Run.streak_speed_mult()
	enemy_dmg_mult = (1.35 + 0.12 * depth) * Run.streak_dmg_mult()

	cam = Camera3D.new()
	cam.fov = 35.0
	cam.far = 260.0
	cam.transform = Transform3D(Basis.looking_at(CAM_TARGET - CAM_POS, Vector3.UP), CAM_POS)
	add_child(cam)
	cam.make_current()
	cam_base = cam.transform
	_compute_bounds()

	var lrng: RandomNumberGenerator = Run.sector_rng()
	level = LevelGen.generate(lrng, depth, Run.biome_for(depth), half_w_top - 3.0)
	var biome: Dictionary = level["biome"]
	build_world(self, biome)

	terrain = Terrain.new()
	terrain.game = self
	add_child(terrain)
	var ground_bottom := _ray_to_plane(Vector2(0.5, 1.0), Terrain.BASE_Y)
	terrain.setup(biome, int(lrng.randi()), ground_bottom.z + 8.0)

	fx = Fx.new()
	add_child(fx)
	bullets = Bullets.new()
	bullets.game = self
	add_child(bullets)

	hud = Hud.new()
	add_child(hud)
	var run_text := "Run %d  -  " % (Run.streak + 1) if Run.streak > 0 else ""
	hud.set_sector("%sSector %d of %d  -  seed %d" % [run_text, depth + 1, Run.MAX_SECTORS, Run.seed_value])
	hud.banner("SECTOR %d" % (depth + 1), level["title"], 2.6)

	player = Player.new()
	add_child(player)
	player.position = Vector3(0, 0, bottom_z - 4.5)
	player.setup(self)


## Sky, fog and sun for a biome. Also used by the biome tour.
static func build_world(parent: Node, biome: Dictionary) -> void:
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	var fog_c: Color = biome["fog"]
	sky_mat.sky_top_color = fog_c.lerp(Color(0.3, 0.4, 0.55), 0.5).darkened(0.25)
	sky_mat.sky_horizon_color = fog_c
	sky_mat.ground_bottom_color = fog_c.darkened(0.5)
	sky_mat.ground_horizon_color = fog_c
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_hdr_threshold = 1.15
	env.glow_bloom = 0.04
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = fog_c
	env.fog_depth_begin = 40.0
	env.fog_depth_end = 105.0
	env.fog_density = 0.55
	env.ssao_enabled = not Run.gfx_low
	var we := WorldEnvironment.new()
	we.environment = env
	# The options panel switches these two while the sector runs.
	we.add_to_group("gfx_env")
	parent.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_color = biome["sun"]
	sun.light_energy = 0.95
	sun.rotation_degrees = Vector3(-56, -38, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 95.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if Run.gfx_low else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.add_to_group("gfx_sun")
	sun.shadow_blur = 1.6
	parent.add_child(sun)


# ---------------------------------------------------------------- geometry

func _ray_to_plane(uv: Vector2, plane_y: float = 0.0) -> Vector3:
	var size := get_viewport().get_visible_rect().size
	var sp := uv * size
	var o := cam.project_ray_origin(sp)
	var d := cam.project_ray_normal(sp)
	return o + d * ((plane_y - o.y) / d.y)


func _compute_bounds() -> void:
	top_z = _ray_to_plane(Vector2(0.5, 0.0)).z
	bottom_z = _ray_to_plane(Vector2(0.5, 1.0)).z
	half_w_top = _ray_to_plane(Vector2(1.0, 0.0)).x
	half_w_bottom = _ray_to_plane(Vector2(1.0, 1.0)).x


func half_w_at(z: float) -> float:
	return lerpf(half_w_bottom, half_w_top, clampf(inverse_lerp(bottom_z, top_z, z), 0.0, 1.0))


func mouse_world() -> Vector3:
	var size := get_viewport().get_visible_rect().size
	return _ray_to_plane(get_viewport().get_mouse_position() / size)


## Where a point below the play plane appears on it, seen from the camera.
## Ground targets are hit at this spot, so what you see is what you can shoot.
func to_plane(world: Vector3) -> Vector3:
	var o: Vector3 = cam_base.origin
	var p: Vector3 = o + (world - o) * plane_scale(world.y)
	p.y = 0.0
	return p


## How much smaller something at height y looks than the same thing at y = 0.
func plane_scale(y: float) -> float:
	var oy: float = cam_base.origin.y
	return oy / (oy - y)


func add_shake(amount: float) -> void:
	shake = minf(1.5, shake + amount)


# ---------------------------------------------------------------- spawning

func spawn_enemy(kind: String, pos: Vector3, opts: Dictionary = {}):
	var e := Enemy.new()
	add_child(e)
	e.setup(self, kind, pos, opts)
	targets.append(e)
	return e


## A target on the terrain. `anchor` is its node on a terrain chunk.
func spawn_ground(kind: String, anchor: Node3D, idx: int, grng: RandomNumberGenerator):
	var g := Ground.new()
	add_child(g)
	g.setup(self, kind, anchor, terrain, idx, grng)
	targets.append(g)
	return g


func _air_targets() -> int:
	var n := 0
	for e in targets:
		if is_instance_valid(e) and e.alive and not e.is_ground:
			n += 1
	return n


func despawn(e) -> void:
	e.alive = false
	e.queue_free()


func _spawn_event(ev: Dictionary) -> void:
	var kind: String = ev["kind"]
	if kind == "sweeper":
		var dir: float = float(ev.get("dir", 1.0))
		var z: float = lerpf(top_z, bottom_z, float(ev.get("zfrac", 0.2)))
		spawn_enemy(kind, Vector3(-dir * (half_w_top + 5.0), 0, z), ev)
	else:
		spawn_enemy(kind, Vector3(float(ev["x"]), 0, top_z - 3.0), ev)


func _spawn_boss() -> void:
	boss = Boss.new()
	add_child(boss)
	boss.setup(self, Run.sector_rng(), depth)
	targets.append(boss)
	hud.show_boss(boss.bar_label())
	_boss_t0 = time
	_boss_hits0 = Run.hits_taken


## Flying enemies that overlap push each other apart, so they slide around
## one another instead of flying through. The push is rate-limited to stay soft.
func _separate(delta: float) -> void:
	var fl: Array = []
	for e in targets:
		if is_instance_valid(e) and e.alive and not e.is_boss and not e.is_part and not e.is_ground:
			fl.append(e)
	var max_push: float = 7.0 * delta
	for i in fl.size():
		var a = fl[i]
		for j in range(i + 1, fl.size()):
			var b = fl[j]
			var d: Vector3 = b.position - a.position
			d.y = 0.0
			var min_d: float = (float(a.radius) + float(b.radius)) * 0.95
			var dist: float = d.length()
			if dist >= min_d:
				continue
			var dir: Vector3 = d / dist if dist > 0.01 else Vector3(1, 0, 0)
			var push: float = minf((min_d - dist) * 0.5, max_push)
			a.nudge(-dir * push)
			b.nudge(dir * push)


# ---------------------------------------------------------------- pickups

func _spawn_pickup(pos: Vector3, type: String, value: int) -> void:
	var node := Node3D.new()
	node.position = pos
	match type:
		"cog":
			var sp := Spinner.new()
			sp.speed = 6.0
			sp.axis = Vector3(0.4, 1.0, 0.0).normalized()
			node.add_child(sp)
			F.part(sp, F.torus(), M.glow("cog", Color(1.0, 0.78, 0.3), 1.2), Vector3.ZERO, Vector3.ZERO, Vector3(0.75, 0.9, 0.75))
			for i in 4:
				F.part(sp, F.box(), M.brass(), Vector3.ZERO, Vector3(0, i * 45.0, 0), Vector3(0.95, 0.12, 0.16))
		"repair":
			F.part(node, F.box(), M.glow("repair", Color(0.4, 1.0, 0.4), 3.0), Vector3.ZERO, Vector3.ZERO, Vector3(1.0, 0.3, 0.32))
			F.part(node, F.box(), M.glow("repair", Color(0.4, 1.0, 0.4), 3.0), Vector3.ZERO, Vector3.ZERO, Vector3(0.32, 0.3, 1.0))
		"bomb":
			F.part(node, F.sphere(), M.aether(), Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 0.8)
			F.part(node, F.torus(), M.brass(), Vector3.ZERO, Vector3.ZERO, Vector3(1.1, 0.8, 1.1))
	add_child(node)
	var a: float = rng.randf() * TAU
	pickups.append({"node": node, "type": type, "value": value, "vel": Vector3(cos(a), 0, sin(a)) * rng.randf_range(2.0, 7.0), "pull": 0.0})


func _drop_cogs(pos: Vector3, value: int) -> void:
	var total: int = maxi(1, int(round(value * 0.26 * Run.cog_mult)))
	var n: int = clampi(int(ceil(total / 6.0)), 1, 14)
	for i in n:
		var v: int = total / n + (1 if i < total % n else 0)
		if v > 0:
			_spawn_pickup(pos, "cog", v)


## A bomb drop, or the same worth in cogs when the rack is full.
func _drop_bomb(pos: Vector3) -> void:
	if Run.bombs < Run.max_bombs():
		_spawn_pickup(pos, "bomb", 0)
		return
	var n := 5
	for i in n:
		_spawn_pickup(pos, "cog", Run.BOMB_COGS / n)


func _tick_pickups(delta: float) -> void:
	var pp: Vector3 = player.position
	var i := pickups.size() - 1
	while i >= 0:
		var pk: Dictionary = pickups[i]
		var node: Node3D = pk["node"]
		var v: Vector3 = pk["vel"]
		v = v.lerp(Vector3(0, 0, 4.0), 1.0 - exp(-2.5 * delta))
		var to := pp - node.position
		to.y = 0.0
		var dist := to.length()
		var gone := false
		if player.alive and (magnet_all or dist < Run.magnet or float(pk["pull"]) > 0.0):
			pk["pull"] = float(pk["pull"]) + delta * 40.0
			v = to.normalized() * (10.0 + float(pk["pull"]))
			if dist < 1.3:
				gone = true
				match pk["type"]:
					"cog":
						Run.add_cogs(int(pk["value"]))
						Run.score += int(pk["value"])
						Sfx.play("pickup", -14.0, 0.15, 0.03)
					"repair":
						Run.hull = minf(Run.max_hull, Run.hull + 20.0)
						hud.banner("", "Hull repaired +20", 1.0)
						Sfx.play("buy", -6.0)
					"bomb":
						if Run.bombs < Run.max_bombs():
							Run.bombs += 1
							hud.banner("", "Aether bomb +1", 1.0)
						else:
							# Picked up with a full rack: paid out in cogs.
							Run.add_cogs(Run.BOMB_COGS)
							Run.score += Run.BOMB_COGS
							hud.banner("", "Bomb rack full: +%d cogs" % Run.BOMB_COGS, 1.0)
						Sfx.play("buy", -6.0)
		pk["vel"] = v
		node.position += v * delta
		if node.position.z > bottom_z + 4.0:
			gone = true
		if gone:
			node.queue_free()
			pickups.remove_at(i)
		i -= 1


# ---------------------------------------------------------------- events

func on_enemy_killed(e) -> void:
	Run.kills += 1
	Run.score += e.value * 10
	var pos: Vector3 = e.global_position
	pos.y = 0.0
	fx.explosion(pos, clampf(e.radius, 0.7, 2.2))
	Sfx.play("explode", -7.0, 0.2, 0.03)
	add_shake(0.14 * e.radius)
	_drop_cogs(pos, e.value)
	var roll := rng.randf()
	if roll < 0.03:
		_spawn_pickup(pos, "repair", 0)
	elif roll < 0.042:
		_drop_bomb(pos)
	e.queue_free()


func on_ground_killed(g) -> void:
	Run.kills += 1
	Run.score += g.value * 10
	var pos: Vector3 = g.position
	# The blast happens down on the ground, so make it bigger to read from above.
	var at: Vector3 = g.anchor.global_position + Vector3(0, 1.0, 0) if is_instance_valid(g.anchor) else pos
	fx.explosion(at, clampf(g.radius * 1.5, 1.2, 3.2))
	Sfx.play("explode", -7.0, 0.2, 0.03)
	add_shake(0.12 * g.radius)
	_drop_cogs(pos, g.value)
	if g.kind == "depot":
		var roll := rng.randf()
		if roll < 0.1:
			_drop_bomb(pos)
		elif roll < 0.2:
			_spawn_pickup(pos, "repair", 0)
	g.wreck()
	g.queue_free()


func on_boss_killed(b) -> void:
	if Run.autoplay:
		print("BOSS sector=%d name=\"%s\" seconds=%.0f hits=%d" % [depth + 1, b.boss_name, time - _boss_t0, Run.hits_taken - _boss_hits0])
	Run.kills += 1
	Run.score += b.value * 20
	var pos: Vector3 = b.global_position
	pos.y = 0.0
	_drop_cogs(pos, b.value)
	_spawn_pickup(pos, "repair", 0)
	add_shake(1.5)
	Sfx.play("boom", 0.0)
	bullets.clear_enemy_bullets()
	for e in targets:
		if is_instance_valid(e) and e.alive and not e.is_boss:
			e.take_damage(9999.0)
	boss = null
	hud.hide_boss()
	hud.banner("THE FLEET IS SCRAP" if depth + 1 >= Run.MAX_SECTORS else "SECTOR CLEARED", "Salvage bonus  +%d cogs" % _bonus(), 3.0)
	Run.add_cogs(_bonus())
	magnet_all = true
	Sfx.jingle("final_victory" if depth + 1 >= Run.MAX_SECTORS else "victory")
	player.leaving = true
	if depth + 1 >= Run.MAX_SECTORS:
		player.hold = player.FINAL_HOLD_TIME
		player.fireworks = true
	state = "cleared"
	state_t = 0.0


func _bonus() -> int:
	return 40 + 20 * depth


func on_player_killed() -> void:
	if Run.autoplay:
		print("DIED sector=%d during=%s" % [depth + 1, state])
	fx.explosion(player.position, 3.0)
	fx.shockwave(player.position, Color(1.0, 0.5, 0.2), 30.0)
	add_shake(1.5)
	Sfx.play("boom", 0.0)
	hud.banner("SHIP LOST", "", 3.0)
	Sfx.music("", 1.5)
	state = "dead"
	state_t = 0.0


# ---------------------------------------------------------------- main loop

func _process(delta: float) -> void:
	time += delta
	state_t += delta
	terrain.tick(delta)

	match state:
		"waves":
			var events: Array = level["events"]
			if Run.boss_only and time > 1.0:
				ev_i = events.size()  # --boss: skip the waves
			while ev_i < events.size() and float(events[ev_i]["t"]) <= time:
				_spawn_event(events[ev_i])
				ev_i += 1
			if ev_i >= events.size() and (_air_targets() == 0 or time > float(level["duration"]) + 14.0):
				state = "warning"
				state_t = 0.0
				hud.banner("WARNING", "Something enormous approaches", 2.4)
				Sfx.play("alarm", -4.0)
				Sfx.music("boss", 2.0, depth + 1)
		"warning":
			if state_t > 3.0:
				_spawn_boss()
				state = "boss"
		"boss":
			if boss != null:
				hud.set_boss(boss.bar())
		"cleared":
			if state_t > player.hold + 1.4:
				state = "done"
				sector_cleared.emit()
		"dead":
			if state_t > 2.8:
				state = "done"
				player_dead.emit()

	player.tick(delta)
	for e in targets.duplicate():
		if is_instance_valid(e) and e.alive and not e.is_boss:
			e.tick(delta)
	if boss != null and is_instance_valid(boss):
		boss.tick(delta)
	_separate(delta)
	bullets.tick(delta)
	_tick_pickups(delta)

	# Ramming.
	if player.alive:
		for e in targets:
			if is_instance_valid(e) and e.alive and not e.is_ground and e.ram > 0.0 and e.hit_test(player.position, player.radius):
				player.hit(e.ram)
				if not e.is_boss and not e.is_part:
					e.take_damage(9999.0)

	targets = targets.filter(func(x): return is_instance_valid(x) and x.alive)
	hud.refresh(player.shield)

	# Camera shake.
	shake = maxf(0.0, shake - delta * 2.2)
	var s := shake * shake * 0.5
	cam.transform = cam_base.translated(Vector3(rng.randf_range(-s, s), 0, rng.randf_range(-s, s)))
