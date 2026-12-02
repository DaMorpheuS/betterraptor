extends Node3D
## Enemy models in the clockwork style: blackened iron plate, copper gone
## green, and a red furnace glow. One node per enemy: `Foes.new("drone")`.
## Authored facing -Z like every other model.
##
## Whoever owns the model can set `aim` (which way its eye or turret looks),
## `charge` (0 to 1, for weapons that wind up) and call `fired()`; the rest
## moves by itself.

const K = preload("res://scripts/mesh_kit.gd")
const P = preload("res://scripts/pbr.gd")
const F = preload("res://scripts/ship_factory.gd")
const M = preload("res://scripts/mats.gd")
const Fx = preload("res://scripts/fx.gd")

const GROUND_KINDS := ["flak", "crawler", "gunboat"]
const KINDS := ["drone", "fighter", "weaver", "sweeper", "kamikaze", "mine", "bomber", "lancer", "turret"]

static var _cache: Dictionary = {}

var kind: String
## Angle (radians, about Y) towards the target, for eyes and turrets.
var aim: float = 0.0
var charge: float = 0.0

var _t: float = 0.0
var _n: int = 0
var _pin_ratio: float = 4.4
var _spins: Array = []
var _kicks: Array = []
var _eye: Node3D
var _wings: Array = []
var _links: Array = []
var _crank: Node3D
var _spikes: Array = []
var _flames: Array = []
var _coil_mat: StandardMaterial3D


func _init(k: String = "drone") -> void:
	kind = k
	# A subclass passes "" and builds its own model.
	if k == "":
		return
	call("_build_" + k)
	_animate(0.0)


# --------------------------------------------------------------- helpers

## Meshes are built once per kind and shared by every enemy of that kind.
## The build order is fixed, so the n-th mesh of a kind is always the same.
func _memo(make: Callable) -> Mesh:
	var key := "%s:%d" % [kind, _n]
	_n += 1
	if not _cache.has(key):
		_cache[key] = make.call()
	return _cache[key]


func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _node(parent: Node3D, pos: Vector3 = Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


## Keeps a node turning about one of its own axes.
func _spin(node: Node3D, axis: Vector3, speed: float) -> void:
	_spins.append([node, axis, speed])


## A hoop round a lofted hull at depth z.
func _hoop(profile: Array, z: float, mat: Material, wide: float = 0.035, grow: float = 0.012) -> void:
	var rings: Array = []
	for dz: float in [-wide, wide]:
		var p := K.profile_at(profile, z + dz)
		rings.append(K.ring(float(p[0]) + grow, float(p[1]) + grow, p[2], z + dz, 20))
	_mesh(self, _memo(func() -> Mesh: return K.skin(rings)), mat)


## Rotor or propeller blades around a hub. The hub turns about `axis`.
func _blades(hub: Node3D, count: int, length: float, chord: float, mat: Material, about_y: bool = true) -> void:
	for i in count:
		var arm := _node(hub)
		if about_y:
			arm.rotation.y = TAU * i / count
		else:
			arm.rotation.z = TAU * i / count
		var b := _mesh(arm, _memo(func() -> Mesh: return K.wing(1.0, length, chord, chord * 0.55, chord * 0.1, 0.09, 4, 5)), mat, Vector3(0.04, 0, -chord * 0.5))
		b.rotation.x = deg_to_rad(-14.0 if about_y else -30.0)


## A gun barrel that recoils along its own Z when fired.
func _gun(parent: Node3D, at: Vector3, length: float, radius: float = 0.035) -> void:
	var g := _node(parent, at)
	F.cylz(g, P.gunmetal(), Vector3(0, 0, -length * 0.5), radius, length)
	F.cylz(g, P.iron(), Vector3(0, 0, -length), radius * 1.35, 0.06)
	var flash := F.part(g, F.sphere(), P.glow("foe_flash", Color(1.0, 0.45, 0.2), 4.0), Vector3(0, 0, -length - 0.08), Vector3.ZERO, Vector3.ZERO)
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_kicks.append({"node": g, "base": at, "kick": 0.0, "glow": 0.0, "flash": flash, "throw": length * 0.14})


## A straight rod kept stretched between two moving points.
func _link(parent: Node3D, thick: float, mat: Material) -> Node3D:
	var n := _node(parent)
	F.part(n, F.box(), mat, Vector3.ZERO, Vector3.ZERO, Vector3(thick, thick, 1.0))
	return n


func _stretch(rod: Node3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	rod.position = (a + b) * 0.5
	rod.scale = Vector3(1, 1, maxf(d.length(), 0.001))
	rod.rotation = Vector3(-asin(clampf(d.normalized().y, -1.0, 1.0)), atan2(d.x, d.z), 0)


## A furnace exhaust: a dark pipe end with a glowing throat that flickers.
func _exhaust(at: Vector3, radius: float) -> void:
	F.cylz(self, P.iron(), at, radius, 0.12)
	var glow := F.cylz(self, P.furnace(), at + Vector3(0, 0, 0.065), radius * 0.78, 0.01)
	_flames.append([glow, glow.scale])


## A red lens in a brass ring, looking along -Z of the node it is on.
func _lens(parent: Node3D, at: Vector3, size: float) -> void:
	F.part(parent, F.torus(), P.bronze(), at, Vector3(90, 0, 0), Vector3(size * 1.5, size, size * 1.5))
	F.part(parent, F.sphere(), P.ember(), at + Vector3(0, 0, size * 0.1), Vector3.ZERO, Vector3(size, size, size * 0.6))


# ----------------------------------------------------------------- drone

## A round iron pod under a guarded rotor, with one red eye.
func _build_drone() -> void:
	var hull := [[-0.52, 0.0, 0.0, 0.0], [-0.42, 0.26, 0.22, 0.0], [0.0, 0.42, 0.34, 0.0], [0.4, 0.28, 0.24, 0.0], [0.52, 0.0, 0.0, 0.0]]
	_mesh(self, _memo(func() -> Mesh: return K.loft(hull, 5, 18, 2.2)), P.iron_plate())
	_hoop(hull, 0.0, P.patina(), 0.05)
	_eye = _node(self, Vector3(0, 0.02, -0.3))
	_lens(_eye, Vector3(0, 0, -0.2), 0.2)
	# Rotor on a mast, inside a patina guard ring on three struts.
	F.part(self, F.cyl(), P.gunmetal(), Vector3(0, 0.44, 0), Vector3.ZERO, Vector3(0.06, 0.26, 0.06))
	var rotor := _node(self, Vector3(0, 0.56, 0))
	F.part(rotor, F.cyl(), P.bronze(), Vector3.ZERO, Vector3.ZERO, Vector3(0.14, 0.06, 0.14))
	# A lamp on the hub: from above the eye is hidden under the rotor.
	F.part(rotor, F.sphere(), P.ember(), Vector3(0, 0.05, 0), Vector3.ZERO, Vector3(0.16, 0.1, 0.16))
	_blades(rotor, 3, 0.74, 0.16, P.gunmetal())
	_spin(rotor, Vector3.UP, 26.0)
	F.part(self, F.torus(), P.patina(), Vector3(0, 0.5, 0), Vector3.ZERO, Vector3(1.78, 0.5, 1.78))
	for i in 3:
		var a := TAU * i / 3.0 + 0.5
		var strut := PackedVector3Array([Vector3(cos(a) * 0.3, 0.22, sin(a) * 0.3), Vector3(cos(a) * 0.62, 0.42, sin(a) * 0.62), Vector3(cos(a) * 0.8, 0.5, sin(a) * 0.8)])
		_mesh(self, _memo(func() -> Mesh: return K.tube(strut, 0.022, 6, 3)), P.gunmetal())
	_exhaust(Vector3(0, 0, 0.5), 0.1)


# --------------------------------------------------------------- fighter

## A narrow iron aircraft with forward-swept patina wings and twin furnace
## engines, each with a turning intake fan.
func _build_fighter() -> void:
	var hull := [[-1.25, 0.0, 0.0, 0.0], [-1.05, 0.1, 0.09, 0.0], [-0.5, 0.22, 0.2, 0.02], [0.2, 0.25, 0.22, 0.02], [0.75, 0.16, 0.15, 0.03], [1.0, 0.0, 0.0, 0.03]]
	_mesh(self, _memo(func() -> Mesh: return K.loft(hull, 5, 18)), P.iron_plate())
	_hoop(hull, -0.7, P.bronze())
	_hoop(hull, 0.45, P.bronze())
	# Armoured cockpit with a red vision slit instead of glass.
	F.part(self, F.sphere(), P.gunmetal(), Vector3(0, 0.17, -0.45), Vector3.ZERO, Vector3(0.24, 0.2, 0.5))
	F.part(self, F.sphere(), P.ember(), Vector3(0, 0.2, -0.6), Vector3.ZERO, Vector3(0.16, 0.05, 0.12))
	for s: float in [-1.0, 1.0]:
		_mesh(self, _memo(func() -> Mesh: return K.wing(s, 0.95, 0.72, 0.34, -0.22, 0.07, 6)), P.patina(), Vector3(s * 0.16, 0.0, -0.1))
		# Engine pod under the wing root with a fan in its mouth.
		F.cylz(self, P.iron_plate(), Vector3(s * 0.42, -0.02, 0.45), 0.15, 0.7)
		F.cylz(self, P.bronze(), Vector3(s * 0.42, -0.02, 0.1), 0.165, 0.05)
		var fan := _node(self, Vector3(s * 0.42, -0.02, 0.08))
		_blades(fan, 5, 0.13, 0.07, P.gunmetal(), false)
		_spin(fan, Vector3.BACK, 30.0 * s)
		_exhaust(Vector3(s * 0.42, -0.02, 0.84), 0.13)
		_gun(self, Vector3(s * 0.2, -0.05, -0.55), 0.7)
		_mesh(self, _memo(func() -> Mesh: return K.wing(s, 0.36, 0.3, 0.16, 0.12, 0.07, 4)), P.patina(), Vector3(s * 0.08, 0.04, 0.62))
	var fin := _mesh(self, _memo(func() -> Mesh: return K.wing(1.0, 0.34, 0.34, 0.18, 0.14, 0.06, 4)), P.patina(), Vector3(0, 0.1, 0.58))
	fin.rotation.z = PI * 0.5


# ---------------------------------------------------------------- weaver

## An ornithopter: cloth wings on ribs, beaten by rods from a crank wheel
## on its back.
func _build_weaver() -> void:
	var hull := [[-0.8, 0.0, 0.0, 0.0], [-0.62, 0.13, 0.13, 0.0], [-0.1, 0.2, 0.2, 0.0], [0.45, 0.13, 0.13, 0.0], [0.75, 0.0, 0.0, 0.0]]
	_mesh(self, _memo(func() -> Mesh: return K.loft(hull, 5, 16)), P.iron_plate())
	_hoop(hull, -0.3, P.patina())
	_eye = _node(self, Vector3(0, 0.03, -0.62))
	_lens(_eye, Vector3(0, 0, -0.12), 0.13)
	_crank = _node(self, Vector3(0, 0.3, -0.05))
	F.part(_crank, F.torus(), P.bronze(), Vector3.ZERO, Vector3(0, 0, 90), Vector3(0.34, 0.3, 0.34))
	for i in 2:
		F.part(_crank, F.box(), P.bronze(), Vector3.ZERO, Vector3(90.0 * i, 0, 0), Vector3(0.03, 0.3, 0.03))
	F.part(self, F.box(), P.gunmetal(), Vector3(0, 0.22, -0.05), Vector3.ZERO, Vector3(0.05, 0.14, 0.1))
	for s: float in [-1.0, 1.0]:
		var w := _node(self, Vector3(s * 0.14, 0.1, -0.05))
		# Cloth panel with a spar and three ribs on top.
		F.part(w, F.box(), P.canvas(), Vector3(s * 0.6, 0, 0.12), Vector3.ZERO, Vector3(1.1, 0.012, 0.62))
		F.part(w, F.cyl(), P.gunmetal(), Vector3(s * 0.58, 0.01, -0.2), Vector3(0, 0, 90), Vector3(0.04, 1.16, 0.04))
		for i in 4:
			F.part(w, F.box(), P.gunmetal(), Vector3(s * (0.12 + 0.34 * i), 0.012, 0.12), Vector3.ZERO, Vector3(0.022, 0.022, 0.64))
		_wings.append([w, s])
		_links.append([_link(self, 0.02, P.gunmetal()), s])
	# Fan tail.
	for a: float in [-0.5, 0.0, 0.5]:
		F.part(self, F.box(), P.canvas(), Vector3(sin(a) * 0.28, 0.02, 0.72 + cos(a) * 0.24), Vector3(0, rad_to_deg(a), 0), Vector3(0.14, 0.012, 0.5))
	_exhaust(Vector3(0, 0, 0.74), 0.07)


# --------------------------------------------------------------- sweeper

## A flying wing with a large gear spinning flat in its middle.
func _build_sweeper() -> void:
	for s: float in [-1.0, 1.0]:
		_mesh(self, _memo(func() -> Mesh: return K.wing(s, 1.05, 0.95, 0.3, 0.62, 0.075, 7)), P.iron_plate(), Vector3(0, 0, -0.5))
		F.part(self, F.sphere(), P.ember(), Vector3(s * 1.07, 0.0, 0.3), Vector3.ZERO, Vector3(0.09, 0.07, 0.2))
		var fin := _mesh(self, _memo(func() -> Mesh: return K.wing(1.0, 0.22, 0.3, 0.16, 0.12, 0.06, 3)), P.patina(), Vector3(s * 0.72, 0.04, 0.12))
		fin.rotation.z = PI * 0.5
		_exhaust(Vector3(s * 0.3, 0.0, 0.5), 0.08)
		_gun(self, Vector3(s * 0.5, 0.0, -0.1), 0.5, 0.028)
	F.part(self, F.cyl(), P.iron(), Vector3(0, 0.07, -0.02), Vector3.ZERO, Vector3(0.98, 0.05, 0.98))
	F.part(self, F.torus(), P.bronze(), Vector3(0, 0.1, -0.02), Vector3.ZERO, Vector3(1.04, 0.1, 1.04))
	var gear := _node(self, Vector3(0, 0.14, -0.02))
	_mesh(gear, _memo(func() -> Mesh: return K.gear(22, 0.036, 0.05, 0.07)), P.patina())
	var in_r := K.gear_inner(22, 0.036, 0.07)
	for i in 3:
		F.part(gear, F.box(), P.patina(), Vector3.ZERO, Vector3(0, 60.0 * i, 0), Vector3(in_r * 2.0, 0.03, 0.05))
	F.part(gear, F.sphere(), P.ember(), Vector3(0, 0.02, 0), Vector3.ZERO, Vector3(0.2, 0.1, 0.2))
	_spin(gear, Vector3.UP, 5.0)


# -------------------------------------------------------------- kamikaze

## A rocket with a wind-up key on its back and a glowing warhead in a cage.
func _build_kamikaze() -> void:
	var hull := [[-0.42, 0.13, 0.13, 0.0], [-0.3, 0.17, 0.17, 0.0], [0.3, 0.17, 0.17, 0.0], [0.6, 0.11, 0.11, 0.0], [0.66, 0.0, 0.0, 0.0]]
	_mesh(self, _memo(func() -> Mesh: return K.loft(hull, 4, 16, 2.0)), P.iron_plate())
	_hoop(hull, -0.3, P.bronze())
	_hoop(hull, 0.3, P.bronze())
	# Warhead: an ember core inside brass ribs.
	F.part(self, F.sphere(), P.ember(), Vector3(0, 0, -0.5), Vector3.ZERO, Vector3(0.24, 0.24, 0.36))
	for i in 4:
		var a := TAU * i / 4.0 + PI * 0.25
		var rib := PackedVector3Array([Vector3(cos(a) * 0.15, sin(a) * 0.15, -0.4), Vector3(cos(a) * 0.15, sin(a) * 0.15, -0.58), Vector3(cos(a) * 0.05, sin(a) * 0.05, -0.74), Vector3(0, 0, -0.78)])
		_mesh(self, _memo(func() -> Mesh: return K.tube(rib, 0.018, 6, 4)), P.bronze())
	for i in 4:
		var fin := _mesh(self, _memo(func() -> Mesh: return K.wing(1.0, 0.3, 0.34, 0.14, 0.18, 0.05, 3)), P.patina(), Vector3(0, 0, 0.22))
		fin.rotation.z = TAU * i / 4.0 + PI * 0.25
	# The key: a shaft with two loops, turning as the spring runs down.
	var key := _node(self, Vector3(0, 0.17, 0.0))
	F.part(key, F.cyl(), P.gunmetal(), Vector3(0, 0.07, 0), Vector3.ZERO, Vector3(0.035, 0.14, 0.035))
	for s: float in [-1.0, 1.0]:
		F.part(key, F.torus(), P.bronze(), Vector3(s * 0.1, 0.16, 0), Vector3(90, 0, 0), Vector3(0.2, 0.3, 0.2))
	_spin(key, Vector3.UP, 5.0)
	_exhaust(Vector3(0, 0, 0.66), 0.1)


# ------------------------------------------------------------------ mine

## A spiked iron sphere with two gear rings turning against each other
## round its middle. The spikes pulse outwards.
func _build_mine() -> void:
	F.part(self, F.sphere(), P.iron_plate(), Vector3.ZERO, Vector3.ZERO, Vector3(1.06, 1.06, 1.06))
	for i in 2:
		var ring := _node(self, Vector3(0, 0.07 - 0.14 * i, 0))
		_mesh(ring, _memo(func() -> Mesh: return K.gear(34, 0.036, 0.07, 0.05)), P.patina() if i == 0 else P.bronze())
		_spin(ring, Vector3.UP, 1.6 if i == 0 else -1.6)
	# Spikes over the top half and the rim, which is what is seen from above.
	var dirs: Array = [Vector3.UP]
	for i in 6:
		var a := TAU * i / 6.0
		dirs.append(Vector3(cos(a) * 0.82, 0.57, sin(a) * 0.82))
		dirs.append(Vector3(cos(a + 0.52) * 0.9, -0.44, sin(a + 0.52) * 0.9))
	for d: Vector3 in dirs:
		var n := _node(self)
		n.basis = Basis(Quaternion(Vector3.UP, d.normalized()))
		F.part(n, F.cyl(), P.bronze(), Vector3(0, 0.5, 0), Vector3.ZERO, Vector3(0.15, 0.06, 0.15))
		var spike := F.part(n, F.cone(), P.gunmetal(), Vector3(0, 0.62, 0), Vector3.ZERO, Vector3(0.1, 0.26, 0.1))
		_spikes.append(spike)
	for i in 4:
		var a := TAU * i / 4.0 + 0.4
		F.part(self, F.sphere(), P.ember(), Vector3(cos(a) * 0.36, 0.36, sin(a) * 0.36), Vector3.ZERO, Vector3(0.16, 0.12, 0.16))


# ---------------------------------------------------------------- bomber

## A fat iron boiler with paddle wheels on both sides, three smokestacks
## and a gun cupola.
func _build_bomber() -> void:
	var hull := [[-1.75, 0.0, 0.0, 0.0], [-1.5, 0.32, 0.28, 0.0], [-0.8, 0.62, 0.52, 0.02], [0.4, 0.66, 0.55, 0.03], [1.2, 0.46, 0.4, 0.05], [1.65, 0.2, 0.18, 0.08], [1.75, 0.0, 0.0, 0.08]]
	_mesh(self, _memo(func() -> Mesh: return K.loft(hull, 6, 22)), P.iron_plate())
	for z: float in [-1.1, -0.3, 0.6, 1.25]:
		_hoop(hull, z, P.patina(), 0.05)
	for s: float in [-1.0, 1.0]:
		# Paddle wheel on an axle, with a patina guard arch over it.
		F.part(self, F.cyl(), P.gunmetal(), Vector3(s * 0.82, 0.02, -0.1), Vector3(0, 0, 90), Vector3(0.09, 0.5, 0.09))
		var wheel := _node(self, Vector3(s * 1.04, 0.02, -0.1))
		for x: float in [-0.13, 0.13]:
			F.part(wheel, F.torus(), P.bronze(), Vector3(x, 0, 0), Vector3(0, 0, 90), Vector3(1.24, 0.5, 1.24))
		for i in 8:
			var a := TAU * i / 8.0
			F.part(wheel, F.box(), P.gunmetal(), Vector3(0, cos(a) * 0.52, sin(a) * 0.52), Vector3(rad_to_deg(a), 0, 0), Vector3(0.3, 0.2, 0.025))
			F.part(wheel, F.box(), P.bronze(), Vector3(0, cos(a) * 0.27, sin(a) * 0.27), Vector3(rad_to_deg(a), 0, 0), Vector3(0.03, 0.5, 0.03))
		_spin(wheel, Vector3.RIGHT, 2.6)
		# Stub wings fore and aft of the wheel.
		_mesh(self, _memo(func() -> Mesh: return K.wing(s, 0.6, 0.5, 0.3, 0.1, 0.07, 4)), P.patina(), Vector3(s * 0.5, 0.0, -1.2))
		_mesh(self, _memo(func() -> Mesh: return K.wing(s, 0.7, 0.55, 0.3, 0.16, 0.07, 4)), P.patina(), Vector3(s * 0.4, 0.05, 1.0))
		_gun(self, Vector3(s * 0.3, -0.1, -1.2), 0.7, 0.045)
		_exhaust(Vector3(s * 0.2, 0.05, 1.72), 0.11)
	for i in 3:
		var z := -0.5 + 0.55 * i
		var top: float = float(K.profile_at(hull, z)[2]) + float(K.profile_at(hull, z)[1])
		F.part(self, F.cyl(), P.iron(), Vector3(0, top + 0.12, z), Vector3.ZERO, Vector3(0.2, 0.34, 0.2))
		F.part(self, F.torus(), P.bronze(), Vector3(0, top + 0.29, z), Vector3.ZERO, Vector3(0.27, 0.16, 0.27))
		var smoke := Fx.steam_trail(self, Vector3(0, top + 0.34, z), 8, 0.16)
		smoke.color_ramp = Fx.smoke_ramp()
	# Cupola with an eye, on the nose.
	var cz := -1.15
	var ctop: float = float(K.profile_at(hull, cz)[2]) + float(K.profile_at(hull, cz)[1])
	_eye = _node(self, Vector3(0, ctop - 0.02, cz))
	F.part(_eye, F.sphere(), P.patina(), Vector3.ZERO, Vector3.ZERO, Vector3(0.46, 0.34, 0.46))
	_lens(_eye, Vector3(0, 0.04, -0.2), 0.16)
	var fin := _mesh(self, _memo(func() -> Mesh: return K.wing(1.0, 0.5, 0.6, 0.3, 0.25, 0.06, 4)), P.patina(), Vector3(0, 0.3, 1.05))
	fin.rotation.z = PI * 0.5


# ---------------------------------------------------------------- lancer

## A long gun with wings: the barrel is wound with coils that glow as it
## charges, and it kicks back when it fires.
func _build_lancer() -> void:
	var hull := [[-0.5, 0.0, 0.0, 0.0], [-0.3, 0.2, 0.18, 0.0], [0.4, 0.26, 0.22, 0.02], [0.95, 0.16, 0.14, 0.03], [1.15, 0.0, 0.0, 0.03]]
	_mesh(self, _memo(func() -> Mesh: return K.loft(hull, 5, 18)), P.iron_plate())
	_hoop(hull, 0.2, P.bronze())
	_hoop(hull, 0.75, P.bronze())
	var gun := _node(self, Vector3(0, 0.0, -0.25))
	F.cylz(gun, P.gunmetal(), Vector3(0, 0, -0.6), 0.075, 1.5)
	F.cylz(gun, P.iron(), Vector3(0, 0, -1.36), 0.1, 0.1)
	_coil_mat = StandardMaterial3D.new()
	M.keep("foe_coil", _coil_mat)
	_coil_mat.albedo_color = Color(0.55, 0.3, 0.2)
	_coil_mat.metallic = 0.9
	_coil_mat.roughness = 0.4
	_coil_mat.emission_enabled = true
	_coil_mat.emission = Color(1.0, 0.2, 0.08)
	for i in 9:
		F.part(gun, F.torus(), _coil_mat, Vector3(0, 0, -0.1 - 0.13 * i), Vector3(90, 0, 0), Vector3(0.24, 0.3, 0.24))
	var flash := F.part(gun, F.sphere(), P.glow("foe_flash", Color(1.0, 0.45, 0.2), 4.0), Vector3(0, 0, -1.45), Vector3.ZERO, Vector3.ZERO)
	_kicks.append({"node": gun, "base": gun.position, "kick": 0.0, "glow": 0.0, "flash": flash, "throw": 0.25})
	for s: float in [-1.0, 1.0]:
		_mesh(self, _memo(func() -> Mesh: return K.wing(s, 0.95, 0.7, 0.26, 0.5, 0.07, 6)), P.patina(), Vector3(s * 0.18, 0.0, 0.0))
		_exhaust(Vector3(s * 0.14, 0.02, 1.1), 0.09)
		# Capacitor jars on the wing roots.
		F.part(self, F.cyl(), P.bronze(), Vector3(s * 0.4, 0.09, 0.42), Vector3.ZERO, Vector3(0.16, 0.14, 0.16))
		F.part(self, F.sphere(), P.ember(), Vector3(s * 0.4, 0.17, 0.42), Vector3.ZERO, Vector3(0.11, 0.08, 0.11))
	var fin := _mesh(self, _memo(func() -> Mesh: return K.wing(1.0, 0.34, 0.36, 0.18, 0.16, 0.06, 4)), P.patina(), Vector3(0, 0.12, 0.68))
	fin.rotation.z = PI * 0.5


# ---------------------------------------------------------------- turret

## An armoured dome with twin barrels, turning on a toothed ring. A small
## pinion on the dome runs round the ring as it turns.
func _build_turret() -> void:
	F.part(self, F.cyl(), P.iron_plate(), Vector3(0, -0.12, 0), Vector3.ZERO, Vector3(1.9, 0.2, 1.9))
	_mesh(self, _memo(func() -> Mesh: return K.gear(44, 0.036, 0.08, 0.09)), P.bronze(), Vector3(0, 0.02, 0))
	_eye = _node(self, Vector3(0, 0.04, 0))
	F.part(_eye, F.sphere(), P.iron_plate(), Vector3.ZERO, Vector3.ZERO, Vector3(1.22, 0.86, 1.22))
	F.part(_eye, F.torus(), P.patina(), Vector3(0, 0.05, 0), Vector3.ZERO, Vector3(1.26, 0.3, 1.26))
	F.part(_eye, F.box(), P.gunmetal(), Vector3(0, 0.18, -0.5), Vector3.ZERO, Vector3(0.62, 0.3, 0.3))
	_lens(_eye, Vector3(0, 0.36, -0.36), 0.13)
	for s: float in [-1.0, 1.0]:
		_gun(_eye, Vector3(s * 0.18, 0.18, -0.6), 0.75, 0.05)
	var pinion := _node(_eye, Vector3(0, 0.0, 0.79 + 0.036 * 5.0))
	_mesh(pinion, _memo(func() -> Mesh: return K.gear(10, 0.036, 0.09, 0.05)), P.patina())
	F.part(pinion, F.cyl(), P.gunmetal(), Vector3(0, 0.03, 0), Vector3.ZERO, Vector3(0.1, 0.14, 0.1))
	pinion.set_meta("pinion", true)
	_crank = pinion


# ------------------------------------------------------- ground helpers

## An armoured dome with barrels and a lens, turning with `aim`. Built at
## the flying turret's size and scaled by `s`.
func _dome(parent: Node3D, at: Vector3, s: float, barrels: int = 2) -> void:
	_eye = _node(parent, at)
	_eye.scale = Vector3.ONE * s
	F.part(_eye, F.sphere(), P.iron_plate(), Vector3.ZERO, Vector3.ZERO, Vector3(1.22, 0.86, 1.22))
	F.part(_eye, F.torus(), P.patina(), Vector3(0, 0.05, 0), Vector3.ZERO, Vector3(1.26, 0.3, 1.26))
	F.part(_eye, F.box(), P.gunmetal(), Vector3(0, 0.18, -0.5), Vector3.ZERO, Vector3(0.62, 0.3, 0.3))
	_lens(_eye, Vector3(0, 0.36, -0.36), 0.13)
	if barrels == 1:
		_gun(_eye, Vector3(0, 0.18, -0.6), 1.05, 0.075)
	else:
		for sd: float in [-1.0, 1.0]:
			_gun(_eye, Vector3(sd * 0.18, 0.18, -0.6), 0.75, 0.05)


## A paddle wheel on an axle along X.
func _paddle(at: Vector3, radius: float, half_w: float, speed: float) -> void:
	var wheel := _node(self, at)
	var d := radius * 2.0 / 0.86
	for x: float in [-half_w, half_w]:
		F.part(wheel, F.torus(), P.bronze(), Vector3(x, 0, 0), Vector3(0, 0, 90), Vector3(d, 0.6, d))
	F.part(wheel, F.cyl(), P.gunmetal(), Vector3.ZERO, Vector3(0, 0, 90), Vector3(0.16, half_w * 2.3, 0.16))
	for i in 8:
		var a := TAU * i / 8.0
		F.part(wheel, F.box(), P.gunmetal(), Vector3(0, cos(a) * radius * 0.86, sin(a) * radius * 0.86), Vector3(rad_to_deg(a), 0, 0), Vector3(half_w * 2.0, radius * 0.36, 0.04))
		for x: float in [-half_w, half_w]:
			F.part(wheel, F.box(), P.bronze(), Vector3(x, cos(a) * radius * 0.45, sin(a) * radius * 0.45), Vector3(rad_to_deg(a), 0, 0), Vector3(0.05, radius * 0.9, 0.05))
	_spin(wheel, Vector3.RIGHT, speed)


## A smokestack with a brass collar and dark smoke.
func _stack(at: Vector3, radius: float, height: float) -> void:
	F.part(self, F.cyl(), P.iron(), at + Vector3(0, height * 0.5, 0), Vector3.ZERO, Vector3(radius * 2.0, height, radius * 2.0))
	F.part(self, F.torus(), P.bronze(), at + Vector3(0, height, 0), Vector3.ZERO, Vector3(radius * 2.7, radius * 1.6, radius * 2.7))
	F.part(self, F.cyl(), P.furnace(), at + Vector3(0, height + 0.01, 0), Vector3.ZERO, Vector3(radius * 1.5, 0.02, radius * 1.5))
	var smoke := Fx.steam_trail(self, at + Vector3(0, height + 0.1, 0), 8, radius * 1.6)
	smoke.color_ramp = Fx.smoke_ramp()


# ------------------------------------------------------------------ flak

## A round gun tower: a brick drum banded with iron, steam pipes running
## up its side from a boiler, and on top a dome with twin barrels turning
## on a toothed ring. The drum goes on far below y = 0, so on sloping
## ground the tower stands clear on the high side and reaches the ground
## on the low side.
func _build_flak() -> void:
	var brick := M.metal("prop_brick", Color(0.34, 0.2, 0.15), 0.0, 0.9)
	var top := 1.7
	var deep := 4.0
	var r := 1.75
	# Wide foot, then the drum, with iron bands.
	F.part(self, F.cyl(), brick, Vector3(0, -deep * 0.5 + 0.3, 0), Vector3.ZERO, Vector3(r * 2.0 + 0.9, deep + 0.6, r * 2.0 + 0.9))
	F.part(self, F.cyl(), P.gunmetal(), Vector3(0, 0.63, 0), Vector3.ZERO, Vector3(r * 2.0 + 1.0, 0.08, r * 2.0 + 1.0))
	F.part(self, F.cyl(), brick, Vector3(0, (top - deep) * 0.5, 0), Vector3.ZERO, Vector3(r * 2.0, top + deep, r * 2.0))
	for y: float in [0.95, 1.45]:
		F.part(self, F.torus(), P.iron_plate(), Vector3(0, y, 0), Vector3.ZERO, Vector3(r * 2.0 / 0.86 + 0.02, 0.45, r * 2.0 / 0.86 + 0.02))
	# Glowing arrow slits and a door.
	for i in 6:
		var a := TAU * i / 6.0 + 0.3
		var slit := F.part(self, F.box(), P.furnace(), Vector3(sin(a), 0, cos(a)) * (r + 0.01) + Vector3(0, 1.2, 0), Vector3(0, rad_to_deg(a), 0), Vector3(0.22, 0.34, 0.05))
		slit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Roof: an iron deck wider than the drum, with a green copper rim.
	F.part(self, F.cyl(), P.iron_plate(), Vector3(0, top + 0.1, 0), Vector3.ZERO, Vector3(r * 2.0 + 0.7, 0.24, r * 2.0 + 0.7))
	F.part(self, F.torus(), P.patina(), Vector3(0, top + 0.22, 0), Vector3.ZERO, Vector3((r * 2.0 + 0.7) / 0.86 - 0.3, 1.6, (r * 2.0 + 0.7) / 0.86 - 0.3))
	# Toothed ring, dome and the pinion that rolls round the ring.
	_mesh(self, _memo(func() -> Mesh: return K.gear(40, 0.085, 0.16, 0.2)), P.bronze(), Vector3(0, top + 0.3, 0))
	_dome(self, Vector3(0, top + 0.42, 0), 2.1)
	var pinion := _node(_eye, Vector3(0, -0.02, (0.085 * 20.0 + 0.085 * 5.0) / 2.1))
	pinion.scale = Vector3.ONE / 2.1
	_mesh(pinion, _memo(func() -> Mesh: return K.gear(10, 0.085, 0.18, 0.1)), P.patina())
	F.part(pinion, F.cyl(), P.gunmetal(), Vector3(0, 0.08, 0), Vector3.ZERO, Vector3(0.22, 0.3, 0.22))
	_crank = pinion
	_pin_ratio = 4.0

	# Boiler standing against the tower, with its own stack.
	var ba := 2.2
	var bpos := Vector3(sin(ba), 0, cos(ba)) * (r + 0.85)
	F.part(self, F.cyl(), P.patina(), bpos + Vector3(0, (0.9 - deep) * 0.5, 0), Vector3.ZERO, Vector3(1.2, 0.9 + deep, 1.2))
	F.part(self, F.sphere(), P.patina(), bpos + Vector3(0, 0.9, 0), Vector3.ZERO, Vector3(1.2, 0.8, 1.2))
	for y: float in [-0.2, 0.5]:
		F.part(self, F.torus(), P.bronze(), bpos + Vector3(0, y, 0), Vector3.ZERO, Vector3(1.46, 0.7, 1.46))
	_stack(bpos + Vector3(0, 1.2, 0), 0.17, 1.1)
	# Pressure gauge on the boiler, facing up.
	F.part(self, F.cyl(), P.bronze(), bpos + Vector3(0.42, 1.12, 0.3), Vector3.ZERO, Vector3(0.34, 0.08, 0.34))
	F.part(self, F.cyl(), P.furnace(), bpos + Vector3(0.42, 1.17, 0.3), Vector3.ZERO, Vector3(0.24, 0.02, 0.24))

	# Steam pipes: from the boiler up and over the roof edge to the ring,
	# and risers from the ground on the other sides, with flanges.
	var feed := PackedVector3Array([bpos + Vector3(0, 1.15, 0), bpos + Vector3(0, 1.75, 0) - bpos.normalized() * 0.2, Vector3(sin(ba), 0, cos(ba)) * (r + 0.1) + Vector3(0, top + 0.55, 0), Vector3(sin(ba), 0, cos(ba)) * (r - 0.45) + Vector3(0, top + 0.4, 0)])
	_mesh(self, _memo(func() -> Mesh: return K.tube(feed, 0.1, 8, 6)), P.copper())
	for pa: float in [-0.5, 0.25, 4.1, 4.6]:
		var out := Vector3(sin(pa), 0, cos(pa))
		var riser := PackedVector3Array([out * (r + 0.75) + Vector3(0, -deep, 0), out * (r + 0.75) + Vector3(0, 0.2, 0), out * (r + 0.3) + Vector3(0, 0.95, 0), out * (r + 0.3) + Vector3(0, top - 0.25, 0), out * (r + 0.55) + Vector3(0, top + 0.2, 0), out * (r + 0.1) + Vector3(0, top + 0.5, 0)])
		_mesh(self, _memo(func() -> Mesh: return K.tube(riser, 0.085, 8, 5)), P.copper())
		for y: float in [0.25, 1.2]:
			var fr := (r + 0.75) if y < 0.5 else (r + 0.3)
			F.part(self, F.torus(), P.bronze(), out * fr + Vector3(0, y, 0), Vector3.ZERO, Vector3(0.34, 0.5, 0.34))
	# A valve wheel on one riser and a pipe ringing the drum.
	var va := 0.25
	var vpos := Vector3(sin(va), 0, cos(va)) * (r + 0.98) + Vector3(0, 0.55, 0)
	var valve := _node(self, vpos)
	valve.rotation.y = va
	F.part(valve, F.torus(), P.ember(), Vector3.ZERO, Vector3(90, 0, 0), Vector3(0.5, 0.5, 0.5))
	for i in 2:
		F.part(valve, F.box(), P.bronze(), Vector3.ZERO, Vector3(0, 0, 90.0 * i), Vector3(0.42, 0.04, 0.04))
	_spin(valve, Vector3.BACK, 1.2)
	F.part(self, F.torus(), P.copper(), Vector3(0, 0.78, 0), Vector3.ZERO, Vector3((r + 0.3) * 2.0 / 0.86, 0.9, (r + 0.3) * 2.0 / 0.86))


# --------------------------------------------------------------- crawler

## A steam tank: a riveted hull between two tracks with turning sprockets
## and road wheels, a boiler and stack at the back, and a one-gun turret.
func _build_crawler() -> void:
	var hull := [[-2.0, 0.0, 0.0, 0.8], [-1.75, 0.8, 0.22, 0.8], [-1.1, 1.05, 0.42, 0.85], [1.4, 1.05, 0.46, 0.88], [1.95, 0.9, 0.36, 0.85], [2.0, 0.0, 0.0, 0.85]]
	_mesh(self, _memo(func() -> Mesh: return K.loft(hull, 4, 16, 5.0)), P.iron_plate())
	_hoop(hull, -0.9, P.patina(), 0.06)
	_hoop(hull, 1.1, P.patina(), 0.06)
	for sd: float in [-1.0, 1.0]:
		var x := sd * 1.42
		# Track: a belt top and bottom with cross ribs, round the wheels.
		F.part(self, F.box(), P.iron(), Vector3(x, 0.84, 0), Vector3.ZERO, Vector3(0.62, 0.07, 3.7))
		F.part(self, F.box(), P.iron(), Vector3(x, 0.04, 0), Vector3.ZERO, Vector3(0.62, 0.07, 3.7))
		for i in 12:
			F.part(self, F.box(), P.gunmetal(), Vector3(x, 0.89, -1.76 + 0.32 * i), Vector3.ZERO, Vector3(0.7, 0.05, 0.1))
		for z: float in [-1.85, 1.85]:
			var sprocket := _node(self, Vector3(x, 0.44, z))
			var g := _mesh(sprocket, _memo(func() -> Mesh: return K.gear(12, 0.075, 0.5, 0.12)), P.bronze())
			g.rotation.z = PI * 0.5
			F.part(sprocket, F.cyl(), P.gunmetal(), Vector3.ZERO, Vector3(0, 0, 90), Vector3(0.3, 0.66, 0.3))
			_spin(sprocket, Vector3.RIGHT, -3.0)
		for i in 4:
			var wheel := _node(self, Vector3(x, 0.36, -1.05 + 0.7 * i))
			F.part(wheel, F.cyl(), P.gunmetal(), Vector3.ZERO, Vector3(0, 0, 90), Vector3(0.6, 0.5, 0.6))
			F.part(wheel, F.box(), P.bronze(), Vector3(sd * 0.26, 0, 0), Vector3.ZERO, Vector3(0.03, 0.5, 0.08))
			_spin(wheel, Vector3.RIGHT, -3.8)
		# Mudguard.
		F.part(self, F.box(), P.patina(), Vector3(x, 0.98, -1.5), Vector3(-12, 0, 0), Vector3(0.74, 0.05, 1.0))
		_exhaust(Vector3(sd * 0.5, 0.9, 2.0), 0.13)
	# Boiler across the back, with its stack.
	F.part(self, F.cyl(), P.patina(), Vector3(0, 1.38, 1.25), Vector3(0, 0, 90), Vector3(0.8, 1.7, 0.8))
	for x: float in [-0.6, 0.0, 0.6]:
		F.part(self, F.torus(), P.bronze(), Vector3(x, 1.38, 1.25), Vector3(0, 0, 90), Vector3(0.98, 0.5, 0.98))
	_stack(Vector3(0.55, 1.6, 1.25), 0.15, 0.9)
	# Turret ring and turret.
	F.part(self, F.torus(), P.bronze(), Vector3(0, 1.3, -0.35), Vector3.ZERO, Vector3(1.9, 0.5, 1.9))
	_dome(self, Vector3(0, 1.36, -0.35), 1.35, 1)


# --------------------------------------------------------------- gunboat

## A river gunboat: a plated hull low in the water, a stern paddle wheel,
## a deckhouse with a funnel, and a twin-gun turret on the bow.
func _build_gunboat() -> void:
	var hull := [[-3.0, 0.0, 0.0, 0.5], [-2.5, 0.42, 0.42, 0.34], [-1.2, 1.0, 0.62, 0.22], [1.2, 1.1, 0.64, 0.2], [2.2, 0.95, 0.56, 0.24], [2.45, 0.0, 0.0, 0.3]]
	_mesh(self, _memo(func() -> Mesh: return K.loft(hull, 5, 20, 3.2)), P.iron_plate())
	for z: float in [-1.6, 0.0, 1.6]:
		_hoop(hull, z, P.patina(), 0.07, 0.02)
	# Deck, with a brass rail on posts along both sides.
	F.part(self, F.box(), P.gunmetal(), Vector3(0, 0.8, -0.1), Vector3.ZERO, Vector3(1.5, 0.1, 4.1))
	for sd: float in [-1.0, 1.0]:
		var rail := PackedVector3Array([Vector3(sd * 0.55, 1.1, -2.0), Vector3(sd * 0.8, 1.1, -1.0), Vector3(sd * 0.82, 1.1, 1.0), Vector3(sd * 0.74, 1.1, 1.9)])
		_mesh(self, _memo(func() -> Mesh: return K.tube(rail, 0.03, 6, 5)), P.bronze())
		for z: float in [-1.0, 0.0, 1.0, 1.9]:
			F.part(self, F.cyl(), P.bronze(), Vector3(sd * 0.8, 0.96, z), Vector3.ZERO, Vector3(0.05, 0.3, 0.05))
		# Running lights.
		F.part(self, F.sphere(), P.ember(), Vector3(sd * 0.7, 1.0, -1.9), Vector3.ZERO, Vector3(0.18, 0.14, 0.18))
	# Deckhouse with lit windows and a curved roof, funnel behind it.
	F.part(self, F.box(), P.iron_plate(), Vector3(0, 1.25, 0.55), Vector3.ZERO, Vector3(1.15, 0.85, 1.3))
	F.part(self, F.cyl(), P.patina(), Vector3(0, 1.62, 0.55), Vector3(90, 0, 0), Vector3(1.3, 1.45, 0.5))
	for sd: float in [-1.0, 1.0]:
		var win := F.part(self, F.box(), P.furnace(), Vector3(sd * 0.58, 1.35, 0.55), Vector3.ZERO, Vector3(0.03, 0.2, 0.8))
		win.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stack(Vector3(0, 1.7, 0.95), 0.2, 1.1)
	# Stern wheel on two arms.
	for sd: float in [-1.0, 1.0]:
		F.part(self, F.box(), P.gunmetal(), Vector3(sd * 0.95, 0.72, 2.55), Vector3.ZERO, Vector3(0.1, 0.14, 1.3))
	_paddle(Vector3(0, 0.7, 3.05), 0.85, 0.8, 2.4)
	# Bow turret on its ring.
	F.part(self, F.torus(), P.bronze(), Vector3(0, 0.86, -1.3), Vector3.ZERO, Vector3(1.5, 0.5, 1.5))
	_dome(self, Vector3(0, 0.92, -1.3), 1.05)


# ------------------------------------------------------------- animation

## Call when the enemy shoots: its guns recoil and flash.
func fired() -> void:
	for k: Dictionary in _kicks:
		k["kick"] = k["throw"]
		k["glow"] = 1.0


func _process(delta: float) -> void:
	_animate(delta)


func _animate(delta: float) -> void:
	_t += delta
	for s: Array in _spins:
		(s[0] as Node3D).rotate_object_local(s[1], float(s[2]) * delta)
	for k: Dictionary in _kicks:
		k["kick"] = move_toward(float(k["kick"]), 0.0, delta * 0.7)
		k["glow"] = move_toward(float(k["glow"]), 0.0, delta * 14.0)
		var n: Node3D = k["node"]
		n.position = (k["base"] as Vector3) + n.basis.z * float(k["kick"])
		(k["flash"] as MeshInstance3D).scale = Vector3(0.16, 0.16, 0.3) * float(k["glow"])
	if _eye != null:
		_eye.rotation.y = aim
	for f: Array in _flames:
		var g: MeshInstance3D = f[0]
		g.scale = (f[1] as Vector3) * (1.0 + 0.1 * sin(_t * 31.0 + g.position.x * 9.0))

	match kind:
		"weaver":
			# The crank turns; each wing is pushed up and down by its rod.
			var a := _t * 9.0
			_crank.rotation.x = a
			for i in _wings.size():
				var w: Node3D = _wings[i][0]
				var s: float = _wings[i][1]
				var flap := sin(a) * 0.42
				w.rotation.z = s * flap
				var pin := _crank.position + Vector3(s * 0.03, cos(a) * 0.12, sin(a) * 0.12)
				var hold := w.position + Vector3(s * 0.32 * cos(flap), 0.32 * sin(flap) + 0.02, -0.2)
				_stretch(_links[i][0], pin, hold)
		"mine":
			var pulse := maxf(0.0, sin(_t * 2.4))
			for sp: MeshInstance3D in _spikes:
				sp.position.y = 0.62 + 0.09 * pulse
		"lancer":
			_coil_mat.emission_energy_multiplier = 0.2 + 5.0 * charge * charge
		"turret", "flak":
			# The pinion rolls on the ring as the dome turns.
			_crank.rotation.y = -aim * _pin_ratio
