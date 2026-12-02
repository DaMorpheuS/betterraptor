extends Node3D
## The boss that ends a sector. Each sector has its own boss type (TYPES): a
## fixed hull, way of moving and signature attack. The rest of its attack set,
## its turret layout, accent colour and the first half of its name come from
## the sector's seeded RNG, so the same boss fights differently every run.

const F = preload("res://scripts/ship_factory.gd")
const Bosses = preload("res://scripts/clockwork_bosses.gd")
const M = preload("res://scripts/mats.gd")
const Enemy = preload("res://scripts/enemy.gd")
const Spinner = preload("res://scripts/spinner.gd")
const Part = preload("res://scripts/boss_part.gd")
const Fx = preload("res://scripts/fx.gd")

const PREFIX := ["Brass", "Iron", "Copper", "Sooty", "Gilded", "Clockwork", "Aether", "Furnace", "Rusted", "Thunder", "Cinder", "Pewter"]
## One per sector, in order, each harder than the last. "sig" is the attack
## only this boss has; "skip" lists pool patterns too close to it to also draw
## at random. "pace" scales how fast it fires, "pairs" is the range of turret
## pairs it can carry and "extra" how many random patterns join the signature.
const TYPES := [
	{"noun": "Dreadnought", "hp": 650.0, "pace": 1.0, "pairs": [1, 1], "extra": 2,
		"hull": "airship", "move": "drift", "sig": "broadside", "skip": []},
	{"noun": "Gearwheel", "hp": 1050.0, "pace": 1.1, "pairs": [1, 2], "extra": 2,
		"hull": "gear", "move": "weave", "sig": "gears", "skip": ["spiral"]},
	{"noun": "Fortress", "hp": 1600.0, "pace": 1.25, "pairs": [2, 2], "extra": 2,
		"hull": "fortress", "move": "sweep", "sig": "carpet", "skip": ["rain", "minions"]},
	{"noun": "Mantis", "hp": 2200.0, "pace": 1.4, "pairs": [0, 0], "extra": 3,
		"hull": "mantis", "move": "dart", "sig": "claws", "skip": ["needles"]},
	{"noun": "Twin Coil", "hp": 3300.0, "pace": 1.55, "pairs": [3, 3], "extra": 3,
		"hull": "twin", "move": "loom", "sig": "wall", "skip": ["ring"]},
	{"noun": "Citadel", "hp": 2400.0, "pace": 1.6, "pairs": [0, 0], "extra": 3,
		"hull": "citadel", "move": "anchor", "sig": "storm", "skip": ["spiral", "minions"]},
]
## The Citadel is fought in stages; each must be finished to open the next.
const STAGES := ["", "Outer batteries", "Boilers", "Core"]
const PATTERNS := ["burst", "fan", "spiral", "ring", "rain", "minions", "needles"]
const ACCENTS := [Color(0.22, 0.48, 0.4), Color(0.5, 0.12, 0.1), Color(0.16, 0.22, 0.42), Color(0.2, 0.19, 0.19), Color(0.36, 0.15, 0.36)]

var game
var hp: float = 100.0
var max_hp: float = 100.0
var radius: float = 3.0
var value: int = 300
var ram: float = 35.0
var alive: bool = true
var is_boss: bool = true
var is_part: bool = false
var is_ground: bool = false
## True while the hull cannot be hurt: aiming weapons then pick something else.
var armoured: bool = false

var boss_name: String = ""
var circles: Array = []
var turrets: Array = []
var patterns: Array = []
var type: Dictionary = {}
var move_style: String = "drift"
var spiral_dir: float = 1.0
var volley: int = 0
var burst: int = 0
var gap: float = 0.0
var claws: Array = []
## Mantis: its six leg emitters, which fire seeking shots in turn.
var stings: Array = []
var sting_i: int = 0
var sting_cd: float = 2.0
var port_set: int = 0
## Citadel only: everything that is drawn hangs under this node, which is
## pushed away from the camera (see _place_visual), so the player's ship
## is drawn over the fortress when it flies across.
var sink: Node3D
const SINK := 1.22
var arc: Node3D
var stage: int = 0  # 0 = not a staged boss
var batteries: Array = []
var boilers: Array = []
var shutters: Node3D
var bubble: MeshInstance3D
var vent_cd: float = 2.0
var home_z: float = 0.0
var half_span: float = 5.0
var state: int = 0  # 0 entering, 1 fighting, 2 dying
var t: float = 0.0
var pat_i: int = 0
var pat_t: float = 0.0
var rest: float = 1.0
var cd: float = 0.0
var spiral_a: float = 0.0
var enraged: bool = false
var queue: Array = []
var target_x: float = 0.0
var move_t: float = 0.0
var move_phase: float = 0.0
var die_t: float = 0.0
var boom_cd: float = 0.0
var depth: int = 0
var model
var core_mat: StandardMaterial3D
var _meshes: Array = []
var _flash: float = 0.0


func setup(g, rng: RandomNumberGenerator, d: int) -> void:
	game = g
	depth = d
	type = TYPES[clampi(d, 0, TYPES.size() - 1)]
	boss_name = "The %s %s" % [PREFIX[rng.randi_range(0, PREFIX.size() - 1)], type["noun"]]
	max_hp = float(type["hp"]) * Run.hp_mult()
	hp = max_hp
	value = 150 + 60 * d
	move_style = type["move"]

	# The signature attack opens the cycle; the rest is drawn at random.
	patterns.append(type["sig"])
	var pool: Array = []
	for pat in PATTERNS:
		if not type["skip"].has(pat):
			pool.append(pat)
	for i in int(type["extra"]):
		var j := rng.randi_range(0, pool.size() - 1)
		patterns.append(pool[j])
		pool.remove_at(j)

	var accent_i := rng.randi_range(0, ACCENTS.size() - 1)
	var pairs: int = rng.randi_range(type["pairs"][0], type["pairs"][1])
	var points := _build(type["hull"], accent_i)
	# Which mounts carry turrets differs per run.
	for i in range(points.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Vector3 = points[i]
		points[i] = points[j]
		points[j] = tmp
	pairs = mini(pairs, points.size())
	var used: Array = []
	for i in pairs:
		used.append(_from_model(points[i]))
	model.add_platforms(used)
	for i in pairs:
		var pt: Vector3 = points[i]
		for s: float in [-1.0, 1.0]:
			var tur := Enemy.new()
			add_child(tur)
			tur.setup(game, "turret", Vector3(pt.x * s, pt.y, pt.z))
			tur.is_part = true
			tur.max_hp = (45.0 + 30.0 * d) * Run.hp_mult()
			tur.hp = tur.max_hp
			turrets.append(tur)
			game.targets.append(tur)

	_meshes = F.collect_meshes(model)
	if type["hull"] == "citadel":
		_build_parts(rng)
	# The Citadel hangs lower, so all of it is on screen.
	home_z = game.top_z + (8.6 if type["hull"] == "citadel" else 6.5)
	position = Vector3(0, 0, game.top_z - 12.0)


## The Citadel's destroyable areas. Batteries are open from the start.
func _build_parts(rng: RandomNumberGenerator) -> void:
	stage = 1
	armoured = true
	for mat_at: Vector3 in Bosses.BATTERY_AT:
		var at := _from_model(mat_at)
		var b := Part.new()
		add_child(b)
		b.setup(game, self, "battery", at, 140.0, rng.randf_range(0.6, 2.6))
		b.sink_into(sink)
		b.armoured = false
		batteries.append(b)
		game.targets.append(b)
	for mbo_at: Vector3 in Bosses.BOILER_AT:
		var at := _from_model(mbo_at)
		var bo := Part.new()
		add_child(bo)
		bo.setup(game, self, "boiler", at, 200.0, 0.0)
		bo.sink_into(sink)
		boilers.append(bo)
		game.targets.append(bo)


func _live(list: Array) -> Array:
	var out: Array = []
	for p in list:
		if is_instance_valid(p) and p.alive:
			out.append(p)
	return out


func on_part_destroyed(_part) -> void:
	if stage == 1 and _live(batteries).is_empty():
		_next_stage()
	elif stage == 2 and _live(boilers).is_empty():
		_next_stage()


func _next_stage() -> void:
	stage += 1
	game.bullets.clear_enemy_bullets()
	queue.clear()
	rest = 2.4
	game.fx.explosion(_at(Vector3.ZERO), 3.5)
	game.add_shake(1.0)
	Sfx.play("boom")
	if stage == 2:
		# The armour over the core blows off; the boilers raise a shield instead.
		model.remove_child(shutters)
		shutters.queue_free()
		_meshes = F.collect_meshes(model)
		bubble.visible = true
		for bo in boilers:
			bo.armoured = false
			Fx.steam_trail(bo.holder, Vector3(0, 2.5, 0), 10, 0.5)
		game.hud.banner("", "The armour is gone. Break the boilers!", 2.2)
	else:
		bubble.visible = false
		game.fx.shockwave(_at(Vector3.ZERO), Color(1.0, 0.2, 0.9), 16.0)
		game.hud.banner("", "The core is exposed!", 2.2)
	armoured = stage < 3
	game.hud.show_boss(bar_label())


func bar_label() -> String:
	if stage == 0:
		return boss_name
	return "%s  -  %s (%d of 3)" % [boss_name, STAGES[stage], stage]


## How full the boss bar is: the open areas of the current stage, or the hull.
func bar() -> float:
	var list: Array = batteries if stage == 1 else boilers
	if stage == 0 or stage == 3:
		return hp / max_hp
	var have: float = 0.0
	var full: float = 0.0
	for p in list:
		full += p.max_hp
		if is_instance_valid(p):
			have += p.hp
	return have / maxf(1.0, full)


func _build(hull: String, accent_i: int) -> Array:
	# The clockwork hull faces -Z; bosses face the player, so it is turned.
	model = Bosses.new(hull, ACCENTS[accent_i])
	model.rotation.y = PI
	add_child(model)
	core_mat = model.core_mat
	shutters = model.shutters
	var points: Array = []
	for pt: Vector3 in Bosses.MOUNTS[hull]:
		points.append(_from_model(pt))
	match hull:
		"airship":
			circles = [[Vector3.ZERO, 2.5], [Vector3(-3.3, 0, 0), 2.0], [Vector3(3.3, 0, 0), 2.0]]
			half_span = 5.6
		"fortress":
			circles = [[Vector3.ZERO, 3.1], [Vector3(-4.7, 0, -0.6), 2.2], [Vector3(4.7, 0, -0.6), 2.2]]
			half_span = 7.2
		"mantis":
			claws = [Vector3(-3.4, 0, 5.3), Vector3(3.4, 0, 5.3)]
			for at: Vector3 in model.sting_at:
				stings.append(_from_model(at))
			circles = [[Vector3.ZERO, 2.3], [Vector3(0, 0, -3.0), 2.1], [Vector3(-3.7, 0, 2.6), 1.2], [Vector3(3.7, 0, 2.6), 1.2]]
			half_span = 5.0
		"twin":
			circles = [[Vector3(-3.7, 0, 0), 2.1], [Vector3(3.7, 0, 0), 2.1], [Vector3(-3.7, 0, 2.3), 1.3], [Vector3(3.7, 0, 2.3), 1.3],
				[Vector3(-3.7, 0, -2.3), 1.3], [Vector3(3.7, 0, -2.3), 1.3], [Vector3.ZERO, 1.5]]
			half_span = 6.0
		"citadel":
			var shield := StandardMaterial3D.new()
			M.keep("citadel_shield", shield)
			shield.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			shield.albedo_color = Color(1.0, 0.25, 0.85, 0.3)
			shield.emission_enabled = true
			shield.emission = Color(1.0, 0.15, 0.8)
			shield.emission_energy_multiplier = 1.4
			shield.cull_mode = BaseMaterial3D.CULL_DISABLED
			sink = Node3D.new()
			sink.top_level = true
			add_child(sink)
			remove_child(model)
			sink.add_child(model)
			bubble = F.part(sink, F.sphere(), shield, Vector3(0, 1.7, 0), Vector3.ZERO, Vector3(5.6, 3.8, 5.6))
			bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bubble.visible = false
			# Only the keep stops shots. The deck must not: its batteries and
			# boilers stand on it and have to be reachable.
			circles = [[Vector3.ZERO, 3.0]]
			half_span = 9.5
			# The player must fly over the fortress to reach the rear
			# batteries, so nothing on it rams, not even the keep.
			ram = 0.0
		_:  # "gear"
			circles = [[Vector3.ZERO, 4.8]]
			half_span = 5.2
	return points


## A point on the clockwork hull, in this boss's own space.
## Scales the Citadel's visuals away from the camera. Seen from the camera
## that changes nothing: every point stays on its own line of sight, so
## the fortress keeps its place and size on screen and still lines up with
## its hit areas on the play plane. But it is now further away than the
## player's ship, so the ship is drawn in front of it.
func place_visual() -> void:
	if sink == null:
		return
	var eye: Vector3 = game.cam_base.origin
	sink.global_position = eye + (global_position - eye) * SINK
	sink.scale = Vector3.ONE * SINK


func _from_model(v: Vector3) -> Vector3:
	return Vector3(-v.x, v.y, -v.z)


func hit_test(p: Vector3, r: float) -> bool:
	var g := global_position
	for c in circles:
		var off: Vector3 = c[0]
		var rr: float = float(c[1]) + r
		var dx := p.x - g.x - off.x
		var dz := p.z - g.z - off.z
		if dx * dx + dz * dz < rr * rr:
			return true
	return false


func take_damage(d: float) -> void:
	if not alive or state != 1 or armoured:
		return
	hp -= d
	_flash = 0.05
	for m in _meshes:
		m.material_overlay = M.flash()
	if not enraged and stage == 0 and hp < max_hp * 0.5:
		enraged = true
		game.hud.banner("", "%s is ENRAGED" % boss_name, 2.0)
		game.fx.explosion(_at(Vector3.ZERO), 2.5)
		game.add_shake(0.8)
		Sfx.play("boom")
	if hp <= 0.0:
		hp = 0.0
		alive = false
		state = 2
		die_t = 0.0
		for tur in turrets:
			if is_instance_valid(tur) and tur.alive:
				tur.alive = false


func _at(off: Vector3) -> Vector3:
	var g := global_position
	return Vector3(g.x + off.x, 0.0, g.z + off.z)


func _intensity() -> float:
	var by_stage: float = [1.0, 0.7, 0.9, 1.25][stage]
	return float(type["pace"]) * (1.4 if enraged else 1.0) * by_stage


func _aim_from(pos: Vector3) -> Vector3:
	var d: Vector3 = game.player.position - pos
	d.y = 0.0
	if d.length() < 0.01:
		return Vector3(0, 0, 1)
	return d.normalized()


func _live_turrets() -> Array:
	var out: Array = []
	for tur in turrets:
		if is_instance_valid(tur) and tur.alive:
			out.append(tur)
	return out


func tick(delta: float) -> void:
	t += delta
	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			for m in _meshes:
				m.material_overlay = null
	model.pulse = 9.0 if enraged else 4.0

	place_visual()
	match state:
		0:
			position.z = move_toward(position.z, home_z, 5.0 * delta)
			if is_equal_approx(position.z, home_z):
				state = 1
				t = 0.0
				if stage > 0:
					game.hud.banner("", "Fly over the fortress to reach every gun", 3.0)
		1:
			_move(delta)
			_attack(delta)
		2:
			_dying(delta)


func _move(delta: float) -> void:
	var amp: float = maxf(2.0, game.half_w_top - half_span - 1.0)
	var k: float = 1.3 if enraged else 1.0
	# Accumulated, so enraging changes the pace without jumping along the path.
	move_phase += delta * k
	match move_style:
		"drift":  # slow and steady, side to side
			position.x = sin(move_phase * 0.5) * amp
		"weave":  # figure of eight, in and out
			position.x = sin(move_phase * 0.6) * amp
			position.z = home_z + sin(move_phase * 1.2) * 2.0
		"loom":  # slow and close, drifting forward and back
			position.x = sin(move_phase * 0.36) * amp * 0.7
			position.z = home_z + 1.0 + sin(move_phase * 0.5) * 1.6
		"anchor":  # too big to manoeuvre: holds the top of the field and sways
			position.x = sin(move_phase * 0.3) * minf(amp, 2.5)
		"sweep":  # long fast passes with a pause at each end
			position.x = clampf(sin(move_phase * 0.8) * 1.35, -1.0, 1.0) * amp
		_:  # "dart": jumps to a new spot every few seconds
			move_t -= delta
			if move_t <= 0.0:
				move_t = 2.6 / k
				target_x = game.rng.randf_range(-amp, amp)
			position.x = lerpf(position.x, target_x, 1.0 - exp(-2.2 * delta))


func _attack(delta: float) -> void:
	# Delayed shots (bursts).
	var qi := queue.size() - 1
	while qi >= 0:
		var q: Dictionary = queue[qi]
		q["t"] = float(q["t"]) - delta
		if float(q["t"]) <= 0.0:
			var src = q["src"]
			if src == null or (is_instance_valid(src) and src.alive):
				var pos: Vector3 = _at(Vector3(0, 0, 2.0)) if src == null else src.global_position
				if src != null:
					src.model.fired()
				pos.y = 0.0
				game.bullets.enemy_shot("orb", pos, _aim_from(pos) * 10.0 * game.bullet_speed_mult, 10.0)
			queue.remove_at(qi)
		qi -= 1

	if not game.player.alive:
		return
	if rest > 0.0:
		model.wheel_speed = 0.5
		model.charge = move_toward(model.charge, 0.0, delta * 2.0)
		rest -= delta
		if rest <= 0.0:
			pat_t = 0.0
			cd = 0.0
			if patterns[pat_i] in ["minions", "carpet"]:
				_spawn_minions()
			if patterns[pat_i] == "gears":
				spiral_dir = -spiral_dir
				port_set = 1 - port_set
		return

	var I := _intensity()
	var bs: float = game.bullet_speed_mult
	if stage == 2:
		# The boilers vent rings of shot while they hold the shield up.
		vent_cd -= delta
		if vent_cd <= 0.0:
			vent_cd = 2.6
			var voff: float = game.rng.randf() * TAU
			for bo in _live(boilers):
				var bg: Vector3 = bo.global_position
				for i in 4:
					var va: float = voff + TAU * i / 4.0
					game.bullets.enemy_shot("orb", Vector3(bg.x, 0, bg.z), Vector3(cos(va), 0, sin(va)) * 6.0 * bs, 10.0)
	var pat: String = patterns[pat_i]
	pat_t += delta
	cd -= delta
	# What the hull shows for the attack that is running.
	match pat:
		"gears":
			model.wheel_speed = 2.1 * I * spiral_dir
		"carpet":
			model.charge = move_toward(model.charge, 1.0, delta * 3.0)
		"wall":
			model.charge = clampf(1.0 - cd * I / 2.3, 0.0, 1.0)
	if not stings.is_empty():
		# The Mantis has no turrets: its legs fire seeking shots in turn.
		sting_cd -= delta
		if sting_cd <= 0.0:
			sting_cd = 1.5 / I
			# Left and right legs alternate, working from front to back.
			var leg: int = [0, 3, 1, 4, 2, 5][sting_i % 6]
			sting_i += 1
			model.fired_leg(leg)
			var leg_pos := _at(stings[leg])
			var out: Vector3 = Vector3(signf(stings[leg].x), 0, 0.6).normalized()
			game.bullets.enemy_seeker(leg_pos, out * 6.5 * bs, 10.0, 1.6, 2.0)
	match pat:
		"broadside":  # Dreadnought: a full row of shots with the gaps shifting
			if cd <= 0.0:
				cd = 1.5 / I
				volley += 1
				model.fired()
				var nb: int = 6 + (depth >> 1)
				var step: float = half_span * 2.0 / nb
				var shift: float = step * 0.5 * (volley % 2)
				for i in nb:
					var bx: float = -half_span + shift + step * i
					game.bullets.enemy_shot("orb", _at(Vector3(bx, 0, 1.6)), Vector3(0, 0, 8.0 * bs), 10.0)
				for tur in _live_turrets():
					queue.append({"t": 0.45, "src": tur})
		"gears":  # Gearwheel: three spiral arms that reverse every time
			if cd <= 0.0:
				cd = 0.14 / I
				# Every other rim port fires straight outwards as the wheel turns.
				for arm in 3:
					var port: int = arm * 2 + port_set
					var now: Array = model.port_now(port)
					var gd := _from_model(now[1])
					model.fired_port(port)
					game.bullets.enemy_shot("orb", _at(_from_model(now[0])), gd * 7.0 * bs, 10.0)
		"carpet":  # Fortress: bombs from alternating wings, with escorts
			if cd <= 0.0:
				cd = 0.4 / I
				volley += 1
				var side: float = 1.0 if volley % 2 == 0 else -1.0
				var cx: float = side * game.rng.randf_range(0.25, 1.0) * half_span
				game.bullets.enemy_shot("orb_big", _at(Vector3(cx, 0, 1.5)), Vector3(0, 0, game.rng.randf_range(7.0, 9.5) * bs), 14.0)
		"claws":  # Mantis: a quick string of needles from one claw, then the other
			if cd <= 0.0:
				if burst == 0:
					burst = 4 + (depth >> 1)
					volley += 1
				burst -= 1
				cd = 0.085 if burst > 0 else 0.7 / I
				model.fired()
				var cpos := _at(claws[volley % 2])
				var cdir := _aim_from(cpos).rotated(Vector3.UP, (burst % 3 - 1) * 0.07)
				game.bullets.enemy_shot("needle", cpos, cdir * 15.0 * bs, 12.0)
		"wall":  # Twin Coil: a wall across the whole field with one gap to fly through
			if cd <= 0.0:
				cd = 2.3 / I
				gap = clampf(gap + game.rng.randf_range(-0.45, 0.45), -0.8, 0.8)
				var z0: float = position.z + 2.0
				var hw0: float = game.half_w_at(z0)
				var hw1: float = game.half_w_at(game.bottom_z)
				var vz: float = 6.0 * bs
				var fly: float = (game.bottom_z - z0) / vz
				var nw: int = int(hw1 * 2.0 / 1.35)
				for i in nw + 1:
					var f: float = -1.0 + 2.0 * i / nw
					if absf(f - gap) < 0.15:
						continue
					# Fans out with the widening field, so it still spans it lower down.
					game.bullets.enemy_shot("orb", Vector3(f * hw0, 0, z0), Vector3(f * (hw1 - hw0) / fly, 0, vz), 10.0)
		"storm":  # Citadel: a slow double spiral with aimed heavy fans on top
			if cd <= 0.0:
				cd = 0.17 / I
				volley += 1
				spiral_a += 0.29
				var spos := _at(Vector3.ZERO)
				for arm in 2:
					var sa: float = spiral_a + arm * PI
					var sd := Vector3(cos(sa), 0, sin(sa))
					game.bullets.enemy_shot("orb", spos + sd * 2.6, sd * 6.5 * bs, 10.0)
				if volley % 8 == 0:
					var fpos := _at(Vector3(0, 0, 3.2))
					var fdir := _aim_from(fpos)
					for i in range(-1, 2):
						game.bullets.enemy_shot("orb_big", fpos, fdir.rotated(Vector3.UP, i * 0.22) * 8.5 * bs, 14.0)
		"burst":
			if cd <= 0.0:
				cd = 1.5 / I
				var live := _live_turrets()
				if live.is_empty():
					for i in 3:
						queue.append({"t": i * 0.13, "src": null})
				for tur in live:
					for i in 3:
						queue.append({"t": i * 0.13, "src": tur})
		"fan":
			if cd <= 0.0:
				cd = 1.05 / I
				var n: int = 5 + (depth >> 1)
				var pos := _at(Vector3(0, 0, 2.2))
				var off: float = game.rng.randf_range(-0.12, 0.12)
				for i in n:
					var a: float = PI * 0.5 + off + (i - (n - 1) * 0.5) * (1.3 / n)
					game.bullets.enemy_shot("orb_big", pos, Vector3(cos(a), 0, sin(a)) * 8.5 * bs, 14.0)
		"spiral":
			if cd <= 0.0:
				cd = 0.1 / I
				spiral_a += 0.33
				var pos2 := _at(Vector3.ZERO)
				for arm in 2:
					var a3: float = spiral_a + arm * PI
					game.bullets.enemy_shot("orb", pos2 + Vector3(cos(a3), 0, sin(a3)) * 2.0, Vector3(cos(a3), 0, sin(a3)) * 7.5 * bs, 10.0)
		"ring":
			if cd <= 0.0:
				cd = 1.45 / I
				var n2: int = 14 + 2 * depth
				var off2: float = game.rng.randf() * TAU
				var pos3 := _at(Vector3.ZERO)
				for i in n2:
					var a4: float = off2 + TAU * i / n2
					game.bullets.enemy_shot("orb", pos3 + Vector3(cos(a4), 0, sin(a4)) * 2.0, Vector3(cos(a4), 0, sin(a4)) * 7.0 * bs, 10.0)
		"rain":
			if cd <= 0.0:
				cd = 0.2 / I
				var x: float = game.rng.randf_range(-half_span, half_span)
				game.bullets.enemy_shot("orb", _at(Vector3(x, 0, 1.5)), Vector3(game.rng.randf_range(-1.5, 1.5), 0, game.rng.randf_range(8.0, 11.5) * bs), 10.0)
		"minions":
			if cd <= 0.0:
				cd = 1.3 / I
				var pos4 := _at(Vector3(0, 0, 2.2))
				game.bullets.enemy_shot("orb_big", pos4, _aim_from(pos4) * 9.0 * bs, 14.0)
		"needles":
			if cd <= 0.0:
				cd = 0.34 / I
				var live2 := _live_turrets()
				var pos5 := _at(Vector3(game.rng.randf_range(-half_span, half_span) * 0.6, 0, 1.5))
				if not live2.is_empty():
					pos5 = live2[game.rng.randi_range(0, live2.size() - 1)].global_position
					pos5.y = 0.0
				game.bullets.enemy_shot("needle", pos5, _aim_from(pos5) * 16.0 * bs, 12.0)

	if pat_t > 4.6:
		pat_i = (pat_i + 1) % patterns.size()
		rest = 1.1 / I


func _spawn_minions() -> void:
	var n: int = 3 + (depth >> 1)
	for i in n:
		var kind: String = "kamikaze" if depth >= 1 and i % 2 == 1 else "drone"
		var x: float = position.x + (i - (n - 1) * 0.5) * 2.6
		game.spawn_enemy(kind, Vector3(x, 0, position.z + 2.0), {"phase": i * 0.7})


func _dying(delta: float) -> void:
	die_t += delta
	boom_cd -= delta
	position.z += 0.8 * delta
	model.rotation.z += 0.12 * delta
	if boom_cd <= 0.0:
		boom_cd = 0.14
		var off := Vector3(game.rng.randf_range(-half_span, half_span), 0, game.rng.randf_range(-2.5, 2.5))
		game.fx.explosion(_at(off), game.rng.randf_range(0.8, 1.8))
		game.add_shake(0.25)
		Sfx.play("explode", -8.0)
	if die_t > 2.4:
		for i in 5:
			var off2 := Vector3(game.rng.randf_range(-half_span, half_span) * 0.7, 0, game.rng.randf_range(-2.0, 2.0))
			game.fx.explosion(_at(off2), 3.0)
		game.on_boss_killed(self)
		queue_free()
