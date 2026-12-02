extends Node3D
## The player's ship: movement (keys, pad or mouse), weapons, shield and hull.

const F = preload("res://scripts/ship_factory.gd")
const Ship = preload("res://scripts/clockwork_ship.gd")
const M = preload("res://scripts/mats.gd")
const Fx = preload("res://scripts/fx.gd")

## Seconds the ship stays mid-screen after the boss, then about 1.3 s to fly off.
const HOLD_TIME := 7.0
const FINAL_HOLD_TIME := 20.0
const FIREWORK_COLOURS := [Color(0.4, 0.95, 1.0), Color(1.0, 0.8, 0.3), Color(1.0, 0.35, 0.6), Color(0.5, 1.0, 0.45), Color(0.75, 0.5, 1.0), Color(1.0, 0.5, 0.15)]

var game
var radius: float = 0.6
var alive: bool = true
var shield: float = 0.0
var shield_delay: float = 0.0
var invuln: float = 0.0
var cds: Dictionary = {}
var mouse_mode: bool = false
var vel: Vector3 = Vector3.ZERO
var model
var bubble: MeshInstance3D
var bubble_mat: StandardMaterial3D
var _meshes: Array = []
var _flash: float = 0.0
var _side: float = 1.0
var _lance_side: int = 0
## Set by the game once the boss is down: the ship flies itself from then on.
var leaving: bool = false
## How long the ship stays mid-screen; the last boss makes it longer, with fireworks.
var hold: float = HOLD_TIME
var fireworks: bool = false
var _fw_cd: float = 1.2
var _leave_t: float = 0.0


func setup(g) -> void:
	game = g
	model = Ship.new()
	model.set_weapons(Run.weapons)
	add_child(model)
	_meshes = F.collect_meshes(model)
	shield = Run.max_shield

	bubble_mat = StandardMaterial3D.new()
	bubble_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bubble_mat.albedo_color = Color(0.4, 0.9, 1.0, 0.0)
	bubble_mat.emission_enabled = true
	bubble_mat.emission = Color(0.3, 0.85, 1.0)
	bubble_mat.emission_energy_multiplier = 1.2
	bubble_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	bubble = MeshInstance3D.new()
	bubble.mesh = F.sphere()
	bubble.material_override = bubble_mat
	M.keep("player_bubble", bubble_mat)
	bubble.scale = Vector3(4.6, 2.0, 4.6)
	bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bubble)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.relative.length() > 1.5:
		mouse_mode = true


func tick(delta: float) -> void:
	if not alive:
		return
	if leaving:
		_leave(delta)
		return
	invuln = maxf(0.0, invuln - delta)

	# --- movement
	var mv := Vector2.ZERO
	if Run.autoplay:
		mv = _bot()
	else:
		mv = Input.get_vector("move_left", "move_right", "move_up", "move_down")
		if mv.length() > 0.1:
			mouse_mode = false
	var want := Vector3(mv.x, 0, mv.y) * Run.speed
	if mouse_mode and not Run.autoplay:
		var to: Vector3 = game.mouse_world() - position
		to.y = 0.0
		want = (to * 14.0).limit_length(Run.speed * 1.7)
	vel = vel.lerp(want, 1.0 - exp(-16.0 * delta))
	position += vel * delta
	position.z = clampf(position.z, game.top_z + 2.0, game.bottom_z - 1.8)
	var lim: float = game.half_w_at(position.z) - 1.8
	position.x = clampf(position.x, -lim, lim)
	model.rotation.z = lerpf(model.rotation.z, clampf(-vel.x * 0.035, -0.6, 0.6), 1.0 - exp(-10.0 * delta))
	_drive_model()

	# --- shield
	shield_delay -= delta
	if shield_delay <= 0.0 and shield < Run.max_shield:
		shield = minf(Run.max_shield, shield + Run.shield_regen * delta)
	bubble.visible = bubble_mat.albedo_color.a > 0.01
	bubble_mat.albedo_color.a = move_toward(bubble_mat.albedo_color.a, 0.0, delta * 1.4)

	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			for m in _meshes:
				m.material_overlay = null

	# --- weapons
	var firing: bool = Run.autoplay or Input.is_action_pressed("fire")
	for id in Run.weapons:
		cds[id] = float(cds.get(id, 0.0)) - delta
		if firing and float(cds[id]) <= 0.0 and game.can_fire:
			cds[id] = _fire(id, int(Run.weapons[id])) / Run.fire_rate_mult
	if (Input.is_action_just_pressed("bomb") or (Run.autoplay and game.bullets.enemy_bullets.size() > 45)) and game.can_fire:
		_bomb()


## After the boss: glide to the middle of the screen, hold there, then fly
## off the top. Nothing can hurt the ship and it does not fire.
func _leave(delta: float) -> void:
	_leave_t += delta
	invuln = 1.0
	if _leave_t < hold:
		var mid := Vector3(0.0, 0.0, (game.top_z + game.bottom_z) * 0.5)
		var before := position
		position = position.lerp(mid, 1.0 - exp(-2.2 * delta))
		vel = (position - before) / maxf(delta, 0.0001)
		_fw_cd -= delta
		if fireworks and _fw_cd <= 0.0 and _leave_t < hold - 0.8:
			_fw_cd = randf_range(0.18, 0.42)
			var z: float = randf_range(game.top_z + 2.5, game.bottom_z - 2.5)
			var x: float = randf_range(-1.0, 1.0) * (game.half_w_at(z) - 1.5)
			var to := Vector3(x, 0, z)
			if to.distance_to(position) > 4.0:
				game.fx.firework(position, to, FIREWORK_COLOURS.pick_random())
				Sfx.play("rocket", -18.0, 0.25, 0.1)
	else:
		vel.x = 0.0
		vel.z -= 70.0 * delta
		position += vel * delta
	model.rotation.z = lerpf(model.rotation.z, clampf(-vel.x * 0.035, -0.6, 0.6), 1.0 - exp(-10.0 * delta))
	_drive_model()
	bubble.visible = false
	for m in _meshes:
		m.material_overlay = null


## Tells the ship model how it is being flown, so its control surfaces,
## engine and guns move to match.
func _drive_model() -> void:
	model.bank = clampf(vel.x / Run.speed, -1.0, 1.0)
	model.throttle = clampf(0.7 - 0.3 * vel.z / Run.speed, 0.0, 1.0)


## Fires one volley; returns the weapon's cooldown.
func _fire(id: String, lvl: int) -> float:
	var p := position
	var dm: float = Run.damage_mult
	var bl = game.bullets
	match id:
		"rivet":
			var dmg: float = [4.0, 5.0, 5.0, 5.0, 7.0][lvl - 1]
			for m: Vector3 in model.muzzles("rivet"):
				bl.player_shot("rivet", p + Vector3(m.x, 0, m.z), Vector3(0, 0, -36.0), dmg * dm)
			model.fired("rivet")
			Sfx.play("shoot", -14.0, 0.06, 0.05)
			return 0.16
		"scatter":
			var n: int = 5 + 2 * lvl
			for i in n:
				var a: float = -PI * 0.5 + randf_range(-0.42, 0.42)
				bl.player_shot("shrapnel", p + Vector3(0, 0, -1.8), Vector3(cos(a), 0, sin(a)) * randf_range(20.0, 26.0), (3.0 + 0.6 * lvl) * dm, {"life": 0.55})
			model.fired("scatter")
			Sfx.play("scatter", -10.0)
			return 0.55
		"tesla":
			var from := p + Vector3(0, 0.2, -2.2)
			var hit_ids: Array = []
			var dmg2: float = (9.0 + 5.0 * lvl) * dm
			var reach: float = 17.0
			for jump in lvl + 1:
				var best = null
				var best_d: float = reach * reach
				for e in game.targets:
					if not e.alive or e.armoured or hit_ids.has(e.get_instance_id()):
						continue
					var ep: Vector3 = e.global_position
					if ep.z < game.top_z - 1.0:
						continue
					var dd: float = Vector2(ep.x - from.x, ep.z - from.z).length_squared()
					if dd < best_d:
						best_d = dd
						best = e
				if best == null:
					break
				var tp: Vector3 = best.global_position
				tp.y = 0.2
				game.fx.lightning(from, tp)
				hit_ids.append(best.get_instance_id())
				best.take_damage(dmg2)
				from = tp
				dmg2 *= 0.7
				reach = 8.0
			if not hit_ids.is_empty():
				model.fired("tesla")
				Sfx.play("zap", -9.0)
				return 0.5
			return 0.1
		"seeker":
			var count: int = [1, 2, 2, 3][lvl - 1]
			for i in count:
				_side = -_side
				var rack: Vector3 = model.muzzles("seeker")[0 if _side < 0.0 else 1]
				bl.player_shot("rocket", p + Vector3(rack.x + _side * 0.12 * (i >> 1), 0, rack.z), Vector3(_side * 6.0, 0, -12.0), (11.0 + 3.0 * lvl) * dm, {"homing": 5.0, "life": 3.0})
				model.fired("seeker", 0 if _side < 0.0 else 1)
			Sfx.play("rocket", -12.0)
			return 0.9
		"vents":
			for m: Vector3 in model.muzzles("vents"):
				bl.player_shot("steam", p + Vector3(m.x, 0, m.z), Vector3(signf(m.x) * 18.0, 0, -2.0), (5.0 + 2.0 * lvl) * dm, {"life": 0.35 + 0.12 * lvl, "pierce": 2})
			model.fired("vents")
			return 0.3
		"lance":
			# One lance at a time until level 3, then both together.
			var lances: Array = model.muzzles("lance")
			_lance_side = 1 - _lance_side
			for i in lances.size():
				if lvl >= 3 or i == _lance_side:
					var m: Vector3 = lances[i]
					bl.player_shot("lance", p + Vector3(m.x, 0, m.z), Vector3(0, 0, -46.0), (13.0 + 6.0 * lvl) * dm, {"pierce": 99})
					model.fired("lance", i)
			Sfx.play("lance", -10.0)
			return 0.8
	return 0.5


func _bomb() -> void:
	if Run.bombs <= 0:
		return
	Run.bombs -= 1
	invuln = 1.5
	game.fx.shockwave(position)
	game.add_shake(1.2)
	Sfx.play("bomb", -3.0)
	for e in game.targets.duplicate():
		if e.alive and e.global_position.z > game.top_z - 2.0:
			e.take_damage(150.0 if e.is_boss else 70.0)
	game.bullets.clear_enemy_bullets()


func hit(dmg: float) -> void:
	if not alive or invuln > 0.0:
		return
	Run.hits_taken += 1
	if Run.god:
		return
	shield_delay = 3.2
	if shield > 0.0:
		var absorbed: float = minf(shield, dmg)
		shield -= absorbed
		dmg -= absorbed
		bubble_mat.albedo_color.a = 0.4
		Sfx.play("shield", -8.0)
	if dmg > 0.5:
		Run.hull -= dmg
		invuln = 0.4
		_flash = 0.1
		for m in _meshes:
			m.material_overlay = M.flash()
		game.add_shake(0.5)
		game.hud.damage_flash()
		Sfx.play("hurt", -5.0)
		if Run.hull <= 0.0:
			Run.hull = 0.0
			alive = false
			visible = false
			game.on_player_killed()


## Crude test pilot used by --autoplay.
func _bot() -> Vector2:
	var tx: float = 0.0
	var best_d: float = 1e9
	for e in game.targets:
		if not e.alive or e.armoured:
			continue
		var ep: Vector3 = e.global_position
		if ep.z < game.top_z or ep.z > position.z:
			continue
		var d: float = absf(ep.x - position.x) + (position.z - ep.z) * 0.3
		if d < best_d:
			best_d = d
			tx = ep.x
	var mx: float = clampf((tx - position.x) * 0.6, -1.0, 1.0)
	# An invulnerable bot has no reason to dodge, and dodging can pin it to
	# the edge under heavy fire, away from what it should be shooting.
	for b in ([] if Run.god else game.bullets.enemy_bullets):
		var bp: Vector3 = b.node.position
		var dz: float = bp.z - position.z
		var dx: float = bp.x - position.x
		if dz < 0.5 and dz > -6.0 and absf(dx) < 1.7:
			mx = -1.0 if dx > 0.0 else 1.0
			break
	var my: float = clampf((game.bottom_z - 4.5 - position.z) * 0.5, -1.0, 1.0)
	return Vector2(mx, my)
