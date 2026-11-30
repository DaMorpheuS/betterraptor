extends Node3D
## A destroyable area of a staged boss: a gun battery or a boiler. It is its
## own target, but only takes damage once the boss stage opens it.

const F = preload("res://scripts/ship_factory.gd")
const M = preload("res://scripts/mats.gd")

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
var model: Node3D
var head: Node3D
var _meshes: Array = []
var _flash: float = 0.0


func setup(g, b, k: String, pos: Vector3, hp_v: float, first_shot: float) -> void:
	game = g
	boss = b
	kind = k
	position = pos
	max_hp = hp_v
	hp = hp_v
	cd = first_shot
	radius = 1.5 if k == "battery" else 1.7
	value = 30 if k == "battery" else 45
	model = Node3D.new()
	add_child(model)
	var iron := M.iron()
	var brass := M.brass()
	if k == "battery":
		F.part(model, F.cyl(), brass, Vector3(0, 0.15, 0), Vector3.ZERO, Vector3(2.5, 0.4, 2.5))
		head = Node3D.new()
		head.position = Vector3(0, 0.5, 0)
		model.add_child(head)
		F.part(head, F.sphere(), iron, Vector3.ZERO, Vector3.ZERO, Vector3(2.0, 1.4, 2.0))
		F.part(head, F.box(), M.furnace(), Vector3(0, 0.25, 0.86), Vector3.ZERO, Vector3(0.9, 0.16, 0.2))
		for s: float in [-1.0, 1.0]:
			F.cylz(head, M.steel(), Vector3(s * 0.42, 0.1, 1.4), 0.17, 1.7)
	else:
		F.part(model, F.cyl(), brass, Vector3(0, 0.1, 0), Vector3.ZERO, Vector3(2.9, 0.3, 2.9))
		F.part(model, F.capsule(), M.copper(), Vector3(0, 0.9, 0), Vector3.ZERO, Vector3(2.3, 1.0, 2.3))
		for y: float in [0.45, 1.3]:
			F.part(model, F.torus(), brass, Vector3(0, y, 0), Vector3.ZERO, Vector3(2.5, 1.2, 2.5))
		F.part(model, F.box(), M.furnace(), Vector3(0, 0.85, 1.1), Vector3.ZERO, Vector3(0.8, 0.5, 0.2))
		F.part(model, F.cyl(), iron, Vector3(0, 2.1, 0), Vector3.ZERO, Vector3(0.6, 0.8, 0.6))
	_meshes = F.collect_meshes(model)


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
	F.part(self, F.cyl(), soot, Vector3(0, 0.15, 0), Vector3.ZERO, Vector3(2.4, 0.4, 2.4))
	F.part(self, F.box(), soot, Vector3(0.3, 0.45, -0.2), Vector3(14, 50, 9), Vector3(1.3, 0.6, 1.0))
	F.part(self, F.box(), M.furnace(), Vector3(0, 0.37, 0), Vector3(0, 30, 0), Vector3(0.9, 0.05, 0.7))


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
	head.global_rotation = Vector3(0, atan2(aim.x, aim.z), 0)
	cd -= delta
	if cd > 0.0 or boss.rest > 1.5:
		return
	cd = 2.9 / boss._intensity()
	var side := Vector3(aim.z, 0, -aim.x) * 0.42
	for s: float in [-1.0, 1.0]:
		game.bullets.enemy_shot("orb", from + aim * 1.8 + side * s, aim * 9.0 * game.bullet_speed_mult, 10.0)
