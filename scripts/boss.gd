extends Node3D
## The boss that ends a sector. Each sector has its own boss type (TYPES): a
## fixed hull, way of moving and signature attack. The rest of its attack set,
## its turret layout, accent colour and the first half of its name come from
## the sector's seeded RNG, so the same boss fights differently every run.

const F = preload("res://scripts/ship_factory.gd")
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
	{"noun": "Mantis", "hp": 2200.0, "pace": 1.4, "pairs": [2, 3], "extra": 3,
		"hull": "mantis", "move": "dart", "sig": "claws", "skip": ["needles"]},
	{"noun": "Twin Coil", "hp": 3300.0, "pace": 1.55, "pairs": [3, 3], "extra": 3,
		"hull": "twin", "move": "loom", "sig": "wall", "skip": ["ring"]},
	{"noun": "Citadel", "hp": 2400.0, "pace": 1.6, "pairs": [0, 0], "extra": 3,
		"hull": "citadel", "move": "anchor", "sig": "storm", "skip": ["spiral", "minions"]},
]
## The Citadel is fought in stages; each must be finished to open the next.
const STAGES := ["", "Outer batteries", "Boilers", "Core"]
const BATTERY_AT := [Vector3(-8.2, 0.55, 1.3), Vector3(8.2, 0.55, 1.3), Vector3(-4.4, 0.55, 2.4), Vector3(4.4, 0.55, 2.4)]
const BOILER_AT := [Vector3(-5.9, 0.55, -1.3), Vector3(5.9, 0.55, -1.3)]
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
var model: Node3D
var core_mat: StandardMaterial3D
var _meshes: Array = []
var _flash: float = 0.0


func setup(g, rng: RandomNumberGenerator, d: int) -> void:
	game = g
	depth = d
	type = TYPES[clampi(d, 0, TYPES.size() - 1)]
	boss_name = "The %s %s" % [PREFIX[rng.randi_range(0, PREFIX.size() - 1)], type["noun"]]
	max_hp = type["hp"]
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
	for i in pairs:
		var pt: Vector3 = points[i]
		for s: float in [-1.0, 1.0]:
			var tur := Enemy.new()
			add_child(tur)
			tur.setup(game, "turret", Vector3(pt.x * s, pt.y, pt.z))
			tur.is_part = true
			tur.max_hp = 45.0 + 30.0 * d
			tur.hp = tur.max_hp
			turrets.append(tur)
			game.targets.append(tur)

	_meshes = F.collect_meshes(model)
	if type["hull"] == "citadel":
		_build_parts(rng)
	home_z = game.top_z + 6.5
	position = Vector3(0, 0, game.top_z - 12.0)


## The Citadel's destroyable areas. Batteries are open from the start.
func _build_parts(rng: RandomNumberGenerator) -> void:
	stage = 1
	armoured = true
	for at: Vector3 in BATTERY_AT:
		var b := Part.new()
		add_child(b)
		b.setup(game, self, "battery", at, 260.0, rng.randf_range(0.6, 2.6))
		b.armoured = false
		batteries.append(b)
		game.targets.append(b)
	for at: Vector3 in BOILER_AT:
		var bo := Part.new()
		add_child(bo)
		bo.setup(game, self, "boiler", at, 480.0, 0.0)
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
			Fx.steam_trail(bo, Vector3(0, 2.5, 0), 10, 0.5)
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
	model = Node3D.new()
	add_child(model)
	var accent := M.metal("boss_accent_%d" % accent_i, ACCENTS[accent_i], 0.45, 0.55)
	var iron := M.iron()
	var brass := M.brass()
	var copper := M.copper()
	var steel := M.steel()
	var furnace := M.furnace()

	core_mat = StandardMaterial3D.new()
	core_mat.albedo_color = Color(1.0, 0.4, 0.1)
	core_mat.emission_enabled = true
	core_mat.emission = Color(1.0, 0.4, 0.1)
	core_mat.emission_energy_multiplier = 4.0

	var points: Array = []
	match hull:
		"airship":  # Dreadnought, broadside on.
			F.part(model, F.capsule(), accent, Vector3.ZERO, Vector3(0, 0, 90), Vector3(3.0, 5.5, 4.2))
			for x: float in [-3.4, -1.7, 0.0, 1.7, 3.4]:
				F.part(model, F.cyl(), iron, Vector3(x, 0, 0), Vector3(0, 0, 90), Vector3(3.1, 0.16, 4.3))
			F.part(model, F.box(), brass, Vector3(0, 1.5, 0), Vector3.ZERO, Vector3(6.5, 0.3, 2.4))
			F.part(model, F.box(), iron, Vector3(0, 1.9, -0.5), Vector3.ZERO, Vector3(1.8, 0.6, 1.1))
			F.part(model, F.sphere(), core_mat, Vector3(0, 1.8, 0.75), Vector3.ZERO, Vector3(1.3, 0.9, 1.3))
			for s: float in [-1.0, 1.0]:
				F.part(model, F.cyl(), iron, Vector3(s * 2.3, 2.1, -0.5), Vector3.ZERO, Vector3(0.55, 1.1, 0.55))
				F.part(model, F.cyl(), furnace, Vector3(s * 2.3, 2.67, -0.5), Vector3.ZERO, Vector3(0.4, 0.06, 0.4))
				F.part(model, F.box(), copper, Vector3(s * 5.7, 0, -0.6), Vector3.ZERO, Vector3(0.2, 2.6, 2.4))
				F.part(model, F.box(), copper, Vector3(s * 5.7, 0, -0.6), Vector3.ZERO, Vector3(0.2, 0.2, 4.4))
				F.rotor(model, Vector3(s * 4.3, 1.4, 1.6), 1.0, steel, 18.0)
				F.cylz(model, copper, Vector3(s * 1.2, 1.2, 1.9), 0.14, 1.6)
			circles = [[Vector3.ZERO, 2.5], [Vector3(-3.3, 0, 0), 2.0], [Vector3(3.3, 0, 0), 2.0]]
			points = [Vector3(2.4, 1.75, 0.9), Vector3(4.3, 1.2, -0.7), Vector3(1.2, 1.75, -1.0)]
			half_span = 5.6
		"fortress":  # Flying fortress.
			F.part(model, F.box(), iron, Vector3.ZERO, Vector3.ZERO, Vector3(4.4, 1.4, 6.2))
			F.conez(model, accent, Vector3(0, 0, 4.1), 2.0, 2.0, 1.0)
			F.part(model, F.sphere(), M.glass(), Vector3(0, 0.8, 0.2), Vector3.ZERO, Vector3(1.7, 1.0, 2.4))
			F.part(model, F.sphere(), core_mat, Vector3(0, 0.75, 2.5), Vector3.ZERO, Vector3(1.3, 0.9, 1.3))
			for s: float in [-1.0, 1.0]:
				F.part(model, F.box(), accent, Vector3(s * 4.6, 0, -0.5), Vector3(0, s * 16.0, 0), Vector3(5.6, 0.5, 3.4))
				F.part(model, F.cyl(), copper, Vector3(s * 4.6, 0.32, 0.9), Vector3(0, s * 16.0, 90), Vector3(0.3, 5.4, 0.3))
				F.cylz(model, iron, Vector3(s * 3.4, 0.3, -2.6), 0.75, 2.4)
				F.cylz(model, furnace, Vector3(s * 3.4, 0.3, -3.84), 0.55, 0.08)
				F.cylz(model, brass, Vector3(s * 3.4, 0.3, -1.4), 0.82, 0.2)
				F.part(model, F.box(), brass, Vector3(s * 7.1, 0.1, -1.6), Vector3.ZERO, Vector3(0.3, 1.2, 2.0))
			circles = [[Vector3.ZERO, 3.1], [Vector3(-4.7, 0, -0.6), 2.2], [Vector3(4.7, 0, -0.6), 2.2]]
			points = [Vector3(2.6, 0.5, 1.6), Vector3(5.2, 0.4, 0.3), Vector3(1.3, 0.9, -1.6)]
			half_span = 7.2
		"mantis":  # Clockwork crab: plated abdomen, two long claw arms.
			F.part(model, F.sphere(), iron, Vector3.ZERO, Vector3.ZERO, Vector3(4.2, 1.6, 3.6))
			F.part(model, F.sphere(), accent, Vector3(0, 0.1, -3.0), Vector3.ZERO, Vector3(3.6, 1.5, 4.6))
			for i in 3:
				F.part(model, F.box(), brass, Vector3(0, 0.82 - 0.06 * i, -1.9 - 1.15 * i), Vector3.ZERO, Vector3(3.0 - 0.5 * i, 0.14, 0.3))
			F.part(model, F.sphere(), iron, Vector3(0, 0.2, 2.1), Vector3.ZERO, Vector3(1.9, 1.1, 1.7))
			F.part(model, F.sphere(), core_mat, Vector3(0, 0.9, 0), Vector3.ZERO, Vector3(1.3, 0.9, 1.3))
			var tip := M.glow("boss_claw", Color(1.0, 0.15, 0.9), 4.0)
			for s: float in [-1.0, 1.0]:
				F.part(model, F.sphere(), core_mat, Vector3(s * 0.55, 0.5, 2.7), Vector3.ZERO, Vector3(0.5, 0.5, 0.5))
				F.part(model, F.box(), copper, Vector3(s * 3.1, 0.2, 1.0), Vector3(0, -s * 9.0, 0), Vector3(2.9, 0.45, 0.6))
				F.part(model, F.sphere(), brass, Vector3(s * 4.4, 0.2, 1.2), Vector3.ZERO, Vector3(0.95, 0.95, 0.95))
				F.part(model, F.box(), copper, Vector3(s * 3.9, 0.2, 2.7), Vector3(0, -s * 18.4, 0), Vector3(0.5, 0.45, 3.2))
				F.part(model, F.sphere(), tip, Vector3(s * 3.4, 0.2, 4.3), Vector3.ZERO, Vector3(0.55, 0.55, 0.55))
				F.conez(model, steel, Vector3(s * 3.4 - 0.38, 0.2, 4.9), 0.26, 1.5, 1.0)
				F.conez(model, steel, Vector3(s * 3.4 + 0.38, 0.2, 4.9), 0.26, 1.5, 1.0)
				for i in 3:
					F.part(model, F.box(), iron, Vector3(s * 2.9, -0.1, -0.7 - 1.1 * i), Vector3(0, s * (14.0 + 12.0 * i), 0), Vector3(3.2, 0.2, 0.26))
			claws = [Vector3(-3.4, 0, 5.2), Vector3(3.4, 0, 5.2)]
			circles = [[Vector3.ZERO, 2.3], [Vector3(0, 0, -3.0), 2.1], [Vector3(-3.7, 0, 2.6), 1.2], [Vector3(3.7, 0, 2.6), 1.2]]
			points = [Vector3(1.5, 0.75, -0.9), Vector3(1.2, 0.8, -3.2), Vector3(2.0, 0.6, 0.6)]
			half_span = 5.0
		"twin":  # Two hulls with coil towers, joined by a bridge and a live arc.
			var arc_mat := M.glow("boss_arc", Color(1.0, 0.15, 0.9), 5.0)
			F.part(model, F.box(), iron, Vector3(0, 0.2, 0), Vector3.ZERO, Vector3(5.6, 0.5, 1.5))
			F.part(model, F.box(), brass, Vector3(0, 0.3, 1.2), Vector3(0, 10, 0), Vector3(5.4, 0.2, 0.2))
			F.part(model, F.box(), brass, Vector3(0, 0.3, -1.2), Vector3(0, -10, 0), Vector3(5.4, 0.2, 0.2))
			F.part(model, F.sphere(), core_mat, Vector3(0, 0.8, 0), Vector3.ZERO, Vector3(1.4, 0.9, 1.4))
			for s: float in [-1.0, 1.0]:
				var hx: float = s * 3.7
				F.part(model, F.capsule(), accent, Vector3(hx, 0, 0), Vector3(90, 0, 0), Vector3(2.6, 3.4, 2.0))
				for z: float in [-1.7, 0.0, 1.7]:
					F.part(model, F.cyl(), iron, Vector3(hx, 0, z), Vector3(90, 0, 0), Vector3(2.7, 0.18, 2.1))
				F.cylz(model, iron, Vector3(hx, 0, -3.5), 0.8, 1.2)
				F.cylz(model, furnace, Vector3(hx, 0, -4.14), 0.6, 0.08)
				F.part(model, F.box(), copper, Vector3(s * 5.15, 0, -1.6), Vector3.ZERO, Vector3(0.2, 1.9, 2.4))
				F.part(model, F.cyl(), copper, Vector3(hx, 1.6, 0), Vector3.ZERO, Vector3(0.7, 1.9, 0.7))
				for y: float in [1.2, 1.7, 2.2]:
					F.part(model, F.torus(), brass, Vector3(hx, y, 0), Vector3.ZERO, Vector3(1.4, 0.9, 1.4))
				F.part(model, F.sphere(), arc_mat, Vector3(hx, 2.75, 0), Vector3.ZERO, Vector3(0.9, 0.9, 0.9))
			arc = Node3D.new()
			arc.position = Vector3(0, 2.75, 0)
			model.add_child(arc)
			F.part(arc, F.cyl(), arc_mat, Vector3(-1.85, 0.12, 0), Vector3(0, 0, 86), Vector3(0.13, 3.75, 0.13))
			F.part(arc, F.cyl(), arc_mat, Vector3(1.85, 0.12, 0), Vector3(0, 0, 94), Vector3(0.13, 3.75, 0.13))
			F.part(arc, F.cyl(), arc_mat, Vector3(0, -0.2, 0), Vector3(0, 0, 90), Vector3(0.07, 7.3, 0.07))
			circles = [[Vector3(-3.7, 0, 0), 2.1], [Vector3(3.7, 0, 0), 2.1], [Vector3(-3.7, 0, 2.3), 1.3], [Vector3(3.7, 0, 2.3), 1.3],
				[Vector3(-3.7, 0, -2.3), 1.3], [Vector3(3.7, 0, -2.3), 1.3], [Vector3.ZERO, 1.5]]
			points = [Vector3(3.7, 1.05, 2.3), Vector3(3.7, 1.05, -2.2), Vector3(1.7, 0.6, 0.0)]
			half_span = 6.0
		"citadel":  # A flying fortress-city: long armoured deck, keep, towers.
			F.part(model, F.box(), iron, Vector3.ZERO, Vector3.ZERO, Vector3(14.5, 1.0, 6.2))
			F.part(model, F.box(), accent, Vector3(0, 0.1, -3.4), Vector3.ZERO, Vector3(11.0, 0.8, 1.4))
			F.part(model, F.box(), brass, Vector3(0, 0.52, 3.0), Vector3.ZERO, Vector3(14.0, 0.14, 0.3))
			F.part(model, F.box(), brass, Vector3(0, 0.52, -2.6), Vector3.ZERO, Vector3(14.0, 0.14, 0.3))
			for s: float in [-1.0, 1.0]:
				F.part(model, F.cyl(), iron, Vector3(s * 7.3, 0, 0), Vector3.ZERO, Vector3(6.2, 1.0, 6.2))
				F.part(model, F.torus(), brass, Vector3(s * 7.3, 0.45, 0), Vector3.ZERO, Vector3(5.6, 1.4, 5.6))
				F.part(model, F.cyl(), accent, Vector3(s * 9.0, 0.9, -1.4), Vector3.ZERO, Vector3(1.3, 1.6, 1.3))
				F.part(model, F.cone(), copper, Vector3(s * 9.0, 2.2, -1.4), Vector3.ZERO, Vector3(1.6, 1.1, 1.6))
				F.part(model, F.cyl(), iron, Vector3(s * 2.6, 1.5, -2.6), Vector3.ZERO, Vector3(0.9, 2.4, 0.9))
				F.part(model, F.cyl(), furnace, Vector3(s * 2.6, 2.72, -2.6), Vector3.ZERO, Vector3(0.7, 0.06, 0.7))
				F.part(model, F.cyl(), copper, Vector3(s * 4.2, 0.75, -1.3), Vector3(0, 0, 90), Vector3(0.35, 3.0, 0.35))
				F.rotor(model, Vector3(s * 10.6, 0.7, 2.2), 1.2, steel, 20.0)
				F.rotor(model, Vector3(s * 10.6, 0.7, -2.2), 1.2, steel, -20.0)
			F.part(model, F.cyl(), accent, Vector3(0, 0.9, 0), Vector3.ZERO, Vector3(5.0, 1.0, 5.0))
			F.part(model, F.torus(), brass, Vector3(0, 1.4, 0), Vector3.ZERO, Vector3(4.6, 1.2, 4.6))
			F.part(model, F.sphere(), core_mat, Vector3(0, 1.7, 0), Vector3.ZERO, Vector3(2.4, 1.6, 2.4))
			shutters = Node3D.new()
			model.add_child(shutters)
			F.part(shutters, F.sphere(), iron, Vector3(0, 1.7, 0), Vector3.ZERO, Vector3(3.3, 2.3, 3.3))
			for i in 4:
				F.part(shutters, F.box(), brass, Vector3(0, 1.8, 0), Vector3(0, 45.0 * i, 0), Vector3(3.5, 0.5, 0.22))
			var shield := StandardMaterial3D.new()
			shield.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			shield.albedo_color = Color(1.0, 0.25, 0.85, 0.3)
			shield.emission_enabled = true
			shield.emission = Color(1.0, 0.15, 0.8)
			shield.emission_energy_multiplier = 1.4
			shield.cull_mode = BaseMaterial3D.CULL_DISABLED
			bubble = F.part(model, F.sphere(), shield, Vector3(0, 1.6, 0), Vector3.ZERO, Vector3(5.2, 3.6, 5.2))
			bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bubble.visible = false
			# Only the keep stops shots. The deck must not: its batteries and
			# boilers sit on it and have to be reachable.
			circles = [[Vector3.ZERO, 3.0]]
			half_span = 10.4
		_:  # "gear": great gearwheel.
			var wheel := Spinner.new()
			wheel.speed = 0.5
			model.add_child(wheel)
			F.part(wheel, F.cyl(), iron, Vector3.ZERO, Vector3.ZERO, Vector3(9.0, 0.8, 9.0))
			F.part(wheel, F.torus(), brass, Vector3(0, 0.4, 0), Vector3.ZERO, Vector3(7.4, 2.4, 7.4))
			for i in 12:
				var a: float = TAU * i / 12.0
				F.part(wheel, F.box(), accent, Vector3(cos(a), 0, sin(a)) * 4.75, Vector3(0, -rad_to_deg(a), 0), Vector3(1.2, 0.8, 1.1))
			var inner := Spinner.new()
			inner.speed = -1.4
			inner.position = Vector3(0, 0.6, 0)
			model.add_child(inner)
			for i in 6:
				var a2: float = TAU * i / 6.0
				F.part(inner, F.box(), copper, Vector3(cos(a2), 0, sin(a2)) * 1.6, Vector3(0, -rad_to_deg(a2), 0), Vector3(2.6, 0.25, 0.3))
			F.part(model, F.sphere(), accent, Vector3(0, 0.7, 0), Vector3.ZERO, Vector3(3.2, 1.8, 3.2))
			F.part(model, F.sphere(), core_mat, Vector3(0, 1.45, 0), Vector3.ZERO, Vector3(1.4, 0.9, 1.4))
			circles = [[Vector3.ZERO, 4.8]]
			points = [Vector3(3.0, 0.6, 1.9), Vector3(3.5, 0.6, -1.3), Vector3(1.5, 0.6, 3.3)]
			half_span = 5.2
	return points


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
	core_mat.emission_energy_multiplier = 3.5 + sin(t * (9.0 if enraged else 4.0)) * 1.5
	if arc != null:
		# The arc jumps about its own axis, so it reads as crackling.
		arc.rotation.x = randf() * TAU
		arc.scale.y = randf_range(0.5, 1.5)

	match state:
		0:
			position.z = move_toward(position.z, home_z, 5.0 * delta)
			if is_equal_approx(position.z, home_z):
				state = 1
				t = 0.0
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
		rest -= delta
		if rest <= 0.0:
			pat_t = 0.0
			cd = 0.0
			if patterns[pat_i] in ["minions", "carpet"]:
				_spawn_minions()
			if patterns[pat_i] == "gears":
				spiral_dir = -spiral_dir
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
				for i in 9:
					var va: float = voff + TAU * i / 9.0
					game.bullets.enemy_shot("orb", Vector3(bg.x, 0, bg.z), Vector3(cos(va), 0, sin(va)) * 6.0 * bs, 10.0)
	var pat: String = patterns[pat_i]
	pat_t += delta
	cd -= delta
	match pat:
		"broadside":  # Dreadnought: a full row of shots with the gaps shifting
			if cd <= 0.0:
				cd = 1.5 / I
				volley += 1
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
				spiral_a += 0.3 * spiral_dir
				var gpos := _at(Vector3.ZERO)
				for arm in 3:
					var ga: float = spiral_a + arm * TAU / 3.0
					var gd := Vector3(cos(ga), 0, sin(ga))
					game.bullets.enemy_shot("orb", gpos + gd * 2.0, gd * 7.0 * bs, 10.0)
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
