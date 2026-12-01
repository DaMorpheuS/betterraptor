extends RefCounted
## Scenery on the terrain: trees, rocks, ice, basalt, city blocks. Each kind
## is modelled once from simple parts, baked into a single mesh and then
## drawn in one batch per terrain chunk (a MultiMesh), so hundreds of trees
## cost about as much as one.

const F = preload("res://scripts/ship_factory.gd")
const K = preload("res://scripts/mesh_kit.gd")
const Fx = preload("res://scripts/fx.gd")

## Things too small to be worth a shadow.
const NO_SHADOW := ["bush", "scrub", "lamp", "drift", "log", "vent"]
const CITY_CELL := 6.6

static var _mats: Dictionary = {}
static var _meshes: Dictionary = {}
static var _detail: Texture2D
static var _lump := FastNoiseLite.new()
static var _dens := FastNoiseLite.new()


class Spin extends Node3D:
	var speed: float = 1.0

	func _process(delta: float) -> void:
		rotate_object_local(Vector3.UP, speed * delta)


# ------------------------------------------------------------ materials

static func _detail_tex() -> Texture2D:
	if _detail == null:
		var n := FastNoiseLite.new()
		n.seed = 99
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX
		n.frequency = 0.045
		n.fractal_octaves = 4
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.68, 0.68, 0.68))
		ramp.set_color(1, Color(1.0, 1.0, 1.0))
		var t := NoiseTexture2D.new()
		t.width = 256
		t.height = 256
		t.seamless = true
		t.generate_mipmaps = true
		t.noise = n
		t.color_ramp = ramp
		_detail = t
	return _detail


## [colour, roughness, metallic, lump, shade, glow]
const MATS := {
	"leaf": [Color(0.2, 0.42, 0.12), 0.9, 0.0, 0.28, true, 0.0],
	"needle": [Color(0.1, 0.27, 0.13), 0.9, 0.0, 0.1, true, 0.0],
	"palm": [Color(0.24, 0.46, 0.14), 0.8, 0.0, 0.0, false, 0.0],
	"bark": [Color(0.28, 0.2, 0.13), 0.95, 0.0, 0.0, false, 0.0],
	"wood": [Color(0.42, 0.3, 0.19), 0.9, 0.0, 0.0, false, 0.0],
	"rock": [Color(0.62, 0.6, 0.57), 0.92, 0.0, 0.3, true, 0.0],
	"strata_a": [Color(0.74, 0.44, 0.26), 0.92, 0.0, 0.22, false, 0.0],
	"strata_b": [Color(0.54, 0.27, 0.16), 0.92, 0.0, 0.22, false, 0.0],
	"scrub": [Color(0.5, 0.46, 0.24), 0.95, 0.0, 0.2, true, 0.0],
	"rust": [Color(0.42, 0.22, 0.12), 0.7, 0.45, 0.0, false, 0.0],
	"snow": [Color(0.95, 0.97, 1.0), 0.7, 0.0, 0.1, false, 0.0],
	"basalt": [Color(0.12, 0.11, 0.12), 0.55, 0.1, 0.0, false, 0.0],
	"basalt_top": [Color(0.22, 0.2, 0.2), 0.8, 0.0, 0.0, false, 0.0],
	"char": [Color(0.06, 0.05, 0.05), 0.95, 0.0, 0.0, false, 0.0],
	"brick": [Color(0.6, 0.3, 0.2), 0.9, 0.0, 0.0, false, 0.0],
	"brick_dark": [Color(0.42, 0.25, 0.2), 0.9, 0.0, 0.0, false, 0.0],
	"slate": [Color(0.36, 0.38, 0.46), 0.6, 0.1, 0.0, false, 0.0],
	"stone": [Color(0.5, 0.48, 0.44), 0.9, 0.0, 0.0, false, 0.0],
	"adobe": [Color(0.78, 0.6, 0.4), 0.95, 0.0, 0.0, false, 0.0],
	"white": [Color(0.9, 0.88, 0.82), 0.8, 0.0, 0.0, false, 0.0],
	"red": [Color(0.62, 0.13, 0.1), 0.7, 0.0, 0.0, false, 0.0],
	"tile": [Color(0.72, 0.33, 0.2), 0.8, 0.0, 0.0, false, 0.0],
	"thatch": [Color(0.5, 0.4, 0.2), 0.95, 0.0, 0.0, false, 0.0],
	"soot": [Color(0.07, 0.06, 0.06), 0.9, 0.2, 0.0, false, 0.0],
	"brass": [Color(0.82, 0.6, 0.24), 0.38, 0.85, 0.0, false, 0.0],
	"copper": [Color(0.75, 0.4, 0.24), 0.4, 0.85, 0.0, false, 0.0],
	"verdigris": [Color(0.33, 0.58, 0.5), 0.7, 0.3, 0.0, false, 0.0],
	"iron": [Color(0.2, 0.2, 0.23), 0.5, 0.7, 0.0, false, 0.0],
	"win": [Color(1.0, 0.74, 0.34), 0.5, 0.0, 0.0, false, 2.4],
	"lampglow": [Color(1.0, 0.82, 0.45), 0.5, 0.0, 0.0, false, 4.5],
	"ember": [Color(1.0, 0.4, 0.08), 0.5, 0.0, 0.0, false, 3.5],
	"aether": [Color(0.4, 0.95, 1.0), 0.5, 0.0, 0.0, false, 3.0],
	"fireball": [Color(1.0, 0.6, 0.12), 0.5, 0.0, 0.0, false, 5.0],
}


static func mat(key: String) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	if key == "ice":
		m.albedo_color = Color(0.62, 0.86, 0.98, 0.78)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.06
		m.metallic = 0.2
		m.emission_enabled = true
		m.emission = Color(0.25, 0.55, 0.8)
		m.emission_energy_multiplier = 0.35
		m.rim_enabled = true
		m.rim = 0.8
	elif key == "beam":
		m.albedo_color = Color(1.0, 0.9, 0.6, 0.16)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	else:
		var d: Array = MATS[key]
		m.albedo_color = d[0]
		m.roughness = d[1]
		m.metallic = d[2]
		m.vertex_color_use_as_albedo = true
		m.set_meta("lump", d[3])
		m.set_meta("shade", d[4])
		if d[5] > 0.0:
			m.emission_enabled = true
			m.emission = d[0]
			m.emission_energy_multiplier = d[5]
		else:
			m.albedo_texture = _detail_tex()
			m.uv1_triplanar = true
			m.uv1_scale = Vector3.ONE * 0.35
	_mats[key] = m
	return m


# -------------------------------------------------------------- baking

static func _gather(n: Node, xf: Transform3D, tools: Dictionary) -> void:
	for c in n.get_children():
		if not c is Node3D:
			continue
		var t: Transform3D = xf * (c as Node3D).transform
		if c is MeshInstance3D and c.mesh != null:
			var m: Material = c.material_override
			if not tools.has(m):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				tools[m] = st
			(tools[m] as SurfaceTool).append_from(c.mesh, 0, t)
		_gather(c, t, tools)


## Turns a model made of parts into one mesh with a surface per material.
## Materials marked "lump" get an uneven, natural surface; "shade" darkens
## the underside, which reads as depth from above.
static func bake(root: Node3D) -> ArrayMesh:
	var tools: Dictionary = {}
	_gather(root, Transform3D.IDENTITY, tools)
	var mesh := ArrayMesh.new()
	for m in tools:
		var arr: Array = (tools[m] as SurfaceTool).commit_to_arrays()
		arr[Mesh.ARRAY_TANGENT] = null
		_finish(arr, m)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(mesh.get_surface_count() - 1, m)
	root.free()
	return mesh


static func _finish(arr: Array, m: Material) -> void:
	var lump: float = m.get_meta("lump", 0.0)
	var shade: bool = m.get_meta("shade", false)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	if lump > 0.0:
		_lump.noise_type = FastNoiseLite.TYPE_SIMPLEX
		_lump.frequency = 0.5
		for i in v.size():
			v[i] += nrm[i] * _lump.get_noise_3dv(v[i]) * lump * 2.2
		# Smooth normals again, joined across the seams of each part.
		var acc: Dictionary = {}
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for t in range(0, idx.size(), 3):
			var a: Vector3 = v[idx[t]]
			var fn: Vector3 = (v[idx[t + 1]] - a).cross(v[idx[t + 2]] - a)
			if fn.dot(nrm[idx[t]] + nrm[idx[t + 1]] + nrm[idx[t + 2]]) < 0.0:
				fn = -fn
			for j in 3:
				var key := Vector3i(v[idx[t + j]] * 200.0)
				acc[key] = acc.get(key, Vector3.ZERO) + fn
		for i in v.size():
			var s: Vector3 = acc.get(Vector3i(v[i] * 200.0), Vector3.ZERO)
			if s.length_squared() > 0.0:
				nrm[i] = s.normalized()
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = nrm
	var cols := PackedColorArray()
	cols.resize(v.size())
	cols.fill(Color.WHITE)
	if shade:
		var lo: float = INF
		var hi: float = -INF
		for p in v:
			lo = minf(lo, p.y)
			hi = maxf(hi, p.y)
		for i in v.size():
			var k: float = pow(clampf((v[i].y - lo) / maxf(0.01, hi - lo), 0.0, 1.0), 0.8)
			var c: float = lerpf(0.42, 1.1, k) * lerpf(0.8, 1.0, clampf(nrm[i].y * 0.5 + 0.5, 0.0, 1.0))
			cols[i] = Color(c, c, c)
	arr[Mesh.ARRAY_COLOR] = cols


static func mesh(kind: String) -> ArrayMesh:
	if not _meshes.has(kind):
		var root := Node3D.new()
		_build(kind, root)
		_meshes[kind] = bake(root)
	return _meshes[kind]


# -------------------------------------------------------------- models

static func _box(p: Node3D, m: String, pos: Vector3, size: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
	F.part(p, F.box(), mat(m), pos, rot, size)


static func _cyl(p: Node3D, m: String, pos: Vector3, d: float, h: float, rot: Vector3 = Vector3.ZERO) -> void:
	F.part(p, F.cyl(), mat(m), pos, rot, Vector3(d, h, d))


static func _ball(p: Node3D, m: String, pos: Vector3, size: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
	F.part(p, F.sphere(), mat(m), pos, rot, size)


static func _roof(p: Node3D, m: String, pos: Vector3, size: Vector3, rot: Vector3 = Vector3.ZERO, lean: float = 0.5) -> void:
	var pm := PrismMesh.new()
	pm.left_to_right = lean
	F.part(p, pm, mat(m), pos, rot, size)


static func _hex(p: Node3D, m: String, pos: Vector3, d: float, h: float) -> void:
	var c := CylinderMesh.new()
	c.radial_segments = 6
	c.rings = 1
	c.top_radius = 0.5
	c.bottom_radius = 0.5
	c.height = 1.0
	F.part(p, c, mat(m), pos + Vector3(0, h * 0.5, 0), Vector3.ZERO, Vector3(d, h, d))
	F.part(p, c, mat(m + "_top"), pos + Vector3(0, h + 0.03, 0), Vector3.ZERO, Vector3(d * 0.96, 0.06, d * 0.96))


static func _tube(p: Node3D, m: String, pts: Array, r: float) -> void:
	F.part(p, K.tube(PackedVector3Array(pts), r, 7, 4), mat(m))


## A chimney stack with a glowing mouth and a brass band.
static func _stack(p: Node3D, pos: Vector3, d: float, h: float, m: String = "brick_dark") -> void:
	_cyl(p, m, pos + Vector3(0, h * 0.5, 0), d, h)
	_cyl(p, "brass", pos + Vector3(0, h * 0.86, 0), d * 1.18, h * 0.05)
	_cyl(p, "ember", pos + Vector3(0, h + 0.02, 0), d * 0.7, 0.05)


## Lit windows along the two long walls and the wall facing the camera.
static func _windows(p: Node3D, w: float, h: float, d: float, y: float) -> void:
	var n: int = maxi(1, int(d / 1.6))
	for i in n:
		var z: float = (float(i) + 0.5) / n * d - d * 0.5
		for s in [-1.0, 1.0]:
			_box(p, "win", Vector3(s * w * 0.5, y, z), Vector3(0.08, h, 0.55))
	var nx: int = maxi(1, int(w / 1.6))
	for i in nx:
		var x: float = (float(i) + 0.5) / nx * w - w * 0.5
		_box(p, "win", Vector3(x, y, d * 0.5), Vector3(0.55, h, 0.08))


static func _conifer(p: Node3D, snowy: bool) -> void:
	_cyl(p, "bark", Vector3(0, 0.7, 0), 0.4, 1.6)
	for i in 4:
		var k: float = i / 3.0
		var r: float = lerpf(3.4, 1.1, k)
		var y: float = 1.5 + i * 1.25
		F.part(p, F.cone(), mat("needle"), Vector3(0, y, 0), Vector3(0, i * 37.0, 0), Vector3(r, 2.0, r))
		if snowy:
			F.part(p, F.cone(), mat("snow"), Vector3(0, y + 0.22, 0), Vector3(0, i * 37.0, 0), Vector3(r * 0.8, 1.75, r * 0.8))


static func _rock(p: Node3D, m: String = "rock") -> void:
	_ball(p, m, Vector3(0, 0.35, 0), Vector3(2.2, 1.5, 1.8), Vector3(0, 20, 8))
	_ball(p, m, Vector3(0.8, 0.2, 0.5), Vector3(1.3, 0.9, 1.2), Vector3(10, 50, 0))


static func _build(kind: String, p: Node3D) -> void:
	match kind:
		"conifer":
			_conifer(p, false)
		"snowfir":
			_conifer(p, true)
		"broadleaf":
			_cyl(p, "bark", Vector3(0, 1.0, 0), 0.5, 2.2)
			_ball(p, "leaf", Vector3(0, 3.5, 0), Vector3(3.2, 2.7, 3.2))
			for i in 4:
				var a: float = i * TAU / 4.0 + 0.5
				_ball(p, "leaf", Vector3(cos(a) * 1.25, 2.9 + 0.25 * (i % 2), sin(a) * 1.25), Vector3(2.3, 1.9, 2.3))
		"bush":
			_ball(p, "leaf", Vector3(0, 0.45, 0), Vector3(1.5, 1.1, 1.4))
			_ball(p, "leaf", Vector3(0.6, 0.35, 0.3), Vector3(1.0, 0.8, 1.0))
		"log":
			_cyl(p, "bark", Vector3(0, 0.25, 0), 0.5, 3.2, Vector3(0, 0, 90))
			_cyl(p, "wood", Vector3(1.61, 0.25, 0), 0.44, 0.03, Vector3(0, 0, 90))
		"rock":
			_rock(p)
		"snowrock":
			_rock(p)
			_ball(p, "snow", Vector3(0, 0.75, 0), Vector3(1.9, 0.9, 1.5), Vector3(0, 20, 8))
		"drift":
			_ball(p, "snow", Vector3(0, 0.0, 0), Vector3(4.0, 0.9, 2.6))
		"mesa":
			var m := ["strata_b", "strata_a", "strata_b", "strata_a"]
			for i in 4:
				var s: float = 1.0 - i * 0.13
				_ball(p, m[i], Vector3(0.2 * i, 0.4 + i * 1.05, 0.1 * i), Vector3(7.0 * s, 1.5, 5.6 * s), Vector3(0, i * 25.0, 0))
		"butte":
			var m2 := ["strata_b", "strata_a", "strata_b", "strata_a", "strata_b"]
			for i in 5:
				var s2: float = 1.0 - i * 0.12
				_ball(p, m2[i], Vector3(0, 0.5 + i * 1.2, 0), Vector3(3.2 * s2, 1.7, 2.9 * s2), Vector3(0, i * 40.0, 0))
		"scrub":
			_ball(p, "scrub", Vector3(0, 0.25, 0), Vector3(1.1, 0.7, 1.0))
			_ball(p, "scrub", Vector3(0.5, 0.2, 0.35), Vector3(0.7, 0.5, 0.7))
		"pipe":
			# A length of old steam main, half sunk in the ground.
			_tube(p, "rust", [Vector3(-3.6, -0.5, 0), Vector3(-2.0, 0.45, 0), Vector3(0, 0.6, 0.2), Vector3(2.2, 0.4, 0), Vector3(3.6, -0.5, 0.3)], 0.42)
			for x in [-1.9, 0.1, 2.1]:
				F.part(p, F.torus(), mat("iron"), Vector3(x, 0.5, 0.1), Vector3(0, 0, 90), Vector3(1.15, 0.5, 1.15))
		"palm":
			_tube(p, "bark", [Vector3.ZERO, Vector3(0.3, 1.5, 0), Vector3(0.85, 3.0, 0), Vector3(1.6, 4.3, 0)], 0.17)
			for i in 8:
				var piv := Node3D.new()
				piv.position = Vector3(1.6, 4.3, 0)
				piv.rotation = Vector3(0, i * TAU / 8.0, 0)
				p.add_child(piv)
				_ball(piv, "palm", Vector3(0, -0.3 - 0.1 * (i % 2), 1.25), Vector3(0.6, 0.07, 2.5), Vector3(20 + 8 * (i % 2), 0, 0))
		"pier":
			_box(p, "wood", Vector3(0, 0, 3.5), Vector3(1.7, 0.16, 8.0))
			for i in 4:
				for s in [-1.0, 1.0]:
					_cyl(p, "bark", Vector3(s * 0.75, -1.3, 0.4 + i * 2.2), 0.24, 3.2)
			_box(p, "wood", Vector3(0, 0.3, 7.2), Vector3(0.9, 0.5, 0.9))
			_cyl(p, "lampglow", Vector3(0.7, 1.3, 7.3), 0.22, 0.25)
			_cyl(p, "iron", Vector3(0.7, 0.65, 7.3), 0.08, 1.2)
		"boat":
			F.part(p, K.loft([[-1.5, 0.1, 0.3, 0.2], [-0.6, 1.0, 0.55, 0.05], [0.7, 1.05, 0.55, 0.05], [1.5, 0.6, 0.45, 0.1]], 4, 12), mat("wood"))
			_box(p, "bark", Vector3(0, 0.22, 0), Vector3(0.75, 0.1, 2.3))
			_cyl(p, "bark", Vector3(0, 1.1, -0.2), 0.08, 2.0)
			_box(p, "white", Vector3(0, 1.3, 0.25), Vector3(0.05, 1.2, 0.8))
		"lighthouse":
			var bands := ["white", "red", "white", "red", "white"]
			for i in 5:
				_cyl(p, bands[i], Vector3(0, 0.75 + i * 1.5 - 1.5, 0), 2.6 - i * 0.28, 1.5)
			_cyl(p, "stone", Vector3(0, -2.0, 0), 3.4, 2.2)
			_cyl(p, "iron", Vector3(0, 6.05, 0), 2.0, 0.14)
			_cyl(p, "lampglow", Vector3(0, 6.6, 0), 1.0, 1.0)
			F.part(p, F.cone(), mat("copper"), Vector3(0, 7.5, 0), Vector3.ZERO, Vector3(1.6, 0.9, 1.6))
		"shards":
			var tilt := [Vector3(0, 0, 0), Vector3(22, 0, 12), Vector3(-18, 0, 20), Vector3(10, 0, -28), Vector3(-24, 0, -10), Vector3(30, 0, -5)]
			var at := [Vector3(0, 0, 0), Vector3(0.8, 0, 0.5), Vector3(-0.7, 0, 0.6), Vector3(0.5, 0, -0.8), Vector3(-0.6, 0, -0.6), Vector3(1.3, 0, -0.2)]
			var hgt := [4.6, 2.9, 2.4, 3.3, 1.9, 1.6]
			for i in 6:
				var c := CylinderMesh.new()
				c.radial_segments = 5
				c.rings = 1
				c.top_radius = 0.02
				c.bottom_radius = 0.5
				c.height = 1.0
				var hold := Node3D.new()
				hold.position = at[i]
				hold.rotation_degrees = tilt[i]
				p.add_child(hold)
				F.part(hold, c, mat("ice"), Vector3(0, hgt[i] * 0.5 - 0.3, 0), Vector3(0, i * 31.0, 0), Vector3(hgt[i] * 0.3, hgt[i], hgt[i] * 0.3))
		"basalt":
			var spots := [[0.0, 0.0, 4.2], [0.95, 0.1, 3.3], [-0.9, 0.35, 3.6], [0.4, 0.9, 2.4], [-0.5, -0.85, 2.8], [0.6, -0.8, 1.8],
				[1.6, 0.8, 1.3], [-1.5, -0.4, 1.5], [-1.1, 1.2, 1.0], [1.7, -0.5, 0.8]]
			for s in spots:
				_hex(p, "basalt", Vector3(s[0], -1.0, s[1]), 1.12, s[2] + 1.0)
		"deadtree":
			_tube(p, "char", [Vector3.ZERO, Vector3(0.1, 1.4, 0), Vector3(-0.1, 2.8, 0.1), Vector3(0.05, 4.0, 0)], 0.2)
			_tube(p, "char", [Vector3(0.05, 1.8, 0), Vector3(0.8, 2.5, 0.2), Vector3(1.5, 3.4, 0.3)], 0.1)
			_tube(p, "char", [Vector3(-0.05, 2.4, 0.05), Vector3(-0.7, 3.0, -0.4), Vector3(-1.2, 3.9, -0.6)], 0.09)
			_tube(p, "char", [Vector3(0, 3.0, 0.05), Vector3(0.2, 3.6, 0.7), Vector3(0.1, 4.4, 1.1)], 0.08)
		"vent":
			F.part(p, F.cone(), mat("basalt"), Vector3(0, 0.35, 0), Vector3.ZERO, Vector3(2.6, 1.3, 2.6))
			_cyl(p, "ember", Vector3(0, 0.72, 0), 0.8, 0.5)
		"lamp":
			_cyl(p, "iron", Vector3(0, 1.0, 0), 0.12, 2.6)
			_ball(p, "lampglow", Vector3(0, 2.4, 0), Vector3(0.42, 0.42, 0.42))
		"house":
			_box(p, "brick", Vector3(0, 0.5, 0), Vector3(4.2, 5.0, 5.4))
			_roof(p, "tile", Vector3(0, 3.9, 0), Vector3(4.7, 1.9, 5.9))
			_box(p, "brick_dark", Vector3(1.2, 4.2, -1.4), Vector3(0.7, 2.0, 0.7))
			_cyl(p, "ember", Vector3(1.2, 5.22, -1.4), 0.4, 0.04)
			_windows(p, 4.2, 0.6, 5.4, 1.8)
		"terrace":
			_box(p, "brick", Vector3(0, 1.0, 0), Vector3(4.6, 6.0, 11.5))
			_roof(p, "slate", Vector3(0, 5.0, 0), Vector3(5.1, 2.0, 12.0))
			for z in [-3.8, 0.0, 3.8]:
				_box(p, "brick_dark", Vector3(-1.3, 5.3, z), Vector3(0.7, 2.2, 0.7))
				_cyl(p, "ember", Vector3(-1.3, 6.42, z), 0.4, 0.04)
			_windows(p, 4.6, 0.6, 11.5, 1.3)
			_windows(p, 4.6, 0.6, 11.5, 2.9)
		"factory":
			_box(p, "brick_dark", Vector3(0, 0.75, 0), Vector3(10.0, 5.5, 7.5))
			for i in 3:
				_roof(p, "slate", Vector3(-3.33 + i * 3.33, 4.2, 0), Vector3(3.33, 1.4, 7.5), Vector3.ZERO, 0.0)
				_box(p, "win", Vector3(-4.97 + i * 3.33, 4.15, 0), Vector3(0.06, 0.9, 6.6))
			_stack(p, Vector3(3.6, 0, -2.4), 1.5, 9.5)
			_tube(p, "copper", [Vector3(-5.0, 1.0, 2.0), Vector3(-5.8, 1.0, 2.0), Vector3(-5.8, 3.4, 2.0), Vector3(-5.0, 3.4, 2.0)], 0.22)
			_windows(p, 10.0, 0.8, 7.5, 1.9)
		"gasometer":
			_cyl(p, "iron", Vector3(0, 0.6, 0), 6.0, 5.2)
			_ball(p, "copper", Vector3(0, 3.2, 0), Vector3(5.9, 2.4, 5.9))
			for y in [0.4, 1.7, 3.0]:
				F.part(p, F.torus(), mat("brass"), Vector3(0, y, 0), Vector3.ZERO, Vector3(7.1, 2.0, 7.1))
			for i in 6:
				var a2: float = i * TAU / 6.0
				_box(p, "iron", Vector3(cos(a2) * 3.15, 1.2, sin(a2) * 3.15), Vector3(0.22, 6.4, 0.22))
		"clocktower":
			_box(p, "stone", Vector3(0, 3.0, 0), Vector3(3.2, 10.0, 3.2))
			_box(p, "brick", Vector3(0, 8.6, 0), Vector3(3.7, 1.6, 3.7))
			for i in 4:
				var piv2 := Node3D.new()
				piv2.rotation = Vector3(0, i * PI * 0.5, 0)
				p.add_child(piv2)
				_cyl(piv2, "win", Vector3(0, 8.6, 1.87), 1.25, 0.06, Vector3(90, 0, 0))
				F.part(piv2, F.torus(), mat("brass"), Vector3(0, 8.6, 1.9), Vector3(90, 0, 0), Vector3(1.55, 1.0, 1.55))
				_box(piv2, "iron", Vector3(0, 8.8, 1.93), Vector3(0.08, 0.5, 0.04))
				_box(piv2, "iron", Vector3(0.18, 8.6, 1.93), Vector3(0.4, 0.07, 0.04))
			F.part(p, F.cone(), mat("verdigris"), Vector3(0, 10.9, 0), Vector3(0, 45, 0), Vector3(4.6, 3.0, 4.6))
			_ball(p, "brass", Vector3(0, 12.5, 0), Vector3(0.5, 0.5, 0.5))


# ----------------------------------------------------------- placement

class Lay:
	var terr
	var idx: int
	var plan: Array
	var rng := RandomNumberGenerator.new()
	var batches: Dictionary = {}
	var north0: float

	func h(x: float, zl: float) -> float:
		return terr._h01(x, north0 - zl)

	## Height above the water line as a fraction: 0 at the shore, 1 on the peaks.
	func k(x: float, zl: float) -> float:
		return (h(x, zl) - terr.water) / maxf(0.05, 0.95 - terr.water)

	func y(x: float, zl: float) -> float:
		return terr._height(h(x, zl))

	func land(x: float, zl: float, margin: float = 0.035) -> bool:
		return h(x, zl) > terr.water + margin

	## True where a ground target stands, or where a crawler or boat drives.
	func blocked(x: float, zl: float, r: float) -> bool:
		for g in plan:
			var gp: Vector3 = g["pos"]
			if g["kind"] in ["crawler", "gunboat"] and absf(gp.z - zl) < r * 0.6 + 2.2:
				return true
			if Vector2(gp.x - x, gp.z - zl).length() < r + 3.5:
				return true
		return false

	func put(kind: String, pos: Vector3, yaw: float, s, tint: Color = Color.WHITE) -> void:
		var sc: Vector3 = s if s is Vector3 else Vector3.ONE * float(s)
		var basis := Basis(Vector3.UP, yaw).scaled_local(sc)
		if not batches.has(kind):
			batches[kind] = []
		batches[kind].append([Transform3D(basis, pos), tint])

	func rx() -> float:
		return rng.randf_range(-terr.CHUNK_W * 0.46, terr.CHUNK_W * 0.46)

	func rz() -> float:
		return rng.randf_range(-terr.CHUNK_L + 0.5, -0.5)

	func grey(lo: float, hi: float) -> Color:
		var c: float = rng.randf_range(lo, hi)
		return Color(c, c, c)


static func scatter(terr, node: Node3D, idx: int, plan: Array) -> void:
	var l := Lay.new()
	l.terr = terr
	l.idx = idx
	l.plan = plan
	l.north0 = idx * terr.CHUNK_L
	l.rng.seed = hash([terr.seed_v, idx, 9])
	_dens.seed = terr.seed_v + 3
	_dens.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_dens.frequency = 0.03
	match terr.biome["id"]:
		"forest":
			_forest(l)
		"rust":
			_rust(l)
		"sea":
			_sea(l, node)
		"frost":
			_frost(l)
		"ash":
			_ash(l, node)
		"city":
			_city(l)
	for kind: String in l.batches:
		var list: Array = l.batches[kind]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh(kind)
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i][0])
			mm.set_instance_color(i, list[i][1])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		if kind in NO_SHADOW or kind == "shards":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)


static func _wood(l: Lay, x: float, zl: float) -> float:
	return _dens.get_noise_2d(x, l.north0 - zl)


static func _forest(l: Lay) -> void:
	for i in 1000:
		var x := l.rx()
		var zl := l.rz()
		if not l.land(x, zl) or l.blocked(x, zl, 1.5):
			continue
		var pos := Vector3(x, l.y(x, zl) - 0.15, zl)
		var yaw := l.rng.randf() * TAU
		var dense: float = _wood(l, x, zl)
		var roll := l.rng.randf()
		if dense > -0.12:
			var s := l.rng.randf_range(0.55, 0.95)
			if l.k(x, zl) > 0.55 or roll < 0.3:
				l.put("conifer", pos, yaw, Vector3(s, s * l.rng.randf_range(0.9, 1.25), s), l.grey(0.8, 1.1))
			else:
				l.put("broadleaf", pos, yaw, Vector3(s, s * l.rng.randf_range(0.85, 1.15), s),
					Color(l.rng.randf_range(0.75, 1.15), l.rng.randf_range(0.85, 1.1), l.rng.randf_range(0.6, 0.9)))
		elif roll < 0.1:
			l.put("bush", pos, yaw, l.rng.randf_range(0.7, 1.4), l.grey(0.8, 1.05))
		elif roll < 0.15:
			l.put("rock", pos, yaw, l.rng.randf_range(0.5, 1.2), Color(0.8, 0.82, 0.78))
		elif roll < 0.18:
			l.put("log", pos + Vector3(0, 0.15, 0), yaw, l.rng.randf_range(0.8, 1.3))


static func _rust(l: Lay) -> void:
	var rock_tint := Color(1.0, 0.62, 0.42)
	for i in 34:
		var x := l.rx()
		var zl := l.rz()
		var roll := l.rng.randf()
		var yaw := l.rng.randf() * TAU
		var pos := Vector3(x, l.y(x, zl) - 0.3, zl)
		if roll < 0.2:
			if not l.blocked(x, zl, 5.0):
				l.put("mesa", pos, yaw, l.rng.randf_range(0.8, 1.5), l.grey(0.9, 1.05))
		elif roll < 0.35:
			if not l.blocked(x, zl, 2.5):
				l.put("butte", pos, yaw, l.rng.randf_range(0.8, 1.4), l.grey(0.9, 1.05))
		elif roll < 0.43:
			if not l.blocked(x, zl, 3.5):
				l.put("pipe", pos + Vector3(0, 0.3, 0), yaw, l.rng.randf_range(0.9, 1.4))
		else:
			# Boulders come in small groups.
			for j in l.rng.randi_range(2, 5):
				var bx := x + l.rng.randf_range(-3.0, 3.0)
				var bz := clampf(zl + l.rng.randf_range(-3.0, 3.0), -l.terr.CHUNK_L + 0.5, -0.5)
				if not l.blocked(bx, bz, 1.2):
					l.put("rock", Vector3(bx, l.y(bx, bz) - 0.1, bz), l.rng.randf() * TAU, l.rng.randf_range(0.35, 1.05), rock_tint * l.rng.randf_range(0.8, 1.05))
	for i in 150:
		var x2 := l.rx()
		var z2 := l.rz()
		if _wood(l, x2, z2) > 0.05 and not l.blocked(x2, z2, 0.8):
			l.put("scrub", Vector3(x2, l.y(x2, z2), z2), l.rng.randf() * TAU, l.rng.randf_range(0.6, 1.5), l.grey(0.75, 1.1))


static func _sea(l: Lay, node: Node3D) -> void:
	for i in 420:
		var x := l.rx()
		var zl := l.rz()
		if not l.land(x, zl, 0.02) or l.blocked(x, zl, 1.5):
			continue
		var k: float = l.k(x, zl)
		var pos := Vector3(x, l.y(x, zl) - 0.1, zl)
		var yaw := l.rng.randf() * TAU
		var roll := l.rng.randf()
		if k < 0.2:
			if roll < 0.3:
				l.put("palm", pos, yaw, l.rng.randf_range(0.8, 1.35), l.grey(0.85, 1.1))
			elif roll < 0.36:
				l.put("rock", pos, yaw, l.rng.randf_range(0.4, 1.1), Color(0.85, 0.82, 0.74))
		elif _wood(l, x, zl) > -0.1:
			if roll < 0.55:
				l.put("broadleaf", pos, yaw, l.rng.randf_range(0.5, 0.85), Color(l.rng.randf_range(0.8, 1.1), l.rng.randf_range(0.9, 1.1), 0.75))
			elif roll < 0.75:
				l.put("palm", pos, yaw, l.rng.randf_range(0.9, 1.4), l.grey(0.85, 1.1))
			else:
				l.put("bush", pos, yaw, l.rng.randf_range(0.8, 1.5))
	# Piers run out from the beach into open water, each with a boat.
	var piers := 0
	for i in 60:
		if piers >= 2:
			break
		var x2 := l.rx() * 0.6
		var z2 := l.rng.randf_range(-l.terr.CHUNK_L + 9.0, -9.0)
		var hh: float = l.h(x2, z2)
		if hh < l.terr.water + 0.01 or hh > l.terr.water + 0.07 or l.blocked(x2, z2, 6.0):
			continue
		for d in 8:
			var a: float = d * TAU / 8.0
			var dir := Vector3(sin(a), 0, cos(a))
			if l.land(x2 + dir.x * 4.0, z2 + dir.z * 4.0, -0.02) or l.land(x2 + dir.x * 8.0, z2 + dir.z * 8.0, -0.04):
				continue
			var wy: float = l.terr._height(l.terr.water)
			l.put("pier", Vector3(x2, wy + 0.55, z2), a, 1.0)
			var side := Vector3(dir.z, 0, -dir.x)
			l.put("boat", Vector3(x2, wy - 0.05, z2) + dir * 5.5 + side * 1.9, a + 0.2, 1.0)
			piers += 1
			break
	for i in 14:
		var x3 := l.rx()
		var z3 := l.rz()
		var h3: float = l.h(x3, z3)
		if h3 < l.terr.water - 0.03 and h3 > l.terr.water - 0.16 and not l.blocked(x3, z3, 3.0):
			l.put("boat", Vector3(x3, l.terr._height(l.terr.water) - 0.05, z3), l.rng.randf() * TAU, l.rng.randf_range(0.8, 1.1))
	if l.rng.randf() < 0.45:
		for i in 30:
			var x4 := l.rx() * 0.5
			var z4 := l.rng.randf_range(-l.terr.CHUNK_L + 5.0, -5.0)
			var k4: float = l.k(x4, z4)
			if k4 > 0.05 and k4 < 0.3 and not l.blocked(x4, z4, 4.0):
				var at := Vector3(x4, l.y(x4, z4), z4)
				l.put("lighthouse", at, 0.0, 1.0)
				var spin := Spin.new()
				spin.position = at + Vector3(0, 6.6, 0)
				spin.speed = 0.9
				node.add_child(spin)
				for s in [-1.0, 1.0]:
					var beam := F.part(spin, F.cone(), mat("beam"), Vector3(0, 0, s * 4.5), Vector3(-90.0 * s, 0, 0), Vector3(2.6, 8.0, 2.6))
					beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				break


static func _frost(l: Lay) -> void:
	for i in 380:
		var x := l.rx()
		var zl := l.rz()
		if l.blocked(x, zl, 1.5):
			continue
		var yaw := l.rng.randf() * TAU
		var roll := l.rng.randf()
		if not l.land(x, zl):
			# Out on the ice: shards pushed up through it.
			if roll < 0.1 and l.h(x, zl) < l.terr.water - 0.02:
				l.put("shards", Vector3(x, l.terr._height(l.terr.water), zl), yaw, l.rng.randf_range(0.5, 1.0))
			continue
		var pos := Vector3(x, l.y(x, zl) - 0.15, zl)
		if _wood(l, x, zl) > 0.08:
			var s := l.rng.randf_range(0.75, 1.3)
			l.put("snowfir", pos, yaw, Vector3(s, s * l.rng.randf_range(0.9, 1.25), s), l.grey(0.9, 1.05))
		elif roll < 0.12:
			l.put("shards", pos, yaw, l.rng.randf_range(0.6, 1.5))
		elif roll < 0.2:
			l.put("snowrock", pos, yaw, l.rng.randf_range(0.6, 1.6), Color(0.7, 0.75, 0.85))
		elif roll < 0.3:
			l.put("drift", pos, yaw, l.rng.randf_range(0.6, 1.5))
		elif roll < 0.315:
			l.put("pipe", pos + Vector3(0, 0.3, 0), yaw, l.rng.randf_range(0.9, 1.3), Color(0.9, 1.3, 1.7))


static func _ash(l: Lay, node: Node3D) -> void:
	var smokers := 0
	for i in 170:
		var x := l.rx()
		var zl := l.rz()
		if not l.land(x, zl) or l.blocked(x, zl, 1.8):
			continue
		var k: float = l.k(x, zl)
		var pos := Vector3(x, l.y(x, zl) - 0.1, zl)
		var yaw := l.rng.randf() * TAU
		var roll := l.rng.randf()
		if roll < 0.3:
			var s := l.rng.randf_range(0.45, 0.95)
			l.put("basalt", pos, yaw, Vector3(s, s * l.rng.randf_range(0.6, 1.2), s))
		elif roll < 0.55:
			l.put("deadtree", pos, yaw, l.rng.randf_range(0.8, 1.4))
		elif roll < 0.8:
			l.put("rock", pos, yaw, l.rng.randf_range(0.5, 1.6), Color(0.28, 0.26, 0.27))
		elif k < 0.35:
			l.put("vent", pos, yaw, l.rng.randf_range(0.7, 1.3))
			if smokers < 3 and absf(x) < 26.0:
				smokers += 1
				var smoke := Fx.steam_trail(node, pos + Vector3(0, 1.0, 0), 8, 0.35)
				smoke.direction = Vector3(0, 1, 0)
				smoke.spread = 12.0
				smoke.initial_velocity_min = 1.5
				smoke.initial_velocity_max = 3.0
				smoke.lifetime = 2.2
				smoke.color_ramp = Fx.smoke_ramp()


static func _city(l: Lay) -> void:
	var cell: float = CITY_CELL
	var nx: int = int(l.terr.CHUNK_W * 0.46 / cell)
	var nz: int = int(l.terr.CHUNK_L / cell)
	var pitch: float = l.terr.CHUNK_L / nz
	for cz in nz:
		for cx in range(-nx, nx + 1):
			var x: float = cx * cell
			var zl: float = -(cz + 0.5) * pitch
			var roll := l.rng.randf()
			var turn: float = (PI * 0.5) if l.rng.randf() < 0.5 else 0.0
			# Lamps stand at the street corners.
			var lx: float = x + cell * 0.5
			var lz: float = zl + pitch * 0.5
			if l.land(lx, lz) and not l.blocked(lx, lz, 0.5) and (cx + cz) % 2 == 0:
				l.put("lamp", Vector3(lx, l.y(lx, lz), lz), 0.0, 0.8)
			var solid := true
			for o in [Vector2(0, 0), Vector2(-2.4, -2.4), Vector2(2.4, -2.4), Vector2(-2.4, 2.4), Vector2(2.4, 2.4)]:
				if not l.land(x + o.x, zl + o.y, 0.03):
					solid = false
			if not solid or roll < 0.14 or l.blocked(x, zl, 3.5):
				continue
			var pos := Vector3(x + l.rng.randf_range(-0.5, 0.5), l.y(x, zl), zl + l.rng.randf_range(-0.4, 0.4))
			var tint := Color(l.rng.randf_range(0.8, 1.15), l.rng.randf_range(0.8, 1.05), l.rng.randf_range(0.8, 1.05))
			if roll < 0.2:
				l.put("gasometer", pos, 0.0, l.rng.randf_range(0.6, 0.75))
			elif roll < 0.24:
				l.put("clocktower", pos, 0.0, 0.75)
			elif roll < 0.4:
				l.put("factory", pos, turn, Vector3(0.56, l.rng.randf_range(0.6, 0.85), 0.56), tint)
			elif roll < 0.6:
				l.put("terrace", pos, turn, Vector3(0.64, l.rng.randf_range(0.55, 0.85), 0.47), tint)
			else:
				# Two houses share a plot.
				for s in [-1.0, 1.0]:
					var off := Vector3(s * 1.5, 0, 0) if turn == 0.0 else Vector3(0, 0, s * 1.5)
					l.put("house", pos + off, turn, Vector3(0.6, l.rng.randf_range(0.5, 0.95), 0.47), tint)


## One of every kind, for the loading screen.
static func all_kinds() -> Array:
	return ["conifer", "snowfir", "broadleaf", "bush", "log", "rock", "snowrock", "drift", "mesa", "butte", "scrub", "pipe",
		"palm", "pier", "boat", "lighthouse", "shards", "basalt", "deadtree", "vent", "lamp", "house", "terrace", "factory",
		"gasometer", "clocktower"]
