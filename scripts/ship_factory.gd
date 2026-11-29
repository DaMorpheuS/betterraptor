extends RefCounted
## Builds every ship out of primitive meshes. Models are authored facing -Z
## (up the screen); enemy models are turned around to face the player.

const M = preload("res://scripts/mats.gd")
const Spinner = preload("res://scripts/spinner.gd")

static var _m: Dictionary = {}


static func box() -> Mesh:
	if not _m.has("box"):
		_m["box"] = BoxMesh.new()
	return _m["box"]


static func cyl() -> Mesh:
	if not _m.has("cyl"):
		var c := CylinderMesh.new()
		c.height = 1.0
		c.radial_segments = 14
		c.rings = 1
		_m["cyl"] = c
	return _m["cyl"]


static func cone() -> Mesh:
	if not _m.has("cone"):
		var c := CylinderMesh.new()
		c.height = 1.0
		c.top_radius = 0.0
		c.radial_segments = 14
		c.rings = 1
		_m["cone"] = c
	return _m["cone"]


static func sphere() -> Mesh:
	if not _m.has("sphere"):
		var s := SphereMesh.new()
		s.radial_segments = 18
		s.rings = 9
		_m["sphere"] = s
	return _m["sphere"]


static func capsule() -> Mesh:
	if not _m.has("capsule"):
		var c := CapsuleMesh.new()
		c.radial_segments = 14
		c.rings = 5
		_m["capsule"] = c
	return _m["capsule"]


static func torus() -> Mesh:
	if not _m.has("torus"):
		var t := TorusMesh.new()
		t.inner_radius = 0.36
		t.outer_radius = 0.5
		t.rings = 24
		t.ring_segments = 8
		_m["torus"] = t
	return _m["torus"]


static func part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO,
		rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	parent.add_child(mi)
	return mi


## Cylinder lying along the Z axis.
static func cylz(parent: Node3D, mat: Material, pos: Vector3, radius: float, length: float) -> MeshInstance3D:
	return part(parent, cyl(), mat, pos, Vector3(90, 0, 0), Vector3(radius * 2.0, length, radius * 2.0))


## Cone lying along Z. dir = -1 points the tip up the screen, +1 down.
static func conez(parent: Node3D, mat: Material, pos: Vector3, radius: float, length: float, dir: float = -1.0) -> MeshInstance3D:
	return part(parent, cone(), mat, pos, Vector3(90.0 * dir, 0, 0), Vector3(radius * 2.0, length, radius * 2.0))


## Horizontal rotor, seen as a spinning cross from above.
static func rotor(parent: Node3D, pos: Vector3, radius: float, mat: Material, spd: float = 24.0) -> Node3D:
	var s := Spinner.new()
	s.position = pos
	s.axis = Vector3.UP
	s.speed = spd
	parent.add_child(s)
	part(s, box(), mat, Vector3.ZERO, Vector3.ZERO, Vector3(radius * 2.0, 0.05, 0.16))
	part(s, box(), mat, Vector3.ZERO, Vector3(0, 90, 0), Vector3(radius * 2.0, 0.05, 0.16))
	part(s, cyl(), mat, Vector3.ZERO, Vector3.ZERO, Vector3(0.22, 0.16, 0.22))
	return s


## Propeller spinning around the flight axis.
static func prop(parent: Node3D, pos: Vector3, radius: float, mat: Material, spd: float = 30.0) -> Node3D:
	var s := Spinner.new()
	s.position = pos
	s.axis = Vector3(0, 0, 1)
	s.speed = spd
	parent.add_child(s)
	part(s, box(), mat, Vector3.ZERO, Vector3.ZERO, Vector3(radius * 2.0, 0.14, 0.05))
	part(s, box(), mat, Vector3.ZERO, Vector3(0, 0, 90), Vector3(radius * 2.0, 0.14, 0.05))
	return s


static func collect_meshes(root: Node, out: Array = []) -> Array:
	for c in root.get_children():
		if c is MeshInstance3D:
			out.append(c)
		collect_meshes(c, out)
	return out


# ---------------------------------------------------------------- player

static func player_ship() -> Node3D:
	var r := Node3D.new()
	var brass := M.brass()
	var copper := M.copper()
	var iron := M.iron()
	var aether := M.aether()

	# Fuselage with copper nose and banding.
	part(r, capsule(), brass, Vector3.ZERO, Vector3(90, 0, 0), Vector3(0.8, 1.35, 0.62))
	conez(r, copper, Vector3(0, 0, -1.7), 0.3, 1.0, -1.0)
	cylz(r, copper, Vector3(0, 0, -0.75), 0.42, 0.12)
	cylz(r, copper, Vector3(0, 0, 0.55), 0.42, 0.12)

	for s: float in [-1.0, 1.0]:
		# Swept wing, leading-edge pipe, wingtip pod.
		part(r, box(), brass, Vector3(s * 1.05, -0.05, 0.35), Vector3(0, s * -14.0, 0), Vector3(1.7, 0.1, 0.9))
		part(r, cyl(), copper, Vector3(s * 1.05, 0.03, -0.08), Vector3(0, s * -14.0, 90), Vector3(0.12, 1.7, 0.12))
		cylz(r, iron, Vector3(s * 1.9, -0.02, 0.55), 0.17, 1.3)
		conez(r, copper, Vector3(s * 1.9, -0.02, -0.28), 0.17, 0.36, -1.0)
		# Engine nacelle with aether exhaust.
		cylz(r, iron, Vector3(s * 0.62, -0.08, 1.0), 0.27, 1.0)
		cylz(r, aether, Vector3(s * 0.62, -0.08, 1.53), 0.2, 0.08)
		# Gun barrels.
		cylz(r, iron, Vector3(s * 0.45, 0.02, -1.0), 0.07, 0.9)
		# Tailplane.
		part(r, box(), brass, Vector3(s * 0.6, 0.0, 1.3), Vector3(0, s * -10.0, 0), Vector3(0.85, 0.08, 0.45))
		# Smokestack.
		part(r, cyl(), iron, Vector3(s * 0.24, 0.4, 0.35), Vector3.ZERO, Vector3(0.14, 0.36, 0.14))

	# Cockpit, dorsal fin, pusher propeller.
	part(r, sphere(), M.glass(), Vector3(0, 0.3, -0.45), Vector3.ZERO, Vector3(0.48, 0.4, 0.95))
	part(r, box(), copper, Vector3(0, 0.42, 1.0), Vector3.ZERO, Vector3(0.07, 0.6, 0.75))
	prop(r, Vector3(0, 0, 1.42), 0.5, iron)
	return r


# ---------------------------------------------------------------- enemies

static func enemy_model(kind: String) -> Node3D:
	var r := Node3D.new()
	var iron := M.iron()
	var steel := M.steel()
	var verd := M.verdigris()
	var ember := M.ember()
	var furnace := M.furnace()
	var copper := M.copper()

	match kind:
		"drone":
			part(r, sphere(), iron, Vector3.ZERO, Vector3.ZERO, Vector3(1.0, 0.7, 1.1))
			part(r, sphere(), ember, Vector3(0, 0.05, -0.45), Vector3.ZERO, Vector3(0.36, 0.3, 0.36))
			part(r, torus(), verd, Vector3.ZERO, Vector3.ZERO, Vector3(1.9, 1.4, 1.9))
			rotor(r, Vector3(0, 0.45, 0), 0.85, steel)
		"fighter":
			part(r, capsule(), iron, Vector3.ZERO, Vector3(90, 0, 0), Vector3(0.6, 1.1, 0.5))
			conez(r, verd, Vector3(0, 0, -1.4), 0.24, 0.7, -1.0)
			for s: float in [-1.0, 1.0]:
				part(r, box(), verd, Vector3(s * 0.85, 0, 0.1), Vector3(0, s * 22.0, 0), Vector3(1.4, 0.1, 0.7))
				cylz(r, iron, Vector3(s * 0.45, 0, 0.8), 0.2, 0.8)
				cylz(r, furnace, Vector3(s * 0.45, 0, 1.22), 0.15, 0.06)
				cylz(r, steel, Vector3(s * 1.2, 0, -0.5), 0.06, 0.8)
			part(r, sphere(), ember, Vector3(0, 0.22, -0.4), Vector3.ZERO, Vector3(0.34, 0.26, 0.6))
		"weaver":
			part(r, cyl(), iron, Vector3.ZERO, Vector3.ZERO, Vector3(1.7, 0.3, 1.7))
			part(r, sphere(), ember, Vector3(0, 0.15, 0), Vector3.ZERO, Vector3(0.7, 0.5, 0.7))
			var ring := Spinner.new()
			ring.speed = 4.0
			r.add_child(ring)
			part(ring, torus(), copper, Vector3.ZERO, Vector3.ZERO, Vector3(2.0, 1.2, 2.0))
			for i in 6:
				var a: float = TAU * i / 6.0
				part(ring, box(), copper, Vector3(cos(a), 0, sin(a)) * 1.05, Vector3(0, -rad_to_deg(a), 0), Vector3(0.36, 0.22, 0.3))
		"sweeper":
			part(r, box(), verd, Vector3(0, 0, 0.1), Vector3.ZERO, Vector3(2.4, 0.14, 0.8))
			part(r, capsule(), iron, Vector3.ZERO, Vector3(90, 0, 0), Vector3(0.55, 0.9, 0.45))
			for s: float in [-1.0, 1.0]:
				part(r, box(), iron, Vector3(s * 1.2, 0, 0.45), Vector3(0, s * -30.0, 0), Vector3(0.7, 0.12, 0.5))
				cylz(r, furnace, Vector3(s * 0.7, 0, 0.55), 0.13, 0.08)
			part(r, sphere(), ember, Vector3(0, 0.2, -0.3), Vector3.ZERO, Vector3(0.3, 0.24, 0.5))
		"kamikaze":
			cylz(r, steel, Vector3.ZERO, 0.3, 1.2)
			conez(r, ember, Vector3(0, 0, -0.9), 0.3, 0.6, -1.0)
			cylz(r, furnace, Vector3(0, 0, 0.63), 0.24, 0.08)
			for i in 4:
				part(r, box(), iron, Vector3(0, 0, 0.4), Vector3(0, 0, i * 90.0 + 45.0), Vector3(1.1, 0.06, 0.45))
		"mine":
			var sp := Spinner.new()
			sp.speed = 1.6
			sp.axis = Vector3(0.3, 1.0, 0.2).normalized()
			r.add_child(sp)
			part(sp, sphere(), iron, Vector3.ZERO, Vector3.ZERO, Vector3(1.3, 1.3, 1.3))
			part(sp, torus(), ember, Vector3.ZERO, Vector3.ZERO, Vector3(1.38, 0.7, 1.38))
			for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK]:
				var spike := part(sp, cone(), steel, d * 0.8, Vector3.ZERO, Vector3(0.24, 0.5, 0.24))
				spike.quaternion = Quaternion(Vector3.UP, d) if d != Vector3.DOWN else Quaternion(Vector3.RIGHT, PI)
				spike.scale = Vector3(0.24, 0.5, 0.24)
		"bomber":
			# Armoured dirigible.
			part(r, capsule(), M.canvas(), Vector3.ZERO, Vector3(90, 0, 0), Vector3(2.4, 2.1, 1.8))
			for z: float in [-1.0, 0.0, 1.0]:
				cylz(r, iron, Vector3(0, 0, z), 1.22, 0.12)
			part(r, box(), iron, Vector3(0, 0.9, 0), Vector3.ZERO, Vector3(0.9, 0.3, 1.8))
			part(r, sphere(), ember, Vector3(0, 1.05, -0.6), Vector3.ZERO, Vector3(0.5, 0.3, 0.5))
			for s: float in [-1.0, 1.0]:
				part(r, box(), verd, Vector3(s * 1.0, 0, 1.75), Vector3(0, s * -20.0, 0), Vector3(1.2, 0.1, 0.7))
				cylz(r, iron, Vector3(s * 1.5, -0.1, 0.2), 0.28, 0.9)
				prop(r, Vector3(s * 1.5, -0.1, 0.72), 0.5, steel)
				cylz(r, steel, Vector3(s * 0.7, 0.1, -1.9), 0.09, 0.8)
			part(r, box(), verd, Vector3(0, 0.6, 1.75), Vector3.ZERO, Vector3(0.1, 1.0, 0.7))
		"lancer":
			part(r, box(), iron, Vector3.ZERO, Vector3.ZERO, Vector3(0.8, 0.5, 2.2))
			cylz(r, steel, Vector3(0, 0.1, -1.5), 0.16, 1.6)
			cylz(r, ember, Vector3(0, 0.1, -2.32), 0.2, 0.08)
			for s: float in [-1.0, 1.0]:
				part(r, box(), verd, Vector3(s * 0.85, 0, 0.1), Vector3(0, s * 8.0, 0), Vector3(0.5, 0.7, 1.9))
				cylz(r, furnace, Vector3(s * 0.4, 0, 1.12), 0.14, 0.06)
			part(r, sphere(), ember, Vector3(0, 0.3, 0.3), Vector3.ZERO, Vector3(0.4, 0.3, 0.6))
		"turret":
			part(r, cyl(), iron, Vector3.ZERO, Vector3.ZERO, Vector3(1.5, 0.4, 1.5))
			part(r, sphere(), steel, Vector3(0, 0.25, 0), Vector3.ZERO, Vector3(1.1, 0.8, 1.1))
			for s: float in [-1.0, 1.0]:
				cylz(r, iron, Vector3(s * 0.22, 0.3, -0.75), 0.09, 1.0)
			part(r, sphere(), ember, Vector3(0, 0.55, 0), Vector3.ZERO, Vector3(0.36, 0.3, 0.36))

	r.rotation.y = PI
	return r


# ---------------------------------------------------------------- ground

static func _head(parent: Node3D, pos: Vector3) -> Node3D:
	var h := Node3D.new()
	h.name = "head"
	h.position = pos
	parent.add_child(h)
	return h


## Big flat cog emblem: marks a building that pays out when destroyed.
static func _cog_sign(parent: Node3D, pos: Vector3, size: float) -> void:
	var gold := M.glow("cog", Color(1.0, 0.78, 0.3), 1.2)
	part(parent, torus(), gold, pos, Vector3.ZERO, Vector3(size, size * 0.9, size))
	for i in 4:
		part(parent, box(), M.brass(), pos, Vector3(0, i * 45.0, 0), Vector3(size * 1.25, 0.14, 0.2))


## Models for things on the terrain or water. Built standing on y = 0 and
## facing +Z; a child named "head" is a turret the owner turns to aim.
static func ground_model(kind: String, variant: int = 0) -> Node3D:
	var r := Node3D.new()
	var iron := M.iron()
	var steel := M.steel()
	var verd := M.verdigris()
	var ember := M.ember()
	var furnace := M.furnace()
	var copper := M.copper()
	var brass := M.brass()
	var brick := M.metal("prop_brick", Color(0.3, 0.18, 0.14), 0.0, 0.9)
	var slate := M.metal("prop_slate", Color(0.2, 0.2, 0.23), 0.1, 0.8)

	match kind:
		"depot":
			if variant == 0:  # Warehouse with a boiler and chimney.
				part(r, box(), brick, Vector3(0, 1.1, 0), Vector3.ZERO, Vector3(4.2, 2.2, 3.2))
				part(r, box(), slate, Vector3(0, 2.35, 0), Vector3.ZERO, Vector3(4.6, 0.3, 3.6))
				part(r, cyl(), brass, Vector3(2.9, 0.8, 0.6), Vector3.ZERO, Vector3(1.3, 1.6, 1.3))
				part(r, sphere(), copper, Vector3(2.9, 1.6, 0.6), Vector3.ZERO, Vector3(1.3, 0.8, 1.3))
				part(r, cyl(), brick, Vector3(-1.4, 1.9, -0.9), Vector3.ZERO, Vector3(0.7, 3.8, 0.7))
				part(r, cyl(), furnace, Vector3(-1.4, 3.82, -0.9), Vector3.ZERO, Vector3(0.5, 0.06, 0.5))
				_cog_sign(r, Vector3(0.5, 2.62, 0.2), 1.9)
			else:  # Row of storage silos.
				for x: float in [-1.7, 0.0, 1.7]:
					part(r, cyl(), copper, Vector3(x, 1.3, 0), Vector3.ZERO, Vector3(1.5, 2.6, 1.5))
					part(r, sphere(), brass, Vector3(x, 2.6, 0), Vector3.ZERO, Vector3(1.5, 0.9, 1.5))
					part(r, torus(), iron, Vector3(x, 1.3, 0), Vector3.ZERO, Vector3(1.6, 1.0, 1.6))
				part(r, box(), iron, Vector3(0, 0.5, 1.0), Vector3.ZERO, Vector3(4.8, 0.3, 0.3))
				part(r, box(), brick, Vector3(0, 0.6, -1.5), Vector3.ZERO, Vector3(2.4, 1.2, 1.2))
				_cog_sign(r, Vector3(0, 3.12, 0), 1.5)
		"flak":
			part(r, cyl(), iron, Vector3(0, 0.25, 0), Vector3.ZERO, Vector3(3.6, 0.5, 3.6))
			part(r, torus(), verd, Vector3(0, 0.45, 0), Vector3.ZERO, Vector3(3.9, 1.6, 3.9))
			var h := _head(r, Vector3(0, 0.8, 0))
			part(h, sphere(), steel, Vector3.ZERO, Vector3.ZERO, Vector3(1.9, 1.4, 1.9))
			for s: float in [-1.0, 1.0]:
				cylz(h, iron, Vector3(s * 0.38, 0.3, 1.3), 0.14, 2.2)
			part(h, sphere(), ember, Vector3(0, 0.75, -0.1), Vector3.ZERO, Vector3(0.6, 0.45, 0.6))
		"crawler":
			part(r, box(), iron, Vector3(0, 0.75, 0), Vector3.ZERO, Vector3(2.4, 0.8, 3.8))
			for s: float in [-1.0, 1.0]:
				part(r, box(), steel, Vector3(s * 1.5, 0.38, 0), Vector3.ZERO, Vector3(0.7, 0.76, 4.3))
			part(r, box(), verd, Vector3(0, 1.0, 1.5), Vector3(-24, 0, 0), Vector3(2.2, 0.2, 1.1))
			part(r, cyl(), iron, Vector3(0.6, 1.6, -1.4), Vector3.ZERO, Vector3(0.4, 1.1, 0.4))
			part(r, cyl(), furnace, Vector3(0.6, 2.17, -1.4), Vector3.ZERO, Vector3(0.3, 0.06, 0.3))
			var h2 := _head(r, Vector3(0, 1.35, 0.2))
			part(h2, cyl(), verd, Vector3.ZERO, Vector3.ZERO, Vector3(1.6, 0.6, 1.6))
			cylz(h2, steel, Vector3(0, 0.05, 1.5), 0.17, 2.2)
			part(h2, sphere(), ember, Vector3(0, 0.35, -0.2), Vector3.ZERO, Vector3(0.5, 0.35, 0.5))
		"gunboat":
			# Hull half under the waterline, bow towards +Z.
			part(r, capsule(), iron, Vector3(0, 0.15, 0), Vector3(90, 0, 0), Vector3(2.2, 3.2, 1.3))
			part(r, box(), verd, Vector3(0, 0.78, 0), Vector3.ZERO, Vector3(1.5, 0.2, 4.2))
			part(r, box(), steel, Vector3(0, 1.3, -1.0), Vector3.ZERO, Vector3(1.1, 0.9, 1.3))
			part(r, cyl(), iron, Vector3(0, 2.2, -1.2), Vector3.ZERO, Vector3(0.5, 1.2, 0.5))
			part(r, cyl(), furnace, Vector3(0, 2.82, -1.2), Vector3.ZERO, Vector3(0.38, 0.06, 0.38))
			for s: float in [-1.0, 1.0]:
				part(r, sphere(), ember, Vector3(s * 0.5, 0.95, -2.3), Vector3.ZERO, Vector3(0.3, 0.25, 0.3))
			var h3 := _head(r, Vector3(0, 1.15, 1.2))
			part(h3, sphere(), steel, Vector3.ZERO, Vector3.ZERO, Vector3(1.3, 0.9, 1.3))
			for s: float in [-1.0, 1.0]:
				cylz(h3, iron, Vector3(s * 0.28, 0.15, 1.0), 0.12, 1.7)
			part(h3, sphere(), ember, Vector3(0, 0.5, -0.1), Vector3.ZERO, Vector3(0.45, 0.35, 0.45))
	return r
