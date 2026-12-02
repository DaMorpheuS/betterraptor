extends Node3D
## Endless scrolling low-poly landscape far below the action, built in chunks
## from seeded noise, with biome props, water and drifting clouds.

const F = preload("res://scripts/ship_factory.gd")
const M = preload("res://scripts/mats.gd")
const Look = preload("res://scripts/ground_look.gd")
const Scenery = preload("res://scripts/scenery.gd")

const CHUNK_L := 48.0
const CHUNK_W := 114.0
const STEP := 1.5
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
var ground_mat: ShaderMaterial
var water_mat: ShaderMaterial
var clouds: Array = []
## Set by the game before setup(); without it no ground targets are placed.
var game = null
var _fire_cd: float = 1.0
## Chunk index -> spots (chunk-local) that scenery must leave free. The
## biome tour uses it for the buildings it puts down itself.
var keep_clear: Dictionary = {}


## A blob of lava thrown up out of a pool; it falls back and splashes.
## Only for show: it stays far below the play plane.
class Fireball extends Node3D:
	var vel: Vector3
	var floor_y: float
	var ball: MeshInstance3D

	func _process(delta: float) -> void:
		vel.y -= 13.0 * delta
		position += vel * delta
		if position.y < floor_y and vel.y < 0.0:
			if ball != null:
				ball.queue_free()
				ball = null
				for c in get_children():
					if c is CPUParticles3D:
						c.emitting = false
				var sp := CPUParticles3D.new()
				sp.one_shot = true
				sp.explosiveness = 1.0
				sp.amount = 14
				sp.lifetime = 0.7
				sp.direction = Vector3(0, 1, 0)
				sp.spread = 60.0
				sp.initial_velocity_min = 2.0
				sp.initial_velocity_max = 5.0
				sp.gravity = Vector3(0, -12, 0)
				sp.mesh = Scenery.F.sphere()
				sp.scale_amount_min = 0.15
				sp.scale_amount_max = 0.4
				sp.material_override = Scenery.mat("ember")
				sp.emitting = true
				add_child(sp)
				vel = Vector3.ZERO
				get_tree().create_timer(1.4).timeout.connect(queue_free)
			set_process(ball != null)


func _fireballs(delta: float) -> void:
	if biome.get("id", "") != "ash":
		return
	_fire_cd -= delta
	if _fire_cd > 0.0:
		return
	_fire_cd = randf_range(0.35, 1.1)
	for attempt in 8:
		var ch: Dictionary = chunks[randi() % chunks.size()]
		var x: float = randf_range(-30.0, 30.0)
		var zl: float = randf_range(-CHUNK_L, 0.0)
		var idx: int = ch["idx"]
		if _h_local(idx, x, zl) > water - 0.03:
			continue
		var fb := Fireball.new()
		fb.floor_y = _height(water)
		fb.position = Vector3(x, fb.floor_y, zl)
		fb.vel = Vector3(randf_range(-2.0, 2.0), randf_range(9.0, 15.0), randf_range(-2.0, 2.0))
		var s: float = randf_range(0.45, 0.95)
		fb.ball = Scenery.F.part(fb, Scenery.F.sphere(), Scenery.mat("fireball"), Vector3.ZERO, Vector3.ZERO, Vector3.ONE * s)
		fb.ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var trail := Scenery.Fx.steam_trail(fb, Vector3.ZERO, 12, s * 0.5)
		trail.lifetime = 0.5
		trail.initial_velocity_min = 0.1
		trail.initial_velocity_max = 0.4
		trail.scale_amount_curve = Scenery.Fx.shrink_curve()
		trail.color_ramp = null
		trail.material_override = Scenery.mat("ember")
		(ch["node"] as Node3D).add_child(fb)
		return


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

	ground_mat = Look.ground(b["id"], water)

	if water > 0.0:
		var plane := PlaneMesh.new()
		plane.size = Vector2(CHUNK_W + 40.0, 260.0)
		water_mat = Look.water(b["id"])
		water_mat.set_shader_parameter("north0", z_bottom)
		var w := MeshInstance3D.new()
		w.mesh = plane
		w.material_override = water_mat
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


## The real ground, which carries on down under the water.
func _ground_y(h: float) -> float:
	return BASE_Y + (h - 0.5) * 2.0 * amp


func _add_chunk() -> void:
	var idx := next_idx
	next_idx += 1
	var cols: int = int(CHUNK_W / STEP)
	var rows: int = int(CHUNK_L / STEP)
	var north0: float = idx * CHUNK_L

	# Heights with one extra sample all round, so the normals at the chunk
	# edge match the next chunk's and no seam shows. Row 0 is the far edge.
	var w: int = cols + 3
	var ys := PackedFloat32Array()
	var hs := PackedFloat32Array()
	for r in range(-1, rows + 2):
		var n: float = north0 + CHUNK_L - r * STEP
		for c in range(-1, cols + 2):
			var h: float = _h01(-CHUNK_W * 0.5 + c * STEP, n)
			hs.append(h)
			ys.append(_ground_y(h))

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var indices := PackedInt32Array()
	for r in rows + 1:
		for c in cols + 1:
			var i: int = (r + 1) * w + c + 1
			var x: float = -CHUNK_W * 0.5 + c * STEP
			verts.append(Vector3(x, ys[i], -CHUNK_L + r * STEP))
			normals.append(Vector3(-(ys[i + 1] - ys[i - 1]) / (2.0 * STEP), 1.0, -(ys[i + w] - ys[i - w]) / (2.0 * STEP)).normalized())
			uvs.append(Vector2(x, north0 + CHUNK_L - r * STEP))
			uv2s.append(Vector2(hs[i], 0.0))
	for r in rows:
		for c in cols:
			var a: int = r * (cols + 1) + c
			var cc: int = a + cols + 1
			indices.append_array([a, a + 1, cc, a + 1, cc + 1, cc])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var node := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = ground_mat
	node.add_child(mi)
	var plan := _plan_ground(idx)
	var clear: Array = plan.duplicate()
	for spot: Vector3 in keep_clear.get(idx, []):
		clear.append({"kind": "depot", "pos": spot})
	Scenery.scatter(self, node, idx, clear)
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
			if kind == "depot" or kind == "flak":
				# Buildings stand on the highest ground under them; their
				# plinth reaches down to the lowest.
				for o in [Vector2(-2, -2), Vector2(2, -2), Vector2(-2, 2), Vector2(2, 2)]:
					pos.y = maxf(pos.y, y_at(idx, x + o.x, zl + o.y))
			var clear := true
			for g in plan:
				if (g["pos"] as Vector3).distance_to(pos) < 7.5:
					clear = false
					break
			if clear:
				plan.append({"kind": kind, "pos": pos, "rng": rng})
				break
	return plan


func _make_clouds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v + 5
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.98, 0.94, 0.07)
	M.keep("clouds", mat)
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
	if water_mat != null:
		water_mat.set_shader_parameter("north0", z_bottom + scroll)
	for ch in chunks:
		_place(ch)
	var first: Dictionary = chunks[0]
	var fn: Node3D = first["node"]
	if fn.position.z - CHUNK_L > z_bottom:
		fn.queue_free()
		chunks.remove_at(0)
		_add_chunk()
	_fireballs(delta)
	for c in clouds:
		var n: Node3D = c["node"]
		n.position.z += float(c["speed"]) * delta
		if n.position.z > 40.0:
			n.position.z = -70.0
			n.position.x = randf_range(-34.0, 34.0)
