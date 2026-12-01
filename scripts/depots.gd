extends RefCounted
## The depot of each biome (the building the player can destroy) and the
## ruin it leaves. Every depot stands on a deep plinth, so it never floats
## or sinks on sloping ground, and carries a brass cog so it reads as the
## same kind of target in every biome.

const F = preload("res://scripts/ship_factory.gd")
const K = preload("res://scripts/mesh_kit.gd")
const S = preload("res://scripts/scenery.gd")
const Fx = preload("res://scripts/fx.gd")

const PLINTH := 4.5

## Wall, roof and plinth material per biome.
const STYLE := {
	"forest": ["wood", "thatch", "stone"],
	"rust": ["adobe", "adobe", "adobe"],
	"sea": ["white", "tile", "stone"],
	"frost": ["stone", "slate", "stone"],
	"ash": ["iron", "iron", "basalt"],
	"city": ["brick", "slate", "brick_dark"],
}


class Rock extends Node3D:
	var t: float = 0.0

	func _process(delta: float) -> void:
		t += delta
		rotation.z = sin(t * 1.6) * 0.28


static func _box(p: Node3D, m: String, pos: Vector3, size: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	return F.part(p, F.box(), S.mat(m), pos, rot, size)


static func _cyl(p: Node3D, m: String, pos: Vector3, d: float, h: float, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	return F.part(p, F.cyl(), S.mat(m), pos, rot, Vector3(d, h, d))


static func _plinth(p: Node3D, m: String, w: float, d: float) -> void:
	_box(p, m, Vector3(0, -PLINTH * 0.5 + 0.15, 0), Vector3(w + 0.5, PLINTH + 0.3, d + 0.5))


static func _cog(p: Node3D, pos: Vector3, size: float, rot: Vector3 = Vector3.ZERO) -> Node3D:
	var spin := S.Spin.new()
	spin.position = pos
	spin.rotation_degrees = rot
	spin.speed = 0.7
	p.add_child(spin)
	F.part(spin, K.gear(12, size / 14.0, 0.18, size * 0.2), S.mat("brass"))
	return spin


static func _smoke(p: Node3D, pos: Vector3, size: float, dark: bool) -> void:
	var s := Fx.steam_trail(p, pos, 8, size)
	s.direction = Vector3(0, 1, 0)
	s.spread = 14.0
	s.initial_velocity_min = 1.5
	s.initial_velocity_max = 3.2
	s.lifetime = 1.8
	if dark:
		s.color_ramp = Fx.smoke_ramp()


static func build(biome: String) -> Node3D:
	var p := Node3D.new()
	var st: Array = STYLE[biome]
	match biome:
		"forest":
			# Sawmill: log walls, a water wheel that turns, stacked logs.
			_plinth(p, st[2], 4.6, 3.6)
			_box(p, "wood", Vector3(0, 1.2, 0), Vector3(4.6, 2.4, 3.6))
			for i in 5:
				_box(p, "bark", Vector3(0, 0.3 + i * 0.5, 1.82), Vector3(4.7, 0.12, 0.06))
			S._roof(p, "thatch", Vector3(0, 3.15, 0), Vector3(5.1, 1.6, 4.2))
			S._stack(p, Vector3(-1.4, 2.4, -0.9), 0.6, 2.2, "stone")
			var wheel := S.Spin.new()
			wheel.position = Vector3(2.75, 1.0, 0.2)
			wheel.rotation.z = PI * 0.5
			wheel.speed = 1.1
			p.add_child(wheel)
			F.part(wheel, F.torus(), S.mat("wood"), Vector3.ZERO, Vector3.ZERO, Vector3(3.0, 1.4, 3.0))
			for i in 8:
				_box(wheel, "bark", Vector3.ZERO, Vector3(2.7, 0.3, 0.1), Vector3(0, i * 22.5, 0))
			for i in 3:
				_cyl(p, "bark", Vector3(-3.0, 0.3 + (0.45 if i == 2 else 0.0), -0.6 + (i % 2) * 0.55 + (0.27 if i == 2 else 0.0)), 0.5, 2.6, Vector3(90, 0, 0))
			_cog(p, Vector3(0.6, 3.3, 1.2), 1.5, Vector3(52, 0, 0))
		"rust":
			# Pump station: adobe block, copper tank, a nodding pump beam.
			_plinth(p, st[2], 4.4, 3.8)
			_box(p, "adobe", Vector3(0, 1.1, 0), Vector3(4.4, 2.2, 3.8))
			_box(p, "adobe", Vector3(0, 2.35, 0), Vector3(4.7, 0.3, 4.1))
			_box(p, "soot", Vector3(0, 2.42, 0), Vector3(4.0, 0.2, 3.4))
			_cyl(p, "copper", Vector3(-1.0, 3.1, -0.5), 1.9, 1.4)
			F.part(p, F.sphere(), S.mat("copper"), Vector3(-1.0, 3.8, -0.5), Vector3.ZERO, Vector3(1.9, 0.9, 1.9))
			F.part(p, F.torus(), S.mat("brass"), Vector3(-1.0, 3.2, -0.5), Vector3.ZERO, Vector3(2.25, 1.0, 2.25))
			_box(p, "iron", Vector3(3.0, 1.5, 0.6), Vector3(0.3, 3.0, 0.3))
			var beam := Rock.new()
			beam.position = Vector3(3.0, 3.0, 0.6)
			p.add_child(beam)
			_box(beam, "rust", Vector3.ZERO, Vector3(3.4, 0.28, 0.3))
			_box(beam, "iron", Vector3(1.7, -0.35, 0), Vector3(0.5, 0.9, 0.4))
			_box(beam, "iron", Vector3(-1.7, -0.6, 0), Vector3(0.12, 1.4, 0.12))
			S._tube(p, "rust", [Vector3(2.2, 0.4, 1.0), Vector3(2.9, 0.4, 1.6), Vector3(4.2, 0.2, 1.6), Vector3(5.0, -0.6, 1.6)], 0.22)
			S._windows(p, 4.4, 0.5, 3.8, 1.2)
			_cog(p, Vector3(1.0, 2.6, 0.9), 1.5)
		"sea":
			# Dock warehouse: white boards, red tiles, a crane and barrels.
			_plinth(p, st[2], 4.6, 3.6)
			_box(p, "white", Vector3(0, 1.2, 0), Vector3(4.6, 2.4, 3.6))
			S._roof(p, "tile", Vector3(0, 3.1, 0), Vector3(5.0, 1.5, 4.1))
			_box(p, "bark", Vector3(0, 0.9, 1.82), Vector3(1.5, 1.8, 0.08))
			_box(p, "iron", Vector3(3.0, 2.0, -0.6), Vector3(0.3, 4.0, 0.3))
			_box(p, "wood", Vector3(3.9, 3.9, 0.3), Vector3(0.24, 0.24, 4.0), Vector3(-14, 28, 0))
			_box(p, "iron", Vector3(4.75, 2.9, 1.9), Vector3(0.05, 1.9, 0.05))
			_box(p, "wood", Vector3(4.75, 1.8, 1.9), Vector3(0.7, 0.6, 0.7))
			for i in 4:
				_cyl(p, "copper", Vector3(-3.0 - 0.75 * (i % 2), 0.5, -0.4 + 0.8 * (i >> 1)), 0.7, 1.0)
			S._windows(p, 4.6, 0.5, 3.6, 1.5)
			_cog(p, Vector3(0, 3.25, 1.15), 1.5, Vector3(54, 0, 0))
		"frost":
			# Boiler house: stone, a steep snowed-in roof, a lagged boiler.
			_plinth(p, st[2], 4.2, 3.6)
			_box(p, "stone", Vector3(0, 1.2, 0), Vector3(4.2, 2.4, 3.6))
			S._roof(p, "slate", Vector3(0, 3.5, 0), Vector3(4.7, 2.3, 4.1))
			S._roof(p, "snow", Vector3(0, 3.72, 0), Vector3(3.9, 2.0, 4.2))
			_cyl(p, "copper", Vector3(3.3, 1.0, 0), 1.8, 3.8, Vector3(90, 0, 0))
			for z in [-1.3, 0.0, 1.3]:
				F.part(p, F.torus(), S.mat("brass"), Vector3(3.3, 1.0, z), Vector3(90, 0, 0), Vector3(2.2, 1.0, 2.2))
			F.part(p, F.sphere(), S.mat("snow"), Vector3(3.3, 1.85, 0), Vector3.ZERO, Vector3(1.5, 0.5, 3.6))
			_box(p, "stone", Vector3(3.3, -0.2, 0), Vector3(1.4, 1.0, 3.2))
			S._stack(p, Vector3(-1.2, 2.4, -0.8), 0.8, 3.4)
			_smoke(p, Vector3(-1.2, 6.0, -0.8), 0.3, false)
			S._tube(p, "copper", [Vector3(2.1, 1.6, 0.8), Vector3(2.5, 2.3, 0.8), Vector3(3.3, 2.3, 0.8), Vector3(3.3, 1.9, 0.8)], 0.16)
			S._windows(p, 4.2, 0.5, 3.6, 1.3)
			_cog(p, Vector3(0, 1.9, 1.86), 1.4, Vector3(90, 0, 0))
		"ash":
			# Blast furnace: a plated stack with glowing bands and a hot main.
			_plinth(p, st[2], 4.4, 4.0)
			_box(p, "iron", Vector3(0, 0.5, 0), Vector3(4.4, 1.0, 4.0))
			var cone := CylinderMesh.new()
			cone.top_radius = 0.3
			cone.bottom_radius = 0.5
			cone.height = 1.0
			F.part(p, cone, S.mat("iron"), Vector3(0, 3.0, 0), Vector3.ZERO, Vector3(3.6, 4.2, 3.6))
			for y in [1.3, 2.7, 4.1]:
				var rr: float = lerpf(3.7, 2.4, (y - 0.9) / 4.2)
				F.part(p, F.torus(), S.mat("ember" if y < 2.0 else "brass"), Vector3(0, y, 0), Vector3.ZERO, Vector3(rr * 1.16, 1.0, rr * 1.16))
			_cyl(p, "ember", Vector3(0, 5.12, 0), 1.9, 0.06)
			_smoke(p, Vector3(0, 5.6, 0), 0.4, true)
			S._tube(p, "rust", [Vector3(1.4, 4.0, 0), Vector3(2.8, 4.4, 0.3), Vector3(3.3, 2.5, 0.5), Vector3(3.3, 0.2, 0.5)], 0.3)
			_box(p, "rust", Vector3(-2.3, 2.4, 0.6), Vector3(0.5, 0.25, 5.4), Vector3(48, 90, 0))
			_box(p, "ember", Vector3(0.6, 0.35, 2.02), Vector3(1.0, 0.5, 0.06))
			_cog(p, Vector3(-1.2, 1.25, 1.2), 1.5)
		_:
			# City works: brick, saw-tooth roof lights, a tall stack.
			_plinth(p, st[2], 4.8, 3.8)
			_box(p, "brick", Vector3(0, 1.25, 0), Vector3(4.8, 2.5, 3.8))
			for i in 3:
				S._roof(p, "slate", Vector3(-1.6 + i * 1.6, 2.95, 0), Vector3(1.6, 0.9, 3.8), Vector3.ZERO, 0.0)
				_box(p, "win", Vector3(-2.38 + i * 1.6, 2.9, 0), Vector3(0.05, 0.6, 3.2))
			S._stack(p, Vector3(1.6, 0.0, -2.6), 1.0, 6.4)
			_smoke(p, Vector3(1.6, 6.8, -2.6), 0.35, true)
			S._tube(p, "copper", [Vector3(-2.4, 0.6, 1.0), Vector3(-3.0, 0.6, 1.0), Vector3(-3.0, 2.0, 1.0), Vector3(-2.4, 2.0, 1.0)], 0.16)
			S._windows(p, 4.8, 0.6, 3.8, 1.3)
			_cog(p, Vector3(0, 1.5, 1.95), 1.7, Vector3(90, 0, 0))
	return p


## What is left after the depot is destroyed: broken walls on the same
## plinth, rubble, a toppled stack, embers and smoke.
static func ruin(p: Node3D, biome: String) -> void:
	var st: Array = STYLE[biome]
	var wall: String = st[0]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(p.global_position)
	var w := 4.5
	var d := 3.7
	_plinth(p, st[2], w, d)
	_box(p, "soot", Vector3(0, 0.33, 0), Vector3(w - 0.3, 0.08, d - 0.3))
	# Wall stubs of uneven height round the floor.
	for side in 4:
		var along: float = w if side < 2 else d
		var n: int = 5
		for i in n:
			var hh: float = rng.randf_range(0.25, 2.3) if rng.randf() < 0.8 else 0.0
			if hh <= 0.0:
				continue
			var a: float = (float(i) + 0.5) / n * along - along * 0.5
			var m: String = wall if rng.randf() < 0.7 else "soot"
			if side < 2:
				_box(p, m, Vector3(a, 0.3 + hh * 0.5, (d * 0.5 - 0.15) * (1 if side == 0 else -1)), Vector3(along / n, hh, 0.3))
			else:
				_box(p, m, Vector3((w * 0.5 - 0.15) * (1 if side == 2 else -1), 0.3 + hh * 0.5, a), Vector3(0.3, hh, along / n))
	# Rubble thrown inside and out.
	for i in 12:
		var pos := Vector3(rng.randf_range(-w * 0.8, w * 0.8), 0.45, rng.randf_range(-d * 0.8, d * 0.8))
		if absf(pos.x) > w * 0.5 or absf(pos.z) > d * 0.5:
			pos.y = -0.2
		var s := rng.randf_range(0.3, 0.8)
		_box(p, wall if i % 3 else st[1], pos, Vector3(s, s * 0.6, s * 0.8), Vector3(rng.randf_range(-30, 30), rng.randf_range(0, 180), rng.randf_range(-30, 30)))
	# Charred roof beams lying across the floor.
	for i in 3:
		_box(p, "char", Vector3(rng.randf_range(-1.0, 1.0), 0.6 + i * 0.12, rng.randf_range(-1.0, 1.0)), Vector3(0.2, 0.2, rng.randf_range(2.5, 4.2)),
			Vector3(rng.randf_range(-12, 12), rng.randf_range(0, 180), 0))
	for i in 2:
		_box(p, "ember", Vector3(rng.randf_range(-1.2, 1.2), 0.39, rng.randf_range(-0.9, 0.9)), Vector3(rng.randf_range(0.6, 1.3), 0.04, rng.randf_range(0.5, 1.0)), Vector3(0, rng.randf_range(0, 90), 0))
	# One recognisable piece of what stood here.
	match biome:
		"forest":
			F.part(p, F.torus(), S.mat("wood"), Vector3(2.9, -0.1, 0.4), Vector3(14, 0, 8), Vector3(3.0, 1.4, 3.0))
		"rust":
			F.part(p, F.sphere(), S.mat("copper"), Vector3(-0.8, 0.6, -0.3), Vector3(30, 0, 20), Vector3(1.9, 1.2, 1.9))
			_box(p, "rust", Vector3(3.0, 0.1, 0.9), Vector3(3.4, 0.28, 0.3), Vector3(0, 30, 12))
		"sea":
			_box(p, "wood", Vector3(3.2, 0.0, 0.8), Vector3(0.24, 0.24, 4.0), Vector3(6, 40, 0))
			_cyl(p, "copper", Vector3(-3.1, 0.1, 0.2), 0.7, 1.0, Vector3(90, 30, 0))
		"frost":
			_cyl(p, "copper", Vector3(3.3, 0.7, 0), 1.8, 3.4, Vector3(90, 14, 6))
			_box(p, "soot", Vector3(3.3, 1.5, 0.3), Vector3(1.0, 0.3, 1.4), Vector3(0, 14, 0))
		"ash":
			_cyl(p, "iron", Vector3(0, 1.0, 0), 3.5, 1.4)
			_cyl(p, "ember", Vector3(0, 1.72, 0), 3.0, 0.06)
		_:
			F.part(p, K.gear(12, 1.7 / 14.0, 0.18, 0.34), S.mat("brass"), Vector3(0.4, 0.5, 2.3), Vector3(14, 0, 0))
	if biome != "ash":
		_cyl(p, "brick_dark" if biome != "frost" else "stone", Vector3(-2.2, 0.0, -1.6), 0.8, 3.6, Vector3(84, rng.randf_range(20, 70), 0))
	_smoke(p, Vector3(0, 0.9, 0), 0.7, true)
