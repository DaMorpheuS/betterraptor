extends RefCounted
## Shared material cache.

static var _c: Dictionary = {}
static var _kept: Dictionary = {}


## Keeps the first material made at a given place alive for the whole
## session. A material that belongs to one object (because that object
## changes it) takes its compiled shader with it when it is freed, and the
## next object like it then compiles again in the middle of play. Holding
## on to one of them keeps the shader.
static func keep(key: String, m: Material) -> void:
	if not _kept.has(key):
		_kept[key] = m


static func metal(key: String, color: Color, metallic: float = 0.75, rough: float = 0.38) -> StandardMaterial3D:
	if _c.has(key):
		return _c[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = rough
	_c[key] = m
	return m


## See-through glowing flash for fireballs and shockwave rings, one per
## colour. Fade it with the mesh instance's `transparency`, never by
## changing the material: a new material per effect makes the renderer
## compile shaders in the middle of play.
static func flash_glow(color: Color) -> StandardMaterial3D:
	var key := "flash_glow_" + color.to_html(false)
	if _c.has(key):
		return _c[key]
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.85, 0.5, 0.9)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 4.0
	_c[key] = m
	return m


static func glow(key: String, color: Color, energy: float = 3.0) -> StandardMaterial3D:
	if _c.has(key):
		return _c[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.roughness = 0.5
	_c[key] = m
	return m


static func brass() -> StandardMaterial3D:
	return metal("brass", Color(0.86, 0.63, 0.24), 0.8, 0.3)


static func copper() -> StandardMaterial3D:
	return metal("copper", Color(0.78, 0.4, 0.22), 0.8, 0.32)


static func iron() -> StandardMaterial3D:
	return metal("iron", Color(0.2, 0.19, 0.2), 0.7, 0.5)


static func steel() -> StandardMaterial3D:
	return metal("steel", Color(0.45, 0.46, 0.5), 0.8, 0.35)


static func verdigris() -> StandardMaterial3D:
	return metal("verdigris", Color(0.22, 0.48, 0.4), 0.55, 0.5)


static func canvas() -> StandardMaterial3D:
	return metal("canvas", Color(0.45, 0.2, 0.15), 0.0, 0.85)


static func aether() -> StandardMaterial3D:
	return glow("aether", Color(0.35, 0.9, 1.0), 3.5)


static func furnace() -> StandardMaterial3D:
	return glow("furnace", Color(1.0, 0.45, 0.1), 3.5)


static func ember() -> StandardMaterial3D:
	return glow("ember", Color(1.0, 0.15, 0.1), 3.5)


static func glass() -> StandardMaterial3D:
	if _c.has("glass"):
		return _c["glass"]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.25, 0.7, 0.85)
	m.metallic = 0.6
	m.roughness = 0.08
	m.emission_enabled = true
	m.emission = Color(0.2, 0.7, 0.9)
	m.emission_energy_multiplier = 0.9
	_c["glass"] = m
	return m


## White overlay used for the hit flash.
static func flash() -> StandardMaterial3D:
	if _c.has("flash"):
		return _c["flash"]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1, 1, 1, 0.75)
	_c["flash"] = m
	return m


## Soft translucent puff (smoke, steam, clouds). Uses particle colour as albedo.
static func puff() -> StandardMaterial3D:
	if _c.has("puff"):
		return _c["puff"]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(1, 1, 1, 1)
	_c["puff"] = m
	return m
