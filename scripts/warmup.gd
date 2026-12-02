extends Node
## One-time shader warm-up shown at startup. Draws the title backdrop and one of
## everything a sector can show behind an opaque cover, so the graphics driver
## compiles its shaders here instead of freezing the game mid-flight. The driver
## caches the result, so later launches pass through almost instantly.

signal finished

const Game = preload("res://scripts/game.gd")
const Enemy = preload("res://scripts/enemy.gd")
const Bullets = preload("res://scripts/bullets.gd")
const Ground = preload("res://scripts/ground.gd")
const Boss = preload("res://scripts/boss.gd")
const Ship = preload("res://scripts/clockwork_ship.gd")
const M = preload("res://scripts/mats.gd")
const UI = preload("res://scripts/ui.gd")
const Scenery = preload("res://scripts/scenery.gd")
const Depots = preload("res://scripts/depots.gd")
const Look = preload("res://scripts/ground_look.gd")
const LevelGen = preload("res://scripts/level_gen.gd")

const MIN_FRAMES := 8
const QUIET_FRAMES := 12
const MAX_FRAMES := 600

var build_hangar: Callable
var build_dock: Callable


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var cover := ColorRect.new()
	cover.color = Color(0.05, 0.035, 0.03)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(cover)
	var text := UI.label("STOKING THE BOILERS\n\nPreparing shaders. The first launch takes the longest.", 26, UI.BRASS)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.add_child(text)
	_run.call_deferred()


func _run() -> void:
	# Let the cover reach the screen before the heavy frames start.
	await get_tree().process_frame
	await get_tree().process_frame

	if build_hangar.is_valid():
		var hangar: Node3D = build_hangar.call()
		add_child(hangar)
		await _settle()
		hangar.queue_free()
		await get_tree().process_frame

	# The drydock, with the ship standing on its wheels.
	if build_dock.is_valid():
		var dock: Node3D = build_dock.call()
		add_child(dock)
		dock.skip()
		await _settle()
		dock.queue_free()
		await get_tree().process_frame

	var game := _build_sector()
	await _settle()
	game.queue_free()
	await get_tree().process_frame

	# Every other biome as a real sector: its terrain, water and scenery are
	# then drawn with the same meshes and batches as in play. A stand-in
	# mesh is not enough, because the renderer compiles per kind of mesh.
	for i in range(1, Run.MAX_SECTORS):
		Run.sector = i
		var other: Node3D = Game.new()
		other.process_mode = Node.PROCESS_MODE_DISABLED
		add_child(other)
		await _settle()
		other.queue_free()
		await get_tree().process_frame
	Run.sector = Run.start_sector

	if Run.perf:
		print("PERF warm-up done, compiled=%d" % Run.compiled())
	finished.emit()
	queue_free()


## A real sector, frozen, with one of every ship, shot, pickup and effect in view.
func _build_sector() -> Node3D:
	Run.new_run()
	var game: Node3D = Game.new()
	game.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(game)

	var kinds: Array = Enemy.STATS.keys()
	for i in kinds.size():
		var x: float = lerpf(-11.0, 11.0, float(i) / maxf(1.0, kinds.size() - 1.0))
		var e = game.spawn_enemy(kinds[i], Vector3(x, 0, -1.0))
		if i % 2 == 0:
			e._set_overlay(M.flash())

	game._spawn_boss()
	game.boss.position = Vector3(-14.0, 0, game.top_z + 5.0)
	# One of every other boss type too, with the Citadel's shield showing.
	var brng := RandomNumberGenerator.new()
	for d in range(1, Boss.TYPES.size()):
		var b: Node3D = Boss.new()
		game.add_child(b)
		b.setup(game, brng, d)
		b.position = Vector3(-14.0 + 5.6 * d, 0, game.top_z + (5.0 if d % 2 == 0 else 11.0))
		if b.bubble != null:
			b.bubble.visible = true
		b.place_visual()
		# Hatches open, so the Fortress's flames are drawn too.
		b.model.process_mode = Node.PROCESS_MODE_ALWAYS
		b.model.charge = 1.0
	game.bullets.enemy_seeker(Vector3(-2.0, 0, 4.0), Vector3(0, 0, 0.01), 0.0)

	# The player ship with every weapon part fitted and firing.
	var all := {}
	for id: String in Ship.WEAPON_IDS:
		all[id] = 3
	var armed: Node3D = Ship.new()
	armed.set_weapons(all)
	armed.position = Vector3(6.0, 0, 6.0)
	armed.process_mode = Node.PROCESS_MODE_ALWAYS
	game.add_child(armed)
	for id: String in Ship.WEAPON_IDS:
		armed.fired(id)

	# Ground targets, lifted clear of the terrain so each one is in view.
	var grng := RandomNumberGenerator.new()
	var gkinds: Array = Ground.STATS.keys()
	for i in gkinds.size():
		var anchor := Node3D.new()
		anchor.position = Vector3(lerpf(-11.0, 11.0, float(i) / maxf(1.0, gkinds.size() - 1.0)), -8.0, -8.0)
		game.terrain.add_child(anchor)
		game.spawn_ground(gkinds[i], anchor, 0, grng)

	# The scenery, depot and ruin of every biome, and each biome's ground
	# and water (one shader each, but drawn once per biome to be sure).
	var skinds: Array = Scenery.all_kinds()
	for i in skinds.size():
		var mi := MeshInstance3D.new()
		mi.mesh = Scenery.mesh(skinds[i])
		mi.position = Vector3(-12.0 + (i % 9) * 3.0, -9.0, -6.0 + (i / 9) * 4.0)
		mi.scale = Vector3.ONE * 0.4
		game.add_child(mi)
	for i in LevelGen.ORDER.size():
		var id: String = LevelGen.ORDER[i]
		var d: Node3D = Depots.build(id)
		d.position = Vector3(-12.0 + i * 4.5, -9.0, 8.0)
		d.scale = Vector3.ONE * 0.5
		game.add_child(d)
		var r := Node3D.new()
		r.position = Vector3(-12.0 + i * 4.5, -9.0, 12.0)
		r.scale = Vector3.ONE * 0.5
		game.add_child(r)
		Depots.ruin(r, id)
		for kind in 2:
			if kind == 1 and float(LevelGen.BIOMES[id]["water"]) <= 0.0:
				continue
			var q := MeshInstance3D.new()
			q.mesh = PlaneMesh.new()
			q.material_override = Look.ground(id, 0.3) if kind == 0 else Look.water(id)
			q.position = Vector3(-12.0 + i * 3.0, -8.0 + kind * 0.5, 15.0)
			game.add_child(q)
	for m in ["ice", "beam", "fireball"]:
		Scenery.F.part(game, Scenery.F.sphere(), Scenery.mat(m), Vector3(-10.0, -6.0, 2.0))

	var looks: Array = Bullets.LOOK.keys()
	for i in looks.size():
		var x: float = lerpf(-9.0, 9.0, float(i) / maxf(1.0, looks.size() - 1.0))
		game.bullets._make(looks[i], Vector3(x, 0, 3.0), Vector3(0, 0, -1), 0.0)

	var types: Array = ["cog", "repair", "bomb"]
	for i in types.size():
		game._spawn_pickup(Vector3(-4.0 + 4.0 * i, 0, 5.0), types[i], 0)

	# Effects must keep running while the rest of the sector stands still.
	game.fx.process_mode = Node.PROCESS_MODE_ALWAYS
	game.fx.explosion(Vector3(-6, 0, 1.0), 1.5)
	game.fx.spark(Vector3(-2, 0, 1.0))
	game.fx.lightning(Vector3(1, 0, 1.0), Vector3(5, 0, 0.0))
	game.fx.shockwave(Vector3(7, 0, 1.0), Color(0.4, 0.95, 1.0), 6.0)
	game.fx.firework(Vector3(-9, 0, 4.0), Vector3(-9, 0, 2.0), Color(1.0, 0.35, 0.6))
	return game


## Wait until the renderer has stopped compiling pipelines for a few frames.
func _settle() -> void:
	var last := -1
	var quiet := 0
	for i in MAX_FRAMES:
		await get_tree().process_frame
		var now := _compiled()
		quiet = quiet + 1 if now == last else 0
		last = now
		if i >= MIN_FRAMES and quiet >= QUIET_FRAMES:
			return


func _compiled() -> int:
	return Run.compiled()
