extends RefCounted
## Realistic metal materials with textures generated at first use: brushing,
## tarnish, plate seams and rivets. All use triplanar mapping, so they work on
## any mesh without UVs.

const SIZE := 512

static var _c: Dictionary = {}
static var _tex: Dictionary = {}


static func _noise(freq: float, seed_value: int, w: int, h: int) -> Image:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.seed = seed_value
	n.fractal_octaves = 4
	var img := n.get_seamless_image(w, h)
	if w != SIZE or h != SIZE:
		img.resize(SIZE, SIZE, Image.INTERPOLATE_CUBIC)
	return img


## Builds the three maps for a metal surface. With `plates`, the surface is
## laid in staggered plates with grooves between them and rivets along the
## seams. Returns {"tint", "rough", "normal"}.
static func _maps(plates: bool, patina: bool = false) -> Dictionary:
	var key := ("plates" if plates else "plain") + ("_patina" if patina else "")
	if _tex.has(key):
		return _tex[key]
	var streak := _noise(0.05, 11, SIZE, 24)
	var blotch := _noise(0.012, 7, SIZE, SIZE)
	var grit := _noise(0.09, 3, SIZE, SIZE)
	var height := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var tint := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var rough := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var cols := 2
	var rows := 3
	var pw := float(SIZE) / cols
	var ph := float(SIZE) / rows
	var rivet_gap := pw / 8.0
	for y in SIZE:
		var row := int(y / ph)
		var fy := fmod(float(y), ph)
		var dy: float = minf(fy, ph - fy)
		for x in SIZE:
			var st: float = streak.get_pixel(x, y).r
			var bl: float = blotch.get_pixel(x, y).r
			var gr: float = grit.get_pixel(x, y).r
			var h := 0.62 + (st - 0.5) * (0.03 if plates else 0.008)
			var dirt := 0.0
			var tone := 1.0
			if plates:
				var sx := float(x) + (pw * 0.5 if row % 2 == 1 else 0.0)
				var fx := fmod(sx, pw)
				var dx: float = minf(fx, pw - fx)
				var d: float = minf(dx, dy)
				# Groove between plates.
				var groove := 1.0 - smoothstep(0.0, 3.0, d)
				h -= groove * 0.5
				dirt = 1.0 - smoothstep(0.0, 9.0, d)
				# Each plate has its own slight tone.
				var id := int(sx / pw) * 7 + row * 13
				tone = 0.9 + 0.14 * fposmod(sin(float(id) * 12.9898) * 43758.5453, 1.0)
				# Rivets along both seams, a little way in from the edge.
				var rx := fmod(fx + rivet_gap * 0.5, rivet_gap) - rivet_gap * 0.5
				var ry := fmod(fy + rivet_gap * 0.5, rivet_gap) - rivet_gap * 0.5
				var rd := 99.0
				if absf(dy - 11.0) < 6.0:
					rd = Vector2(rx, dy - 11.0).length()
				if absf(dx - 11.0) < 6.0:
					rd = minf(rd, Vector2(dx - 11.0, ry).length())
				if rd < 5.0:
					h += 0.38 * sqrt(1.0 - (rd / 5.0) * (rd / 5.0))
					dirt *= 0.3
			var tarnish := smoothstep(0.52, 0.78, bl + (gr - 0.5) * 0.3) * (1.0 if plates else 0.45)
			var t := tone * lerpf(1.0, 0.6, tarnish * 0.75) * lerpf(1.0, 0.42, dirt) * (0.97 + (st - 0.5) * (0.1 if plates else 0.03))
			var r := clampf(0.34 + (st - 0.5) * (0.28 if plates else 0.1) + tarnish * 0.3 + dirt * 0.35, 0.05, 1.0)
			height.set_pixel(x, y, Color(h, h, h))
			# Tarnish leans green-brown, which is what old brass and copper do.
			if patina:
				# Old copper: brown metal showing through a green crust.
				var crust := smoothstep(0.3, 0.7, bl + (gr - 0.5) * 0.9)
				var shade := tone * lerpf(1.0, 0.5, dirt) * (0.9 + (gr - 0.5) * 0.4)
				var c := Color(0.4, 0.25, 0.18).lerp(Color(0.3, 0.62, 0.52), crust) * shade
				tint.set_pixel(x, y, Color(c.r, c.g, c.b))
				r = clampf(0.45 + crust * 0.45 + dirt * 0.2, 0.05, 1.0)
				rough.set_pixel(x, y, Color(r, r, r))
				continue
			tint.set_pixel(x, y, Color(t, t * lerpf(1.0, 0.96, tarnish), t * lerpf(1.0, 0.78, tarnish)))
			rough.set_pixel(x, y, Color(r, r, r))
	height.bump_map_to_normal_map(5.0 if plates else 2.0)
	var out := {}
	for pair: Array in [["tint", tint], ["rough", rough], ["normal", height]]:
		var img: Image = pair[1]
		img.generate_mipmaps()
		out[pair[0]] = ImageTexture.create_from_image(img)
	_tex[key] = out
	return out


static func _metal(key: String, color: Color, plates: bool, scale: float, rough: float = 1.0) -> StandardMaterial3D:
	if _c.has(key):
		return _c[key]
	var maps := _maps(plates)
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.albedo_texture = maps["tint"]
	m.metallic = 1.0
	m.roughness = rough
	m.roughness_texture = maps["rough"]
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.normal_enabled = true
	m.normal_texture = maps["normal"]
	m.normal_scale = 1.0
	m.uv1_triplanar = true
	m.uv1_triplanar_sharpness = 4.0
	m.uv1_scale = Vector3(scale, scale, scale)
	_c[key] = m
	return m


## Hull and wing skin: brass laid in riveted plates.
static func brass_plate() -> StandardMaterial3D:
	return _metal("brass_plate", Color(0.82, 0.64, 0.33), true, 1.1)


## Machined brass for gears and fittings: brushed, no seams.
static func brass() -> StandardMaterial3D:
	return _metal("brass", Color(0.86, 0.69, 0.36), false, 2.4)


## Darker, redder brass, so meshing gears can be told apart.
static func bronze() -> StandardMaterial3D:
	return _metal("bronze", Color(0.62, 0.42, 0.24), false, 2.4)


static func copper_plate() -> StandardMaterial3D:
	return _metal("copper_plate", Color(0.76, 0.45, 0.33), true, 1.1)


static func copper() -> StandardMaterial3D:
	return _metal("copper", Color(0.8, 0.47, 0.34), false, 2.4)


static func steel() -> StandardMaterial3D:
	return _metal("steel", Color(0.78, 0.8, 0.82), false, 3.0, 0.7)


static func iron() -> StandardMaterial3D:
	return _metal("iron", Color(0.16, 0.16, 0.17), false, 2.0, 1.3)


## Enemy armour: blackened iron in riveted plates.
static func iron_plate() -> StandardMaterial3D:
	# Less than fully metallic, so it still shows its plates under the
	# game's plain sky instead of going black.
	var m := _metal("iron_plate", Color(0.43, 0.43, 0.49), true, 1.1, 1.15)
	m.metallic = 0.6
	return m


## Iron plate for boss hulls: the same metal in much larger plates.
static func hull_iron() -> StandardMaterial3D:
	var m := _metal("hull_iron", Color(0.4, 0.4, 0.46), true, 0.42, 1.15)
	m.metallic = 0.6
	return m


## Painted armour plate in a boss's accent colour.
static func paint(color: Color) -> StandardMaterial3D:
	var c := color.lightened(0.12)
	var m := _metal("paint_" + color.to_html(false), c, true, 0.42, 1.25)
	m.metallic = 0.25
	return m


## Dark gunmetal for enemy machinery.
static func gunmetal() -> StandardMaterial3D:
	var m := _metal("gunmetal", Color(0.5, 0.52, 0.56), false, 2.4, 0.9)
	m.metallic = 0.7
	return m


## Copper gone green: the enemies' second colour.
static func patina() -> StandardMaterial3D:
	if _c.has("patina"):
		return _c["patina"]
	var maps := _maps(true, true)
	var m := StandardMaterial3D.new()
	m.albedo_texture = maps["tint"]
	m.metallic = 0.3
	m.roughness = 1.0
	m.roughness_texture = maps["rough"]
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.normal_enabled = true
	m.normal_texture = maps["normal"]
	m.uv1_triplanar = true
	m.uv1_triplanar_sharpness = 4.0
	m.uv1_scale = Vector3(1.3, 1.3, 1.3)
	_c["patina"] = m
	return m


## Dark waxed cloth for wings stretched over ribs.
static func canvas() -> StandardMaterial3D:
	if _c.has("canvas"):
		return _c["canvas"]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.2, 0.24, 0.2)
	m.roughness = 0.92
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_c["canvas"] = m
	return m


## Furnace light: the enemies' glow.
static func furnace() -> StandardMaterial3D:
	return glow("furnace", Color(1.0, 0.38, 0.1), 4.0)


static func ember() -> StandardMaterial3D:
	return glow("ember", Color(1.0, 0.13, 0.08), 4.5)


static func glass() -> StandardMaterial3D:
	if _c.has("glass"):
		return _c["glass"]
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.55, 0.9, 1.0, 0.22)
	m.metallic = 0.3
	m.roughness = 0.04
	m.rim_enabled = true
	m.rim = 0.6
	m.cull_mode = BaseMaterial3D.CULL_BACK
	_c["glass"] = m
	return m


static func glow(key: String, color: Color, energy: float) -> StandardMaterial3D:
	if _c.has(key):
		return _c[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	_c[key] = m
	return m
