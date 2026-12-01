extends Node3D
## A tour of the six biomes: `-- --start=biomes`. Each one is shown for
## EACH seconds, first from a low angle, then from the game's own camera.
## A depot and its ruin stand side by side in view.

const LevelGen = preload("res://scripts/level_gen.gd")
const Terrain = preload("res://scripts/terrain.gd")
const Game = preload("res://scripts/game.gd")
const Depots = preload("res://scripts/depots.gd")
const UI = preload("res://scripts/ui.gd")

const EACH := 8.0

var t: float = 0.0
var cur: int = -1
var holder: Node3D
var terrain
var cam: Camera3D
var label: Label


func _ready() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	label = UI.label("", 30, UI.BRASS)
	label.position = Vector2(24, 16)
	layer.add_child(label)


func _show(i: int) -> void:
	if holder != null:
		holder.queue_free()
	holder = Node3D.new()
	add_child(holder)
	var id: String = LevelGen.ORDER[i]
	var biome: Dictionary = LevelGen.BIOMES[id]
	Game.build_world(holder, biome)
	terrain = Terrain.new()
	holder.add_child(terrain)
	var spots := {0: [Vector3(-5.5, 0, -40.0), Vector3(5.5, 0, -40.0)], 1: [Vector3(-4.0, 0, -6.0), Vector3(7.0, 0, -6.0), Vector3(-6.0, 0, -30.0), Vector3(5.0, 0, -30.0)]}
	terrain.keep_clear = spots
	terrain.setup(biome, 1234 + i * 7, 34.0)
	# The drifting clouds would hide the low view.
	for c in terrain.clouds:
		c["node"].visible = false
	cam = Camera3D.new()
	cam.fov = 35.0
	cam.far = 260.0
	holder.add_child(cam)
	cam.make_current()
	label.text = "%d  %s" % [i + 1, biome["title"]]
	# A depot and its ruin side by side, a few times along the way.
	for c: int in spots:
		var node: Node3D = terrain.chunks[c]["node"]
		var list: Array = spots[c]
		for n in list.size():
			var at: Vector3 = list[n]
			var dry := true
			for o in [Vector2(0, 0), Vector2(-3, -2), Vector2(3, -2), Vector2(-3, 2), Vector2(3, 2)]:
				if terrain.is_water(c, at.x + o.x, at.z + o.y):
					dry = false
				at.y = maxf(at.y if o != Vector2.ZERO else -INF, terrain.y_at(c, at.x + o.x, at.z + o.y))
			if not dry:
				continue
			var anchor := Node3D.new()
			anchor.position = at
			node.add_child(anchor)
			if n % 2 == 0:
				anchor.add_child(Depots.build(id))
			else:
				Depots.ruin(anchor, id)


func _process(delta: float) -> void:
	t += delta
	var i: int = int(t / EACH)
	if i >= LevelGen.ORDER.size():
		get_tree().quit()
		return
	if i != cur:
		cur = i
		_show(i)
	terrain.tick(delta)
	var k: float = fmod(t, EACH) / EACH
	if k < 0.55:
		var a: float = k / 0.55
		cam.position = Vector3(lerpf(-10.0, 10.0, a), Terrain.BASE_Y + 19.0, 24.0)
		cam.look_at(Vector3(lerpf(-3.0, 3.0, a), Terrain.BASE_Y, -4.0))
	else:
		cam.transform = Transform3D(Basis.looking_at(Game.CAM_TARGET - Game.CAM_POS, Vector3.UP), Game.CAM_POS)
