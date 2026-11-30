extends Node3D
## Explosions, sparks, lightning, shockwaves and steam trails.

const M = preload("res://scripts/mats.gd")
const F = preload("res://scripts/ship_factory.gd")

static var _shrink: Curve
static var _grow: Curve
static var _smoke_ramp: Gradient
static var _steam_ramp: Gradient


static func shrink_curve() -> Curve:
	if _shrink == null:
		_shrink = Curve.new()
		_shrink.add_point(Vector2(0.0, 1.0))
		_shrink.add_point(Vector2(1.0, 0.0))
	return _shrink


static func grow_curve() -> Curve:
	if _grow == null:
		_grow = Curve.new()
		_grow.add_point(Vector2(0.0, 0.35))
		_grow.add_point(Vector2(1.0, 1.0))
	return _grow


static func smoke_ramp() -> Gradient:
	if _smoke_ramp == null:
		_smoke_ramp = Gradient.new()
		_smoke_ramp.set_color(0, Color(0.25, 0.2, 0.17, 0.75))
		_smoke_ramp.set_color(1, Color(0.1, 0.1, 0.1, 0.0))
	return _smoke_ramp


static func steam_ramp() -> Gradient:
	if _steam_ramp == null:
		_steam_ramp = Gradient.new()
		_steam_ramp.set_color(0, Color(0.8, 0.97, 1.0, 0.5))
		_steam_ramp.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	return _steam_ramp


## Continuous exhaust trail, drifting down the screen behind a ship.
static func steam_trail(parent: Node3D, pos: Vector3, amount: int = 14, size: float = 0.3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = F.sphere()
	p.material_override = M.puff()
	p.amount = amount
	p.lifetime = 0.45
	p.direction = Vector3(0, 0, 1)
	p.spread = 10.0
	p.initial_velocity_min = 5.0
	p.initial_velocity_max = 9.0
	p.gravity = Vector3.ZERO
	p.scale_amount_min = size * 0.7
	p.scale_amount_max = size * 1.3
	p.scale_amount_curve = grow_curve()
	p.color_ramp = steam_ramp()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = pos
	parent.add_child(p)
	return p


func _burst_root(pos: Vector3, life: float) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	var tw := root.create_tween()
	tw.tween_interval(life)
	tw.tween_callback(root.queue_free)
	return root


func explosion(pos: Vector3, size: float = 1.0, color: Color = Color(1.0, 0.55, 0.15)) -> void:
	var root := _burst_root(pos, 1.8)

	var sparks := CPUParticles3D.new()
	sparks.mesh = F.box()
	sparks.material_override = M.glow("spark", Color(1.0, 0.6, 0.2), 5.0)
	sparks.amount = int(12.0 * size) + 8
	sparks.lifetime = 0.5 + 0.12 * size
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.direction = Vector3.UP
	sparks.spread = 180.0
	sparks.initial_velocity_min = 4.0 + 2.0 * size
	sparks.initial_velocity_max = 10.0 + 5.0 * size
	sparks.gravity = Vector3(0, -8, 0)
	sparks.damping_min = 2.0
	sparks.damping_max = 5.0
	sparks.scale_amount_min = 0.12
	sparks.scale_amount_max = 0.3 * sqrt(size)
	sparks.scale_amount_curve = shrink_curve()
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sparks)
	sparks.emitting = true

	var smoke := CPUParticles3D.new()
	smoke.mesh = F.sphere()
	smoke.material_override = M.puff()
	smoke.amount = int(5.0 * size) + 4
	smoke.lifetime = 1.1
	smoke.one_shot = true
	smoke.explosiveness = 0.9
	smoke.direction = Vector3.UP
	smoke.spread = 180.0
	smoke.initial_velocity_min = 0.8
	smoke.initial_velocity_max = 2.5 * size
	smoke.gravity = Vector3(0, 0, 4.0)
	smoke.scale_amount_min = 0.8 * size
	smoke.scale_amount_max = 1.6 * size
	smoke.scale_amount_curve = grow_curve()
	smoke.color_ramp = smoke_ramp()
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(smoke)
	smoke.emitting = true

	# Fireball flash.
	var ball := MeshInstance3D.new()
	ball.mesh = F.sphere()
	var bm := StandardMaterial3D.new()
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.albedo_color = Color(1.0, 0.85, 0.5, 0.9)
	bm.emission_enabled = true
	bm.emission = color
	bm.emission_energy_multiplier = 4.0
	ball.material_override = bm
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ball.scale = Vector3.ONE * 0.4 * size
	root.add_child(ball)
	var tw := ball.create_tween().set_parallel(true)
	tw.tween_property(ball, "scale", Vector3.ONE * 3.0 * size, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(bm, "albedo_color:a", 0.0, 0.3)
	tw.chain().tween_callback(ball.queue_free)

	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 3.0 * size
	light.omni_range = 7.0 * size
	light.position = Vector3(0, 1.5, 0)
	root.add_child(light)
	var lt := light.create_tween()
	lt.tween_property(light, "light_energy", 0.0, 0.4)
	lt.tween_callback(light.queue_free)


func spark(pos: Vector3, color: Color = Color(1.0, 0.8, 0.4)) -> void:
	var root := _burst_root(pos, 0.5)
	var p := CPUParticles3D.new()
	p.mesh = F.box()
	p.material_override = M.glow("spark_" + color.to_html(false), color, 5.0)
	p.amount = 5
	p.lifetime = 0.25
	p.one_shot = true
	p.explosiveness = 1.0
	p.direction = Vector3(0, 0, 1)
	p.spread = 70.0
	p.initial_velocity_min = 4.0
	p.initial_velocity_max = 10.0
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 0.08
	p.scale_amount_max = 0.18
	p.scale_amount_curve = shrink_curve()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)
	p.emitting = true


## A rocket that flies from `from` to `to` and bursts there in a ring of sparks.
func firework(from: Vector3, to: Vector3, color: Color) -> void:
	var fly := 0.55
	var root := _burst_root(from, fly + 1.6)
	var mat := M.glow("fw_" + color.to_html(false), color, 2.2)
	var head := F.part(root, F.sphere(), mat, Vector3.ZERO, Vector3.ZERO, Vector3(0.28, 0.28, 0.28))
	steam_trail(head, Vector3.ZERO, 14, 0.12)
	var tw := root.create_tween()
	tw.tween_property(root, "position", to, fly).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(_firework_burst.bind(root, head, mat))


func _firework_burst(root: Node3D, head: Node3D, mat: Material) -> void:
	head.queue_free()
	Sfx.play("explode", -16.0, 0.3, 0.12)
	for ring in 2:
		var p := CPUParticles3D.new()
		p.mesh = F.box()
		p.material_override = mat
		p.amount = 48 if ring == 0 else 24
		p.lifetime = 1.2
		p.one_shot = true
		p.explosiveness = 1.0
		p.direction = Vector3(0, 0, 1)
		p.spread = 180.0
		p.flatness = 0.75
		p.initial_velocity_min = 11.0 if ring == 0 else 3.0
		p.initial_velocity_max = 13.0 if ring == 0 else 7.0
		p.damping_min = 5.0
		p.damping_max = 7.0
		p.gravity = Vector3(0, 0, 2.5)
		p.scale_amount_min = 0.3
		p.scale_amount_max = 0.5
		p.scale_amount_curve = shrink_curve()
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(p)
		p.emitting = true


func lightning(a: Vector3, b: Vector3, color: Color = Color(0.6, 0.9, 1.0)) -> void:
	var root := _burst_root(Vector3.ZERO, 0.11)
	var mat := M.glow("bolt_" + color.to_html(false), color, 6.0)
	var dist := a.distance_to(b)
	var n: int = maxi(2, int(dist / 1.4))
	var prev := a
	for i in range(1, n + 1):
		var p := a.lerp(b, float(i) / n)
		if i < n:
			p += Vector3(randf_range(-0.5, 0.5), randf_range(-0.2, 0.2), randf_range(-0.5, 0.5))
		var d := p - prev
		var length := d.length()
		if length > 0.01:
			var mi := MeshInstance3D.new()
			mi.mesh = F.box()
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var up := Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.RIGHT
			mi.transform = Transform3D(Basis.looking_at(d / length, up) * Basis.from_scale(Vector3(0.12, 0.12, length)), (p + prev) * 0.5)
			root.add_child(mi)
		prev = p


func shockwave(pos: Vector3, color: Color = Color(0.4, 0.95, 1.0), max_scale: float = 60.0) -> void:
	var root := _burst_root(pos, 0.8)
	var ring := MeshInstance3D.new()
	ring.mesh = F.torus()
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color.r, color.g, color.b, 0.9)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 4.0
	ring.material_override = m
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.scale = Vector3(1, 1, 1)
	root.add_child(ring)
	var tw := ring.create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(max_scale, 2.0, max_scale), 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.7)
