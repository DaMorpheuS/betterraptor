extends RefCounted
## How each biome's ground and water look: one ground shader and one water
## shader for all biomes, steered by the numbers in LOOK. Using one shader
## for every biome means the loading screen compiles it once.

const GROUND := """
shader_type spatial;

uniform sampler2D blotch : repeat_enable, filter_linear_mipmap;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D cell : repeat_enable, filter_linear_mipmap;
uniform vec3 c_shore : source_color;
uniform vec3 c_low : source_color;
uniform vec3 c_mid : source_color;
uniform vec3 c_high : source_color;
uniform vec3 c_cliff : source_color;
uniform vec3 c_bed : source_color;
uniform float water_level = 0.0;
uniform float shore_w = 0.08;
uniform float cliff_at = 0.05;
uniform float cliff_w = 0.05;
uniform float grain_amt = 0.3;
uniform float grain_scale = 0.45;
uniform float bump = 0.6;
uniform float rough = 0.95;
uniform float rough_shore = 0.6;
uniform float ripple = 0.0;
uniform float crack = 0.0;
uniform float crack_scale = 0.12;
uniform float crack_w = 0.12;
uniform float crack_top = 9.0;
uniform vec3 crack_col : source_color;
uniform vec3 heat : source_color;
uniform float heat_amt = 0.0;
uniform float heat_w = 0.3;

varying vec3 wn;

void vertex() {
	wn = NORMAL;
}

void fragment() {
	vec2 uv = UV;
	float h = UV2.x;
	float k = (h - water_level) / max(0.05, 0.95 - water_level);
	float b = texture(blotch, uv * 0.021).r;
	float b2 = texture(blotch, uv * 0.083 + vec2(0.37, 0.11)).r;
	float e = 0.004;
	float g = texture(grain, uv * grain_scale).r;
	float gx = texture(grain, uv * grain_scale + vec2(e, 0.0)).r - g;
	float gy = texture(grain, uv * grain_scale + vec2(0.0, e)).r - g;
	vec3 n = normalize(wn);
	float slope = 1.0 - n.y;

	float kk = k + (b - 0.5) * 0.4 + (g - 0.5) * 0.08;
	vec3 col = mix(c_low, c_mid, smoothstep(0.1, 0.5, kk));
	col = mix(col, c_high, smoothstep(0.55, 0.9, kk));
	float shore = 1.0 - smoothstep(0.0, shore_w, k + (b2 - 0.5) * shore_w * 0.9);
	col = mix(col, c_shore, shore);
	float cl = smoothstep(cliff_at, cliff_at + cliff_w, slope + (g - 0.5) * 0.04 + (b2 - 0.5) * 0.03);
	col = mix(col, c_cliff, cl);
	col = mix(col, c_bed, smoothstep(0.0, -0.12, k));
	col *= 0.78 + 0.44 * b2;
	col *= 1.0 + (g - 0.5) * grain_amt;

	// Wind ripples in sand: only on the open, flatter ground.
	float rp = sin(uv.x * 0.9 + uv.y * 2.3 + b * 22.0 + b2 * 5.0);
	float rmask = ripple * (1.0 - cl) * (1.0 - shore);
	col *= 1.0 + rp * 0.07 * rmask;

	// Cracks or joints: dried mud, split crust, cobbles.
	float c = texture(cell, uv * crack_scale).r;
	float line = (1.0 - smoothstep(0.0, crack_w, c)) * crack * (1.0 - smoothstep(crack_top, crack_top + 0.2, kk));
	col = mix(col, crack_col, line * 0.85);

	float near = 1.0 - smoothstep(0.0, heat_w, k + (b2 - 0.5) * 0.1);
	EMISSION = heat * heat_amt * near * (line * 2.5 + 0.12 * near);

	vec3 nd = normalize(n + vec3(-gx, 0.0, gy) * bump * 22.0 + vec3(-0.25, 0.0, 0.6) * rp * 0.25 * rmask);
	NORMAL = normalize((VIEW_MATRIX * vec4(nd, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = mix(rough, rough_shore, shore);
	SPECULAR = 0.3;
}
"""

const WATER := """
shader_type spatial;
render_mode depth_draw_never, cull_back;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D blotch : repeat_enable, filter_linear_mipmap;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D cell : repeat_enable, filter_linear_mipmap;
uniform float north0 = 0.0;
uniform vec3 deep : source_color;
uniform vec3 shallow : source_color;
uniform vec3 foam_col : source_color;
uniform float foam_w = 0.5;
uniform float clarity = 3.0;
uniform float min_alpha = 0.35;
uniform float wave = 0.5;
uniform float wave_scale = 0.12;
uniform float speed = 0.5;
uniform float rough = 0.1;
uniform float metal = 0.3;
uniform float crack = 0.0;
uniform float snow = 0.0;
uniform float lava = 0.0;
uniform vec3 lava_hot : source_color;
uniform vec3 lava_cool : source_color;
uniform float glow = 0.0;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = vec2(wp.x, north0 - wp.z);
	float t = TIME * speed;
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 up = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float thick = max(0.0, -up.z / up.w + VERTEX.z);

	float b = texture(blotch, uv * 0.03).r;
	vec2 u1 = uv * wave_scale + vec2(t * 0.05, t * 0.031);
	vec2 u2 = uv * wave_scale * 2.3 + vec2(-t * 0.043, t * 0.058);
	float e = 0.004;
	float g1 = texture(grain, u1).r;
	float g2 = texture(grain, u2).r;
	float gx = texture(grain, u1 + vec2(e, 0.0)).r - g1 + texture(grain, u2 + vec2(e, 0.0)).r - g2;
	float gy = texture(grain, u1 + vec2(0.0, e)).r - g1 + texture(grain, u2 + vec2(0.0, e)).r - g2;
	vec3 nd = normalize(vec3(-gx * wave * 14.0, 1.0, gy * wave * 14.0));

	float depth_k = smoothstep(0.0, clarity * 1.6, thick);
	vec3 col = mix(shallow, deep, depth_k);
	col *= 0.85 + 0.3 * b;
	float alpha = mix(min_alpha, 1.0, smoothstep(0.0, clarity, thick));
	float rgh = max(rough, 0.16);
	vec3 emi = vec3(0.0);

	// Foam, or the bright edge of lava, where the surface meets the land.
	float fo = 1.0 - smoothstep(0.0, foam_w, thick + (g1 + g2 - 1.0) * foam_w * 1.2);
	fo *= step(0.001, foam_w);

	// Ice: white veins at two sizes and drifts of snow lying on it.
	float c1 = texture(cell, uv * 0.045).r;
	float c2 = texture(cell, uv * 0.13 + vec2(0.3, 0.7)).r;
	float vein = max(1.0 - smoothstep(0.0, 0.05, c1), (1.0 - smoothstep(0.0, 0.07, c2)) * 0.55) * crack;
	float inner = (1.0 - smoothstep(0.0, 0.35, c1)) * 0.25 * crack;
	col = mix(col, vec3(0.9, 0.97, 1.0), clamp(vein + inner, 0.0, 1.0));
	float drift = smoothstep(0.52, 0.7, b + (g1 - 0.5) * 0.25) * snow;
	col = mix(col, vec3(0.95, 0.97, 1.0), drift);
	rgh = mix(rgh, 0.9, drift);
	alpha = max(alpha, max(drift, vein));

	// Lava: slow plates of dark crust drifting on the glowing melt.
	vec2 lf = vec2(TIME * 0.012, TIME * 0.02) * lava;
	float lh = texture(blotch, uv * 0.045 + lf).r * 0.55 + texture(cell, uv * 0.07 - lf * 0.7).r * 0.75 + (g1 - 0.5) * 0.15;
	float crust = smoothstep(0.3, 0.5, lh);
	vec3 melt = mix(lava_hot, lava_cool, smoothstep(0.0, 0.3, lh));
	vec3 lcol = mix(melt, vec3(0.05, 0.035, 0.03), crust);
	float pulse = 0.85 + 0.15 * sin(TIME * 1.3 + b * 20.0);
	vec3 lemi = melt * (1.0 - crust) * glow * pulse + lava_hot * fo * glow * 1.4;
	col = mix(col, lcol, lava);
	emi = lemi * lava;
	rgh = mix(rgh, mix(0.35, 0.95, crust), lava);
	alpha = max(alpha, lava);

	col = mix(col, foam_col, fo * (1.0 - lava));
	alpha = max(alpha, fo);
	rgh = mix(rgh, 0.8, fo * (1.0 - lava));

	NORMAL = normalize((VIEW_MATRIX * vec4(nd, 0.0)).xyz);
	ALBEDO = col;
	EMISSION = emi;
	ROUGHNESS = rgh;
	METALLIC = metal * (1.0 - lava);
	SPECULAR = 0.5;
	ALPHA = alpha;
}
"""

const LOOK := {
	"forest": {
		"g": {"c_shore": Color(0.3, 0.25, 0.17), "c_low": Color(0.24, 0.38, 0.1), "c_mid": Color(0.13, 0.28, 0.07),
			"c_high": Color(0.24, 0.3, 0.13), "c_cliff": Color(0.3, 0.28, 0.24), "c_bed": Color(0.12, 0.13, 0.09),
			"shore_w": 0.07, "cliff_at": 0.13, "cliff_w": 0.1, "grain_amt": 0.45, "bump": 0.7, "rough": 0.95},
		"w": {"deep": Color(0.02, 0.07, 0.1), "shallow": Color(0.1, 0.26, 0.26), "foam_col": Color(0.6, 0.7, 0.62),
			"foam_w": 0.12, "clarity": 2.2, "min_alpha": 0.45, "wave": 0.35, "speed": 0.5, "rough": 0.08, "metal": 0.4},
	},
	"rust": {
		"g": {"c_shore": Color(0.5, 0.3, 0.19), "c_low": Color(0.56, 0.36, 0.22), "c_mid": Color(0.8, 0.58, 0.36),
			"c_high": Color(0.72, 0.44, 0.26), "c_cliff": Color(0.5, 0.26, 0.16), "c_bed": Color(0.4, 0.25, 0.15),
			"shore_w": 0.0, "cliff_at": 0.13, "cliff_w": 0.1, "grain_amt": 0.25, "bump": 0.4, "rough": 0.92,
			"ripple": 1.0, "crack": 0.8, "crack_scale": 0.16, "crack_w": 0.07, "crack_top": 0.12, "crack_col": Color(0.3, 0.17, 0.1)},
		"w": {},
	},
	"sea": {
		"g": {"c_shore": Color(0.86, 0.78, 0.56), "c_low": Color(0.42, 0.5, 0.2), "c_mid": Color(0.2, 0.36, 0.13),
			"c_high": Color(0.46, 0.47, 0.4), "c_cliff": Color(0.42, 0.4, 0.35), "c_bed": Color(0.5, 0.52, 0.4),
			"shore_w": 0.16, "cliff_at": 0.13, "cliff_w": 0.1, "grain_amt": 0.35, "bump": 0.5, "rough": 0.93, "rough_shore": 0.75},
		"w": {"deep": Color(0.01, 0.13, 0.27), "shallow": Color(0.1, 0.55, 0.55), "foam_col": Color(0.95, 0.98, 1.0),
			"foam_w": 0.3, "clarity": 3.2, "min_alpha": 0.3, "wave": 0.6, "speed": 0.9, "rough": 0.06, "metal": 0.35},
	},
	"frost": {
		"g": {"c_shore": Color(0.62, 0.75, 0.86), "c_low": Color(0.84, 0.89, 0.95), "c_mid": Color(0.93, 0.95, 0.98),
			"c_high": Color(0.98, 0.98, 1.0), "c_cliff": Color(0.36, 0.42, 0.52), "c_bed": Color(0.4, 0.55, 0.7),
			"shore_w": 0.07, "cliff_at": 0.13, "cliff_w": 0.1, "grain_amt": 0.1, "bump": 0.35, "rough": 0.8, "rough_shore": 0.3},
		"w": {"deep": Color(0.03, 0.17, 0.3), "shallow": Color(0.4, 0.68, 0.8), "foam_col": Color(0.9, 0.95, 1.0),
			"foam_w": 0.25, "clarity": 2.6, "min_alpha": 0.8, "wave": 0.06, "wave_scale": 0.3, "speed": 0.0, "rough": 0.07, "metal": 0.25,
			"crack": 1.0, "snow": 1.0},
	},
	"ash": {
		"g": {"c_shore": Color(0.2, 0.06, 0.03), "c_low": Color(0.09, 0.08, 0.08), "c_mid": Color(0.16, 0.15, 0.15),
			"c_high": Color(0.3, 0.28, 0.27), "c_cliff": Color(0.07, 0.065, 0.07), "c_bed": Color(0.2, 0.05, 0.02),
			"shore_w": 0.08, "cliff_at": 0.13, "cliff_w": 0.1, "grain_amt": 0.4, "bump": 0.8, "rough": 0.9,
			"crack": 1.0, "crack_scale": 0.11, "crack_w": 0.06, "crack_col": Color(0.03, 0.02, 0.02),
			"heat": Color(1.0, 0.3, 0.04), "heat_amt": 1.6, "heat_w": 0.22},
		"w": {"deep": Color(0.6, 0.15, 0.02), "shallow": Color(0.9, 0.4, 0.05), "foam_col": Color(1.0, 0.8, 0.3),
			"foam_w": 0.35, "clarity": 1.0, "min_alpha": 1.0, "wave": 0.15, "speed": 0.1, "rough": 0.5, "metal": 0.0,
			"lava": 1.0, "lava_hot": Color(1.0, 0.72, 0.18), "lava_cool": Color(0.7, 0.1, 0.01), "glow": 1.7},
	},
	"city": {
		"g": {"c_shore": Color(0.22, 0.21, 0.19), "c_low": Color(0.33, 0.31, 0.29), "c_mid": Color(0.39, 0.36, 0.32),
			"c_high": Color(0.41, 0.37, 0.31), "c_cliff": Color(0.25, 0.23, 0.21), "c_bed": Color(0.1, 0.11, 0.1),
			"shore_w": 0.05, "cliff_at": 0.13, "cliff_w": 0.1, "grain_amt": 0.3, "bump": 0.4, "rough": 0.85,
			"crack": 0.9, "crack_scale": 0.3, "crack_w": 0.14, "crack_col": Color(0.13, 0.12, 0.11)},
		"w": {"deep": Color(0.03, 0.06, 0.06), "shallow": Color(0.1, 0.15, 0.12), "foam_col": Color(0.35, 0.38, 0.33),
			"foam_w": 0.1, "clarity": 1.4, "min_alpha": 0.7, "wave": 0.25, "speed": 0.35, "rough": 0.12, "metal": 0.45},
	},
}

static var _tex: Dictionary = {}
static var _shaders: Dictionary = {}


## Tiling noise images, made once and shared by every sector.
static func tex(kind: String) -> Texture2D:
	if _tex.has(kind):
		return _tex[kind]
	var n := FastNoiseLite.new()
	n.seed = 4711
	match kind:
		"blotch":
			n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			n.frequency = 0.012
			n.fractal_octaves = 4
		"grain":
			n.noise_type = FastNoiseLite.TYPE_SIMPLEX
			n.frequency = 0.03
			n.fractal_octaves = 5
			n.fractal_gain = 0.6
		_:  # "cell": zero on the edges between cells
			n.noise_type = FastNoiseLite.TYPE_CELLULAR
			n.frequency = 0.028
			n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
			n.cellular_jitter = 0.9
			n.fractal_type = FastNoiseLite.FRACTAL_NONE
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.generate_mipmaps = true
	t.noise = n
	_tex[kind] = t
	return t


static var _made: Dictionary = {}


static func _shader(code: String) -> Shader:
	if not _shaders.has(code):
		var s := Shader.new()
		s.code = code
		_shaders[code] = s
	return _shaders[code]


static func _mat(code: String, values: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader(code)
	for kind in ["blotch", "grain", "cell"]:
		m.set_shader_parameter(kind, tex(kind))
	for key in values:
		m.set_shader_parameter(key, values[key])
	return m


## One material per biome, made once and reused by every sector: a fresh
## material per sector makes the renderer compile again at sector start.
static func ground(biome_id: String, water_level: float) -> ShaderMaterial:
	var key := "g_%s_%.3f" % [biome_id, water_level]
	if not _made.has(key):
		var m := _mat(GROUND, LOOK[biome_id]["g"])
		m.set_shader_parameter("water_level", water_level)
		_made[key] = m
	return _made[key]


static func water(biome_id: String) -> ShaderMaterial:
	var key := "w_" + biome_id
	if not _made.has(key):
		_made[key] = _mat(WATER, LOOK[biome_id]["w"])
	return _made[key]
