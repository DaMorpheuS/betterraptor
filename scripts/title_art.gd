extends RefCounted
## Title screen art: the game's name as a riveted nameplate whose gear
## train drives the hangar's turntable, the menu as brass plates on a steam
## pipe, and the dressing of the hangar. Sign and menu are built facing +Z,
## x to the right and y up.

const F = preload("res://scripts/ship_factory.gd")
const M = preload("res://scripts/mats.gd")
const MK = preload("res://scripts/mesh_kit.gd")
const P = preload("res://scripts/pbr.gd")
const Fx = preload("res://scripts/fx.gd")

const FONTS := {
	"rye": "res://fonts/Rye-Regular.ttf",
	"cinzel": "res://fonts/Cinzel.ttf",
}
const AETHER := Color(0.4, 0.95, 1.0)
## The nameplate's big wheel drives the turntable through a ring of upward
## teeth on it. Sizes follow from the tooth pitch being the same on both.
const SIGN_SCALE := 0.84
const SIGN_MODULE := 0.18
const SIGN_TEETH := 40
const CROWN_TEETH := 45
const CROWN_R := CROWN_TEETH * SIGN_MODULE * SIGN_SCALE * 0.5

static var _fonts: Dictionary = {}


static func font(key: String) -> Font:
	if not _fonts.has(key):
		var f: Font = load(FONTS[key])
		if key == "cinzel":
			var v := FontVariation.new()
			v.base_font = f
			v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 800}
			f = v
		_fonts[key] = f
	return _fonts[key]


## Turns about its own Y axis.
class Turn extends Node3D:
	var speed: float = 1.0

	func _process(delta: float) -> void:
		rotate_object_local(Vector3.UP, speed * delta)


## Turns the nameplate's gear train in step with the turntable it drives:
## the big wheel follows the turntable's angle tooth for tooth, the other
## wheels follow the big one.
class Drive extends Node:
	var source: Node3D
	var main: Node3D
	var phase: float = 0.0
	var others: Array = []
	var _a: float = 0.0

	func _process(delta: float) -> void:
		var th := 0.0
		if source != null and is_instance_valid(source):
			th = source.rotation.y
		else:
			_a += 0.45 * delta
			th = _a
		var p1 := phase - float(CROWN_TEETH) / SIGN_TEETH * th
		_turn(main, p1)
		for o: Array in others:
			_turn(o[0], -float(o[1]) * p1 + float(o[2]))

	func _turn(n: Node3D, a: float) -> void:
		n.basis = Basis(Vector3.RIGHT, PI * 0.5) * Basis(Vector3.UP, a)


## Jagged electric arcs that jump between pairs of points in bursts.
class Arcs extends Node3D:
	var pairs: Array = []
	var jitter: float = 0.35
	var thick: float = 0.07
	var seg: float = 0.7
	var rest := Vector2(0.5, 1.6)
	var burst := Vector2(0.25, 0.6)
	var light: OmniLight3D
	var on: bool = false
	var _left: float = 0.4
	var _redraw: float = 0.0
	var _pair: int = 0
	var _bolts: Node3D
	var _mat: Material

	func _ready() -> void:
		_bolts = Node3D.new()
		add_child(_bolts)
		_mat = P.glow("title_arc", Color(0.7, 0.95, 1.0), 7.0)
		if light != null:
			light.visible = false

	func _process(delta: float) -> void:
		_left -= delta
		if _left <= 0.0:
			on = not on
			if on:
				_pair = randi() % pairs.size()
				_left = randf_range(burst.x, burst.y)
				_redraw = 0.0
			else:
				_left = randf_range(rest.x, rest.y)
				_clear()
			if light != null:
				light.visible = on
		if on:
			_redraw -= delta
			if _redraw <= 0.0:
				_redraw = 0.05
				_draw()

	func _clear() -> void:
		for c in _bolts.get_children():
			c.queue_free()

	func _draw() -> void:
		_clear()
		var a: Vector3 = pairs[_pair][0]
		var b: Vector3 = pairs[_pair][1]
		var n: int = maxi(3, int(a.distance_to(b) / seg))
		var prev := a
		for i in range(1, n + 1):
			var p := a.lerp(b, float(i) / n)
			if i < n:
				p += Vector3(randf_range(-jitter, jitter), randf_range(-jitter, jitter), randf_range(-jitter, jitter) * 0.4)
			var d := p - prev
			var length := d.length()
			if length > 0.01:
				var mi := MeshInstance3D.new()
				mi.mesh = F.box()
				mi.material_override = _mat
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var up := Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.RIGHT
				mi.transform = Transform3D(Basis.looking_at(d / length, up) * Basis.from_scale(Vector3(thick, thick, length)), (p + prev) * 0.5)
				_bolts.add_child(mi)
			prev = p
		if light != null:
			light.position = a.lerp(b, randf_range(0.3, 0.7))


## Makes a light, and optionally a glowing material, waver like a flame or
## a failing tube.
class Flicker extends Node:
	var light: Light3D
	var mat: StandardMaterial3D
	var base: float = 1.0
	var mat_base: float = 2.0
	var depth: float = 0.3
	var rate: float = 7.0
	var _t: float = 0.0

	func _process(delta: float) -> void:
		_t += delta * rate
		var k := 1.0 - depth * (0.5 + 0.3 * sin(_t) + 0.2 * sin(_t * 2.7 + 1.0))
		if randf() < depth * 0.04:
			k *= 0.4
		if light != null:
			light.light_energy = base * k
		if mat != null:
			mat.emission_energy_multiplier = mat_base * k


# ----------------------------------------------------------------- helpers

## Raised lettering. `em` is the letter size in units; with `fit` the text
## is scaled to exactly that width. `pos` is where its middle goes.
static func text(parent: Node3D, s: String, f: Font, em: float, depth: float, mat: Material,
		pos: Vector3, fit: float = 0.0) -> MeshInstance3D:
	var tm := TextMesh.new()
	tm.font = f
	tm.font_size = 64
	tm.pixel_size = em / 64.0
	tm.depth = depth
	tm.curve_step = 0.5
	tm.text = s
	var mi := MeshInstance3D.new()
	mi.mesh = tm
	mi.material_override = mat
	var bb := tm.get_aabb()
	var k := 1.0
	if fit > 0.0 and bb.size.x > 0.001:
		k = fit / bb.size.x
	var c := bb.get_center()
	mi.scale = Vector3(k, k, 1.0)
	mi.position = pos - Vector3(c.x * k, c.y * k, 0.0)
	parent.add_child(mi)
	return mi


static var _hex: CylinderMesh


## A spur gear facing the viewer, turning. With `spokes` it gets a knurled
## lip inside the rim, ribbed spokes (or, with `web`, a drilled disc), rim
## rivets and a stepped hub with bolts and a hex nut on a steel axle.
## `phase` is its starting angle, so that meshing gears fit tooth in gap.
static func gear(parent: Node3D, teeth: int, module: float, thick: float, mat: Material,
		pos: Vector3, speed: float, spokes: int = 3, web: bool = false, phase: float = 0.0) -> Turn:
	var g := Turn.new()
	g.speed = speed
	g.position = pos
	g.rotation.x = PI * 0.5
	parent.add_child(g)
	g.rotate_object_local(Vector3.UP, phase)
	var rim := module * 2.2
	F.part(g, MK.gear(teeth, module, thick, rim), mat)
	var inr: float = MK.gear_inner(teeth, module, rim)
	if spokes <= 0:
		return g
	var trim: Material = P.bronze() if mat == P.brass() else P.brass()
	var dark: Material = P.gunmetal()
	# A dark groove turned into the face at the foot of the teeth.
	var groove_r := module * float(teeth) * 0.5 - 1.7 * module
	F.part(g, MK.gear(64, groove_r * 2.0 / 64.0, thick * 1.03, module * 0.12), dark)
	# Knurled lip just inside the teeth.
	var lip_r := inr + rim * 0.42
	F.part(g, MK.gear(56, lip_r * 2.0 / 56.0, thick * 1.22, rim * 0.22), trim)
	var r0 := inr * 0.3
	if web:
		# A thinner disc with a ring of drilled holes, each in a raised collar.
		F.part(g, F.cyl(), mat, Vector3.ZERO, Vector3.ZERO, Vector3(inr * 2.02, thick * 0.5, inr * 2.02))
		for i in spokes:
			var a := TAU * (i + 0.5) / spokes
			var at := Vector3(cos(a), 0, sin(a)) * inr * 0.66
			var d := minf(inr * 0.44, inr * 3.2 / spokes)
			F.part(g, F.cyl(), dark, at, Vector3.ZERO, Vector3(d, thick * 0.56, d))
			F.part(g, MK.gear(28, (d * 0.56) * 2.0 / 28.0, thick * 0.7, d * 0.07), trim, at)
	else:
		for i in spokes:
			var a := TAU * i / spokes
			var dir := Vector3(cos(a), 0, sin(a))
			var length := inr * 1.03 - r0
			var mid := dir * (r0 + length * 0.5)
			var turn := Vector3(0, -rad_to_deg(a), 0)
			F.part(g, F.box(), mat, mid, turn, Vector3(length, thick * 0.6, inr * 0.2))
			F.part(g, F.box(), trim, mid, turn, Vector3(length * 0.86, thick * 0.9, inr * 0.055))
			# A gusset where the spoke meets the rim.
			F.part(g, F.box(), mat, dir * inr * 0.93, turn, Vector3(inr * 0.14, thick * 0.6, inr * 0.36))
	for i in spokes:
		var a := TAU * i / spokes
		for side: float in [-1.0, 1.0]:
			var ar := a + side * 0.09 * (6.0 / spokes)
			F.part(g, F.sphere(), trim, Vector3(cos(ar), 0, sin(ar)) * (inr + rim * 0.42) + Vector3(0, thick * 0.6, 0),
				Vector3.ZERO, Vector3(module * 0.5, module * 0.35, module * 0.5))
	# The hub: a boss, a knurled collar, a cap with bolts, a hex nut and the axle.
	if _hex == null:
		_hex = CylinderMesh.new()
		_hex.top_radius = 0.5
		_hex.bottom_radius = 0.5
		_hex.height = 1.0
		_hex.radial_segments = 6
		_hex.rings = 1
	F.part(g, F.cyl(), mat, Vector3.ZERO, Vector3.ZERO, Vector3(inr * 0.7, thick * 1.25, inr * 0.7))
	F.part(g, MK.gear(30, inr * 0.3 * 2.0 / 30.0, thick * 1.6, inr * 0.07), trim)
	F.part(g, F.cyl(), trim, Vector3.ZERO, Vector3.ZERO, Vector3(inr * 0.5, thick * 1.75, inr * 0.5))
	for i in 6:
		var a := TAU * i / 6.0
		F.part(g, F.sphere(), P.steel(), Vector3(cos(a), 0, sin(a)) * inr * 0.2 + Vector3(0, thick * 0.88, 0),
			Vector3.ZERO, Vector3(inr * 0.07, inr * 0.05, inr * 0.07))
	F.part(g, _hex, P.steel(), Vector3.ZERO, Vector3.ZERO, Vector3(inr * 0.24, thick * 2.15, inr * 0.24))
	F.part(g, F.cyl(), dark, Vector3.ZERO, Vector3.ZERO, Vector3(inr * 0.1, thick * 2.6, inr * 0.1))
	return g


## Starting angle for a gear with `t2` teeth that meshes with one of `t1`
## teeth (starting at angle 0) and sits in direction `theta` from it.
static func mesh_phase(t1: int, t2: int, theta: float) -> float:
	return theta * (1.0 + float(t1) / t2) + PI - PI / t2


static func _rivets(parent: Node3D, mat: Material, from: Vector3, to: Vector3, n: int, size: float) -> void:
	for i in n:
		var p := from.lerp(to, float(i) / maxf(1.0, n - 1.0))
		F.part(parent, F.sphere(), mat, p, Vector3.ZERO, Vector3(size, size, size * 0.7))


## A plate with a raised border and rivets round the edge.
static func _plate(parent: Node3D, w: float, h: float, plate: Material, trim: Material, pos: Vector3, rivet_gap: float = 0.8) -> void:
	F.part(parent, F.box(), plate, pos, Vector3.ZERO, Vector3(w, h, 0.3))
	var b := minf(0.22, h * 0.12)
	for s: float in [-1.0, 1.0]:
		F.part(parent, F.box(), trim, pos + Vector3(0, s * (h - b) * 0.5, 0.06), Vector3.ZERO, Vector3(w + b, b, 0.42))
		F.part(parent, F.box(), trim, pos + Vector3(s * (w - b) * 0.5, 0, 0.06), Vector3.ZERO, Vector3(b, h, 0.42))
		var n := maxi(2, int(w / rivet_gap))
		_rivets(parent, trim, pos + Vector3(-w * 0.5 + b * 1.6, s * (h * 0.5 - b * 1.7), 0.17), pos + Vector3(w * 0.5 - b * 1.6, s * (h * 0.5 - b * 1.7), 0.17), n, b * 0.7)


static func _chain(parent: Node3D, mat: Material, from: Vector3, length: float, link: float = 0.3) -> void:
	var n := int(length / (link * 0.72))
	for i in n:
		F.part(parent, F.torus(), mat, from + Vector3(0, i * link * 0.72, 0), Vector3(90, 90.0 * (i % 2), 0), Vector3(link, link * 0.9, link * 0.62))


static func _steam(parent: Node3D, pos: Vector3, dir: Vector3, amount: int, size: float, speed: float, life: float) -> CPUParticles3D:
	var p := Fx.steam_trail(parent, pos, amount, size)
	p.direction = dir
	p.spread = 22.0
	p.initial_velocity_min = speed * 0.6
	p.initial_velocity_max = speed
	p.lifetime = life
	p.color_ramp = _soft_ramp(0.3)
	soft_puff(p)
	return p


static var _soft: StandardMaterial3D


## A soft round puff that always faces the viewer, for steam that should
## look like vapour instead of balls.
static func soft_puff(p: CPUParticles3D) -> void:
	if _soft == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.55))
		var tex := GradientTexture2D.new()
		tex.gradient = g
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(0.5, 0.0)
		tex.width = 128
		tex.height = 128
		_soft = StandardMaterial3D.new()
		_soft.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_soft.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_soft.vertex_color_use_as_albedo = true
		_soft.albedo_texture = tex
		_soft.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_soft.billboard_keep_scale = true
		_soft.cull_mode = BaseMaterial3D.CULL_DISABLED
	var q := QuadMesh.new()
	q.size = Vector2(2.2, 2.2)
	p.mesh = q
	p.material_override = _soft


static func _soft_ramp(alpha: float) -> Gradient:
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.9, 0.86, 0.8, 0.0))
	ramp.set_color(1, Color(0.9, 0.86, 0.8, 0.0))
	ramp.add_point(0.25, Color(0.9, 0.86, 0.8, alpha))
	return ramp


static func _lamp(parent: Node3D, pos: Vector3, color: Color, energy: float, reach: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	parent.add_child(l)
	return l


# -------------------------------------------------------------------- signs

static func logo() -> Node3D:
	var root := Node3D.new()
	_logo_plate(root)
	return root


## The nameplate: brass letters on a riveted iron plate on an iron frame,
## a gear train behind it, furnace lamps and leaking steam.
static func _logo_plate(root: Node3D) -> void:
	# The train behind the plate: the big wheel drives a drilled wheel that
	# shows over the top right and a spoked one on the left. Same tooth
	# size, so they mesh.
	var m := SIGN_MODULE
	var c := Vector3(0, 0.25, -0.5)
	var drive := Drive.new()
	drive.main = gear(root, SIGN_TEETH, m, 0.34, P.bronze(), c, 0.0, 6)
	# A gap of the big wheel is at the bottom when a tooth of the
	# turntable's ring is at the back.
	drive.phase = -PI * 0.5 - PI / SIGN_TEETH
	var th := deg_to_rad(30.0)
	var d2 := m * (SIGN_TEETH + 18) * 0.5
	var g2 := gear(root, 18, m, 0.34, P.brass(), c + Vector3(cos(th), sin(th), 0) * d2, 0.0, 6, true)
	drive.others.append([g2, SIGN_TEETH / 18.0, mesh_phase(SIGN_TEETH, 18, th)])
	th = deg_to_rad(197.0)
	var d3 := m * (SIGN_TEETH + 24) * 0.5
	var g3 := gear(root, 24, m, 0.34, P.copper(), c + Vector3(cos(th), sin(th), 0) * d3, 0.0, 5, false)
	drive.others.append([g3, SIGN_TEETH / 24.0, mesh_phase(SIGN_TEETH, 24, th)])
	root.add_child(drive)
	root.set_meta("drive", drive)
	# The iron frame the sign and its axles stand on, behind the wheels.
	var floor_y := -4.13
	for sd: float in [-1.0, 1.0]:
		var px := sd * 4.4
		F.part(root, F.box(), P.iron_plate(), Vector3(px, (floor_y + 2.6) * 0.5, -1.05), Vector3.ZERO, Vector3(0.42, 2.6 - floor_y, 0.42))
		F.part(root, F.box(), P.gunmetal(), Vector3(px, floor_y + 0.12, -1.05), Vector3.ZERO, Vector3(1.3, 0.24, 1.5))
		F.part(root, F.box(), P.iron_plate(), Vector3(px, floor_y + 1.3, -1.9), Vector3(-32, 0, 0), Vector3(0.26, 3.2, 0.26))
		_rivets(root, P.brass(), Vector3(px, floor_y + 0.5, -0.82), Vector3(px, -1.9, -0.82), 7, 0.13)
		# Stand-offs that carry the plate.
		for sy: float in [-1.0, 1.0]:
			F.part(root, F.cyl(), P.steel(), Vector3(px, sy * 1.2, -0.55), Vector3(90, 0, 0), Vector3(0.22, 1.0, 0.22))
	F.part(root, F.box(), P.iron_plate(), Vector3(0, 2.6, -1.05), Vector3.ZERO, Vector3(9.6, 0.36, 0.42))
	F.part(root, F.box(), P.iron_plate(), Vector3(0, -2.6, -1.05), Vector3.ZERO, Vector3(9.2, 0.3, 0.36))
	F.part(root, F.cyl(), P.steel(), c + Vector3(0, 0, -0.3), Vector3(90, 0, 0), Vector3(0.3, 0.9, 0.3))
	# A small pair in front of the lower right corner.
	var e := Vector3(5.75, -1.55, -0.22)
	gear(root, 14, 0.13, 0.26, P.brass(), e, 0.7, 5, true)
	th = deg_to_rad(65.0)
	gear(root, 10, 0.13, 0.26, P.copper(), e + Vector3(cos(th), sin(th), 0) * 0.13 * 12.0, -0.7 * 14.0 / 10.0, 4, false, mesh_phase(14, 10, th))
	_plate(root, 10.6, 3.5, P.iron_plate(), P.brass(), Vector3.ZERO)
	text(root, "BETTER", font("rye"), 1.0, 0.16, P.copper(), Vector3(0, 0.98, 0.23), 4.6)
	text(root, "RAPTOR", font("rye"), 2.0, 0.3, P.brass(), Vector3(0, -0.5, 0.3), 9.3)
	# A copper pipe along the top with two valves that leak steam.
	F.part(root, F.cyl(), P.copper(), Vector3(0, 2.0, 0.05), Vector3(0, 0, 90), Vector3(0.2, 10.9, 0.2))
	for s: float in [-1.0, 1.0]:
		F.part(root, F.cyl(), P.brass(), Vector3(s * 3.4, 2.0, 0.05), Vector3(0, 0, 90), Vector3(0.36, 0.3, 0.36))
		F.part(root, F.torus(), P.paint(Color(0.5, 0.12, 0.1)), Vector3(s * 3.4, 2.0, 0.34), Vector3(90, 0, 0), Vector3(0.5, 0.4, 0.5))
		_steam(root, Vector3(s * 3.4, 2.2, 0.1), Vector3(s * 0.3, 1, 0.1), 16, 0.34, 1.6, 1.5)
		_steam(root, Vector3(s * 5.4, -1.2, 0.1), Vector3(s, 0.5, 0.2), 10, 0.28, 1.3, 1.3)
	# Two furnace lamps let into the plate.
	for s: float in [-1.0, 1.0]:
		F.part(root, F.torus(), P.brass(), Vector3(s * 4.3, 0.98, 0.18), Vector3(90, 0, 0), Vector3(0.62, 0.5, 0.62))
		F.part(root, F.sphere(), P.ember(), Vector3(s * 4.3, 0.98, 0.16), Vector3.ZERO, Vector3(0.4, 0.4, 0.22))
	_lamp(root, Vector3(-4.0, 2.5, 4.5), Color(1.0, 0.86, 0.62), 3.2, 9.0)
	_lamp(root, Vector3(5.0, -2.0, 3.5), Color(1.0, 0.6, 0.3), 1.4, 8.0)


# -------------------------------------------------------------------- menus

## The menu as brass plates. Works with the mouse (point and click), the
## keyboard and a gamepad (left/right or up/down, then accept).
class Menu extends Node3D:
	var items: Array = []
	var actions: Array = []
	var cam: Camera3D
	var chosen: int = -1
	var live: bool = true

	func select(i: int, quiet: bool = false) -> void:
		if i == chosen:
			return
		chosen = i
		if not quiet:
			Sfx.play("pickup", -16.0, 0.05)
		for j in items.size():
			var it: Dictionary = items[j]
			var on := j == i
			var tw := create_tween()
			tw.tween_property(it["node"], "position:z", 0.35 if on else 0.0, 0.18)
			for l: MeshInstance3D in it["lamps"]:
				l.material_override = P.glow("title_lamp", AETHER, 4.0) if on else P.gunmetal()
			(it["light"] as Light3D).visible = on
			if on and not quiet:
				(it["puff"] as CPUParticles3D).restart()

	## Which plate is under a point on the screen, or -1.
	func _at(pos: Vector2) -> int:
		if cam == null or not is_instance_valid(cam):
			return -1
		for j in items.size():
			var n: Node3D = items[j]["node"]
			var a := cam.unproject_position(n.global_transform * Vector3(-1.78, -0.43, 0))
			var b := cam.unproject_position(n.global_transform * Vector3(1.78, 0.43, 0))
			if Rect2(a, Vector2.ZERO).expand(b).grow(4.0).has_point(pos):
				return j
		return -1

	func _go() -> void:
		if chosen < 0 or chosen >= actions.size():
			return
		live = false
		Sfx.play("buy", -8.0)
		(actions[chosen] as Callable).call()

	func _unhandled_input(ev: InputEvent) -> void:
		if not live or not is_visible_in_tree() or items.is_empty():
			return
		var n := items.size()
		if ev is InputEventMouseMotion:
			var j := _at(ev.position)
			if j >= 0:
				select(j)
		elif ev is InputEventMouseButton:
			if ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				var j := _at(ev.position)
				if j >= 0:
					select(j)
					_go()
		elif ev.is_action_pressed("ui_left") or ev.is_action_pressed("ui_up"):
			select((maxi(chosen, 0) + n - 1) % n)
		elif ev.is_action_pressed("ui_right") or ev.is_action_pressed("ui_down"):
			select((chosen + 1) % n)
		elif ev.is_action_pressed("ui_accept"):
			_go()


## A plate per label; `actions` are the Callables they run.
static func menu(labels: Array, actions: Array = []) -> Menu:
	var m := Menu.new()
	m.actions = actions
	_menu_plates(m, labels)
	_lamp(m, Vector3(-2.5, 1.5, 3.5), Color(1.0, 0.86, 0.62), 1.6, 6.0)
	_lamp(m, Vector3(3.0, 0.5, 3.0), Color(1.0, 0.75, 0.5), 0.9, 5.5)
	return m


## Brass plates hanging on chains from a steam pipe; the chosen one swings
## forward, its lamps light and the pipe puffs.
static func _menu_plates(m: Menu, labels: Array) -> void:
	var n := labels.size()
	var gap := 4.3
	F.part(m, F.cyl(), P.copper(), Vector3(0, 0.75, -0.05), Vector3(0, 0, 90), Vector3(0.16, gap * n + 0.6, 0.16))
	for i in n:
		var x := (i - (n - 1) * 0.5) * gap
		for s: float in [-1.0, 1.0]:
			F.part(m, F.cyl(), P.brass(), Vector3(x + s * 1.35, 0.75, -0.05), Vector3(0, 0, 90), Vector3(0.26, 0.2, 0.26))
		var node := Node3D.new()
		node.position = Vector3(x, 0, 0)
		m.add_child(node)
		for s: float in [-1.0, 1.0]:
			_chain(node, P.iron(), Vector3(s * 1.35, 0.4, 0.0), 0.36, 0.17)
		F.part(node, F.box(), P.brass_plate(), Vector3.ZERO, Vector3.ZERO, Vector3(3.5, 0.82, 0.12))
		for s: float in [-1.0, 1.0]:
			F.part(node, F.box(), P.bronze(), Vector3(0, s * 0.37, 0.03), Vector3.ZERO, Vector3(3.56, 0.08, 0.16))
		# Long labels are squeezed to stay between the lamps.
		var label := text(node, labels[i], font("cinzel"), 0.46, 0.07, P.iron(), Vector3(0, 0, 0.09))
		if label.mesh.get_aabb().size.x > 2.3:
			node.remove_child(label)
			label.free()
			text(node, labels[i], font("cinzel"), 0.46, 0.07, P.iron(), Vector3(0, 0, 0.09), 2.3)
		var lamps: Array = []
		for s: float in [-1.0, 1.0]:
			F.part(node, F.torus(), P.bronze(), Vector3(s * 1.47, 0, 0.07), Vector3(90, 0, 0), Vector3(0.36, 0.3, 0.36))
			lamps.append(F.part(node, F.sphere(), P.gunmetal(), Vector3(s * 1.47, 0, 0.07), Vector3.ZERO, Vector3(0.24, 0.24, 0.16)))
		var light := _lamp(node, Vector3(0, 0, 0.9), AETHER, 1.6, 3.5)
		light.visible = false
		var puff := Fx.steam_trail(m, Vector3(x, 0.86, 0.0), 12, 0.2)
		puff.direction = Vector3(0, 1, 0.2)
		puff.spread = 30.0
		puff.initial_velocity_min = 1.0
		puff.initial_velocity_max = 2.2
		puff.lifetime = 0.9
		puff.one_shot = true
		puff.explosiveness = 0.8
		puff.emitting = false
		puff.color_ramp = _soft_ramp(0.4)
		soft_puff(puff)
		m.items.append({"node": node, "lamps": lamps, "light": light, "puff": puff})


# --------------------------------------------------------------- atmosphere

## Dresses the hangar: a plated floor and back wall, furnace mouths, steam
## drifting over the floor and two coils that arc behind the ship.
static func atmosphere(root: Node3D, coils: bool = true) -> Node3D:
	var a := Node3D.new()
	root.add_child(a)
	var floor_mat := M.metal("title_floor", Color(0.085, 0.07, 0.062), 0.35, 0.72)
	var fl := F.part(a, F.box(), floor_mat, Vector3(0, -2.0, -6.0), Vector3.ZERO, Vector3(70.0, 1.0, 50.0))
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	F.part(a, F.box(), P.hull_iron(), Vector3(0, 6.0, -17.0), Vector3.ZERO, Vector3(90.0, 16.0, 1.0))
	# Rails in the floor towards the turntable, and pipes along the wall.
	for s: float in [-1.0, 1.0]:
		F.part(a, F.box(), P.steel(), Vector3(s * 1.1, -1.47, -11.0), Vector3.ZERO, Vector3(0.16, 0.1, 14.0))
		F.part(a, F.cyl(), P.copper(), Vector3(0, -0.6 + s * 0.5, -16.3), Vector3(0, 0, 90), Vector3(0.4, 60.0, 0.4))
	# Furnace mouths in the back wall, with a wavering light.
	for s: float in [-1.0, 1.0]:
		var x := s * 10.0
		F.part(a, F.box(), P.brass(), Vector3(x, -0.3, -16.4), Vector3.ZERO, Vector3(3.4, 2.6, 0.3))
		F.part(a, F.box(), P.furnace(), Vector3(x, -0.4, -16.3), Vector3.ZERO, Vector3(2.8, 2.0, 0.3))
		for i in 5:
			F.part(a, F.box(), P.iron(), Vector3(x - 1.2 + i * 0.6, -0.4, -16.1), Vector3.ZERO, Vector3(0.14, 2.0, 0.14))
		var f := Flicker.new()
		f.light = _lamp(a, Vector3(x, 0.0, -13.5), Color(1.0, 0.45, 0.12), 4.0, 14.0)
		f.base = 4.0
		f.depth = 0.4
		f.rate = 4.0 + s
		a.add_child(f)
	# Steam creeping over the floor.
	var ramp := _soft_ramp(0.1)
	var st := Fx.steam_trail(a, Vector3(-2.0, -0.9, -3.0), 34, 2.6)
	st.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	st.emission_box_extents = Vector3(11.0, 0.15, 7.0)
	st.direction = Vector3(1, 0.05, 0.2)
	st.spread = 25.0
	st.initial_velocity_min = 0.3
	st.initial_velocity_max = 0.8
	st.lifetime = 7.0
	st.preprocess = 7.0
	st.color_ramp = ramp
	# Floor mist lies flat: seen from above it reads as drifting vapour.
	var flat: StandardMaterial3D = _soft.duplicate() if _soft != null else null
	if flat == null:
		soft_puff(st)
		flat = _soft.duplicate()
	flat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	var q := QuadMesh.new()
	q.size = Vector2(2.4, 2.4)
	q.orientation = PlaneMesh.FACE_Y
	st.mesh = q
	st.material_override = flat
	if coils:
		var arcs := Arcs.new()
		var tops: Array = []
		for s: float in [-1.0, 1.0]:
			var base := Vector3(s * 7.4, -1.5, -7.5)
			F.part(a, F.cyl(), P.iron_plate(), base + Vector3(0, 0.25, 0), Vector3.ZERO, Vector3(2.0, 0.5, 2.0))
			F.part(a, F.cyl(), P.paint(Color(0.86, 0.82, 0.72)), base + Vector3(0, 2.1, 0), Vector3.ZERO, Vector3(0.8, 3.4, 0.8))
			for i in 14:
				F.part(a, F.torus(), P.copper(), base + Vector3(0, 0.7 + i * 0.22, 0), Vector3.ZERO, Vector3(1.25, 0.7, 1.25))
			F.part(a, F.torus(), P.steel(), base + Vector3(0, 4.0, 0), Vector3.ZERO, Vector3(2.3, 2.2, 2.3))
			F.part(a, F.sphere(), P.steel(), base + Vector3(0, 4.2, 0), Vector3.ZERO, Vector3(1.0, 1.0, 1.0))
			tops.append(base + Vector3(-s * 0.6, 4.3, 0))
			arcs.pairs.append([base + Vector3(0, 4.3, 0), base + Vector3(-s * 2.2, -1.4, 1.5)])
		arcs.pairs.append([tops[0], tops[1]])
		arcs.pairs.append([tops[0], tops[1]])
		arcs.jitter = 0.55
		arcs.thick = 0.1
		arcs.seg = 1.1
		arcs.rest = Vector2(1.2, 3.2)
		arcs.burst = Vector2(0.2, 0.5)
		arcs.light = _lamp(a, Vector3.ZERO, AETHER, 6.0, 16.0)
		# A speck of the bolt material that is always drawn, so its shader is
		# compiled by the loading screen and not at the first arc.
		F.part(a, F.box(), P.glow("title_arc", Color(0.7, 0.95, 1.0), 7.0), tops[0], Vector3.ZERO, Vector3.ONE * 0.02)
		a.add_child(arcs)
	return a


## Stands the nameplate behind the turntable so that its big wheel runs
## in the turntable's ring of teeth, and ties the gear train to it.
static func stand_plate(sign: Node3D, table: Node3D) -> void:
	sign.scale = Vector3.ONE * SIGN_SCALE
	var tip := (SIGN_TEETH * 0.5 + 1.0) * SIGN_MODULE * SIGN_SCALE
	var centre_y := -1.0 + tip
	sign.position = Vector3(0, centre_y - 0.25 * SIGN_SCALE, -CROWN_R + 0.5 * SIGN_SCALE)
	(sign.get_meta("drive") as Drive).source = table


## The clockwork turntable: a plated iron deck inside a brass ring gear,
## with the ring of upward teeth the nameplate's wheel runs in.
static func turntable(table: Node3D) -> void:
	F.part(table, F.cyl(), P.iron_plate(), Vector3(0, -1.3, 0), Vector3.ZERO, Vector3(7.1, 0.4, 7.1))
	F.part(table, MK.gear(64, 0.117, 0.42, 0.42), P.brass(), Vector3(0, -1.25, 0))
	F.part(table, MK.gear(96, 3.56 * 2.0 / 96.0, 0.44, 0.05), P.gunmetal(), Vector3(0, -1.25, 0))
	F.part(table, MK.gear(80, 3.08 * 2.0 / 80.0, 0.52, 0.1), P.bronze(), Vector3(0, -1.25, 0))
	# The ring of upward teeth the nameplate's big wheel runs in. One tooth
	# is at the back (-Z) when the table's angle is zero.
	var pitch := TAU * CROWN_R / CROWN_TEETH
	for i in CROWN_TEETH:
		var ca: float = -PI * 0.5 + TAU * i / CROWN_TEETH
		F.part(table, F.box(), P.bronze(), Vector3(cos(ca) * CROWN_R, -0.92, sin(ca) * CROWN_R), Vector3(0, -rad_to_deg(ca), 0), Vector3(0.38, 0.28, pitch * 0.4))
	for i in 16:
		var a: float = TAU * i / 16.0
		F.part(table, F.sphere(), P.brass(), Vector3(cos(a) * 2.95, -1.1, sin(a) * 2.95), Vector3.ZERO, Vector3(0.2, 0.12, 0.2))
	for i in 4:
		F.part(table, F.box(), P.gunmetal(), Vector3(0, -1.09, 0), Vector3(0, 45.0 * i, 0), Vector3(4.6, 0.03, 0.1))
