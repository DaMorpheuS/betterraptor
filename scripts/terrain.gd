extends Node3D
## Endless scrolling low-poly landscape far below the action, built in chunks
## from seeded noise, with biome props, water and drifting clouds.

const F = preload("res://scripts/ship_factory.gd")
const M = preload("res://scripts/mats.gd")

const CHUNK_L := 48.0
const CHUNK_W := 114.0
const STEP := 3.0
const BASE_Y := -17.0
const NUM := 3

var biome: Dictionary
var amp: float = 6.0
var water: float = 0.0
var noise := FastNoiseLite.new()
var detail := FastNoiseLite.new()
var seed_v: int = 0
var scroll: float = 0.0
var speed: float = 6.0
var z_bottom: float = 34.0
var chunks: Array = []
var next_idx: int = 0
var ground_mat: StandardMaterial3D
var clouds: Array = []
## Set by the game before setup(); without it no ground targets are placed.
var game = null


func setup(b: Dictionary, s: int, zb: float) -> void:
	biome = b
	seed_v = s
	z_bottom = zb
	amp = float(b["amp"])
	water = float(b["water"])
	noise.seed = s
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = float(b["freq"])
	noise.fractal_octaves = 4
	detail.seed = s + 77
	detail.noise_type = FastNoiseLite.TYPE_SIMPLEX
	detail.frequency = 0.35

	ground_mat = StandardMaterial3D.new()
	ground_mat.vertex_color_use_as_albedo = true
	ground_mat.roughness = 0.95

	if water > 0.0:
		var plane := PlaneMesh.new()
		plane.size = Vector2(CHUNK_W + 40.0, 260.0)
		var wm := StandardMaterial3D.new()
		var wc: Color = b["water_color"]
		wm.albedo_color = wc
		wm.roughness = 0.12
		wm.metallic = 0.35
		var glow: float = float(b["water_glow"])
		if glow > 0.0:
			wm.emission_enabled = true
			wm.emission = wc
			wm.emission_energy_multiplier = glow
			wm.roughness = 0.6
		var w := MeshInstance3D.new()
		w.mesh = plane
		w.material_override = wm
		w.position = Vector3(0, _height(water), -40.0)
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(w)

	for i in NUM:
		_add_chunk()
	_make_clouds()


func _h01(x: float, n: float) -> float:
	return clampf(noise.get_noise_2d(x, n) * 0.8 + 0.5, 0.0, 1.0)


func _height(h: float) -> float:
	return BASE_Y + (maxf(h, water - 0.03) - 0.5) * 2.0 * amp


func _color(h: float, x: float, n: float) -> Color:
	var cols: Array = biome["colors"]
	var span: float = maxf(0.05, 0.95 - water)
	var k: float = clampf((h - water) / span, 0.0, 0.999) * (cols.size() - 1)
	var i: int = int(k)
	var c: Color = (cols[i] as Color).lerp(cols[i + 1], k - i)
	var j: float = 1.0 + detail.get_noise_2d(x, n) * 0.09
	return Color(c.r * j, c.g * j, c.b * j)


func _add_chunk() -> void:
	var idx := next_idx
	next_idx += 1
	var cols: int = int(CHUNK_W / STEP)
	var rows: int = int(CHUNK_L / STEP)
	var north0: float = idx * CHUNK_L

	# Height samples: row 0 is the chunk's top (far) edge.
	var hs: Array = []
	for r in rows + 1:
		var row := PackedFloat32Array()
		row.resize(cols + 1)
		var n: float = north0 + CHUNK_L - r * STEP
		for c in cols + 1:
			row[c] = _h01(-CHUNK_W * 0.5 + c * STEP, n)
		hs.append(row)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rows:
		var z0: float = -CHUNK_L + r * STEP
		var z1: float = z0 + STEP
		var n0: float = north0 + CHUNK_L - r * STEP
		var top: PackedFloat32Array = hs[r]
		var bot: PackedFloat32Array = hs[r + 1]
		for c in cols:
			var x0: float = -CHUNK_W * 0.5 + c * STEP
			var x1: float = x0 + STEP
			var a := Vector3(x0, _height(top[c]), z0)
			var b := Vector3(x1, _height(top[c + 1]), z0)
			var cc := Vector3(x0, _height(bot[c]), z1)
			var d := Vector3(x1, _height(bot[c + 1]), z1)
			st.set_color(_color((top[c] + top[c + 1] + bot[c]) / 3.0, x0, n0))
			st.add_vertex(a)
			st.add_vertex(b)
			st.add_vertex(cc)
			st.set_color(_color((top[c + 1] + bot[c + 1] + bot[c]) / 3.0, x1, n0 + 1.3))
			st.add_vertex(b)
			st.add_vertex(d)
			st.add_vertex(cc)
	st.generate_normals()

	var node := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = ground_mat
	node.add_child(mi)
	var plan := _plan_ground(idx)
	_add_props(node, idx, plan)
	add_child(node)
	chunks.append({"node": node, "idx": idx})
	_place(chunks[-1])
	for g in plan:
		var anchor := Node3D.new()
		anchor.position = g["pos"]
		node.add_child(anchor)
		game.spawn_ground(g["kind"], anchor, idx, g["rng"])


func _place(ch: Dictionary) -> void:
	var node: Node3D = ch["node"]
	node.position.z = z_bottom + scroll - float(ch["idx"]) * CHUNK_L


## Height fraction at a chunk-local spot.
func _h_local(idx: int, x: float, zl: float) -> float:
	return _h01(x, idx * CHUNK_L - zl)


func is_water(idx: int, x: float, zl: float) -> bool:
	return water > 0.0 and _h_local(idx, x, zl) < water + 0.02


func y_at(idx: int, x: float, zl: float) -> float:
	return _height(_h_local(idx, x, zl))


## Decides which ground targets a chunk gets and where. Seeded per chunk, so a
## run seed gives the same layout. Nothing is placed on the first chunk (it is
## already under the player) or once the waves are over.
func _plan_ground(idx: int) -> Array:
	var plan: Array = []
	if game == null or idx < 1 or game.state != "waves":
		return plan
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_v, idx, 31])
	var depth: int = game.depth
	var want: Array = []
	for i in rng.randi_range(1, 2):
		want.append("depot")
	for i in mini(2, rng.randi_range(0, 1) + (depth >> 1)):
		want.append("flak")
	if depth >= 1:
		for i in rng.randi_range(0, 1 + (1 if depth >= 3 else 0)):
			want.append("crawler")
	if water > 0.0:
		for i in rng.randi_range(1, 2):
			want.append("gunboat")
	for kind: String in want:
		var afloat: bool = kind == "gunboat"
		for attempt in 14:
			var x: float = rng.randf_range(-19.0, 19.0)
			var zl: float = rng.randf_range(-CHUNK_L + 4.0, -4.0)
			var h: float = _h_local(idx, x, zl)
			if afloat != (water > 0.0 and h < water - 0.05):
				continue
			# A boat needs open water to either side, not a puddle.
			if afloat and not (is_water(idx, x - 5.0, zl) and is_water(idx, x + 5.0, zl)):
				continue
			if not afloat and h < water + 0.06:
				continue
			var pos := Vector3(x, _height(h), zl)
			var clear := true
			for g in plan:
				if (g["pos"] as Vector3).distance_to(pos) < 7.5:
					clear = false
					break
			if clear:
				plan.append({"kind": kind, "pos": pos, "rng": rng})
				break
	return plan


func _add_props(node: Node3D, idx: int, plan: Array = []) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_v, idx, 9])
	var style: String = biome["props"]
	var count: int = 46 if style == "city" else 20
	var rock := M.metal("prop_rock_" + style, (biome["colors"][1] as Color).darkened(0.25), 0.0, 0.95)
	var brick := M.metal("prop_brick", Color(0.3, 0.18, 0.14), 0.0, 0.9)
	var slate := M.metal("prop_slate", Color(0.2, 0.2, 0.23), 0.1, 0.8)
	var ice := M.metal("prop_ice", Color(0.75, 0.9, 1.0), 0.3, 0.15)
	for i in count:
		var x: float = rng.randf_range(-CHUNK_W * 0.42, CHUNK_W * 0.42)
		var zl: float = rng.randf_range(-CHUNK_L + 2.0, -2.0)
		var h: float = _h01(x, idx * CHUNK_L - zl)
		if h < water + 0.04:
			continue
		var y: float = _height(h)
		var taken := false
		for g in plan:
			var gp: Vector3 = g["pos"]
			if Vector2(gp.x - x, gp.z - zl).length() < 5.0:
				taken = true
				break
		if taken:
			continue
		var roll: float = rng.randf()
		match style:
			"city":
				if roll < 0.75:
					var bh: float = rng.randf_range(1.5, 6.0)
					var bw: float = rng.randf_range(2.0, 4.5)
					F.part(node, F.box(), brick if rng.randf() < 0.6 else slate, Vector3(x, y + bh * 0.5, zl), Vector3.ZERO, Vector3(bw, bh, rng.randf_range(2.0, 4.5)))
					if rng.randf() < 0.4:
						F.part(node, F.box(), M.glow("window", Color(1.0, 0.75, 0.3), 2.0), Vector3(x, y + bh + 0.05, zl), Vector3.ZERO, Vector3(bw * 0.5, 0.1, 0.5))
				else:
					_chimney(node, Vector3(x, y, zl), rng.randf_range(4.0, 8.0))
			"rocks":
				if roll < 0.8:
					var s: float = rng.randf_range(1.2, 3.6)
					F.part(node, F.box(), rock, Vector3(x, y + s * 0.2, zl), Vector3(rng.randf_range(-20, 20), rng.randf_range(0, 90), rng.randf_range(-20, 20)), Vector3(s, s * 0.8, s * 1.2))
				elif roll < 0.92:
					_tank(node, Vector3(x, y, zl), rng.randf_range(1.2, 2.2))
				else:
					_chimney(node, Vector3(x, y, zl), rng.randf_range(3.0, 6.0))
			"docks":
				if roll < 0.5:
					_tank(node, Vector3(x, y, zl), rng.randf_range(1.0, 2.0))
				elif roll < 0.8:
					F.part(node, F.sphere(), M.metal("prop_tree", Color(0.16, 0.32, 0.14), 0.0, 0.9), Vector3(x, y + 0.9, zl), Vector3.ZERO, Vector3.ONE * rng.randf_range(1.6, 3.0))
				else:
					_chimney(node, Vector3(x, y, zl), rng.randf_range(3.0, 5.0))
			"spikes":
				if roll < 0.8:
					var sh: float = rng.randf_range(2.0, 6.5)
					F.part(node, F.cone(), ice, Vector3(x, y + sh * 0.45, zl), Vector3(rng.randf_range(-12, 12), 0, rng.randf_range(-12, 12)), Vector3(sh * 0.4, sh, sh * 0.4))
				else:
					_tank(node, Vector3(x, y, zl), rng.randf_range(1.2, 2.0))
			"spires":
				if roll < 0.75:
					var sh2: float = rng.randf_range(2.5, 7.5)
					F.part(node, F.cone(), slate, Vector3(x, y + sh2 * 0.45, zl), Vector3(rng.randf_range(-10, 10), 0, rng.randf_range(-10, 10)), Vector3(sh2 * 0.45, sh2, sh2 * 0.45))
				else:
					_chimney(node, Vector3(x, y, zl), rng.randf_range(3.0, 6.0))


func _tank(node: Node3D, pos: Vector3, r: float) -> void:
	F.part(node, F.cyl(), M.copper(), pos + Vector3(0, r * 0.5, 0), Vector3.ZERO, Vector3(r * 2.0, r, r * 2.0))
	F.part(node, F.sphere(), M.brass(), pos + Vector3(0, r, 0), Vector3.ZERO, Vector3(r * 2.0, r * 0.9, r * 2.0))
	F.part(node, F.torus(), M.iron(), pos + Vector3(0, r * 0.6, 0), Vector3.ZERO, Vector3(r * 2.1, r, r * 2.1))


func _chimney(node: Node3D, pos: Vector3, h: float) -> void:
	F.part(node, F.cyl(), M.metal("prop_brick", Color(0.3, 0.18, 0.14), 0.0, 0.9), pos + Vector3(0, h * 0.5, 0), Vector3.ZERO, Vector3(1.3, h, 1.3))
	F.part(node, F.cyl(), M.furnace(), pos + Vector3(0, h + 0.02, 0), Vector3.ZERO, Vector3(0.9, 0.06, 0.9))
	F.part(node, F.torus(), M.brass(), pos + Vector3(0, h * 0.9, 0), Vector3.ZERO, Vector3(1.5, 1.0, 1.5))


func _make_clouds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v + 5
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.98, 0.94, 0.07)
	for i in 7:
		var c := Node3D.new()
		c.position = Vector3(rng.randf_range(-34.0, 34.0), rng.randf_range(-11.0, -5.0), rng.randf_range(-60.0, 30.0))
		for k in 4:
			var puff := F.part(c, F.sphere(), mat, Vector3(rng.randf_range(-4.0, 4.0), rng.randf_range(-0.4, 0.4), rng.randf_range(-3.0, 3.0)), Vector3.ZERO,
				Vector3(rng.randf_range(6.0, 11.0), rng.randf_range(1.0, 1.8), rng.randf_range(5.0, 9.0)))
			puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(c)
		clouds.append({"node": c, "speed": rng.randf_range(8.0, 11.0)})


func tick(delta: float) -> void:
	scroll += speed * delta
	for ch in chunks:
		_place(ch)
	var first: Dictionary = chunks[0]
	var fn: Node3D = first["node"]
	if fn.position.z - CHUNK_L > z_bottom:
		fn.queue_free()
		chunks.remove_at(0)
		_add_chunk()
	for c in clouds:
		var n: Node3D = c["node"]
		n.position.z += float(c["speed"]) * delta
		if n.position.z > 40.0:
			n.position.z = -70.0
			n.position.x = randf_range(-34.0, 34.0)
