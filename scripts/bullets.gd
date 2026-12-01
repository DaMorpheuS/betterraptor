extends Node3D
## Owns every projectile. Collision is simple circle tests on the XZ plane.

const M = preload("res://scripts/mats.gd")
const F = preload("res://scripts/ship_factory.gd")

class B:
	var node: MeshInstance3D
	var vel: Vector3
	var dmg: float
	var radius: float
	var shape: Vector3
	var pierce: int = 0
	var homing: float = 0.0
	var life: float = 5.0
	var hit: Array = []
	var color: Color
	## Enemy shots only: how fast it turns towards the player (rad/s), and
	## for how long it keeps steering.
	var seek: float = 0.0
	var seek_time: float = 0.0

const LOOK := {
	"rivet": {"s": Vector3(0.17, 0.17, 0.95), "r": 0.3, "c": Color(1.0, 0.8, 0.3), "e": 4.5},
	"shrapnel": {"s": Vector3(0.22, 0.22, 0.34), "r": 0.3, "c": Color(1.0, 0.5, 0.15), "e": 4.5},
	"steam": {"s": Vector3(0.8, 0.45, 0.8), "r": 0.65, "c": Color(0.85, 0.95, 1.0), "e": 1.6},
	"rocket": {"s": Vector3(0.26, 0.26, 0.85), "r": 0.42, "c": Color(1.0, 0.65, 0.2), "e": 3.5},
	"lance": {"s": Vector3(0.24, 0.24, 2.8), "r": 0.5, "c": Color(0.4, 0.95, 1.0), "e": 5.5},
	"orb": {"s": Vector3(0.62, 0.62, 0.62), "r": 0.26, "c": Color(1.0, 0.08, 0.2), "e": 2.4},
	"orb_big": {"s": Vector3(0.95, 0.95, 0.95), "r": 0.43, "c": Color(1.0, 0.3, 0.0), "e": 2.6},
	"needle": {"s": Vector3(0.3, 0.3, 1.3), "r": 0.22, "c": Color(0.95, 0.1, 0.9), "e": 2.8},
	"seeker": {"s": Vector3(0.42, 0.42, 1.0), "r": 0.3, "c": Color(0.75, 0.25, 1.0), "e": 3.4},
}

var game
var player_bullets: Array = []
var enemy_bullets: Array = []


func _make(kind: String, pos: Vector3, vel: Vector3, dmg: float) -> B:
	var look: Dictionary = LOOK[kind]
	var b := B.new()
	b.vel = vel
	b.dmg = dmg
	b.radius = look["r"]
	b.shape = look["s"]
	b.color = look["c"]
	var mi := MeshInstance3D.new()
	mi.mesh = F.sphere()
	mi.material_override = M.glow("b_" + kind, look["c"], look["e"])
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.node = mi
	pos.y = 0.0
	_orient(b, pos)
	add_child(mi)
	return b


func _orient(b: B, pos: Vector3) -> void:
	var d := b.vel
	d.y = 0.0
	if d.length() < 0.001:
		d = Vector3(0, 0, -1)
	b.node.transform = Transform3D(Basis.looking_at(d.normalized(), Vector3.UP) * Basis.from_scale(b.shape), pos)


func player_shot(kind: String, pos: Vector3, vel: Vector3, dmg: float, opts: Dictionary = {}) -> void:
	var b := _make(kind, pos, vel, dmg)
	b.pierce = int(opts.get("pierce", 0))
	b.homing = float(opts.get("homing", 0.0))
	b.life = float(opts.get("life", 3.0))
	player_bullets.append(b)


func enemy_shot(kind: String, pos: Vector3, vel: Vector3, dmg: float) -> void:
	var b := _make(kind, pos, vel, dmg * game.enemy_dmg_mult)
	b.life = 8.0
	enemy_bullets.append(b)


## A shot that turns towards the player for `seek_time` seconds, then flies
## straight. It cannot be shot down: the player dodges it by letting it
## run out of steering.
func enemy_seeker(pos: Vector3, vel: Vector3, dmg: float, turn: float = 1.5, seek_time: float = 2.0) -> void:
	var b := _make("seeker", pos, vel, dmg * game.enemy_dmg_mult)
	b.life = 7.0
	b.seek = turn
	b.seek_time = seek_time
	enemy_bullets.append(b)


func _offscreen(p: Vector3) -> bool:
	return absf(p.x) > game.half_w_top + 6.0 or p.z < game.top_z - 4.0 or p.z > game.bottom_z + 4.0


func tick(delta: float) -> void:
	var targets: Array = game.targets
	var i := player_bullets.size() - 1
	while i >= 0:
		var b: B = player_bullets[i]
		var pos: Vector3 = b.node.position
		if b.homing > 0.0:
			var best = null
			var best_d := 1e9
			for e in targets:
				if not e.alive or e.armoured:
					continue
				var ep: Vector3 = e.global_position
				if ep.z < game.top_z:
					continue
				var dd := Vector2(ep.x - pos.x, ep.z - pos.z).length_squared()
				if dd < best_d:
					best_d = dd
					best = e
			if best != null:
				var want: Vector3 = best.global_position - pos
				want.y = 0.0
				var spd := b.vel.length()
				b.vel = b.vel.normalized().slerp(want.normalized(), clampf(b.homing * delta, 0.0, 1.0)).normalized() * minf(spd + 30.0 * delta, 30.0)
		pos += b.vel * delta
		b.life -= delta
		var dead := b.life <= 0.0 or _offscreen(pos)
		if not dead:
			for e in targets:
				if not e.alive:
					continue
				if e.hit_test(pos, b.radius):
					var id: int = e.get_instance_id()
					if b.hit.has(id):
						continue
					e.take_damage(b.dmg)
					game.fx.spark(pos, b.color)
					if b.pierce > 0:
						b.pierce -= 1
						b.hit.append(id)
					else:
						dead = true
						break
		if dead:
			b.node.queue_free()
			player_bullets.remove_at(i)
		else:
			_orient(b, pos)
		i -= 1

	var pl = game.player
	var pp: Vector3 = pl.position
	var pr: float = pl.radius
	i = enemy_bullets.size() - 1
	while i >= 0:
		var b2: B = enemy_bullets[i]
		if b2.seek > 0.0 and b2.seek_time > 0.0 and pl.alive:
			b2.seek_time -= delta
			var want: Vector3 = pp - b2.node.position
			want.y = 0.0
			if want.length() > 0.5:
				b2.vel = b2.vel.normalized().slerp(want.normalized(), clampf(b2.seek * delta, 0.0, 1.0)).normalized() * b2.vel.length()
		var pos2: Vector3 = b2.node.position + b2.vel * delta
		b2.life -= delta
		var dead2 := b2.life <= 0.0 or _offscreen(pos2)
		if not dead2 and pl.alive:
			var dx := pos2.x - pp.x
			var dz := pos2.z - pp.z
			var rr := b2.radius + pr
			if dx * dx + dz * dz < rr * rr:
				pl.hit(b2.dmg)
				game.fx.spark(pos2, b2.color)
				dead2 = true
		if dead2:
			b2.node.queue_free()
			enemy_bullets.remove_at(i)
		elif b2.seek > 0.0:
			_orient(b2, pos2)
		else:
			b2.node.position = pos2
		i -= 1


func clear_enemy_bullets() -> void:
	for b in enemy_bullets:
		game.fx.spark(b.node.position, Color(0.5, 0.95, 1.0))
		b.node.queue_free()
	enemy_bullets.clear()
