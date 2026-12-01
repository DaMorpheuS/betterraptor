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

const MIN_FRAMES := 8
const QUIET_FRAMES := 5
const MAX_FRAMES := 600

var build_hangar: Callable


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

	var game := _build_sector()
	await _settle()
	game.queue_free()
	await get_tree().process_frame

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
	var n := 0
	for what in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		n += RenderingServer.get_rendering_info(what)
	return n
