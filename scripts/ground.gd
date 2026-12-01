extends Node3D
## A target down on the terrain or water: depot, flak gun, crawler tank, gunboat.
##
## This node lives on the play plane, at the spot where the thing appears on
## screen, so every weapon, homing and collision rule treats it like any other
## target. The visible model hangs under `anchor`, a node on a terrain chunk
## far below, and scrolls away with that chunk.

const F = preload("res://scripts/ship_factory.gd")
const M = preload("res://scripts/mats.gd")
const Fx = preload("res://scripts/fx.gd")
const Foes = preload("res://scripts/clockwork_foes.gd")
const Depots = preload("res://scripts/depots.gd")

## "r" is the real radius down on the ground; it looks smaller from above.
const STATS := {
	"depot": {"hp": 34.0, "r": 3.0, "value": 40, "speed": 0.0},
	"flak": {"hp": 24.0, "r": 2.2, "value": 14, "speed": 0.0},
	"crawler": {"hp": 38.0, "r": 2.4, "value": 20, "speed": 2.2},
	"gunboat": {"hp": 44.0, "r": 3.0, "value": 24, "speed": 2.8},
}
const X_LIMIT := 21.0

var game
var terrain
var chunk_idx: int = 0
var anchor: Node3D
var kind: String = "depot"
var hp: float = 1.0
var max_hp: float = 1.0
var radius: float = 1.0
var ground_r: float = 1.0
var value: int = 1
var ram: float = 0.0
var speed: float = 0.0
var alive: bool = true
var is_boss: bool = false
var is_part: bool = false
var is_ground: bool = true
var armoured: bool = false
var t: float = 0.0
var dir: float = 1.0
var cd: float = 1.0
var burst: int = 0
var model: Node3D
var head: Node3D
## The clockwork model inside `model`, for the kinds that have one.
var foe
var _meshes: Array = []
var _flash: float = 0.0


func setup(g, k: String, anchor_node: Node3D, terr, idx: int, rng: RandomNumberGenerator) -> void:
	game = g
	terrain = terr
	chunk_idx = idx
	anchor = anchor_node
	kind = k
	var s: Dictionary = STATS[k]
	max_hp = float(s["hp"]) * (1.0 + 0.3 * g.depth) * Run.hp_mult()
	hp = max_hp
	ground_r = float(s["r"])
	value = int(s["value"])
	speed = float(s["speed"])
	dir = 1.0 if rng.randf() < 0.5 else -1.0
	cd = rng.randf_range(0.8, 2.4)
	var variant := rng.randi_range(0, 1)
	if k in Foes.GROUND_KINDS:
		# Clockwork models face -Z; ground models face +Z.
		model = Node3D.new()
		foe = Foes.new(k)
		foe.rotation.y = PI
		model.add_child(foe)
	elif k == "depot":
		model = Depots.build(terrain.biome["id"])
	else:
		model = F.ground_model(k, variant)
	anchor.add_child(model)
	head = model.get_node_or_null("head")
	_meshes = F.collect_meshes(model)
	if speed > 0.0:
		model.rotation.y = PI * 0.5 * dir
	_follow()


## Puts this node where the model appears on the play plane.
func _follow() -> void:
	var w: Vector3 = anchor.global_position
	position = game.to_plane(w)
	radius = ground_r * game.plane_scale(w.y)


func hit_test(p: Vector3, r: float) -> bool:
	var dx := p.x - position.x
	var dz := p.z - position.z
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
		game.on_ground_killed(self)


func _set_overlay(mat: Material) -> void:
	for m in _meshes:
		if is_instance_valid(m):
			m.material_overlay = mat


func _can_shoot() -> bool:
	return game.time > 3.0 and game.player.alive and position.z > game.top_z + 0.5 \
		and position.z < game.bottom_z - 7.0 and absf(position.x) < game.half_w_at(position.z)


func _aim() -> Vector3:
	var d: Vector3 = game.player.position - position
	d.y = 0.0
	if d.length() < 0.01:
		return Vector3(0, 0, 1)
	return d.normalized()


func tick(delta: float) -> void:
	if not alive:
		return
	if not is_instance_valid(anchor):
		# The terrain chunk scrolled away and was freed.
		alive = false
		queue_free()
		return
	t += delta
	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			_set_overlay(null)

	if speed > 0.0:
		_drive(delta)
	_follow()
	if position.z > game.bottom_z + 5.0:
		alive = false
		queue_free()
		return

	var a := _aim()
	if head != null:
		# The hull is turned sideways on movers, so aim the turret in world space.
		head.global_rotation = Vector3(0, atan2(a.x, a.z), 0)
	if foe != null:
		foe.aim = atan2(a.x, a.z) - model.global_rotation.y
	if kind == "depot":
		return
	cd -= delta
	if cd > 0.0 or not _can_shoot():
		return
	var bs: float = game.bullet_speed_mult
	var from := position + a * (radius + 0.3)
	if foe != null:
		foe.fired()
	match kind:
		"flak":
			cd = 3.6
			game.bullets.enemy_shot("orb", from, a * 7.5 * bs, 10.0)
		"crawler":
			if burst == 0:
				burst = 2
			burst -= 1
			cd = 0.25 if burst > 0 else 4.2
			game.bullets.enemy_shot("needle", from, a * 11.5 * bs, 10.0)
		"gunboat":
			cd = 4.4
			var base: float = atan2(a.z, a.x)
			for i in range(-1, 2):
				var ang: float = base + i * 0.24
				game.bullets.enemy_shot("orb", from, Vector3(cos(ang), 0, sin(ang)) * 7.0 * bs, 10.0)


## Crawlers keep to dry land and gunboats to open water; both turn at the edge.
func _drive(delta: float) -> void:
	var p := anchor.position
	var nx: float = p.x + dir * speed * delta
	var probe: float = nx + dir * ground_r
	var wet: bool = terrain.is_water(chunk_idx, probe, p.z)
	var blocked: bool = absf(probe) > X_LIMIT or (wet if kind == "crawler" else not wet)
	if blocked:
		dir = -dir
		if kind != "crawler":
			model.rotation.y = PI * 0.5 * dir
		return
	p.x = nx
	if kind == "crawler":
		_ride(p, delta)
	anchor.position = p


## Sets a crawler on the slope under it: its height is the mean of the
## ground under its four track ends, and it leans the way the ground does.
func _ride(p: Vector3, delta: float) -> void:
	var fx := 1.7
	var fz := 1.2
	var e: float = terrain.y_at(chunk_idx, p.x + fx, p.z)
	var w: float = terrain.y_at(chunk_idx, p.x - fx, p.z)
	var s: float = terrain.y_at(chunk_idx, p.x, p.z + fz)
	var n: float = terrain.y_at(chunk_idx, p.x, p.z - fz)
	p.y = maxf((e + w + s + n) * 0.25, terrain.y_at(chunk_idx, p.x, p.z)) + 0.12
	anchor.position.y = p.y
	var up := Vector3(-(e - w) / (2.0 * fx), 1.0, -(s - n) / (2.0 * fz)).normalized()
	var fwd := Vector3(dir, 0, 0)
	var z_axis := (fwd - up * fwd.dot(up)).normalized()
	var want := Basis(up.cross(z_axis), up, z_axis)
	model.basis = model.basis.orthonormalized().slerp(want, clampf(delta * 5.0, 0.0, 1.0))


## A destroyed gunboat goes down by the stern: it lists and settles first,
## then the bow lifts and the hull slides under, with steam where the hot
## boiler meets the water.
func _sink() -> void:
	if foe != null:
		foe.set_process(false)
	_set_overlay(null)
	var side := 1.0 if randf() < 0.5 else -1.0
	var tw := model.create_tween()
	tw.set_parallel(true)
	tw.tween_property(model, "position:y", -0.7, 1.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(model, "rotation:x", -0.3, 1.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(model, "rotation:z", 0.3 * side, 1.6).set_trans(Tween.TRANS_SINE)
	tw.chain().tween_property(model, "position:y", -7.5, 4.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(model, "rotation:x", -1.05, 3.4).set_trans(Tween.TRANS_SINE)
	tw.tween_property(model, "rotation:z", 0.55 * side, 4.2)
	tw.chain().tween_callback(model.queue_free)

	# On lava the hull burns as it goes under: flames along its length and
	# black smoke instead of steam.
	var lava: bool = terrain.biome["id"] == "ash"
	var steam := Fx.steam_trail(anchor, Vector3(0, 0.3, 0), 22, ground_r * (0.55 if lava else 0.4))
	steam.direction = Vector3(0, 1, 0)
	steam.spread = 35.0
	steam.initial_velocity_min = 1.5
	steam.initial_velocity_max = 4.0
	steam.lifetime = 2.0 if lava else 1.4
	steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	steam.emission_sphere_radius = ground_r * 0.5
	if lava:
		steam.color_ramp = Fx.smoke_ramp()
	_fade_out(steam, 5.4, 2.2)
	if lava:
		var fire := Fx.steam_trail(anchor, Vector3(0, 0.4, 0), 40, ground_r * 0.3)
		fire.material_override = M.furnace()
		fire.color_ramp = null
		fire.scale_amount_curve = Fx.shrink_curve()
		fire.direction = Vector3(0, 1, 0)
		fire.spread = 14.0
		fire.initial_velocity_min = 2.0
		fire.initial_velocity_max = 4.5
		fire.lifetime = 0.7
		fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		fire.emission_box_extents = Vector3(ground_r * 0.8, 0.15, ground_r * 0.3)
		_fade_out(fire, 5.6, 0.8)


## Stops a particle emitter after `burn` seconds and frees it once the last
## particles have gone.
func _fade_out(p: CPUParticles3D, burn: float, tail: float) -> void:
	var tw := p.create_tween()
	tw.tween_interval(burn)
	tw.tween_callback(func() -> void: p.emitting = false)
	tw.tween_interval(tail)
	tw.tween_callback(p.queue_free)


## Swaps the model for what is left of it. Called once, when destroyed.
func wreck() -> void:
	if not is_instance_valid(anchor):
		return
	if kind == "gunboat":
		_sink()
		return
	model.queue_free()
	if kind == "depot":
		Depots.ruin(anchor, terrain.biome["id"])
		return
	var r := ground_r
	var soot := M.metal("wreck", Color(0.07, 0.06, 0.06), 0.2, 0.9)
	if kind == "flak":
		# The tower's stump stays, so a wreck on a slope does not float.
		F.part(anchor, F.cyl(), M.metal("prop_brick", Color(0.34, 0.2, 0.15), 0.0, 0.9), Vector3(0, -1.8, 0), Vector3.ZERO, Vector3(4.4, 4.4, 4.4))
		F.part(anchor, F.cyl(), soot, Vector3(0, 0.42, 0), Vector3.ZERO, Vector3(3.9, 0.1, 3.9))
		F.part(anchor, F.cyl(), M.furnace(), Vector3(0.3, 0.46, -0.2), Vector3.ZERO, Vector3(1.6, 0.06, 1.3))
		var fsmoke := Fx.steam_trail(anchor, Vector3(0, 0.8, 0), 10, r * 0.35)
		fsmoke.direction = Vector3(0, 1, 0)
		fsmoke.spread = 18.0
		fsmoke.initial_velocity_min = 2.0
		fsmoke.initial_velocity_max = 4.0
		fsmoke.lifetime = 1.6
		fsmoke.color_ramp = Fx.smoke_ramp()
		return
	F.part(anchor, F.box(), soot, Vector3(0, 0.25, 0), Vector3(0, 23, 0), Vector3(r * 1.3, 0.5, r * 1.1))
	F.part(anchor, F.box(), soot, Vector3(r * 0.3, 0.5, -r * 0.2), Vector3(12, 60, 8), Vector3(r * 0.6, 0.8, r * 0.5))
	F.part(anchor, F.box(), M.furnace(), Vector3(0, 0.52, 0), Vector3(0, 23, 0), Vector3(r * 0.5, 0.06, r * 0.4))
	var smoke := Fx.steam_trail(anchor, Vector3(0, 0.8, 0), 10, r * 0.35)
	smoke.direction = Vector3(0, 1, 0)
	smoke.spread = 18.0
	smoke.initial_velocity_min = 2.0
	smoke.initial_velocity_max = 4.0
	smoke.lifetime = 1.6
	smoke.color_ramp = Fx.smoke_ramp()
