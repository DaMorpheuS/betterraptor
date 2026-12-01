extends Node3D
## A regular enemy (or a boss turret when is_part is set).

const F = preload("res://scripts/ship_factory.gd")
const M = preload("res://scripts/mats.gd")
const Foes = preload("res://scripts/clockwork_foes.gd")

const STATS := {
	"drone": {"hp": 6.0, "r": 0.9, "value": 4, "speed": 8.5, "ram": 15.0},
	"fighter": {"hp": 16.0, "r": 1.05, "value": 10, "speed": 7.0, "ram": 20.0},
	"weaver": {"hp": 11.0, "r": 1.0, "value": 8, "speed": 4.6, "ram": 15.0},
	"sweeper": {"hp": 12.0, "r": 1.1, "value": 9, "speed": 9.0, "ram": 20.0},
	"kamikaze": {"hp": 8.0, "r": 0.75, "value": 8, "speed": 6.0, "ram": 28.0},
	"mine": {"hp": 22.0, "r": 0.95, "value": 12, "speed": 3.0, "ram": 30.0},
	"bomber": {"hp": 70.0, "r": 1.9, "value": 40, "speed": 2.4, "ram": 40.0},
	"lancer": {"hp": 34.0, "r": 1.2, "value": 25, "speed": 6.0, "ram": 25.0},
	"turret": {"hp": 60.0, "r": 1.0, "value": 30, "speed": 0.0, "ram": 30.0},
}

## The clockwork models are drawn a little larger than they were authored,
## so they read from the game camera's height.
const MODEL_SCALE := 1.25

var game
var kind: String = "drone"
var hp: float = 1.0
var max_hp: float = 1.0
var radius: float = 1.0
var value: int = 1
var ram: float = 20.0
var speed: float = 6.0
var alive: bool = true
var is_boss: bool = false
var is_part: bool = false
var is_ground: bool = false
var armoured: bool = false
var t: float = 0.0
var state: int = 0
var base_x: float = 0.0
var phase: float = 0.0
var dir: float = 1.0
var hold_z: float = 0.0
var cd: float = 1.0
var burst: int = 0
var vel: Vector3 = Vector3.ZERO
var model
var _meshes: Array = []
var _flash: float = 0.0


func setup(g, k: String, pos: Vector3, opts: Dictionary = {}) -> void:
	game = g
	kind = k
	var s: Dictionary = STATS[k]
	var depth: int = g.depth
	max_hp = float(s["hp"]) * (1.0 + 0.3 * depth) * Run.hp_mult()
	hp = max_hp
	radius = float(s["r"])
	value = int(s["value"])
	ram = float(s["ram"])
	speed = float(s["speed"]) * (1.0 + 0.04 * depth)
	position = pos
	base_x = pos.x
	dir = float(opts.get("dir", 1.0))
	phase = float(opts.get("phase", 0.0))
	hold_z = g.top_z + g.rng.randf_range(4.0, 9.0)
	cd = g.rng.randf_range(0.5, 1.3)
	vel = Vector3(0, 0, speed)
	model = Foes.new(k)
	model.rotation.y = PI
	model.scale = Vector3.ONE * MODEL_SCALE
	add_child(model)
	_meshes = F.collect_meshes(model)
	if k == "sweeper":
		rotation.y = PI * 0.5 * dir


## Shove from the separation pass. Moves the flight path along with the ship,
## so kinds that weave around base_x do not snap back.
func nudge(v: Vector3) -> void:
	position += v
	base_x += v.x


func hit_test(p: Vector3, r: float) -> bool:
	var g := global_position
	var dx := p.x - g.x
	var dz := p.z - g.z
	var rr := radius + r
	return dx * dx + dz * dz < rr * rr


func take_damage(d: float) -> void:
	if not alive:
		return
	hp -= d
	_flash = 0.06
	_set_overlay(M.flash())
	if hp <= 0.0:
		alive = false
		if kind == "mine":
			_radial(10, 7.5, "orb")
		game.on_enemy_killed(self)


func _set_overlay(mat: Material) -> void:
	for m in _meshes:
		m.material_overlay = mat


func _can_shoot() -> bool:
	var g := global_position
	return game.player.alive and g.z > game.top_z + 0.5 and g.z < game.bottom_z - 7.0


func _aim() -> Vector3:
	var d: Vector3 = game.player.position - global_position
	d.y = 0.0
	if d.length() < 0.01:
		return Vector3(0, 0, 1)
	return d.normalized()


func _muzzle(offset: float = 1.0) -> Vector3:
	var g := global_position
	return Vector3(g.x, 0.0, g.z) + _aim() * offset


func _radial(n: int, spd: float, bullet: String) -> void:
	var g := global_position
	var off: float = game.rng.randf() * TAU
	for i in n:
		var a: float = off + TAU * i / n
		game.bullets.enemy_shot(bullet, Vector3(g.x, 0, g.z), Vector3(cos(a), 0, sin(a)) * spd * game.bullet_speed_mult, 10.0)


## Turns the model's eye or turret towards the player.
func _look() -> void:
	var a := _aim()
	model.aim = atan2(a.x, a.z) - global_rotation.y


func tick(delta: float) -> void:
	if not alive:
		return
	t += delta
	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			_set_overlay(null)

	var bs: float = game.bullet_speed_mult
	if is_part:
		# Boss turret: just track the player.
		_look()
		return

	var p := position
	var pl = game.player
	var px: float = pl.position.x
	match kind:
		"drone":
			p.z += speed * delta
			p.x = base_x + sin(t * 2.2 + phase) * 1.4
		"fighter":
			if state == 0:
				p.z += speed * delta
				if p.z >= hold_z:
					state = 1
					t = 0.0
			elif state == 1:
				p.x = move_toward(p.x, px, 3.2 * delta)
				p.z += 0.7 * delta
				cd -= delta
				if cd <= 0.0 and _can_shoot():
					cd = 1.5
					game.bullets.enemy_shot("orb", _muzzle(), _aim() * 9.5 * bs, 10.0)
					model.fired()
				if t > 4.5:
					state = 2
					t = 0.0
			else:
				p.z += (speed + 16.0 * t) * delta
		"weaver":
			p.z += speed * delta
			p.x = base_x + sin(t * 1.5 + phase) * game.half_w_top * 0.5
			cd -= delta
			if cd <= 0.0 and _can_shoot():
				cd = 1.5
				game.bullets.enemy_shot("orb", Vector3(p.x, 0, p.z + 0.8), Vector3(0, 0, 9.0 * bs), 10.0)
				model.fired()
		"sweeper":
			p.x += dir * speed * delta
			p.z += 1.3 * delta
			cd -= delta
			if cd <= 0.0 and _can_shoot() and absf(p.x) < game.half_w_top:
				cd = 0.6
				game.bullets.enemy_shot("orb", Vector3(p.x, 0, p.z + 0.5), Vector3(0, 0, 8.5 * bs), 10.0)
				model.fired()
		"kamikaze":
			var want := _aim() if pl.alive and p.z < pl.position.z + 1.0 else vel.normalized()
			var spd: float = minf(speed + 7.0 * t, 19.0)
			vel = vel.normalized().slerp(want, clampf(2.4 * delta, 0.0, 1.0)).normalized() * spd
			p += vel * delta
			rotation.y = atan2(vel.x, vel.z)
		"mine":
			p.z += speed * delta
			p.x = base_x + sin(t * 0.8 + phase) * 0.8
		"bomber":
			p.z += speed * delta
			cd -= delta
			if cd <= 0.0 and _can_shoot():
				cd = 2.3
				var a2 := _aim()
				var base: float = atan2(a2.z, a2.x)
				for i in range(-2, 3):
					var ang: float = base + i * 0.2
					game.bullets.enemy_shot("orb_big", Vector3(p.x, 0, p.z + 1.6), Vector3(cos(ang), 0, sin(ang)) * 8.0 * bs, 14.0)
					model.fired()
		"lancer":
			if state == 0:
				p.z += speed * delta
				if p.z >= game.top_z + 3.5:
					state = 1
					t = 0.0
					cd = 1.0
			elif state == 1:
				p.x = move_toward(p.x, px, 2.2 * delta)
				cd -= delta
				if cd <= 0.0 and _can_shoot():
					if burst == 0:
						burst = 3
					game.bullets.enemy_shot("needle", _muzzle(2.0), _aim() * 17.0 * bs, 12.0)
					model.fired()
					burst -= 1
					cd = 0.14 if burst > 0 else 2.0
				if t > 8.0:
					state = 2
			else:
				p.z -= speed * delta
				if p.z < game.top_z - 5.0:
					game.despawn(self)
					return
	position = p
	_look()
	if kind == "lancer":
		model.charge = clampf(1.0 - cd / 2.0, 0.0, 1.0) if state == 1 and burst == 0 else 0.0

	if p.z > game.bottom_z + 4.0 or absf(p.x) > game.half_w_top + 9.0:
		game.despawn(self)
