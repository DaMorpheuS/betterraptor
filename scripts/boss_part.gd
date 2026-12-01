extends Node3D
## A destroyable area of a staged boss: a gun battery or a boiler. It is its
## own target, but only takes damage once the boss stage opens it.

const F = preload("res://scripts/ship_factory.gd")
const M = preload("res://scripts/mats.gd")
const Bosses = preload("res://scripts/clockwork_bosses.gd")

var game
var boss
var kind: String = "battery"
var hp: float = 1.0
var max_hp: float = 1.0
var radius: float = 1.5
var value: int = 30
var ram: float = 0.0
var alive: bool = true
var is_boss: bool = false
var is_part: bool = true
var is_ground: bool = false
## True while the boss keeps this area closed: shots do nothing to it.
var armoured: bool = true
var cd: float = 1.0
var model
## What the model and its wreck hang under: this node, or a node inside
## the boss's sunk visuals.
var holder: Node3D
var _meshes: Array = []
var _flash: float = 0.0


func setup(g, b, k: String, pos: Vector3, hp_v: float, first_shot: float) -> void:
	game = g
	boss = b
	kind = k
	position = pos
	max_hp = hp_v * Run.hp_mult()
	hp = max_hp
	cd = first_shot
	radius = 1.5 if k == "battery" else 1.7
	value = 30 if k == "battery" else 45
	holder = self
	model = Bosses.new(k, b.model.accent)
	model.rotation.y = PI
	add_child(model)
	_meshes = F.collect_meshes(model)


## Moves what is drawn into the boss's sunk visuals, at this part's place.
func sink_into(sink: Node3D) -> void:
	holder = Node3D.new()
	holder.position = position
	sink.add_child(holder)
	remove_child(model)
	holder.add_child(model)


func hit_test(p: Vector3, r: float) -> bool:
	var g := global_position
	var dx := p.x - g.x
	var dz := p.z - g.z
	var rr := radius + r
	return dx * dx + dz * dz < rr * rr


func take_damage(d: float) -> void:
	if not alive or armoured or boss.state != 1:
		return
	hp -= d
	_flash = 0.06
	_set_overlay(M.flash())
	if hp <= 0.0:
		hp = 0.0
		alive = false
		_wreck()
		boss.on_part_destroyed(self)


func _set_overlay(mat: Material) -> void:
	for m in _meshes:
		if is_instance_valid(m):
			m.material_overlay = mat


func _wreck() -> void:
	var g := global_position
	var pos := Vector3(g.x, 0.0, g.z)
	Run.kills += 1
	Run.score += value * 10
	game.fx.explosion(pos, 2.2)
	game.add_shake(0.6)
	Sfx.play("boom", -3.0)
	game._drop_cogs(pos, value)
	model.queue_free()
	_meshes.clear()
	var soot := M.metal("wreck", Color(0.07, 0.06, 0.06), 0.2, 0.9)
	F.part(holder, F.cyl(), soot, Vector3(0, 0.15, 0), Vector3.ZERO, Vector3(2.4, 0.4, 2.4))
	F.part(holder, F.box(), soot, Vector3(0.3, 0.45, -0.2), Vector3(14, 50, 9), Vector3(1.3, 0.6, 1.0))
	F.part(holder, F.box(), M.furnace(), Vector3(0, 0.37, 0), Vector3(0, 30, 0), Vector3(0.9, 0.05, 0.7))


func tick(delta: float) -> void:
	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			_set_overlay(null)
	if kind != "battery" or armoured or boss.state != 1 or not game.player.alive:
		return
	var g := global_position
	var from := Vector3(g.x, 0.0, g.z)
	var aim: Vector3 = game.player.position - from
	aim.y = 0.0
	aim = aim.normalized() if aim.length() > 0.01 else Vector3(0, 0, 1)
	model.aim = atan2(aim.x, aim.z) - holder.global_rotation.y
	cd -= delta
	if cd > 0.0 or boss.rest > 1.5:
		return
	# Six batteries share the fire four used to give.
	cd = 5.0 / boss._intensity()
	model.fired()
	var side := Vector3(aim.z, 0, -aim.x) * 0.42
	for s: float in [-1.0, 1.0]:
		game.bullets.enemy_shot("orb", from + aim * 2.3 + side * s, aim * 9.0 * game.bullet_speed_mult, 10.0)
