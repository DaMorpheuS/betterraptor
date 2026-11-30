extends Node3D
## The clockwork ship: aged brass and copper with its mechanism in the open.
## Authored facing -Z (up the screen), about the size of the first player ship.
##
## Everything that moves is a real part: the gear trains on the wings mesh
## tooth for tooth, the piston drives the flywheel's crank through a
## connecting rod, the governor's weights swing out with speed. Each weapon
## is a part that is only there once it is owned (`set_weapons`). Whoever
## owns the ship sets `bank` and `throttle` and calls `fired()`; the ship
## animates itself.

const K = preload("res://scripts/mesh_kit.gd")
const P = preload("res://scripts/pbr.gd")
const F = preload("res://scripts/ship_factory.gd")
const Fx = preload("res://scripts/fx.gd")

## Tooth size shared by every gear, so any two of them can mesh.
const MODULE := 0.032
const GEAR_Y := 0.13
## Hull profile: [z, half-width, half-height, centre height].
const HULL := [
	[-1.95, 0.0, 0.0, 0.0], [-1.8, 0.1, 0.09, 0.0], [-1.45, 0.22, 0.2, 0.01],
	[-0.9, 0.35, 0.3, 0.03], [-0.2, 0.43, 0.35, 0.04], [0.5, 0.41, 0.34, 0.04],
	[1.1, 0.31, 0.26, 0.04], [1.55, 0.2, 0.17, 0.05], [1.8, 0.1, 0.09, 0.05], [1.88, 0.0, 0.0, 0.05],
]
const WING_AT := Vector3(0.3, -0.02, -0.45)
const WING := {"span": 1.85, "root": 1.25, "tip": 0.55, "back": 0.7, "ratio": 0.062}
const FLY_AT := Vector3(0.0, 0.46, 0.1)
const CRANK_R := 0.13
const ROD_LEN := 0.5
const WEAPON_IDS := ["rivet", "scatter", "tesla", "seeker", "vents", "lance"]
const RACK_X := 2.36
const LANCE_X := 0.8

## -1 (banking left) to 1 (banking right): moves ailerons and rudder.
var bank: float = 0.0
## 0 to 1: how hard the engine runs.
var throttle: float = 1.0

var _spin: float = 0.0
var _trains: Array = []
var _flywheel: Node3D
var _crosshead: Node3D
var _rod: Node3D
var _governor: Node3D
var _arms: Array = []
var _prop: Node3D
var _ailerons: Array = []
var _flaps: Array = []
var _elevators: Array = []
var _rudder: Node3D
var _levels: Dictionary = {}
var _mods: Dictionary = {}
var _kicks: Array = []
var _rockets: Array = []
var _horns: Array = []
var _arcs: Array = []
var _arc_cd: float = 0.0
var _orb: MeshInstance3D
var _orb_light: OmniLight3D
var _orb_size: float = 0.09
var _orb_boost: float = 0.0
var _steam: Array = []


func _init() -> void:
	_build_hull()
	_build_wings()
	_build_tail()
	_build_engine()
	set_weapons({"rivet": 1})


func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _hull_ring(z: float, grow: float, n: int = 24) -> PackedVector3Array:
	var p := K.profile_at(HULL, z)
	return K.ring(float(p[0]) + grow, float(p[1]) + grow, p[2], z, n)


## Height of the hull's top at depth z.
func _hull_top(z: float) -> float:
	var p := K.profile_at(HULL, z)
	return float(p[2]) + float(p[1])


## Height of the wing's upper skin at a point given in ship space.
func _wing_top(x: float, z: float) -> float:
	var s: float = clampf((absf(x) - WING_AT.x) / float(WING["span"]), 0.0, 1.0)
	var chord: float = lerpf(WING["root"], WING["tip"], s)
	var u: float = (z - WING_AT.z - float(WING["back"]) * s) / chord
	return WING_AT.y + float(WING["ratio"]) * chord * K.airfoil(u)


## Small domed rivets as one multimesh.
func _rivets(points: PackedVector3Array, mat: Material, size: float = 0.026) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = F.sphere()
	mm.instance_count = points.size()
	for i in points.size():
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(size, size * 0.7, size)), points[i]))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# ------------------------------------------------------------------ hull

func _build_hull() -> void:
	_mesh(self, K.loft(HULL), P.copper_plate())
	# Brass hoops with a ring of rivets on each.
	var dots := PackedVector3Array()
	for z: float in [-1.45, -0.62, 0.78, 1.5]:
		_mesh(self, K.skin([_hull_ring(z - 0.04, 0.012), _hull_ring(z + 0.04, 0.012)]), P.brass())
		var r := _hull_ring(z, 0.014, 22)
		for j in r.size():
			if r[j].y > -0.1:
				dots.append(r[j])
	_rivets(dots, P.brass())

	# Glass dome on a brass collar, with a seat and a lit gauge inside.
	var dz := -0.95
	var dy := _hull_top(dz) - 0.06
	F.part(self, F.sphere(), P.iron(), Vector3(0, dy + 0.02, dz + 0.05), Vector3.ZERO, Vector3(0.3, 0.16, 0.5))
	F.part(self, F.box(), P.brass(), Vector3(0, dy + 0.09, dz - 0.22), Vector3(-30, 0, 0), Vector3(0.2, 0.02, 0.1))
	F.part(self, F.sphere(), P.glow("gauge", Color(0.4, 0.95, 1.0), 3.0), Vector3(0, dy + 0.1, dz - 0.22), Vector3.ZERO, Vector3(0.07, 0.03, 0.05))
	F.part(self, F.sphere(), P.glass(), Vector3(0, dy + 0.02, dz), Vector3.ZERO, Vector3(0.5, 0.44, 0.92))
	F.part(self, F.torus(), P.brass(), Vector3(0, dy + 0.045, dz), Vector3.ZERO, Vector3(0.5, 0.22, 0.9))
	for a: float in [-0.5, 0.0, 0.5]:
		# Frame ribs over the glass.
		var rib := PackedVector3Array()
		for k in 7:
			var t := PI * float(k) / 6.0
			rib.append(Vector3(cos(t) * 0.25, dy + 0.02 + sin(t) * 0.225, dz + a * 0.55))
		_mesh(self, K.tube(rib, 0.012, 6, 3), P.brass())


# ----------------------------------------------------------------- wings

func _build_wings() -> void:
	var dots := PackedVector3Array()
	for s: float in [-1.0, 1.0]:
		var at := Vector3(WING_AT.x * s, WING_AT.y, WING_AT.z)
		_mesh(self, K.wing(s, WING["span"], WING["root"], WING["tip"], WING["back"], WING["ratio"]), P.brass_plate(), at)
		# Copper pipe along the leading edge.
		var le := PackedVector3Array()
		for i in 6:
			var t := float(i) / 5.0
			le.append(Vector3(s * (0.42 + 1.7 * t), 0.0, -0.47 + 0.7 * t * (1.7 / 1.85) + 0.02))
		_mesh(self, K.tube(le, 0.03, 8, 3), P.copper())
		# Aether lamp on the wingtip.
		F.part(self, F.sphere(), P.glow("lamp", Color(0.4, 0.95, 1.0), 4.0), Vector3(s * 2.2, 0.0, 0.52), Vector3.ZERO, Vector3(0.08, 0.06, 0.16))

		# Trailing edge: aileron outboard, flap inboard, both on real hinges.
		_ailerons.append(_surface(Vector3(s * 1.66, 0.0, 0.8), 0.86, 0.2))
		_flaps.append(_surface(Vector3(s * 0.8, 0.0, 0.8), 0.78, 0.22))

		# Rivet rows along two spars.
		for back: float in [0.16, 0.74]:
			for i in 14:
				var x: float = s * (0.5 + 0.115 * i)
				var sp: float = (absf(x) - WING_AT.x) / float(WING["span"])
				var z: float = WING_AT.z + float(WING["back"]) * sp + lerpf(WING["root"], WING["tip"], sp) * back
				dots.append(Vector3(x, _wing_top(x, z) + 0.002, z))

		_build_train(s)
	_rivets(dots, P.brass())


## A hinged control surface: the node sits on the hinge line, the plate
## trails behind it.
func _surface(hinge: Vector3, width: float, chord: float) -> Node3D:
	var n := Node3D.new()
	n.position = hinge
	add_child(n)
	F.part(n, F.box(), P.brass_plate(), Vector3(0, 0, chord * 0.5), Vector3.ZERO, Vector3(width, 0.03, chord))
	F.part(n, F.cyl(), P.steel(), Vector3.ZERO, Vector3(0, 0, 90), Vector3(0.035, width + 0.04, 0.035))
	return n


## Three meshing gears on a raised bed on the wing: a pinion by the hull, a
## large wheel, and a small fast one outboard.
func _build_train(s: float) -> void:
	var z := 0.37
	var ra := MODULE * 12.0 * 0.5
	var rb := MODULE * 24.0 * 0.5
	var rc := MODULE * 10.0 * 0.5
	var pa := Vector3(s * 0.68, GEAR_Y, z)
	var pb := pa + Vector3(s * (ra + rb), 0, 0)
	var lean := deg_to_rad(12.0)
	var pc := pb + Vector3(s * cos(lean), 0, sin(lean)) * (rb + rc)
	var mats: Array = [P.bronze(), P.brass(), P.bronze()]
	var gears: Array = []
	var teeth: Array = [12, 24, 10]
	var places: Array = [pa, pb, pc]
	for i in 3:
		var p: Vector3 = places[i]
		var r: float = MODULE * float(teeth[i]) * 0.5 + MODULE
		# Bed: a dark well with a brass rim, standing on the wing.
		var floor_y: float = _wing_top(p.x, p.z) - 0.03
		var bed_h: float = GEAR_Y - 0.035 - floor_y
		F.part(self, F.cyl(), P.brass(), Vector3(p.x, floor_y + bed_h * 0.5, p.z), Vector3.ZERO, Vector3(r * 2.0 + 0.07, bed_h, r * 2.0 + 0.07))
		F.part(self, F.cyl(), P.iron(), Vector3(p.x, floor_y + bed_h + 0.002, p.z), Vector3.ZERO, Vector3(r * 2.0 + 0.05, 0.006, r * 2.0 + 0.05))
		var rim := (r * 2.0 + 0.11)
		F.part(self, F.torus(), P.brass(), Vector3(p.x, GEAR_Y - 0.035, p.z), Vector3.ZERO, Vector3(rim, 0.09, rim))
		gears.append(_gear(teeth[i], p, mats[i]))
	# Direction from each gear to the next, as an angle in the gear plane.
	var ab := 0.0 if s > 0.0 else PI
	var bc := lean if s > 0.0 else PI - lean
	_trains.append({"gears": gears, "teeth": teeth, "dirs": [ab, bc], "side": s})

	# Drive shaft from the hull to the pinion, with a bevel box on the hull.
	F.part(self, F.cyl(), P.steel(), Vector3(s * 0.5, GEAR_Y + 0.07, z), Vector3(0, 0, 90), Vector3(0.04, 0.34, 0.04))
	F.part(self, F.cyl(), P.brass(), Vector3(s * 0.4, GEAR_Y + 0.07, z), Vector3(0, 0, 90), Vector3(0.16, 0.1, 0.16))


## A spur gear with hub, spokes and axle cap. Rotates about Y.
func _gear(teeth: int, pos: Vector3, mat: Material) -> Node3D:
	var g := Node3D.new()
	g.position = pos
	add_child(g)
	var rim := MODULE * 2.0
	_mesh(g, K.gear(teeth, MODULE, 0.05, rim), mat)
	var in_r := K.gear_inner(teeth, MODULE, rim)
	var hub := maxf(0.08, in_r * 0.55)
	F.part(g, F.cyl(), mat, Vector3.ZERO, Vector3.ZERO, Vector3(hub, 0.07, hub))
	var spokes := 2 if teeth < 16 else 3
	for i in spokes:
		F.part(g, F.box(), mat, Vector3.ZERO, Vector3(0, 180.0 * i / spokes, 0), Vector3(in_r * 2.0 + 0.01, 0.028, maxf(0.026, in_r * 0.16)))
	F.part(g, F.cyl(), P.steel(), Vector3(0, 0.03, 0), Vector3.ZERO, Vector3(hub * 0.5, 0.05, hub * 0.5))
	return g


## Angle of gear B so that it meshes with gear A. `dir` is the direction
## from A to B; a gear's angle is where one of its teeth points.
func _mesh_angle(angle_a: float, teeth_a: int, teeth_b: int, dir: float) -> float:
	return dir + PI + PI / float(teeth_b) - (angle_a - dir) * float(teeth_a) / float(teeth_b)


# ------------------------------------------------------------------ tail

func _build_tail() -> void:
	for s: float in [-1.0, 1.0]:
		_mesh(self, K.wing(s, 0.72, 0.5, 0.28, 0.2, 0.07, 5), P.brass_plate(), Vector3(s * 0.12, 0.05, 1.12))
		_elevators.append(_surface(Vector3(s * 0.5, 0.05, 1.62), 0.6, 0.12))
	# Fin: a wing stood upright, with the rudder hinged on its trailing edge.
	var fin := _mesh(self, K.wing(1.0, 0.5, 0.52, 0.3, 0.2, 0.06, 5), P.brass_plate(), Vector3(0, 0.12, 1.15))
	fin.rotation.z = PI * 0.5
	_rudder = Node3D.new()
	_rudder.position = Vector3(0, 0.4, 1.68)
	add_child(_rudder)
	F.part(_rudder, F.box(), P.copper_plate(), Vector3(0, 0, 0.09), Vector3.ZERO, Vector3(0.03, 0.42, 0.18))
	F.part(_rudder, F.cyl(), P.steel(), Vector3.ZERO, Vector3.ZERO, Vector3(0.035, 0.46, 0.035))

	# Pusher propeller: four pitched blades on a spinner.
	_prop = Node3D.new()
	_prop.position = Vector3(0, 0.05, 1.93)
	add_child(_prop)
	F.cylz(_prop, P.steel(), Vector3(0, 0, -0.04), 0.035, 0.14)
	F.conez(_prop, P.brass(), Vector3(0, 0, 0.1), 0.1, 0.22, 1.0)
	for i in 4:
		var arm := Node3D.new()
		arm.rotation.z = TAU * i / 4.0
		_prop.add_child(arm)
		var blade := _mesh(arm, K.wing(1.0, 0.5, 0.15, 0.09, 0.03, 0.1, 4, 5), P.brass(), Vector3(0.05, 0, -0.07))
		blade.rotation.x = deg_to_rad(-28.0)


# ---------------------------------------------------------------- engine

func _build_engine() -> void:
	# Flywheel with a crank pin, flat on top of the hull.
	var base_y := _hull_top(FLY_AT.z)
	F.part(self, F.cyl(), P.iron(), Vector3(0, (base_y + FLY_AT.y) * 0.5 - 0.03, FLY_AT.z), Vector3.ZERO, Vector3(0.2, FLY_AT.y - base_y + 0.06, 0.2))
	_flywheel = Node3D.new()
	_flywheel.position = FLY_AT
	add_child(_flywheel)
	F.part(_flywheel, F.torus(), P.brass(), Vector3.ZERO, Vector3.ZERO, Vector3(0.64, 0.5, 0.64))
	for i in 3:
		F.part(_flywheel, F.box(), P.bronze(), Vector3.ZERO, Vector3(0, 60.0 * i, 0), Vector3(0.52, 0.03, 0.045))
	F.part(_flywheel, F.cyl(), P.bronze(), Vector3.ZERO, Vector3.ZERO, Vector3(0.13, 0.08, 0.13))
	F.part(_flywheel, F.box(), P.steel(), Vector3(CRANK_R * 0.5, 0.045, 0), Vector3.ZERO, Vector3(CRANK_R + 0.06, 0.025, 0.06))
	F.part(_flywheel, F.cyl(), P.steel(), Vector3(CRANK_R, 0.075, 0), Vector3.ZERO, Vector3(0.04, 0.08, 0.04))

	# Steam cylinder behind it; the piston rod slides in and out of it.
	var cy := FLY_AT.y + 0.09
	F.cylz(self, P.copper_plate(), Vector3(0, cy, 1.12), 0.1, 0.42)
	for z: float in [0.9, 1.34]:
		F.cylz(self, P.brass(), Vector3(0, cy, z), 0.12, 0.035)
	for z: float in [0.98, 1.26]:
		var top := _hull_top(z)
		F.part(self, F.box(), P.iron(), Vector3(0, (top + cy) * 0.5 - 0.04, z), Vector3.ZERO, Vector3(0.16, cy - top, 0.06))
	# Guide rails for the crosshead.
	for x: float in [-0.045, 0.045]:
		F.cylz(self, P.steel(), Vector3(x, cy - 0.04, 0.72), 0.012, 0.42)
	_crosshead = Node3D.new()
	add_child(_crosshead)
	F.part(_crosshead, F.box(), P.brass(), Vector3.ZERO, Vector3.ZERO, Vector3(0.12, 0.05, 0.07))
	F.cylz(_crosshead, P.steel(), Vector3(0, 0, 0.24), 0.022, 0.48)
	_rod = Node3D.new()
	add_child(_rod)
	F.part(_rod, F.box(), P.steel(), Vector3(0, 0, -ROD_LEN * 0.5), Vector3.ZERO, Vector3(0.035, 0.022, ROD_LEN))
	F.part(_rod, F.cyl(), P.brass(), Vector3(0, 0, -ROD_LEN), Vector3.ZERO, Vector3(0.07, 0.03, 0.07))
	F.part(_rod, F.cyl(), P.brass(), Vector3.ZERO, Vector3.ZERO, Vector3(0.06, 0.03, 0.06))

	# Flyball governor ahead of the flywheel.
	var gz := -0.38
	_governor = Node3D.new()
	_governor.position = Vector3(0, _hull_top(gz) - 0.02, gz)
	add_child(_governor)
	F.part(_governor, F.cyl(), P.steel(), Vector3(0, 0.15, 0), Vector3.ZERO, Vector3(0.03, 0.3, 0.03))
	F.part(_governor, F.cyl(), P.brass(), Vector3(0, 0.02, 0), Vector3.ZERO, Vector3(0.14, 0.05, 0.14))
	F.part(_governor, F.sphere(), P.brass(), Vector3(0, 0.3, 0), Vector3.ZERO, Vector3(0.06, 0.06, 0.06))
	for s: float in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(0, 0.28, 0)
		_governor.add_child(arm)
		F.part(arm, F.box(), P.steel(), Vector3(0, -0.09, 0), Vector3.ZERO, Vector3(0.016, 0.18, 0.016))
		F.part(arm, F.sphere(), P.brass(), Vector3(0, -0.19, 0), Vector3.ZERO, Vector3(0.1, 0.1, 0.1))
		_arms.append([arm, s])

	# Two stacks that puff, and copper steam pipes down to the gear trains.
	for s: float in [-1.0, 1.0]:
		var sz := 1.42
		var sy := _hull_top(sz) - 0.04
		F.part(self, F.cyl(), P.iron(), Vector3(s * 0.12, sy + 0.1, sz), Vector3.ZERO, Vector3(0.09, 0.24, 0.09))
		F.part(self, F.torus(), P.brass(), Vector3(s * 0.12, sy + 0.22, sz), Vector3.ZERO, Vector3(0.13, 0.1, 0.13))
		var puff := Fx.steam_trail(self, Vector3(s * 0.12, sy + 0.26, sz), 10, 0.1)
		_steam.append(puff)
		var pipe := PackedVector3Array([
			Vector3(s * 0.1, cy, 1.1), Vector3(s * 0.24, cy - 0.05, 1.0),
			Vector3(s * 0.34, _hull_top(0.8) - 0.1, 0.8), Vector3(s * 0.41, GEAR_Y + 0.1, 0.55), Vector3(s * 0.4, GEAR_Y + 0.08, 0.42),
		])
		_mesh(self, K.tube(pipe, 0.028), P.copper())


# --------------------------------------------------------------- weapons

## Shows the parts for the weapons owned ({id: level}); a weapon that is not
## owned has no part on the ship. Call again after buying something; with
## `announce`, new parts pop into place.
func set_weapons(owned: Dictionary, announce: bool = false) -> void:
	for id: String in WEAPON_IDS:
		var lvl: int = int(owned.get(id, 0))
		if int(_levels.get(id, 0)) == lvl:
			continue
		_levels[id] = lvl
		if _mods.has(id):
			(_mods[id] as Node3D).free()
			_mods.erase(id)
		_kicks = _kicks.filter(func(k: Dictionary) -> bool: return k["id"] != id)
		match id:
			"tesla":
				_arcs.clear()
				_orb = null
				_orb_light = null
			"seeker":
				_rockets.clear()
			"vents":
				_horns.clear()
		if lvl > 0:
			var m := Node3D.new()
			add_child(m)
			_mods[id] = m
			call("_build_" + id, m, lvl)
			if announce and is_inside_tree():
				# A freshly fitted part swells into place.
				m.scale = Vector3.ONE * 0.6
				m.create_tween().tween_property(m, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_animate(0.0)


## Where each weapon's shots leave the ship, in ship space.
func muzzles(id: String) -> Array:
	match id:
		"rivet":
			var out: Array = []
			for g: Array in _rivet_layout(int(_levels.get("rivet", 1))):
				out.append((g[0] as Vector3) + Vector3(0, 0, -0.98))
			return out
		"scatter":
			return [Vector3(0, 0, -1.8)]
		"tesla":
			return [Vector3(0, 0.1, -2.2)]
		"seeker":
			return [Vector3(-RACK_X, 0, 0.1), Vector3(RACK_X, 0, 0.1)]
		"vents":
			return [Vector3(-0.62, 0, 1.0), Vector3(0.62, 0, 1.0)]
		"lance":
			return [Vector3(-LANCE_X, 0, -1.35), Vector3(LANCE_X, 0, -1.35)]
	return [Vector3.ZERO]


## Call when a weapon fires, so its part moves. `side` is 0 (left) or 1
## (right) for weapons that fire from one side at a time, -1 for all.
func fired(id: String, side: int = -1) -> void:
	for k: Dictionary in _kicks:
		if k["id"] == id and (side < 0 or int(k["side"]) < 0 or int(k["side"]) == side):
			k["kick"] = k["throw"]
			k["glow"] = 1.0
	match id:
		"tesla":
			_orb_boost = 1.0
		"seeker":
			for r: Dictionary in _rockets:
				if (side < 0 or int(r["side"]) == side) and float(r["t"]) <= 0.0:
					r["t"] = 0.7
					if side >= 0:
						break
		"vents":
			for h: Dictionary in _horns:
				var puff: CPUParticles3D = h["puff"]
				puff.restart()
				puff.emitting = true
				h["open"] = 1.0


## A part that recoils when its weapon fires, with an optional muzzle flash.
func _kicker(id: String, node: Node3D, throw: float, flash_at: Vector3, flash_size: Vector3,
		color: Color, side: int = -1, lit: bool = false) -> void:
	var flash: MeshInstance3D = null
	if flash_size != Vector3.ZERO:
		flash = F.part(node, F.sphere(), P.glow("flash_" + color.to_html(false), color, 4.0), flash_at, Vector3.ZERO, Vector3.ZERO)
		flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light: OmniLight3D = null
	if lit:
		light = OmniLight3D.new()
		light.position = flash_at + Vector3(0, 0.12, 0)
		light.light_color = color
		light.omni_range = 2.2
		light.light_energy = 0.0
		node.add_child(light)
	_kicks.append({"id": id, "node": node, "base": node.position, "throw": throw, "kick": 0.0, "glow": 0.0,
		"flash": flash, "size": flash_size, "light": light, "side": side})


## A horn or bell: a round tube that widens from r0 to r1 along -Z, with a
## dark throat.
func _flare(parent: Node3D, mat: Material, r0: float, r1: float, length: float) -> void:
	var rings: Array = []
	for i in 7:
		var t := float(i) / 6.0
		var r := lerpf(r0, r1, t * t)
		rings.append(K.ring(r, r, 0.0, -length * t, 14, 2.0))
	_mesh(parent, K.skin(rings), mat)
	F.cylz(parent, P.iron(), Vector3(0, 0, -length - 0.001), r1 * 0.86, 0.004)


## Gun positions for a rivet cannon level: [mount position, heavy].
func _rivet_layout(lvl: int) -> Array:
	var inner_l := Vector3(-0.52, 0.0, -0.5)
	var inner_r := Vector3(0.52, 0.0, -0.5)
	if lvl <= 2:
		return [[inner_l, lvl == 2], [inner_r, lvl == 2]]
	if lvl == 3:
		return [[inner_l, true], [Vector3(0, _hull_top(-1.2) + 0.02, -1.05), false], [inner_r, true]]
	return [[Vector3(-1.15, 0.0, -0.08), lvl == 5], [inner_l, true], [inner_r, true], [Vector3(1.15, 0.0, -0.08), lvl == 5]]


## Rivet cannon: two guns at the wing roots; a third on the nose at level 3,
## then four across the wings. "Heavy" guns have a cooling jacket.
func _build_rivet(m: Node3D, lvl: int) -> void:
	var first := true
	for g: Array in _rivet_layout(lvl):
		var at: Vector3 = g[0]
		F.part(m, F.capsule(), P.brass_plate(), at + Vector3(0, 0, 0.12), Vector3(90, 0, 0), Vector3(0.2, 0.36, 0.17))
		var gun := Node3D.new()
		gun.position = at
		m.add_child(gun)
		F.cylz(gun, P.iron(), Vector3(0, 0, -0.45), 0.035, 0.9)
		F.cylz(gun, P.iron(), Vector3(0, 0, -0.9), 0.048, 0.07)
		if g[1]:
			F.cylz(gun, P.steel(), Vector3(0, 0, -0.38), 0.062, 0.46)
			for z: float in [-0.2, -0.38, -0.56]:
				F.cylz(gun, P.brass(), Vector3(0, 0, z), 0.07, 0.03)
		else:
			F.cylz(gun, P.steel(), Vector3(0, 0, -0.3), 0.055, 0.3)
		_kicker("rivet", gun, 0.11, Vector3(0, 0, -1.02), Vector3(0.12, 0.12, 0.3), Color(1.0, 0.8, 0.45), -1, first or absf(at.x) < 0.6)
		first = false


## Scatter boiler: a pair of flared bells beside the nose, each on its own
## small boiler drum. The bells widen with the level.
func _build_scatter(m: Node3D, lvl: int) -> void:
	var mouth := 0.12 + 0.02 * lvl
	for s: float in [-1.0, 1.0]:
		var n := Node3D.new()
		n.position = Vector3(s * 0.36, -0.04, -1.28)
		n.rotation.y = -s * 0.2
		m.add_child(n)
		F.cylz(m, P.copper_plate(), Vector3(s * 0.36, -0.04, -1.05), 0.1, 0.36)
		F.cylz(m, P.brass(), Vector3(s * 0.36, -0.04, -0.88), 0.11, 0.04)
		F.cylz(m, P.brass(), Vector3(s * 0.36, -0.04, -1.22), 0.11, 0.04)
		_flare(n, P.brass(), 0.06, mouth, 0.42)
		_kicker("scatter", n, 0.09, Vector3(0, 0, -0.46), Vector3(mouth * 2.4, mouth * 2.4, 0.3), Color(1.0, 0.6, 0.3))


## Tesla arc: two brass prongs on the nose holding an aether orb, with arcs
## jumping between them. A third prong and a larger orb from level 3.
func _build_tesla(m: Node3D, lvl: int) -> void:
	var tips: Array = []
	var roots: Array = [Vector3(-0.12, 0.0, -1.72), Vector3(0.12, 0.0, -1.72)]
	if lvl >= 3:
		roots.append(Vector3(0.0, 0.1, -1.72))
	for root: Vector3 in roots:
		var out := Vector3(root.x, root.y, 0.0).normalized()
		var tip := out * 0.085 + Vector3(0, 0, -2.27)
		var prong := PackedVector3Array([root, root + out * 0.04 + Vector3(0, 0, -0.23), tip + out * 0.015 + Vector3(0, 0, 0.07), tip])
		_mesh(m, K.tube(prong, 0.022, 8), P.brass())
		F.part(m, F.sphere(), P.brass(), tip, Vector3.ZERO, Vector3(0.06, 0.06, 0.06))
		tips.append(tip)
		# Insulator rings where the prong leaves the hull.
		F.cylz(m, P.iron(), root + Vector3(0, 0, -0.03), 0.04, 0.05)
	for s: float in [-1.0, 1.0]:
		var feed := PackedVector3Array([
			Vector3(s * 0.2, _hull_top(-1.2) - 0.08, -1.2), Vector3(s * 0.19, _hull_top(-1.5) - 0.07, -1.5), Vector3(s * 0.12, 0.05, -1.74),
		])
		_mesh(m, K.tube(feed, 0.02, 8), P.copper())
	_orb_size = 0.08 + 0.012 * lvl
	_orb = F.part(m, F.sphere(), P.glow("orb", Color(0.45, 0.95, 1.0), 6.0), Vector3(0, 0, -2.2), Vector3.ZERO, Vector3.ONE * _orb_size)
	_orb_light = OmniLight3D.new()
	_orb_light.position = Vector3(0, 0.05, -2.2)
	_orb_light.light_color = Color(0.4, 0.95, 1.0)
	_orb_light.omni_range = 1.1
	m.add_child(_orb_light)
	for tip: Vector3 in tips:
		var row: Array = []
		for i in 4:
			var seg := F.part(m, F.box(), P.glow("arc", Color(0.8, 1.0, 1.0), 8.0))
			seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			row.append(seg)
		_arcs.append({"from": tip, "segs": row})


## Redraws the arcs between the prong tips and the orb as fresh zigzags.
func _redraw_arcs() -> void:
	var to := Vector3(0, 0, -2.2)
	var wild := 0.025 + 0.04 * _orb_boost
	for arc: Dictionary in _arcs:
		var from: Vector3 = arc["from"]
		var prev := from
		for i in 4:
			var p := from.lerp(to, float(i + 1) / 4.0)
			if i < 3:
				p += Vector3(randf_range(-wild, wild), randf_range(-wild, wild), randf_range(-wild, wild))
			var seg: MeshInstance3D = arc["segs"][i]
			var d := p - prev
			seg.position = (prev + p) * 0.5
			seg.scale = Vector3(0.008, 0.008, maxf(d.length(), 0.001))
			seg.rotation = Vector3(-asin(clampf(d.normalized().y, -1.0, 1.0)), atan2(d.x, d.z), 0)
			prev = p


## Seeker rockets: a launch rack on each wingtip with the rockets lying in
## it. More rockets per rack at higher levels.
func _build_seeker(m: Node3D, lvl: int) -> void:
	var count: int = [1, 2, 2, 3][lvl - 1]
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var width := 0.12 * count + 0.04
		var cx := s * (RACK_X + (width - 0.16) * 0.5)
		# Arm from the wingtip, two cross bars and a rail under each rocket.
		F.part(m, F.box(), P.brass(), Vector3(s * (RACK_X - 0.12), 0.0, 0.52), Vector3.ZERO, Vector3(0.2, 0.05, 0.16))
		for z: float in [0.3, 0.72]:
			F.part(m, F.box(), P.brass(), Vector3(cx, 0.0, z), Vector3.ZERO, Vector3(width, 0.04, 0.05))
		for j in count:
			var x := cx + s * (float(j) - (count - 1) * 0.5) * 0.12
			F.cylz(m, P.steel(), Vector3(x, 0.02, 0.5), 0.012, 0.6)
			var r := Node3D.new()
			r.position = Vector3(x, 0.075, 0.5)
			m.add_child(r)
			F.cylz(r, P.copper(), Vector3.ZERO, 0.042, 0.32)
			F.conez(r, P.brass(), Vector3(0, 0, -0.22), 0.042, 0.12, -1.0)
			F.cylz(r, P.iron(), Vector3(0, 0, 0.17), 0.03, 0.03)
			for a: float in [0.0, 120.0, 240.0]:
				F.part(r, F.box(), P.brass(), Vector3(0, 0, 0.12).rotated(Vector3.FORWARD, 0.0), Vector3(0, 0, a), Vector3(0.012, 0.15, 0.09))
			_rockets.append({"node": r, "side": i, "home": r.position, "t": 0.0})


## Side vents: steam horns on both flanks behind the wing, one per level,
## each with a lid that snaps open when it blows.
func _build_vents(m: Node3D, lvl: int) -> void:
	for s: float in [-1.0, 1.0]:
		for i in lvl:
			var z := 0.9 + 0.12 * i
			var w: float = K.profile_at(HULL, z)[0]
			var n := Node3D.new()
			n.position = Vector3(s * (w - 0.03), 0.08, z)
			n.rotation.y = -s * (PI * 0.5 - 0.15)
			m.add_child(n)
			_flare(n, P.copper(), 0.03, 0.065, 0.24)
			F.cylz(n, P.brass(), Vector3(0, 0, -0.02), 0.04, 0.03)
			var lid := Node3D.new()
			lid.position = Vector3(0, 0.065, -0.245)
			n.add_child(lid)
			F.part(lid, F.cyl(), P.brass(), Vector3(0, -0.065, 0), Vector3(90, 0, 0), Vector3(0.14, 0.012, 0.14))
			var puff := Fx.steam_trail(n, Vector3(0, 0, -0.26), 12, 0.09)
			puff.emitting = false
			puff.one_shot = true
			puff.explosiveness = 0.85
			puff.lifetime = 0.45
			puff.direction = Vector3(0, 0, -1)
			puff.spread = 14.0
			puff.initial_velocity_min = 3.0
			puff.initial_velocity_max = 6.0
			_horns.append({"lid": lid, "puff": puff, "open": 0.0})


## Aether lance: a long barrel on each wing wound with copper coils, with a
## glowing tip. Focusing rings are added at level 3, when both fire at once.
func _build_lance(m: Node3D, lvl: int) -> void:
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var n := Node3D.new()
		n.position = Vector3(s * LANCE_X, 0.05, -0.3)
		m.add_child(n)
		F.cylz(n, P.steel(), Vector3(0, 0, -0.4), 0.028, 1.3)
		F.part(n, F.box(), P.brass(), Vector3(0, -0.01, 0.2), Vector3.ZERO, Vector3(0.14, 0.1, 0.24))
		for j in 6:
			F.part(n, F.torus(), P.copper(), Vector3(0, 0, 0.0 - 0.09 * j), Vector3(90, 0, 0), Vector3(0.1, 0.12, 0.1))
		if lvl >= 3:
			for j in 3:
				F.part(n, F.torus(), P.glow("lance_ring", Color(0.4, 0.95, 1.0), 3.0), Vector3(0, 0, -0.66 - 0.13 * j), Vector3(90, 0, 0), Vector3(0.13 - 0.015 * j, 0.06, 0.13 - 0.015 * j))
		F.part(n, F.sphere(), P.glow("lance_tip", Color(0.4, 0.95, 1.0), 3.0), Vector3(0, 0, -1.06), Vector3.ZERO, Vector3(0.05, 0.05, 0.08))
		_kicker("lance", n, 0.07, Vector3(0, 0, -1.1), Vector3(0.1, 0.1, 0.5), Color(0.55, 0.95, 1.0), i)


# ------------------------------------------------------------- animation

func _process(delta: float) -> void:
	_animate(delta)


func _animate(delta: float) -> void:
	var speed := 1.6 + 5.4 * throttle
	_spin += speed * delta

	# Flywheel, crank, connecting rod and piston: a real slider-crank.
	_flywheel.rotation.y = -_spin
	var pin := FLY_AT + Vector3(cos(_spin), 0, sin(_spin)) * CRANK_R
	var reach := sqrt(ROD_LEN * ROD_LEN - pin.x * pin.x)
	var head := Vector3(0, FLY_AT.y + 0.075, pin.z + reach)
	_crosshead.position = head
	_rod.position = head
	_rod.rotation.y = atan2(-(pin.x - head.x), -(pin.z - head.z))

	# Gear trains: the pinion turns with the engine, the others follow tooth
	# for tooth.
	for tr: Dictionary in _trains:
		var gears: Array = tr["gears"]
		var teeth: Array = tr["teeth"]
		var dirs: Array = tr["dirs"]
		var angle: float = float(tr["side"]) * _spin * 1.5
		for i in 3:
			if i > 0:
				angle = _mesh_angle(angle, teeth[i - 1], teeth[i], dirs[i - 1])
			(gears[i] as Node3D).rotation.y = -angle

	# Governor: spins with the engine, weights swing out as it speeds up.
	_governor.rotation.y = -_spin * 2.0
	var swing := deg_to_rad(lerpf(14.0, 62.0, throttle))
	for pair: Array in _arms:
		(pair[0] as Node3D).rotation.z = swing * float(pair[1])

	_prop.rotation.z += (6.0 + 22.0 * throttle) * delta

	# Control surfaces follow the stick.
	var k := 1.0 - exp(-10.0 * delta) if delta > 0.0 else 1.0
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var ail: Node3D = _ailerons[i]
		ail.rotation.x = lerpf(ail.rotation.x, s * bank * 0.55, k)
		var flap: Node3D = _flaps[i]
		flap.rotation.x = lerpf(flap.rotation.x, (1.0 - throttle) * 0.3, k)
		var el: Node3D = _elevators[i]
		el.rotation.x = lerpf(el.rotation.x, (throttle - 0.6) * -0.35, k)
	_rudder.rotation.y = lerpf(_rudder.rotation.y, -bank * 0.5, k)

	# Steam puffs in time with the piston.
	for i in _steam.size():
		var puff: CPUParticles3D = _steam[i]
		puff.emitting = sin(_spin + PI * i) > 0.2

	# Anything that recoils slides back, and its muzzle flash dies away.
	for kk: Dictionary in _kicks:
		kk["kick"] = move_toward(float(kk["kick"]), 0.0, delta * 0.9)
		kk["glow"] = move_toward(float(kk["glow"]), 0.0, delta * 16.0)
		var node: Node3D = kk["node"]
		node.position = (kk["base"] as Vector3) + node.basis.z * float(kk["kick"])
		var f: float = kk["glow"]
		if kk["flash"] != null:
			(kk["flash"] as MeshInstance3D).scale = (kk["size"] as Vector3) * f
		if kk["light"] != null:
			(kk["light"] as OmniLight3D).light_energy = 2.5 * f

	# A fired rocket is gone for a moment, then a new one slides into the rack.
	for r: Dictionary in _rockets:
		var left: float = maxf(0.0, float(r["t"]) - delta)
		r["t"] = left
		var rn: Node3D = r["node"]
		rn.visible = left < 0.35
		rn.position = (r["home"] as Vector3) + Vector3(0, 0, 0.5) * (left / 0.35 if left < 0.35 else 0.0)

	# Vent lids snap open and fall shut.
	for h: Dictionary in _horns:
		h["open"] = move_toward(float(h["open"]), 0.0, delta * 3.0)
		(h["lid"] as Node3D).rotation.x = float(h["open"]) * 1.3

	# Coil: the arcs jump several times a second and the orb flickers; it
	# flares when the weapon discharges.
	_orb_boost = move_toward(_orb_boost, 0.0, delta * 4.0)
	_arc_cd -= delta
	if _arc_cd <= 0.0 and _orb != null:
		_arc_cd = 0.05
		_redraw_arcs()
		var e := randf_range(0.8, 1.25) + _orb_boost * 1.2
		_orb.scale = Vector3.ONE * _orb_size * e
		_orb_light.light_energy = 0.5 * e
