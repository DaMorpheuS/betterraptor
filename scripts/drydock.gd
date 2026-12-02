extends Node3D
## The drydock behind the shop: a hangar bay seen from just above eye
## level. The ship flies in through the open door on the left with its
## wheels down, lands on the deck, rolls out and turns onto its spot,
## stands there while the player shops, and takes off to the right at
## launch.

const F = preload("res://scripts/ship_factory.gd")
const M = preload("res://scripts/mats.gd")
const P = preload("res://scripts/pbr.gd")
const Fx = preload("res://scripts/fx.gd")
const Art = preload("res://scripts/title_art.gd")
const Ship = preload("res://scripts/clockwork_ship.gd")

signal landed
signal departed

enum { ARRIVE, PARKED, DEPART, GONE }

## Where the ship stands, and the way it faces there: nose to the right
## and a little towards the viewer.
const PAD := Vector3(0.0, 0.0, -3.0)
## The ship is drawn larger here than in flight, so that it is aircraft
## sized next to the workshop gear.
const SHIP_SCALE := 1.8
## Height of the ship's origin above the floor when it stands on its wheels.
const GROUND := 0.81
const REST_Y := GROUND * SHIP_SCALE
const REST_YAW := -PI * 0.5 - 0.62
const FLY_YAW := -PI * 0.5
const ARRIVE_TIME := 3.8
const DEPART_TIME := 2.1
const DOOR_X := -8.5
const CAM_EYE := Vector3(8.0, 3.4, 9.5)
const CAM_AT := Vector3(-1.0, -0.4, -3.0)
## Hull fraction below which the ship smokes.
const SMOKE_BELOW := 0.6

var ship: Node3D
var cam: Camera3D
var state: int = ARRIVE
var t: float = 0.0
var _lamps: Array = []
var _lamp_on: Material
var _lamp_off: Material
var _trolley: Node3D
var _hook: Node3D
var _trolley_to: float = 5.5
var _weld: OmniLight3D
var _weld_t: float = 0.0
var _sparks: CPUParticles3D
var _smoke: CPUParticles3D
var _puffs: Array = []
var _hurt: float = 0.0
var _legs: Array = []
var _wheels: Array = []


func _ready() -> void:
	_build_world()
	_build_hall()
	_build_deck()
	_build_crane()
	_build_props()
	ship = Ship.new()
	ship.scale = Vector3.ONE * SHIP_SCALE
	add_child(ship)
	_build_gear()
	_smoke = Fx.steam_trail(ship, Vector3(0, 0.3, 0.9), 26, 0.34)
	_smoke.direction = Vector3(0, 1, 0)
	_smoke.spread = 16.0
	_smoke.initial_velocity_min = 0.8
	_smoke.initial_velocity_max = 1.8
	_smoke.lifetime = 1.8
	_smoke.color_ramp = Fx.smoke_ramp()
	_smoke.emitting = false
	_place(0.0)


func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.04, 0.03, 0.028)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.4, 0.32)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	cam = Camera3D.new()
	cam.fov = 34.0
	cam.transform = Transform3D(Basis.looking_at(CAM_AT - CAM_EYE, Vector3.UP), CAM_EYE)
	add_child(cam)
	cam.make_current()
	# Daylight falling in through the door, low and warm.
	var sun := SpotLight3D.new()
	sun.light_color = Color(1.0, 0.82, 0.58)
	sun.light_energy = 14.0
	sun.spot_range = 34.0
	sun.spot_angle = 38.0
	sun.shadow_enabled = true
	add_child(sun)
	sun.look_at_from_position(Vector3(DOOR_X - 7.0, 6.5, -3.4), Vector3(2.0, 0.0, -3.0), Vector3.UP)
	# A cool fill from the viewer's side so the ship's near flank is not black.
	var fill := OmniLight3D.new()
	fill.position = Vector3(5.0, 4.0, 6.0)
	fill.light_color = Color(0.55, 0.75, 1.0)
	fill.light_energy = 2.2
	fill.omni_range = 18.0
	add_child(fill)


func _box(mat: Material, pos: Vector3, size: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	return F.part(self, F.box(), mat, pos, rot, size)


func _cyl(mat: Material, pos: Vector3, size: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	return F.part(self, F.cyl(), mat, pos, rot, size)


## Floor, back wall with ribs and lit windows, the door wall and the sky.
func _build_hall() -> void:
	var deck := M.metal("dock_floor", Color(0.1, 0.085, 0.075), 0.35, 0.68)
	var floor_mi := _box(deck, Vector3(4.0, -0.5, -1.0), Vector3(60.0, 1.0, 34.0))
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Seams in the floor plating.
	var seam := M.metal("dock_seam", Color(0.03, 0.028, 0.026), 0.2, 0.9)
	for i in 9:
		_box(seam, Vector3(4.0, 0.005, -8.0 + i * 2.2), Vector3(60.0, 0.012, 0.05))
	for i in 12:
		_box(seam, Vector3(-9.0 + i * 3.4, 0.005, -1.0), Vector3(0.05, 0.012, 34.0))
	# Back wall.
	var wall_z := -9.0
	_box(P.hull_iron(), Vector3(6.0, 6.0, wall_z - 0.5), Vector3(50.0, 12.0, 1.0))
	_box(P.iron_plate(), Vector3(6.0, 0.55, wall_z + 0.08), Vector3(50.0, 1.1, 0.2))
	_box(P.brass(), Vector3(6.0, 1.14, wall_z + 0.1), Vector3(50.0, 0.1, 0.24))
	for i in 9:
		var x := -8.0 + i * 3.6
		_box(P.iron_plate(), Vector3(x, 6.0, wall_z + 0.22), Vector3(0.4, 12.0, 0.45))
		Art._rivets(self, P.brass(), Vector3(x, 1.5, wall_z + 0.47), Vector3(x, 5.2, wall_z + 0.47), 7, 0.11)
	# Tall windows with warm light behind them, between the ribs.
	var pane := P.glow("dock_window", Color(1.0, 0.62, 0.25), 1.5)
	for i: int in [1, 3, 5, 7]:
		var x := -8.0 + (i + 0.5) * 3.6
		_box(P.brass(), Vector3(x, 3.5, wall_z + 0.05), Vector3(2.3, 2.9, 0.1))
		_box(pane, Vector3(x, 3.5, wall_z + 0.09), Vector3(2.0, 2.6, 0.06))
		for k in 2:
			_box(P.iron(), Vector3(x - 0.34 + k * 0.68, 3.5, wall_z + 0.13), Vector3(0.07, 2.6, 0.05))
		_box(P.iron(), Vector3(x, 3.5, wall_z + 0.13), Vector3(2.0, 0.07, 0.05))
	# Pipes along the wall, and two wheels turning on it.
	_cyl(P.copper(), Vector3(6.0, 1.55, wall_z + 0.5), Vector3(0.26, 50.0, 0.26), Vector3(0, 0, 90))
	_cyl(P.copper(), Vector3(6.0, 1.9, wall_z + 0.42), Vector3(0.16, 50.0, 0.16), Vector3(0, 0, 90))
	Art.gear(self, 22, 0.13, 0.22, P.bronze(), Vector3(-2.6, 2.95, wall_z + 0.4), 0.5, 5)
	Art.gear(self, 12, 0.13, 0.22, P.brass(), Vector3(-2.6 + 0.13 * 17.0, 2.95, wall_z + 0.4), -0.5 * 22.0 / 12.0, 4, true,
		Art.mesh_phase(22, 12, 0.0))
	Art.text(self, "BAY 7", Art.font("rye"), 1.0, 0.05, P.paint(Color(0.78, 0.7, 0.55)), Vector3(5.9, 2.75, wall_z + 0.5))

	# The door wall on the left: an opening with the sky behind it.
	var z0 := -8.5
	var z1 := 0.6
	var top := 6.2
	_box(P.hull_iron(), Vector3(DOOR_X - 0.4, 6.0, (z1 + 17.0) * 0.5), Vector3(0.8, 12.0, 17.0 - z1))
	_box(P.hull_iron(), Vector3(DOOR_X - 0.4, (top + 12.0) * 0.5, (z0 + z1) * 0.5), Vector3(0.8, 12.0 - top, z1 - z0))
	for z: float in [z0, z1]:
		_box(P.iron_plate(), Vector3(DOOR_X, top * 0.5, z), Vector3(0.9, top, 0.5))
		for k in 5:
			_box(P.paint(Color(0.8, 0.62, 0.12)), Vector3(DOOR_X + 0.46, 0.4 + k * 0.8, z), Vector3(0.02, 0.36, 0.52))
	_box(P.iron_plate(), Vector3(DOOR_X, top + 0.25, (z0 + z1) * 0.5), Vector3(0.9, 0.5, z1 - z0 + 0.5))
	_box(deck, Vector3(DOOR_X - 4.0, -0.5, -4.0), Vector3(8.0, 1.0, 12.0))
	# Sky: dusk orange at the horizon rising to blue.
	var g := Gradient.new()
	g.set_color(0, Color(0.16, 0.3, 0.55))
	g.set_color(1, Color(1.0, 0.5, 0.2))
	g.add_point(0.45, Color(0.5, 0.55, 0.7))
	g.add_point(0.62, Color(1.0, 0.72, 0.42))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0, 1)
	var sky := StandardMaterial3D.new()
	M.keep("dock_sky", sky)
	sky.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sky.albedo_texture = tex
	var sky_mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(40.0, 16.0)
	sky_mi.mesh = q
	sky_mi.material_override = sky
	sky_mi.position = Vector3(DOOR_X - 9.0, 5.0, -4.0)
	sky_mi.rotation.y = PI * 0.5
	sky_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sky_mi)
	# Soft shafts of light slanting in through the door.
	var shaft := StandardMaterial3D.new()
	M.keep("dock_shaft", shaft)
	shaft.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shaft.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shaft.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	shaft.cull_mode = BaseMaterial3D.CULL_DISABLED
	shaft.albedo_color = Color(1.0, 0.8, 0.55, 0.07)
	var sg := Gradient.new()
	sg.set_color(0, Color(1, 1, 1, 1))
	sg.set_color(1, Color(1, 1, 1, 0))
	var st := GradientTexture2D.new()
	st.gradient = sg
	st.fill = GradientTexture2D.FILL_RADIAL
	st.fill_from = Vector2(0.5, 0.5)
	st.fill_to = Vector2(0.5, 0.0)
	shaft.albedo_texture = st
	for z: float in [-6.6, -4.2, -1.8]:
		var s := MeshInstance3D.new()
		var sq := QuadMesh.new()
		sq.size = Vector2(15.0, 2.6)
		s.mesh = sq
		s.material_override = shaft
		s.position = Vector3(DOOR_X + 5.5, 2.9, z)
		s.rotation.z = -0.42
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(s)


## Landing deck: painted lines, the approach lamps and the cradle.
func _build_deck() -> void:
	var paint := P.paint(Color(0.8, 0.62, 0.12))
	var w := 12.4
	var d := 8.2
	for s: float in [-1.0, 1.0]:
		_box(paint, PAD + Vector3(0, 0.012, s * d * 0.5), Vector3(w, 0.014, 0.14))
		_box(paint, PAD + Vector3(s * w * 0.5, 0.012, 0), Vector3(0.14, 0.014, d))
	# Hazard stripes at the corners and a dashed line in from the door.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			for k in 3:
				_box(paint, PAD + Vector3(sx * (w * 0.5 - 0.5 - k * 0.42), 0.012, sz * (d * 0.5 - 0.5)), Vector3(0.16, 0.014, 0.7), Vector3(0, 35.0 * sx * sz, 0))
	for k in 5:
		_box(paint, Vector3(DOOR_X + 0.9 + k * 1.0, 0.012, PAD.z), Vector3(0.6, 0.014, 0.14))
	_lamp_on = P.glow("dock_lamp_on", Color(0.45, 0.95, 1.0), 4.0)
	_lamp_off = P.glow("dock_lamp_off", Color(0.1, 0.3, 0.34), 0.5)
	for k in 7:
		var x := DOOR_X + 1.2 + k * 1.25
		for s: float in [-1.0, 1.0]:
			var at := Vector3(x, 0.05, PAD.z + s * 2.7)
			_cyl(P.brass(), at, Vector3(0.24, 0.1, 0.24))
			_lamps.append(F.part(self, F.sphere(), _lamp_off, at + Vector3(0, 0.06, 0), Vector3.ZERO, Vector3(0.16, 0.12, 0.16)))
	# Vents that puff when the ship sets down.
	for s: float in [-1.0, 1.0]:
		var at := PAD + Vector3(s * 4.9, 0.0, -3.3)
		_box(P.gunmetal(), at + Vector3(0, 0.02, 0), Vector3(0.9, 0.04, 0.5))
		for k in 4:
			_box(P.brass(), at + Vector3(-0.3 + k * 0.2, 0.045, 0), Vector3(0.05, 0.02, 0.44))
		var p := Art._steam(self, at + Vector3(0, 0.1, 0), Vector3(0, 1, 0), 16, 0.5, 2.4, 1.3)
		p.one_shot = true
		p.explosiveness = 0.7
		p.emitting = false
		_puffs.append(p)
	# One vent that always leaks a little.
	Art._steam(self, Vector3(5.6, 0.1, -6.8), Vector3(0.1, 1, 0), 12, 0.45, 1.2, 2.2)


## A crane on a rail over the deck. Its hook swings over the ship when a
## part is fitted.
func _build_crane() -> void:
	var y := 5.6
	_box(P.iron_plate(), Vector3(4.0, y, PAD.z), Vector3(40.0, 0.36, 0.4))
	_box(P.brass(), Vector3(4.0, y - 0.2, PAD.z), Vector3(40.0, 0.06, 0.5))
	_trolley = Node3D.new()
	_trolley.position = Vector3(_trolley_to, y, PAD.z)
	add_child(_trolley)
	F.part(_trolley, F.box(), P.gunmetal(), Vector3(0, -0.36, 0), Vector3.ZERO, Vector3(1.2, 0.4, 0.8))
	for s: float in [-1.0, 1.0]:
		F.part(_trolley, F.cyl(), P.brass(), Vector3(s * 0.4, -0.08, 0), Vector3(90, 0, 0), Vector3(0.3, 0.6, 0.3))
	_hook = Node3D.new()
	_hook.position = Vector3(0, -0.6, 0)
	_trolley.add_child(_hook)
	F.part(_hook, F.cyl(), P.steel(), Vector3(0, -0.4, 0), Vector3.ZERO, Vector3(0.05, 0.8, 0.05))
	F.part(_hook, F.box(), P.brass(), Vector3(0, -0.85, 0), Vector3.ZERO, Vector3(0.3, 0.26, 0.22))
	F.part(_hook, F.torus(), P.steel(), Vector3(0, -1.15, 0), Vector3(90, 0, 0), Vector3(0.42, 0.5, 0.42))
	_weld = OmniLight3D.new()
	_weld.light_color = Color(0.7, 0.95, 1.0)
	_weld.omni_range = 9.0
	_weld.light_energy = 0.0
	_weld.position = PAD + Vector3(0, REST_Y + 1.6, 1.0)
	add_child(_weld)
	_sparks = CPUParticles3D.new()
	_sparks.mesh = F.sphere()
	_sparks.material_override = P.glow("dock_spark", Color(1.0, 0.85, 0.5), 5.0)
	_sparks.amount = 28
	_sparks.lifetime = 0.5
	_sparks.one_shot = true
	_sparks.explosiveness = 0.85
	_sparks.direction = Vector3(0, 1, 0)
	_sparks.spread = 70.0
	_sparks.initial_velocity_min = 2.0
	_sparks.initial_velocity_max = 5.0
	_sparks.gravity = Vector3(0, -9.0, 0)
	_sparks.scale_amount_min = 0.04
	_sparks.scale_amount_max = 0.08
	_sparks.emitting = false
	_sparks.position = PAD + Vector3(0, REST_Y + 0.9, 0)
	add_child(_sparks)


## Workshop clutter along the back wall, and lamps on long cables.
func _build_props() -> void:
	var wood := P.paint(Color(0.36, 0.24, 0.14))
	# Workbench with a vice and a lamp.
	_box(wood, Vector3(-6.2, 0.95, -8.1), Vector3(3.2, 0.14, 1.0))
	for s: float in [-1.0, 1.0]:
		_box(P.iron(), Vector3(-6.2 + s * 1.4, 0.45, -8.1), Vector3(0.14, 0.9, 0.9))
	_box(P.steel(), Vector3(-7.2, 1.15, -8.0), Vector3(0.3, 0.26, 0.4))
	_cyl(P.brass(), Vector3(-5.4, 1.12, -8.1), Vector3(0.3, 0.2, 0.3))
	Art.gear(self, 10, 0.05, 0.1, P.brass(), Vector3(-6.2, 1.06, -7.9), 0.0, 3).rotation.x = 0.0
	# Crates.
	for c: Array in [[7.4, 0.6, -7.9, 1.2, 0.0], [8.7, 0.5, -7.7, 1.0, 14.0], [7.6, 1.6, -7.9, 0.8, -8.0], [10.3, 0.45, -8.0, 0.9, 30.0]]:
		var s: float = c[3]
		_box(wood, Vector3(c[0], c[1], c[2]), Vector3(s, s, s), Vector3(0, c[4], 0))
		_box(P.iron(), Vector3(c[0], c[1], c[2]), Vector3(s * 1.03, s * 0.1, s * 1.03), Vector3(0, c[4], 0))
	# Fuel tanks on saddles, with a hose reel.
	for k in 2:
		var x := 1.8 + k * 2.3
		_cyl(P.copper_plate(), Vector3(x, 1.0, -8.0), Vector3(1.4, 1.9, 1.4), Vector3(90, 0, 0))
		for z: float in [-8.6, -7.4]:
			_cyl(P.brass(), Vector3(x, 1.0, z), Vector3(1.46, 0.12, 1.46), Vector3(90, 0, 0))
		_box(P.iron(), Vector3(x, 0.22, -8.0), Vector3(1.0, 0.44, 1.6))
		F.part(self, F.sphere(), P.ember(), Vector3(x, 1.0, -7.0), Vector3.ZERO, Vector3(0.14, 0.14, 0.08))
	# Barrels.
	for b: Array in [[-3.6, -8.2], [-2.9, -8.0], [-3.3, -7.5], [12.0, -8.1]]:
		_cyl(P.patina(), Vector3(b[0], 0.5, b[1]), Vector3(0.62, 1.0, 0.62))
		_cyl(P.bronze(), Vector3(b[0], 0.5, b[1]), Vector3(0.66, 0.08, 0.66))
	# Tool chest on wheels near the cradle.
	var cart := Node3D.new()
	cart.position = Vector3(7.4, 0, -6.4)
	cart.rotation.y = -0.4
	add_child(cart)
	F.part(cart, F.box(), P.paint(Color(0.42, 0.1, 0.08)), Vector3(0, 0.55, 0), Vector3.ZERO, Vector3(1.0, 0.7, 0.56))
	F.part(cart, F.box(), P.brass(), Vector3(0, 0.92, 0), Vector3.ZERO, Vector3(1.06, 0.05, 0.62))
	for k in 3:
		F.part(cart, F.box(), P.gunmetal(), Vector3(0, 0.34 + k * 0.2, 0.285), Vector3.ZERO, Vector3(0.9, 0.02, 0.02))
		F.part(cart, F.box(), P.brass(), Vector3(0, 0.44 + k * 0.2, 0.3), Vector3.ZERO, Vector3(0.3, 0.04, 0.04))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			F.part(cart, F.cyl(), P.iron(), Vector3(sx * 0.4, 0.1, sz * 0.2), Vector3(90, 0, 0), Vector3(0.2, 0.08, 0.2))
	# Lamps hanging low on long cables.
	for at: Vector3 in [Vector3(-4.6, 4.6, -6.4), Vector3(4.9, 4.4, -6.0), Vector3(10.0, 4.8, -5.0)]:
		_cyl(P.iron(), at + Vector3(0, 3.0, 0), Vector3(0.04, 6.0, 0.04))
		F.part(self, F.cone(), P.patina(), at + Vector3(0, 0.1, 0), Vector3.ZERO, Vector3(1.0, 0.5, 1.0))
		F.part(self, F.sphere(), P.glow("dock_bulb", Color(1.0, 0.8, 0.5), 3.5), at + Vector3(0, -0.12, 0), Vector3.ZERO, Vector3(0.26, 0.26, 0.26))
		Art._lamp(self, at + Vector3(0, -0.5, 0), Color(1.0, 0.78, 0.5), 3.2, 8.0)


# ----------------------------------------------------------------- the ship

## The undercarriage: two main wheels under the wings and a tail wheel.
## Each leg hangs on a pivot that folds it back and up into the ship.
func _build_gear() -> void:
	var tyre := M.metal("dock_tyre", Color(0.035, 0.032, 0.03), 0.0, 0.95)
	for spec: Array in [[Vector3(-0.9, -0.05, -0.15), 0.6, 0.16], [Vector3(0.9, -0.05, -0.15), 0.6, 0.16], [Vector3(0, -0.18, 1.35), 0.5, 0.13]]:
		var length: float = spec[1]
		var r: float = spec[2]
		var pivot := Node3D.new()
		pivot.position = spec[0]
		ship.add_child(pivot)
		F.part(pivot, F.cyl(), P.brass(), Vector3(0, -length * 0.26, 0), Vector3.ZERO, Vector3(0.11, length * 0.52, 0.11))
		F.part(pivot, F.cyl(), P.steel(), Vector3(0, -length * 0.5, 0), Vector3.ZERO, Vector3(0.06, length, 0.06))
		F.part(pivot, F.box(), P.steel(), Vector3(0, -length * 0.35, 0.13), Vector3(38, 0, 0), Vector3(0.035, length * 0.6, 0.035))
		for s: float in [-1.0, 1.0]:
			F.part(pivot, F.box(), P.brass(), Vector3(s * 0.07, -length + 0.03, 0), Vector3.ZERO, Vector3(0.02, 0.2, 0.06))
		var wheel := Node3D.new()
		wheel.position = Vector3(0, -length, 0)
		pivot.add_child(wheel)
		F.part(wheel, F.cyl(), tyre, Vector3.ZERO, Vector3(0, 0, 90), Vector3(r * 2.0, 0.1, r * 2.0))
		F.part(wheel, F.cyl(), P.brass(), Vector3.ZERO, Vector3(0, 0, 90), Vector3(r * 1.1, 0.115, r * 1.1))
		for k in 3:
			F.part(wheel, F.box(), P.bronze(), Vector3.ZERO, Vector3(60.0 * k, 0, 0), Vector3(0.12, r * 1.05, 0.03))
		_legs.append(pivot)
		_wheels.append(wheel)
	_set_gear(0.0)


## Undercarriage position: 0 folded away, 1 down and locked.
func _set_gear(k: float) -> void:
	for pivot: Node3D in _legs:
		pivot.visible = k > 0.03
		pivot.rotation.x = lerpf(-1.5, 0.0, k)
		pivot.scale = Vector3.ONE * lerpf(0.4, 1.0, k)


## Rolls the wheels for a distance travelled along the floor.
func _roll(dist: float) -> void:
	for wheel: Node3D in _wheels:
		wheel.rotate_object_local(Vector3.RIGHT, -dist / (0.16 * SHIP_SCALE))


## How much of the hull is left (0 to 1). Below `SMOKE_BELOW` it smokes.
func set_hull(frac: float) -> void:
	_hurt = clampf(inverse_lerp(SMOKE_BELOW, 0.15, frac), 0.0, 1.0)
	_smoke.emitting = _hurt > 0.0 and state != GONE
	_smoke.amount = 26
	_smoke.scale_amount_min = 0.2 + 0.25 * _hurt
	_smoke.scale_amount_max = 0.3 + 0.4 * _hurt


## The crane brings a part over and it is welded on.
func fitted() -> void:
	if state != PARKED:
		return
	_trolley_to = PAD.x + 0.3
	_weld_t = 0.9
	_sparks.restart()
	get_tree().create_timer(1.6).timeout.connect(func() -> void: _trolley_to = 5.5)


func skip() -> void:
	if state == ARRIVE:
		t = ARRIVE_TIME
		_place(1.0)
		_land()


func depart() -> void:
	if state == GONE or state == DEPART:
		return
	if state == ARRIVE:
		skip()
	state = DEPART
	t = 0.0


func _land() -> void:
	state = PARKED
	t = 0.0
	for p: CPUParticles3D in _puffs:
		p.restart()
	for l: MeshInstance3D in _lamps:
		l.material_override = _lamp_off
	landed.emit()


func _process(delta: float) -> void:
	t += delta
	match state:
		ARRIVE:
			_place(t / ARRIVE_TIME)
			# The approach lamps run towards the cradle.
			var head := int(t * 9.0) % 7
			for i in _lamps.size():
				(_lamps[i] as MeshInstance3D).material_override = _lamp_on if i / 2 == head else _lamp_off
			if t >= ARRIVE_TIME:
				_land()
		PARKED:
			ship.throttle = lerpf(ship.throttle, 0.12, delta * 2.0)
			# The engine's tick-over shakes it slightly on its wheels.
			ship.position.y = REST_Y + sin(t * 9.0) * 0.004
		DEPART:
			_leave(t / DEPART_TIME)
			if t >= DEPART_TIME:
				state = GONE
				ship.visible = false
				_smoke.emitting = false
				departed.emit()
	_trolley.position.x = lerpf(_trolley.position.x, _trolley_to, delta * 3.0)
	_hook.rotation.z = (_trolley_to - _trolley.position.x) * 0.06
	if _weld_t > 0.0:
		_weld_t -= delta
		_weld.light_energy = (8.0 if randf() < 0.6 else 1.0) if _weld_t > 0.0 else 0.0


## Arrival, u from 0 to 1: wheels come down on the way in, it touches
## down just inside the door with the nose up, rolls out slowing all the
## way, and turns onto its spot at walking pace.
func _place(u: float) -> void:
	u = clampf(u, 0.0, 1.0)
	var run := clampf(u / 0.92, 0.0, 1.0)
	var ease := 1.0 - pow(1.0 - run, 2.6)
	var x := lerpf(DOOR_X - 17.0, PAD.x, ease)
	# Down to the floor by `touch`, with a small bounce of the suspension.
	var touch := 0.4
	var fall := clampf(u / touch, 0.0, 1.0)
	var y := lerpf(REST_Y + 2.3, REST_Y, 1.0 - pow(1.0 - fall, 2.0))
	if u > touch:
		y -= sin(clampf((u - touch) / 0.12, 0.0, 1.0) * PI) * 0.07
	var turn := smoothstep(0.62, 1.0, u)
	var before := ship.position
	ship.position = Vector3(x, y, lerpf(PAD.z - 0.4, PAD.z, ease))
	var flare := sin(clampf(u / (touch + 0.08), 0.0, 1.0) * PI) * 0.16
	ship.rotation = Vector3(flare, lerpf(FLY_YAW, REST_YAW, turn), 0.0)
	ship.bank = sin(turn * PI) * 0.15
	ship.throttle = lerpf(1.0, 0.2, ease)
	_set_gear(smoothstep(0.04, 0.3, u))
	if u > touch:
		_roll(ship.position.distance_to(before))


## Departure, u from 0 to 1: turn the nose to the right while starting to
## roll, accelerate along the deck, lift off and fold the wheels away.
func _leave(u: float) -> void:
	u = clampf(u, 0.0, 1.0)
	var turn := smoothstep(0.0, 0.38, u)
	var go := smoothstep(0.12, 1.0, u)
	var lift := smoothstep(0.55, 1.0, u)
	var before := ship.position
	ship.position = Vector3(PAD.x + go * go * 34.0, REST_Y + lift * lift * 3.0, PAD.z)
	ship.rotation = Vector3(0.14 * lift, lerpf(REST_YAW, FLY_YAW, turn), 0.0)
	ship.bank = -sin(turn * PI) * 0.15
	ship.throttle = lerpf(0.3, 1.0, turn)
	_set_gear(1.0 - smoothstep(0.62, 0.95, u))
	if lift < 0.05:
		_roll(ship.position.distance_to(before))
