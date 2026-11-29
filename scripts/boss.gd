extends Node3D
## Procedurally assembled boss: hull style, turret count, attack patterns,
## movement and name all come from the sector's seeded RNG.

const F = preload("res://scripts/ship_factory.gd")
const M = preload("res://scripts/mats.gd")
const Enemy = preload("res://scripts/enemy.gd")
const Spinner = preload("res://scripts/spinner.gd")

const PREFIX := ["Brass", "Iron", "Copper", "Sooty", "Gilded", "Clockwork", "Aether", "Furnace", "Rusted", "Thunder", "Cinder", "Pewter"]
const NOUN := ["Leviathan", "Colossus", "Behemoth", "Dreadnought", "Kraken", "Juggernaut", "Monarch", "Harbinger", "Goliath", "Tempest", "Warden", "Basilisk"]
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

var boss_name: String = ""
var circles: Array = []
var turrets: Array = []
var patterns: Array = []
var move_style: int = 0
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
	boss_name = "The %s %s" % [PREFIX[rng.randi_range(0, PREFIX.size() - 1)], NOUN[rng.randi_range(0, NOUN.size() - 1)]]
	max_hp = 600.0 + 380.0 * d
	hp = max_hp
	value = 150 + 60 * d
	move_style = rng.randi_range(0, 2)

	var pool: Array = PATTERNS.duplicate()
	var count: int = 3 if d < 3 else 4
	for i in count:
		var j := rng.randi_range(0, pool.size() - 1)
		patterns.append(pool[j])
		pool.remove_at(j)

	var style := rng.randi_range(0, 2)
	var accent_i := rng.randi_range(0, ACCENTS.size() - 1)
	var pairs: int = clampi(1 + (d >> 1) + rng.randi_range(0, 1), 1, 3)
	var points := _build(style, accent_i)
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
	home_z = game.top_z + 6.5
	position = Vector3(0, 0, game.top_z - 12.0)


func _build(style: int, accent_i: int) -> Array:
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
	match style:
		0:  # Dreadnought airship, broadside on.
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
		1:  # Flying fortress.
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
		_:  # Great gearwheel.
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
	if not alive or state != 1:
		return
	hp -= d
	_flash = 0.05
	for m in _meshes:
		m.material_overlay = M.flash()
	if not enraged and hp < max_hp * 0.5:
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
	return (1.1 + 0.13 * depth) * (1.4 if enraged else 1.0)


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
		0:
			position.x = sin(move_phase * 0.55) * amp
		1:
			position.x = sin(move_phase * 0.6) * amp
			position.z = home_z + sin(move_phase * 1.2) * 2.0
		_:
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
			if patterns[pat_i] == "minions":
				_spawn_minions()
		return

	var I := _intensity()
	var bs: float = game.bullet_speed_mult
	var pat: String = patterns[pat_i]
	pat_t += delta
	cd -= delta
	match pat:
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
