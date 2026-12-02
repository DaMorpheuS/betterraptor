extends "res://scripts/clockwork_foes.gd"
## Boss hulls in the clockwork style, and the Citadel's deck parts.
## `Bosses.new("airship", accent)`. Authored facing -Z like every clockwork
## model. Positions match the old hulls in `boss.gd` with z negated.
##
## The owner can set `charge` (0 to 1: hatches open, coils glow) and call
## `fired()` (broadside guns recoil, claws snap).

const HULLS := ["airship", "gear", "fortress", "mantis", "twin", "citadel"]
const PARTS := ["battery", "boiler"]
## Where turrets can sit, per hull (x is mirrored).
const MOUNTS := {
	"airship": [Vector3(2.4, 1.75, -0.9), Vector3(4.3, 1.2, 0.7), Vector3(1.2, 1.75, 1.0)],
	"gear": [Vector3(3.0, 0.6, -1.9), Vector3(3.5, 0.6, 1.3), Vector3(1.5, 0.6, -3.3)],
	# Two only: a third would sit on the mortar hatches.
	"fortress": [Vector3(2.6, 0.5, -1.6), Vector3(5.2, 0.4, -0.3)],
	# The Mantis has none: its back moves. It shoots from its six legs.
	"mantis": [],
	"twin": [Vector3(3.7, 1.05, -2.3), Vector3(3.7, 1.05, 2.2), Vector3(1.7, 0.6, 0.0)],
	"citadel": [],
}
## The Citadel is a square fortress: six batteries on the walls, four
## boilers in the court round the keep.
const BATTERY_AT := [Vector3(-6.2, 0.55, -4.9), Vector3(6.2, 0.55, -4.9), Vector3(-6.2, 0.55, 4.9), Vector3(6.2, 0.55, 4.9),
	Vector3(-2.9, 0.55, -4.3), Vector3(2.9, 0.55, -4.3)]
const BOILER_AT := [Vector3(-4.7, 0.55, -1.0), Vector3(4.7, 0.55, -1.0), Vector3(-2.4, 0.55, 4.0), Vector3(2.4, 0.55, 4.0)]

var accent: Color
var paint: StandardMaterial3D
## The glowing heart; pulses by itself.
var core_mat: StandardMaterial3D
var arc: Node3D
var shutters: Node3D

var _gears: Array = []
var _sways: Array = []
var _lids: Array = []
var _pincers: Array = []
var _pumps: Array = []
var _snap: float = 0.0
var _stings: Array = []
var _ports: Array = []
var _wheel: Node3D
## Gearwheel: the angle of each rim port on the wheel, before its spin.
var port_angle: Array = []
var _sparks: Array = []
var _flames_out: Array = []
## How fast the core pulses; the owner raises it when the boss is enraged.
var pulse: float = 4.0
## Gearwheel: how fast the great wheel turns (rad/s, signed).
var wheel_speed: float = 0.5
## Mantis: where its six leg emitters are, in model space.
var sting_at: Array = []
var _glow_mat: StandardMaterial3D


func _init(hull: String = "airship", colour: Color = Color(0.22, 0.48, 0.4)) -> void:
	super("")
	kind = hull
	accent = colour
	paint = P.paint(colour)
	core_mat = StandardMaterial3D.new()
	M.keep("boss_core", core_mat)
	core_mat.albedo_color = Color(1.0, 0.4, 0.1)
	core_mat.emission_enabled = true
	core_mat.emission = Color(1.0, 0.4, 0.1)
	core_mat.emission_energy_multiplier = 4.0
	call("_build_" + hull)
	_animate(0.0)


# --------------------------------------------------------------- helpers

## A band round a lofted hull, on any parent.
func _band(parent: Node3D, profile: Array, z: float, mat: Material, wide: float = 0.07, grow: float = 0.03) -> void:
	var rings: Array = []
	for dz: float in [-wide, wide]:
		var p := K.profile_at(profile, z + dz)
		rings.append(K.ring(float(p[0]) + grow, float(p[1]) + grow, p[2], z + dz, 24))
	_mesh(parent, _memo(func() -> Mesh: return K.skin(rings)), mat)


## Puts a round platform on a column under each turret. The owner calls
## this with the mounts that really carry a turret, so none stands empty.
func add_platforms(points: Array) -> void:
	for pt: Vector3 in points:
		for s: float in [-1.0, 1.0]:
			var at := Vector3(pt.x * s, pt.y, pt.z)
			F.part(self, F.cyl(), P.gunmetal(), at + Vector3(0, -0.7, 0), Vector3.ZERO, Vector3(1.1, 1.2, 1.1))
			F.part(self, F.cyl(), P.gunmetal(), at + Vector3(0, -0.12, 0), Vector3.ZERO, Vector3(2.1, 0.16, 2.1))


## The core: a glowing sphere in a brass collar.
func _core(at: Vector3, size: float) -> void:
	F.part(self, F.sphere(), core_mat, at, Vector3.ZERO, Vector3(size, size * 0.7, size))
	F.part(self, F.torus(), P.bronze(), at + Vector3(0, -size * 0.12, 0), Vector3.ZERO, Vector3(size * 1.28, size * 1.4, size * 1.28))


## A lift rotor on a mast inside a guard ring.
func _lift_rotor(at: Vector3, radius: float, speed: float) -> void:
	F.part(self, F.cyl(), P.gunmetal(), at + Vector3(0, -0.3, 0), Vector3.ZERO, Vector3(0.22, 0.6, 0.22))
	var rotor := _node(self, at)
	F.part(rotor, F.cyl(), P.bronze(), Vector3.ZERO, Vector3.ZERO, Vector3(0.4, 0.14, 0.4))
	_blades(rotor, 4, radius, radius * 0.24, P.gunmetal())
	_spin(rotor, Vector3.UP, speed)
	var d := (radius + 0.12) * 2.0 / 0.86
	F.part(self, F.torus(), P.patina(), at + Vector3(0, -0.08, 0), Vector3.ZERO, Vector3(d, 1.0, d))


## A propeller turning about the Z axis, with a spinner cap.
func _prop(parent: Node3D, at: Vector3, radius: float, count: int, speed: float) -> void:
	var hub := _node(parent, at)
	F.part(hub, F.sphere(), P.bronze(), Vector3.ZERO, Vector3.ZERO, Vector3(radius * 0.36, radius * 0.36, radius * 0.5))
	_blades(hub, count, radius, radius * 0.26, P.gunmetal(), false)
	_spin(hub, Vector3.BACK, speed)


func _sway(node: Node3D, axis: String, amp: float, speed: float, phase: float = 0.0) -> void:
	_sways.append([node, axis, amp, speed, phase, float(node.rotation[axis])])


static var _flame_m: StandardMaterial3D
static var _flame_g: Gradient


## Bright, see-through fire that adds its light to what is behind it.
static func _flame_mat() -> StandardMaterial3D:
	if _flame_m == null:
		_flame_m = StandardMaterial3D.new()
		_flame_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flame_m.vertex_color_use_as_albedo = true
		_flame_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flame_m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return _flame_m


static func _flame_ramp() -> Gradient:
	if _flame_g == null:
		_flame_g = Gradient.new()
		_flame_g.set_color(0, Color(1.0, 0.9, 0.45, 0.95))
		_flame_g.set_color(1, Color(0.8, 0.1, 0.02, 0.0))
		_flame_g.add_point(0.45, Color(1.0, 0.45, 0.08, 0.7))
	return _flame_g


# --------------------------------------------------------------- airship

## Dreadnought: an armoured airship flying broadside on. Bow to -X, stern
## with fins, rudder and propellers to +X, a gun gallery along the front.
func _build_airship() -> void:
	var env := _node(self)
	env.rotation.y = PI * 0.5
	var hull := [[-5.6, 0.0, 0.0, 0.0], [-5.0, 0.95, 0.7, 0.0], [-3.4, 1.85, 1.3, 0.0], [0.0, 2.1, 1.5, 0.0], [3.4, 1.85, 1.3, 0.0], [5.0, 0.95, 0.7, 0.0], [5.6, 0.0, 0.0, 0.0]]
	_mesh(env, _memo(func() -> Mesh: return K.loft(hull, 6, 28, 2.2)), paint)
	for z: float in [-4.5, -3.4, -2.3, -1.15, 0.0, 1.15, 2.3, 3.4, 4.5]:
		_band(env, hull, z, P.hull_iron(), 0.09, 0.035)
	# Top deck with the bridge, the core and two stacks.
	F.part(self, F.box(), P.gunmetal(), Vector3(0, 1.5, 0), Vector3.ZERO, Vector3(7.4, 0.12, 2.5))
	for z: float in [-1.25, 1.25]:
		var rail := PackedVector3Array([Vector3(-3.7, 1.75, z), Vector3(0, 1.78, z), Vector3(3.7, 1.75, z)])
		_mesh(self, _memo(func() -> Mesh: return K.tube(rail, 0.035, 6, 3)), P.bronze())
		for i in 9:
			F.part(self, F.cyl(), P.bronze(), Vector3(-3.7 + 0.925 * i, 1.65, z), Vector3.ZERO, Vector3(0.05, 0.24, 0.05))
	F.part(self, F.box(), P.hull_iron(), Vector3(0, 1.9, 0.5), Vector3.ZERO, Vector3(1.9, 0.7, 1.1))
	F.part(self, F.cyl(), P.patina(), Vector3(0, 2.25, 0.5), Vector3(0, 0, 90), Vector3(0.5, 2.05, 1.25))
	var win := F.part(self, F.box(), P.furnace(), Vector3(0, 1.95, -0.06), Vector3.ZERO, Vector3(1.5, 0.2, 0.04))
	win.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_core(Vector3(0, 1.85, -0.75), 1.25)
	for s: float in [-1.0, 1.0]:
		_stack(Vector3(s * 2.3, 1.5, 0.55), 0.27, 1.15)
	# Gun gallery along the front: five ports on a brass rail.
	var gallery := PackedVector3Array()
	for x: float in [-4.2, -3.2, -1.6, 0.0, 1.6, 3.2, 4.2]:
		gallery.append(Vector3(x, -0.05, -float(K.profile_at(hull, x)[0]) - 0.12))
	_mesh(self, _memo(func() -> Mesh: return K.tube(gallery, 0.07, 8, 4)), P.bronze())
	for x: float in [-3.2, -1.6, 0.0, 1.6, 3.2]:
		var gz := -float(K.profile_at(hull, x)[0])
		F.part(self, F.box(), P.gunmetal(), Vector3(x, -0.05, gz + 0.1), Vector3.ZERO, Vector3(0.7, 0.5, 0.5))
		_gun(self, Vector3(x, -0.05, gz - 0.05), 0.95, 0.09)
	# Bow cap with a lamp.
	F.part(self, F.cone(), P.bronze(), Vector3(-5.45, 0, 0), Vector3(0, 0, 90), Vector3(1.5, 1.1, 1.5))
	F.part(self, F.sphere(), P.ember(), Vector3(-6.0, 0, 0), Vector3.ZERO, Vector3(0.36, 0.36, 0.36))
	# Stern: fins either side and on top, a rudder that swings, and two
	# propellers on outriggers.
	var tail := _node(self, Vector3(3.9, 0, 0))
	tail.rotation.y = PI * 0.5
	for s: float in [-1.0, 1.0]:
		_mesh(tail, _memo(func() -> Mesh: return K.wing(s, 2.0, 1.6, 0.8, 0.7, 0.07, 5)), P.patina(), Vector3(s * 0.9, 0, 0))
	var fin := _mesh(tail, _memo(func() -> Mesh: return K.wing(1.0, 1.7, 1.6, 0.8, 0.7, 0.07, 5)), P.patina(), Vector3(0, 0.7, 0))
	fin.rotation.z = PI * 0.5
	var rudder := _node(self, Vector3(5.5, 1.5, 0))
	F.part(rudder, F.box(), paint, Vector3(0.55, 0, 0), Vector3.ZERO, Vector3(1.1, 1.3, 0.08))
	F.part(rudder, F.cyl(), P.bronze(), Vector3.ZERO, Vector3.ZERO, Vector3(0.12, 1.4, 0.12))
	_sway(rudder, "y", 0.45, 1.1)
	for s: float in [-1.0, 1.0]:
		F.part(self, F.box(), P.gunmetal(), Vector3(4.3, -0.1, s * 1.7), Vector3.ZERO, Vector3(0.2, 0.16, 1.6))
		F.part(self, F.cyl(), P.hull_iron(), Vector3(4.5, -0.1, s * 2.5), Vector3(0, 0, 90), Vector3(0.75, 1.7, 0.75))
		F.part(self, F.torus(), P.bronze(), Vector3(3.8, -0.1, s * 2.5), Vector3(0, 0, 90), Vector3(0.95, 0.8, 0.95))
		var mount := _node(self, Vector3(5.5, -0.1, s * 2.5))
		mount.rotation.y = PI * 0.5
		_prop(mount, Vector3.ZERO, 1.0, 4, 13.0 * s)
		# Lift rotors forward, on the envelope's shoulders.
		_lift_rotor(Vector3(-4.4, 1.5, s * 1.5), 0.85, 18.0 * s)


# ------------------------------------------------------------------ gear

## Gearwheel: a great toothed wheel turning under a fixed frame. On the
## hub a sun gear drives four planet gears, tooth for tooth.
func _build_gear() -> void:
	var wheel := _node(self)
	_mesh(wheel, _memo(func() -> Mesh: return K.gear(36, 0.26, 0.8, 1.0)), P.hull_iron())
	var in_r := K.gear_inner(36, 0.26, 1.0)
	F.part(wheel, F.cyl(), P.iron(), Vector3(0, -0.15, 0), Vector3.ZERO, Vector3(in_r * 2.0 + 0.1, 0.3, in_r * 2.0 + 0.1))
	for i in 3:
		F.part(wheel, F.box(), paint, Vector3(0, 0.05, 0), Vector3(0, 60.0 * i, 0), Vector3(in_r * 2.0 + 0.3, 0.5, 0.8))
	for i in 6:
		var a := TAU * i / 6.0
		F.part(wheel, F.cyl(), P.bronze(), Vector3(cos(a), 0, sin(a)) * (in_r + 0.45) + Vector3(0, 0.42, 0), Vector3.ZERO, Vector3(0.5, 0.1, 0.5))
		# A gun port on the rim, pointing outwards. It turns with the wheel,
		# so the Gearwheel sprays shots in every direction as it spins.
		var pa := a + PI / 6.0
		var out := Vector3(cos(pa), 0, sin(pa))
		F.part(wheel, F.box(), P.bronze(), out * 4.25 + Vector3(0, 0.35, 0), Vector3(0, -rad_to_deg(pa), 0), Vector3(1.0, 0.5, 0.9))
		F.part(wheel, F.cyl(), P.gunmetal(), out * 4.75 + Vector3(0, 0.35, 0), Vector3(0, -rad_to_deg(pa), 90), Vector3(0.5, 1.0, 0.5))
		F.part(wheel, F.cyl(), P.bronze(), out * 5.2 + Vector3(0, 0.35, 0), Vector3(0, -rad_to_deg(pa), 90), Vector3(0.64, 0.14, 0.64))
		var port := F.part(wheel, F.sphere(), P.furnace(), out * 5.3 + Vector3(0, 0.35, 0), Vector3.ZERO, Vector3(0.3, 0.3, 0.3))
		port.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ports.append([port, 0.0])
		port_angle.append(pa)
	var rd := (in_r + 0.08) * 2.0 / 0.86
	F.part(wheel, F.torus(), P.bronze(), Vector3(0, 0.4, 0), Vector3.ZERO, Vector3(rd, 0.8, rd))
	_wheel = wheel
	# Fixed frame: a ring that carries the turrets, on four arms.
	var fd := 3.6 * 2.0 / 0.86
	F.part(self, F.torus(), P.patina(), Vector3(0, 0.42, 0), Vector3.ZERO, Vector3(fd, 1.7, fd))
	for i in 4:
		var a := PI * 0.5 * i
		var out := Vector3(cos(a), 0, sin(a))
		F.part(self, F.box(), P.gunmetal(), out * 2.3 + Vector3(0, 0.5, 0), Vector3(0, -rad_to_deg(a), 0), Vector3(2.8, 0.16, 0.34))
		# Planet gear on the arm, meshing with the sun gear.
		var planet := _node(self, out * (0.18 * 11.0) + Vector3(0, 0.72, 0))
		_mesh(planet, _memo(func() -> Mesh: return K.gear(8, 0.18, 0.22, 0.2)), P.bronze())
		F.part(planet, F.cyl(), P.gunmetal(), Vector3(0, 0.02, 0), Vector3.ZERO, Vector3(0.3, 0.4, 0.3))
		_gears.append([planet, a, 14.0 / 8.0, 8.0, -1.3])
	F.part(self, F.cyl(), paint, Vector3(0, 0.45, 0), Vector3.ZERO, Vector3(2.0, 0.5, 2.0))
	var sun := _node(self, Vector3(0, 0.72, 0))
	_mesh(sun, _memo(func() -> Mesh: return K.gear(14, 0.18, 0.24, 0.3)), P.patina())
	for i in 2:
		F.part(sun, F.box(), P.patina(), Vector3.ZERO, Vector3(0, 90.0 * i, 0), Vector3(2.0, 0.12, 0.2))
	_gears.append([sun, 0.0, 0.0, 0.0, -1.3])
	_core(Vector3(0, 1.1, 0), 1.4)


# -------------------------------------------------------------- fortress

## Fortress: a heavy flying wing with four engines, a glazed bridge and a
## double row of mortar hatches that open for its carpet attack.
func _build_fortress() -> void:
	var hull := [[-5.0, 0.0, 0.0, 0.0], [-4.2, 1.0, 0.5, 0.0], [-2.2, 2.1, 0.74, 0.0], [1.8, 2.1, 0.72, 0.0], [3.1, 1.3, 0.5, 0.05], [3.6, 0.0, 0.0, 0.1]]
	_mesh(self, _memo(func() -> Mesh: return K.loft(hull, 6, 26, 3.4)), P.hull_iron())
	for z: float in [-3.4, -2.0, 2.0]:
		_band(self, hull, z, P.bronze(), 0.06, 0.03)
	# Painted nose, bridge glass, core.
	var nose := [[-5.02, 0.0, 0.0, 0.0], [-4.2, 1.03, 0.53, 0.0], [-3.5, 1.5, 0.66, 0.0]]
	_mesh(self, _memo(func() -> Mesh: return K.loft(nose, 4, 26, 3.4)), paint)
	_core(Vector3(0, 0.72, -2.5), 1.25)
	F.part(self, F.sphere(), P.glass(), Vector3(0, 0.72, -0.5), Vector3.ZERO, Vector3(1.6, 0.9, 2.0))
	for i in 3:
		F.part(self, F.torus(), P.bronze(), Vector3(0, 0.72, -1.1 + 0.6 * i), Vector3(90, 0, 0), Vector3(1.78 - 0.1 * absf(i - 1.0), 0.5, 1.02))
	# Mortar hatches behind the bridge.
	for i in 3:
		for s: float in [-1.0, 1.0]:
			var z := 0.95 + 0.72 * i
			var pit := F.part(self, F.box(), P.furnace(), Vector3(s * 0.62, 0.7, z), Vector3.ZERO, Vector3(0.8, 0.04, 0.5))
			pit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var lid := _node(self, Vector3(s * 1.08, 0.74, z))
			F.part(lid, F.box(), P.patina(), Vector3(-s * 0.46, 0, 0), Vector3.ZERO, Vector3(0.92, 0.06, 0.6))
			_lids.append([lid, s])
			# Flames roar out of the open pit.
			var flame := Fx.steam_trail(self, Vector3(s * 0.62, 0.72, z), 16, 0.5)
			flame.material_override = _flame_mat()
			flame.direction = Vector3(-s * 0.25, 1, 0)
			flame.spread = 14.0
			flame.initial_velocity_min = 4.0
			flame.initial_velocity_max = 7.5
			flame.lifetime = 0.42
			flame.color_ramp = _flame_ramp()
			flame.emitting = false
			_flames_out.append(flame)
	for s: float in [-1.0, 1.0]:
		_mesh(self, _memo(func() -> Mesh: return K.wing(s, 5.6, 4.4, 1.9, 1.5, 0.1, 9)), paint, Vector3(s * 1.7, 0.0, -1.9))
		# Spar and plate lines on the wing.
		var spar := PackedVector3Array([Vector3(s * 1.9, 0.26, -0.4), Vector3(s * 4.5, 0.2, 0.1), Vector3(s * 7.1, 0.1, 0.5)])
		_mesh(self, _memo(func() -> Mesh: return K.tube(spar, 0.09, 8, 3)), P.copper())
		for j in 2:
			var x: float = s * (3.4 + 2.2 * j)
			var lead: float = -1.9 + (absf(x) - 1.7) / 5.6 * 1.5
			F.cylz(self, P.hull_iron(), Vector3(x, 0.12, lead + 1.1), 0.62 - 0.08 * j, 3.2 - 0.5 * j)
			F.cylz(self, P.bronze(), Vector3(x, 0.12, lead - 0.4), 0.68 - 0.08 * j, 0.18)
			_prop(self, Vector3(x, 0.12, lead - 0.62), 1.15 - 0.15 * j, 4, 15.0 * s)
			_exhaust(Vector3(x, 0.12, lead + 2.7 - 0.25 * j), 0.46 - 0.06 * j)
		# Tip fin and a flap that works.
		var fin := _mesh(self, _memo(func() -> Mesh: return K.wing(1.0, 1.2, 1.9, 1.0, 0.7, 0.07, 4)), P.patina(), Vector3(s * 7.2, 0.0, -0.3))
		fin.rotation.z = PI * 0.5
		var flap := _node(self, Vector3(s * 3.3, 0.05, 2.15))
		flap.rotation.y = -s * 0.2
		F.part(flap, F.box(), P.patina(), Vector3(0, 0, 0.3), Vector3.ZERO, Vector3(2.6, 0.07, 0.6))
		_sway(flap, "x", 0.3, 0.9, s)


# ---------------------------------------------------------------- mantis

## Mantis: a narrow thorax, a segmented abdomen under wing cases that
## lift, and two jointed arms ending in pincers that snap.
func _build_mantis() -> void:
	var thorax := [[-2.0, 0.0, 0.0, 0.1], [-1.5, 1.2, 0.6, 0.1], [0.0, 2.1, 0.8, 0.0], [1.4, 1.5, 0.7, 0.0], [1.9, 0.9, 0.5, 0.0]]
	_mesh(self, _memo(func() -> Mesh: return K.loft(thorax, 5, 24, 2.6)), P.hull_iron())
	var abdomen := [[1.3, 0.9, 0.5, 0.0], [2.2, 1.7, 0.74, 0.05], [3.4, 1.75, 0.72, 0.08], [4.7, 1.0, 0.5, 0.1], [5.4, 0.0, 0.0, 0.12]]
	_mesh(self, _memo(func() -> Mesh: return K.loft(abdomen, 6, 24, 2.3)), P.iron_plate())
	for z: float in [1.9, 2.6, 3.3, 4.0, 4.6]:
		_band(self, abdomen, z, P.bronze(), 0.06, 0.03)
	# Vents glow along the back, under the wing cases.
	for i in 4:
		var vent := F.part(self, F.box(), P.furnace(), Vector3(0, 0.8, 2.1 + 0.6 * i), Vector3.ZERO, Vector3(0.9 - 0.12 * i, 0.06, 0.22))
		vent.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for s: float in [-1.0, 1.0]:
		var hinge := _node(self, Vector3(s * 0.12, 0.72, 1.7))
		var case := [[0.0, 0.0, 0.0, 0.0], [0.5, 0.75, 0.2, 0.0], [1.9, 0.85, 0.22, 0.0], [3.2, 0.45, 0.14, 0.0], [3.7, 0.0, 0.0, 0.0]]
		_mesh(hinge, _memo(func() -> Mesh: return K.loft(case, 5, 16, 2.2)), paint, Vector3(s * 0.85, 0.12, 0))
		hinge.rotation.y = s * 0.1
		_sway(hinge, "z", 0.2, 1.3, 0.0)
		_sways[-1][5] = s * 0.2
		_sways[-1][2] = s * 0.2
	_core(Vector3(0, 0.82, 0), 1.25)
	# Head with two lamp eyes and feelers; it looks at the player.
	_eye = _node(self, Vector3(0, 0.15, -2.0))
	F.part(_eye, F.sphere(), P.hull_iron(), Vector3(0, 0, -0.2), Vector3.ZERO, Vector3(1.8, 1.0, 1.5))
	for s: float in [-1.0, 1.0]:
		F.part(_eye, F.sphere(), core_mat, Vector3(s * 0.55, 0.3, -0.6), Vector3.ZERO, Vector3(0.55, 0.45, 0.55))
		F.part(_eye, F.torus(), P.bronze(), Vector3(s * 0.55, 0.26, -0.6), Vector3.ZERO, Vector3(0.72, 0.6, 0.72))
		var feeler := PackedVector3Array([Vector3(s * 0.3, 0.3, -0.8), Vector3(s * 0.7, 0.6, -1.5), Vector3(s * 1.3, 0.5, -2.1)])
		_mesh(_eye, _memo(func() -> Mesh: return K.tube(feeler, 0.04, 6, 4)), P.bronze())
		F.part(_eye, F.cone(), P.gunmetal(), Vector3(s * 0.3, -0.05, -1.0), Vector3(-90, 0, s * 12.0), Vector3(0.24, 0.7, 0.24))
	var tip := M.glow("boss_claw", Color(1.0, 0.15, 0.9), 4.0)
	for s: float in [-1.0, 1.0]:
		# Arm: shoulder, upper arm out to the elbow, forearm forward to the
		# wrist, two pincers. A piston from the thorax works the upper arm.
		var shoulder := _node(self, Vector3(s * 1.7, 0.2, -0.9))
		F.part(self, F.sphere(), P.bronze(), shoulder.position, Vector3.ZERO, Vector3(1.0, 0.8, 1.0))
		var elbow_at := Vector3(s * 2.7, 0, -0.3)
		var upper := _link(shoulder, 0.42, P.hull_iron())
		_stretch(upper, Vector3.ZERO, elbow_at)
		var elbow := _node(shoulder, elbow_at)
		F.part(elbow, F.sphere(), P.bronze(), Vector3.ZERO, Vector3.ZERO, Vector3(0.95, 0.8, 0.95))
		var wrist_at := Vector3(-s * 1.0, 0, -3.1)
		var fore := _link(elbow, 0.36, paint)
		_stretch(fore, Vector3.ZERO, wrist_at)
		var tendon := PackedVector3Array([Vector3(s * 0.25, 0.25, -0.3), Vector3(-s * 0.2, 0.42, -1.6), Vector3(-s * 0.85, 0.25, -2.8)])
		_mesh(elbow, _memo(func() -> Mesh: return K.tube(tendon, 0.06, 6, 4)), P.copper())
		var wrist := _node(elbow, wrist_at)
		F.part(wrist, F.sphere(), tip, Vector3.ZERO, Vector3.ZERO, Vector3(0.6, 0.6, 0.6))
		F.part(wrist, F.torus(), P.bronze(), Vector3.ZERO, Vector3.ZERO, Vector3(0.9, 1.2, 0.9))
		for side: float in [-1.0, 1.0]:
			var pin := _node(wrist, Vector3(side * 0.22, 0, -0.2))
			F.part(pin, F.cone(), P.gunmetal(), Vector3(side * 0.12, 0, -0.85), Vector3(-90, 0, 0), Vector3(0.5, 1.7, 0.4))
			F.part(pin, F.box(), P.bronze(), Vector3(side * 0.12, 0, -0.2), Vector3.ZERO, Vector3(0.3, 0.3, 0.5))
			_pincers.append([pin, side])
		_sway(shoulder, "y", 0.07, 1.6, s * 1.2)
		_sway(elbow, "y", 0.06, 2.3, s * 0.4)
		var rod := _link(self, 0.12, P.steel())
		_pumps.append(["rod", rod, Vector3(s * 0.9, 0.5, 0.2), shoulder, elbow_at * 0.6 + Vector3(0, 0.25, 0)])
		F.part(self, F.cyl(), P.gunmetal(), Vector3(s * 0.9, 0.5, 0.2), Vector3.ZERO, Vector3(0.4, 0.3, 0.4))
		# Three legs trailing back, each ending in a small pincer round a
		# glowing emitter: the Mantis fires its seeking shots from these.
		for i in 3:
			var z0 := 0.4 + 0.75 * i
			var tip_at := Vector3(s * 4.15, 0.35, z0 + 2.0 + 0.6 * i)
			var knee := Vector3(s * 2.6, 0.55, z0 + 0.5 + 0.3 * i)
			var leg := PackedVector3Array([Vector3(s * 1.4, 0.0, z0), knee, Vector3(s * 3.6, 0.6, z0 + 1.4 + 0.5 * i), tip_at])
			_mesh(self, _memo(func() -> Mesh: return K.tube(leg, 0.11, 8, 5)), P.gunmetal())
			F.part(self, F.sphere(), P.bronze(), knee, Vector3.ZERO, Vector3(0.4, 0.4, 0.4))
			var sting := _node(self, tip_at)
			sting.rotation.y = atan2(-(tip_at.x - leg[2].x), -(tip_at.z - leg[2].z))
			F.part(sting, F.torus(), P.bronze(), Vector3.ZERO, Vector3(90, 0, 0), Vector3(0.62, 0.9, 0.62))
			var orb := F.part(sting, F.sphere(), tip, Vector3(0, 0, -0.1), Vector3.ZERO, Vector3(0.36, 0.36, 0.36))
			orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for side: float in [-1.0, 1.0]:
				var jaw := _node(sting, Vector3(side * 0.17, 0, -0.1))
				F.part(jaw, F.cone(), P.gunmetal(), Vector3(side * 0.06, 0, -0.42), Vector3(-90, 0, 0), Vector3(0.24, 0.85, 0.2))
				_pincers.append([jaw, side])
			_stings.append([orb, 0.0])
			sting_at.append(tip_at)


# ------------------------------------------------------------------ twin

## Twin Coil: two hulls joined by a trussed bridge. Each carries a coil
## tower; lightning stands between the two towers.
func _build_twin() -> void:
	var arc_mat := M.glow("boss_arc", Color(1.0, 0.15, 0.9), 5.0)
	_glow_mat = StandardMaterial3D.new()
	M.keep("boss_glow", _glow_mat)
	_glow_mat.albedo_color = Color(0.6, 0.3, 0.22)
	_glow_mat.metallic = 0.9
	_glow_mat.roughness = 0.4
	_glow_mat.emission_enabled = true
	_glow_mat.emission = Color(1.0, 0.15, 0.9)
	# Bridge: a deck on two trusses, with the core in the middle.
	F.part(self, F.box(), P.hull_iron(), Vector3(0, 0.2, 0), Vector3.ZERO, Vector3(5.6, 0.4, 1.5))
	for z: float in [-0.85, 0.85]:
		for i in 6:
			var x0 := -2.5 + i * 1.0 - 0.5
			var up := (i % 2 == 0)
			var brace := _link(self, 0.09, P.bronze())
			_stretch(brace, Vector3(x0, 0.4 if up else 1.0, z), Vector3(x0 + 1.0, 1.0 if up else 0.4, z))
		var chord := PackedVector3Array([Vector3(-3.0, 1.0, z), Vector3(0, 1.05, z), Vector3(3.0, 1.0, z)])
		_mesh(self, _memo(func() -> Mesh: return K.tube(chord, 0.07, 8, 3)), P.bronze())
	_core(Vector3(0, 0.75, 0), 1.3)
	for s: float in [-1.0, 1.0]:
		var hx: float = s * 3.7
		var hull := [[-3.6, 0.0, 0.0, 0.0], [-2.9, 0.8, 0.6, 0.0], [-1.4, 1.3, 0.95, 0.0], [1.6, 1.3, 0.95, 0.0], [2.9, 0.95, 0.75, 0.0], [3.4, 0.6, 0.55, 0.0]]
		var body := _node(self, Vector3(hx, 0, 0))
		_mesh(body, _memo(func() -> Mesh: return K.loft(hull, 6, 24, 2.4)), paint)
		for z: float in [-2.4, -1.2, 0.0, 1.2, 2.4]:
			_band(body, hull, z, P.hull_iron(), 0.08, 0.03)
		_exhaust(Vector3(hx, 0, 3.45), 0.5)
		F.cylz(self, P.bronze(), Vector3(hx, 0, 3.3), 0.62, 0.16)
		F.part(self, F.cone(), P.bronze(), Vector3(hx, 0, -3.5), Vector3(-90, 0, 0), Vector3(0.7, 0.8, 0.7))
		var fin := _mesh(self, _memo(func() -> Mesh: return K.wing(s, 1.3, 2.0, 1.0, 0.8, 0.07, 4)), P.patina(), Vector3(hx + s * 1.1, 0.0, 0.9))
		fin.rotation.z = s * 0.25
		# Capacitor drum that turns, in a cradle on the outer flank.
		var drum := _node(self, Vector3(hx + s * 1.05, 0.55, -1.1))
		F.cylz(drum, P.copper(), Vector3.ZERO, 0.42, 1.5)
		for i in 4:
			F.part(drum, F.box(), P.bronze(), Vector3.ZERO, Vector3(0, 0, 45.0 * i), Vector3(0.9, 0.08, 1.4))
		_spin(drum, Vector3.BACK, 3.0 * s)
		for z: float in [-1.9, -0.3]:
			F.part(self, F.box(), P.gunmetal(), Vector3(hx + s * 1.05, 0.4, z), Vector3.ZERO, Vector3(0.7, 0.9, 0.1))
		# Coil tower: an iron foot, a copper column wound with rings, a ball.
		F.part(self, F.cyl(), P.hull_iron(), Vector3(hx, 1.05, 0), Vector3.ZERO, Vector3(1.5, 0.4, 1.5))
		F.part(self, F.cyl(), P.copper(), Vector3(hx, 1.85, 0), Vector3.ZERO, Vector3(0.6, 1.5, 0.6))
		for i in 6:
			F.part(self, F.torus(), _glow_mat, Vector3(hx, 1.35 + 0.2 * i, 0), Vector3.ZERO, Vector3(1.25 - 0.06 * i, 1.0, 1.25 - 0.06 * i))
		F.part(self, F.torus(), P.bronze(), Vector3(hx, 2.6, 0), Vector3.ZERO, Vector3(1.5, 1.3, 1.5))
		F.part(self, F.sphere(), arc_mat, Vector3(hx, 2.8, 0), Vector3.ZERO, Vector3(0.85, 0.85, 0.85))
		for i in 3:
			var a := TAU * i / 3.0 + 0.4
			var stay := _link(self, 0.05, P.gunmetal())
			_stretch(stay, Vector3(hx + cos(a) * 1.05, 0.9, sin(a) * 1.05), Vector3(hx + cos(a) * 0.3, 2.5, sin(a) * 0.3))
	arc = _node(self, Vector3(0, 2.8, 0))
	for i in 4:
		var x0 := -3.3 + 1.65 * i
		var y0 := 0.0 if i == 0 else (0.28 if i % 2 == 1 else -0.25)
		var y1 := 0.0 if i == 3 else (0.28 if i % 2 == 0 else -0.25)
		var bolt := _link(arc, 0.1, arc_mat)
		_stretch(bolt, Vector3(x0, y0, 0), Vector3(x0 + 1.65, y1, 0))
		bolt.get_child(0).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# --------------------------------------------------------------- citadel

## Citadel: a square flying fortress, far larger than the other bosses.
## Walls with a round bastion on each corner, a gatehouse, a court with
## the boilers, and in the middle the keep, whose gear ring turns round the
## shuttered core.
func _build_citadel() -> void:
	var hw := 6.5
	var hd := 5.5
	F.part(self, F.box(), P.hull_iron(), Vector3.ZERO, Vector3.ZERO, Vector3(hw * 2.0, 1.0, hd * 2.0))
	# Painted court floor and a raised round dais for the keep.
	F.part(self, F.box(), paint, Vector3(0, 0.5, 0.2), Vector3.ZERO, Vector3(hw * 2.0 - 2.2, 0.05, hd * 2.0 - 2.4))
	F.part(self, F.cyl(), P.hull_iron(), Vector3(0, 0.55, 0), Vector3.ZERO, Vector3(7.4, 0.2, 7.4))
	F.part(self, F.torus(), P.bronze(), Vector3(0, 0.62, 0), Vector3.ZERO, Vector3(8.5, 1.0, 8.5))
	# Walls with merlons on all four sides.
	for sz: float in [-1.0, 1.0]:
		F.part(self, F.box(), P.patina(), Vector3(0, 0.72, sz * (hd - 0.3)), Vector3.ZERO, Vector3(hw * 2.0, 0.5, 0.6))
		for i in 13:
			F.part(self, F.box(), P.iron_plate(), Vector3(-hw + 0.5 + i * (hw * 2.0 - 1.0) / 12.0, 1.08, sz * (hd - 0.3)), Vector3.ZERO, Vector3(0.55, 0.26, 0.66))
	for sx: float in [-1.0, 1.0]:
		F.part(self, F.box(), P.patina(), Vector3(sx * (hw - 0.3), 0.72, 0), Vector3.ZERO, Vector3(0.6, 0.5, hd * 2.0))
		for i in 11:
			F.part(self, F.box(), P.iron_plate(), Vector3(sx * (hw - 0.3), 1.08, -hd + 0.5 + i * (hd * 2.0 - 1.0) / 10.0), Vector3.ZERO, Vector3(0.66, 0.26, 0.55))
	# Corner bastions: round drums that carry a battery each.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var c := Vector3(sx * 6.2, 0, sz * 4.9)
			F.part(self, F.cyl(), P.hull_iron(), c + Vector3(0, 0.05, 0), Vector3.ZERO, Vector3(4.7, 1.1, 4.7))
			F.part(self, F.torus(), P.bronze(), c + Vector3(0, 0.6, 0), Vector3.ZERO, Vector3(5.3, 1.3, 5.3))
			F.part(self, F.torus(), paint, c + Vector3(0, 0.1, 0), Vector3.ZERO, Vector3(5.5, 3.0, 5.5))
			# Lift rotor on an outrigger beyond each bastion.
			F.part(self, F.box(), P.gunmetal(), c + Vector3(sx * 2.9, 0.2, 0), Vector3.ZERO, Vector3(1.6, 0.2, 0.3))
			_lift_rotor(c + Vector3(sx * 3.7, 0.75, 0), 1.15, 20.0 * sx * sz)
		# A watch tower with a copper roof in the middle of each side wall.
		var tw := Vector3(sx * (hw - 0.2), 0, 0)
		F.part(self, F.cyl(), paint, tw + Vector3(0, 1.1, 0), Vector3.ZERO, Vector3(1.5, 2.0, 1.5))
		F.part(self, F.torus(), P.bronze(), tw + Vector3(0, 2.05, 0), Vector3.ZERO, Vector3(2.0, 1.4, 2.0))
		F.part(self, F.cone(), P.patina(), tw + Vector3(0, 2.75, 0), Vector3.ZERO, Vector3(1.9, 1.4, 1.9))
		for i in 4:
			var a := PI * 0.5 * i + 0.4
			var slit := F.part(self, F.box(), P.furnace(), tw + Vector3(sin(a) * 0.75, 1.5, cos(a) * 0.75), Vector3(0, rad_to_deg(a), 0), Vector3(0.14, 0.4, 0.04))
			slit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_stack(Vector3(sx * 0.9, 0.5, hd - 0.9), 0.38, 2.0)
		# Marked pads for the front-wall batteries.
		F.part(self, F.cyl(), P.gunmetal(), Vector3(sx * 2.9, 0.56, -4.3), Vector3.ZERO, Vector3(3.0, 0.1, 3.0))
	# Gatehouse on the front wall.
	F.part(self, F.box(), paint, Vector3(0, 1.0, -hd + 0.2), Vector3.ZERO, Vector3(2.0, 1.4, 1.2))
	F.part(self, F.cyl(), P.patina(), Vector3(0, 1.7, -hd + 0.2), Vector3(0, 0, 90), Vector3(0.9, 2.1, 1.3))
	var gate := F.part(self, F.box(), P.furnace(), Vector3(0, 0.85, -hd - 0.41), Vector3.ZERO, Vector3(0.9, 0.9, 0.04))
	gate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Steam mains from the four boilers to the keep.
	for at: Vector3 in BOILER_AT:
		var to := Vector3(at.x, 0, at.z).normalized() * 2.4
		var mid := (Vector3(at.x, 0, at.z) + to) * 0.5
		var main := PackedVector3Array([Vector3(at.x, 1.0, at.z), mid + Vector3(0, 1.25, 0), to + Vector3(0, 1.0, 0)])
		_mesh(self, _memo(func() -> Mesh: return K.tube(main, 0.17, 10, 5)), P.copper())
		F.part(self, F.cyl(), P.gunmetal(), Vector3(at.x, 0.66, at.z), Vector3.ZERO, Vector3(3.1, 0.06, 3.1))
	# Keep: a painted drum, a gear ring turning round it, two idlers.
	F.part(self, F.cyl(), paint, Vector3(0, 1.0, 0), Vector3.ZERO, Vector3(5.0, 1.0, 5.0))
	var ring := _node(self, Vector3(0, 1.55, 0))
	_mesh(ring, _memo(func() -> Mesh: return K.gear(30, 0.17, 0.3, 0.5)), P.bronze())
	_gears.append([ring, 0.0, 0.0, 0.0, 0.5])
	for dir: float in [0.5, PI - 0.5]:
		var idler := _node(self, Vector3(cos(dir), 0, sin(dir)) * (0.17 * 20.0) + Vector3(0, 1.55, 0))
		_mesh(idler, _memo(func() -> Mesh: return K.gear(10, 0.17, 0.3, 0.25)), P.patina())
		F.part(idler, F.cyl(), P.gunmetal(), Vector3(0, -0.5, 0), Vector3.ZERO, Vector3(0.4, 1.3, 0.4))
		_gears.append([idler, dir, 3.0, 10.0, 0.5])
	# The fortress is live: lightning crawls along its walls and across the
	# court, and jumps between the tower tops, the bastions and the keep.
	var spark_mat := M.glow("citadel_spark", Color(0.4, 0.7, 1.0), 7.0)
	var wy := 1.3
	# Each entry: [from A, to A, from B, to B, how far it wanders sideways].
	# The arc starts between the A points and ends between the B points.
	var paths: Array = []
	for sz: float in [-1.0, 1.0]:
		var z := sz * (hd - 0.3)
		paths.append([Vector3(-hw, wy, z), Vector3(-1.0, wy, z), Vector3(1.0, wy, z), Vector3(hw, wy, z), 0.35])
		paths.append([Vector3(hw, wy, z), Vector3(1.0, wy, z), Vector3(-1.0, wy, z), Vector3(-hw, wy, z), 0.35])
	for sx: float in [-1.0, 1.0]:
		var x := sx * (hw - 0.3)
		paths.append([Vector3(x, wy, -hd), Vector3(x, wy, -0.5), Vector3(x, wy, 0.5), Vector3(x, wy, hd), 0.35])
		var top := Vector3(sx * (hw - 0.2), 3.5, 0)
		F.part(self, F.sphere(), spark_mat, top, Vector3.ZERO, Vector3(0.4, 0.4, 0.4))
		# Tower top to the keep, and to the bastions on its side.
		paths.append([top, Vector3(sx * 2.5, 1.8, 0.4), top, Vector3(sx * 2.5, 1.8, -0.4), 0.7])
		for sz: float in [-1.0, 1.0]:
			paths.append([top, Vector3(sx * 6.2, 0.9, sz * 2.8), top, Vector3(sx * 5.0, 0.9, sz * 3.4), 0.6])
			# Across the court, from the keep ring out to a bastion.
			paths.append([Vector3(sx * 1.9, 1.75, sz * 1.9), Vector3(sx * 3.4, 0.7, sz * 2.6), Vector3(sx * 1.9, 1.75, sz * 1.9), Vector3(sx * 5.0, 0.9, sz * 3.6), 0.5])
	# Round the keep's gear ring.
	for i in 6:
		var a0 := TAU * i / 6.0
		paths.append([Vector3(cos(a0), 0, sin(a0)) * 2.75 + Vector3(0, 1.8, 0), Vector3(cos(a0 + 0.9), 0, sin(a0 + 0.9)) * 2.75 + Vector3(0, 1.8, 0),
			Vector3(cos(a0 + 0.9), 0, sin(a0 + 0.9)) * 2.75 + Vector3(0, 1.8, 0), Vector3(cos(a0 + 1.8), 0, sin(a0 + 1.8)) * 2.75 + Vector3(0, 1.8, 0), 0.3])
	for i in 7:
		var sp := _node(self)
		var links: Array = []
		for j in 9:
			var seg := _link(sp, 0.13, spark_mat)
			seg.get_child(0).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			links.append(seg)
		var glim := OmniLight3D.new()
		glim.light_color = Color(0.4, 0.65, 1.0)
		glim.light_energy = 6.0
		glim.omni_range = 6.0
		sp.add_child(glim)
		sp.visible = false
		_sparks.append({"node": sp, "links": links, "light": glim, "wait": 0.2 + 0.45 * i, "t": 0.0, "len": 1.0, "path": paths[0], "paths": paths})
	F.part(self, F.sphere(), core_mat, Vector3(0, 1.8, 0), Vector3.ZERO, Vector3(2.4, 1.6, 2.4))
	shutters = _node(self)
	F.part(shutters, F.sphere(), P.hull_iron(), Vector3(0, 1.8, 0), Vector3.ZERO, Vector3(3.3, 2.3, 3.3))
	for i in 4:
		F.part(shutters, F.torus(), P.bronze(), Vector3(0, 1.8, 0), Vector3(90, 45.0 * i, 0), Vector3(3.95, 1.0, 2.76))


## Citadel gun battery: a twin-gun dome on a toothed ring.
func _build_battery() -> void:
	F.part(self, F.cyl(), P.hull_iron(), Vector3(0, 0.1, 0), Vector3.ZERO, Vector3(2.7, 0.3, 2.7))
	_mesh(self, _memo(func() -> Mesh: return K.gear(30, 0.085, 0.14, 0.18)), P.bronze(), Vector3(0, 0.3, 0))
	_dome(self, Vector3(0, 0.4, 0), 1.75)


## Citadel boiler: an upright copper tank with bands, a gauge, a furnace
## door and a piston pump on its side.
func _build_boiler() -> void:
	F.part(self, F.cyl(), P.bronze(), Vector3(0, 0.1, 0), Vector3.ZERO, Vector3(2.9, 0.3, 2.9))
	F.part(self, F.cyl(), P.copper_plate(), Vector3(0, 0.95, 0), Vector3.ZERO, Vector3(2.2, 1.5, 2.2))
	F.part(self, F.sphere(), P.copper_plate(), Vector3(0, 1.7, 0), Vector3.ZERO, Vector3(2.2, 1.3, 2.2))
	for y: float in [0.45, 1.0, 1.55]:
		F.part(self, F.torus(), P.bronze(), Vector3(0, y, 0), Vector3.ZERO, Vector3(2.62, 1.0, 2.62))
	var door := F.part(self, F.box(), P.furnace(), Vector3(0, 0.8, -1.1), Vector3.ZERO, Vector3(0.8, 0.5, 0.1))
	door.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	F.part(self, F.box(), P.gunmetal(), Vector3(0, 0.8, -1.12), Vector3.ZERO, Vector3(1.0, 0.1, 0.12))
	_stack(Vector3(0, 2.2, 0.3), 0.26, 0.7)
	F.part(self, F.cyl(), P.bronze(), Vector3(0.55, 2.22, -0.4), Vector3.ZERO, Vector3(0.5, 0.1, 0.5))
	F.part(self, F.cyl(), P.furnace(), Vector3(0.55, 2.28, -0.4), Vector3.ZERO, Vector3(0.36, 0.02, 0.36))
	# Pump: a cylinder on the side, its piston rod going up and down.
	for s: float in [-1.0, 1.0]:
		F.part(self, F.cyl(), P.gunmetal(), Vector3(s * 1.3, 0.75, 0.2), Vector3.ZERO, Vector3(0.5, 1.0, 0.5))
		var rod := _node(self, Vector3(s * 1.3, 1.5, 0.2))
		F.part(rod, F.cyl(), P.steel(), Vector3.ZERO, Vector3.ZERO, Vector3(0.16, 1.0, 0.16))
		F.part(rod, F.sphere(), P.bronze(), Vector3(0, 0.5, 0), Vector3.ZERO, Vector3(0.34, 0.34, 0.34))
		_pumps.append(["piston", rod, 1.3, s])


# ------------------------------------------------------------- animation

func fired() -> void:
	super()
	_snap = 1.0


## Gearwheel: rim port `i` (0 to 5) flares as it fires.
func fired_port(i: int) -> void:
	if i < _ports.size():
		_ports[i][1] = 1.0


## Gearwheel: where rim port `i` is now and which way it points, in model
## space, as [position, direction].
func port_now(i: int) -> Array:
	var a: float = float(port_angle[i]) - _wheel.rotation.y
	var out := Vector3(cos(a), 0, sin(a))
	return [out * 5.3, out]


## Mantis: leg emitter `i` (0 to 5) flares as it fires.
func fired_leg(i: int) -> void:
	if i < _stings.size():
		_stings[i][1] = 1.0


func _animate(delta: float) -> void:
	super(delta)
	for pt: Array in _ports:
		pt[1] = move_toward(float(pt[1]), 0.0, delta * 4.0)
		(pt[0] as MeshInstance3D).scale = Vector3.ONE * (0.3 + 0.6 * float(pt[1]))
	for sk: Dictionary in _sparks:
		var sn: Node3D = sk["node"]
		if float(sk["t"]) > 0.0:
			sk["t"] = float(sk["t"]) - delta
			var u := clampf(1.0 - float(sk["t"]) / float(sk["len"]), 0.0, 1.0)
			var path: Array = sk["path"]
			var from: Vector3 = (path[0] as Vector3).lerp(path[2], u)
			var to: Vector3 = (path[1] as Vector3).lerp(path[3], u)
			var wander: float = path[4]
			# A fresh jagged line every frame.
			var links: Array = sk["links"]
			var prev := from
			for j in links.size():
				var f := float(j + 1) / links.size()
				var next := from.lerp(to, f)
				if j < links.size() - 1:
					next += Vector3(randf_range(-wander, wander), randf_range(0.0, wander), randf_range(-wander, wander))
				_stretch(links[j], prev, next)
				prev = next
			(sk["light"] as OmniLight3D).position = from.lerp(to, randf())
			sn.visible = randf() < 0.85 and float(sk["t"]) > 0.0
		else:
			sn.visible = false
			sk["wait"] = float(sk["wait"]) - delta
			if float(sk["wait"]) <= 0.0:
				sk["wait"] = randf_range(0.5, 2.6)
				sk["path"] = sk["paths"][randi() % (sk["paths"] as Array).size()]
				sk["len"] = randf_range(0.35, 0.9)
				sk["t"] = sk["len"]
	for st: Array in _stings:
		st[1] = move_toward(float(st[1]), 0.0, delta * 3.0)
		(st[0] as MeshInstance3D).scale = Vector3.ONE * (0.36 + 0.5 * float(st[1]))
	core_mat.emission_energy_multiplier = 3.5 + sin(_t * pulse) * 1.5
	if _wheel != null:
		_wheel.rotate_y(wheel_speed * delta)
	for s: Array in _sways:
		var n: Node3D = s[0]
		var r := n.rotation
		r[s[1]] = float(s[5]) + float(s[2]) * sin(_t * float(s[3]) + float(s[4]))
		n.rotation = r
	for g: Array in _gears:
		var driver := _t * float(g[4])
		if float(g[3]) == 0.0:
			(g[0] as Node3D).rotation.y = -driver
		else:
			var dir := float(g[1])
			(g[0] as Node3D).rotation.y = -(dir + PI + PI / float(g[3]) - (driver - dir) * float(g[2]))
	for l: Array in _lids:
		(l[0] as Node3D).rotation.z = -float(l[1]) * charge * 1.9
	for fl: CPUParticles3D in _flames_out:
		fl.emitting = charge > 0.55
	_snap = move_toward(_snap, 0.0, delta * 3.0)
	for pc: Array in _pincers:
		(pc[0] as Node3D).rotation.y = -float(pc[1]) * (0.42 - 0.4 * _snap + 0.08 * sin(_t * 2.0))
	for pm: Array in _pumps:
		if pm[0] == "piston":
			(pm[1] as Node3D).position.y = float(pm[2]) + 0.22 * sin(_t * 5.0 + float(pm[3]))
		else:
			var sh: Node3D = pm[3]
			_stretch(pm[1], pm[2], sh.position + sh.basis * (pm[4] as Vector3))
	if arc != null:
		arc.rotation.x = randf() * TAU
		arc.scale.y = randf_range(0.5, 1.6)
	if _glow_mat != null:
		_glow_mat.emission_energy_multiplier = 0.3 + 4.0 * charge
