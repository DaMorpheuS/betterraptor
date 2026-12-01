extends RefCounted
## Procedural sector generation: biome plus a timeline of enemy spawn events.

## One biome per sector, in this order.
const ORDER := ["forest", "rust", "sea", "frost", "ash", "city"]

const BIOMES := {
	"forest": {
		"id": "forest",
		"title": "The Gearwood",
		"colors": [Color(0.3, 0.26, 0.16), Color(0.2, 0.36, 0.14), Color(0.14, 0.29, 0.11), Color(0.36, 0.38, 0.3)],
		"water": 0.3, "water_color": Color(0.1, 0.26, 0.24), "water_glow": 0.0,
		"amp": 6.5, "freq": 0.03, "fog": Color(0.62, 0.74, 0.62), "sun": Color(1.0, 0.95, 0.8), "props": "forest",
	},
	"rust": {
		"id": "rust",
		"title": "The Rust Wastes",
		"colors": [Color(0.26, 0.14, 0.1), Color(0.48, 0.25, 0.13), Color(0.62, 0.38, 0.2), Color(0.74, 0.55, 0.36)],
		"water": 0.0, "water_color": Color(0, 0, 0), "water_glow": 0.0,
		"amp": 7.0, "freq": 0.03, "fog": Color(0.8, 0.55, 0.35), "sun": Color(1.0, 0.9, 0.75), "props": "rocks",
	},
	"sea": {
		"id": "sea",
		"title": "The Boiler Sea",
		"colors": [Color(0.8, 0.74, 0.52), Color(0.34, 0.5, 0.22), Color(0.24, 0.38, 0.18), Color(0.55, 0.53, 0.47)],
		"water": 0.56, "water_color": Color(0.08, 0.3, 0.42), "water_glow": 0.0,
		"amp": 6.0, "freq": 0.028, "fog": Color(0.6, 0.75, 0.85), "sun": Color(1.0, 0.95, 0.85), "props": "docks",
	},
	"frost": {
		"id": "frost",
		"title": "The Frostworks",
		"colors": [Color(0.55, 0.65, 0.75), Color(0.8, 0.86, 0.92), Color(0.93, 0.95, 0.98), Color(1.0, 1.0, 1.0)],
		"water": 0.42, "water_color": Color(0.35, 0.6, 0.75), "water_glow": 0.0,
		"amp": 8.0, "freq": 0.032, "fog": Color(0.78, 0.86, 0.95), "sun": Color(0.9, 0.95, 1.0), "props": "spikes",
	},
	"ash": {
		"id": "ash",
		"title": "The Cinder Fields",
		"colors": [Color(0.3, 0.12, 0.08), Color(0.17, 0.15, 0.15), Color(0.26, 0.24, 0.24), Color(0.4, 0.38, 0.37)],
		"water": 0.4, "water_color": Color(1.0, 0.35, 0.05), "water_glow": 2.2,
		"amp": 7.5, "freq": 0.034, "fog": Color(0.5, 0.25, 0.15), "sun": Color(1.0, 0.75, 0.6), "props": "spires",
	},
	"city": {
		"id": "city",
		"title": "Cogtown Sprawl",
		"colors": [Color(0.24, 0.22, 0.2), Color(0.34, 0.3, 0.26), Color(0.42, 0.36, 0.3), Color(0.5, 0.44, 0.36)],
		"water": 0.36, "water_color": Color(0.1, 0.17, 0.18), "water_glow": 0.0,
		"amp": 2.6, "freq": 0.022, "fog": Color(0.6, 0.52, 0.42), "sun": Color(1.0, 0.88, 0.7), "props": "city",
	},
}

## Enemy kinds unlocked at each depth.
const UNLOCK := [
	["drone", "fighter", "weaver", "sweeper"],
	["kamikaze", "mine"],
	["bomber"],
	["lancer"],
]

const WEIGHT := {
	"drone": 3.0, "fighter": 2.5, "weaver": 2.0, "sweeper": 1.6,
	"kamikaze": 1.8, "mine": 1.2, "bomber": 1.2, "lancer": 1.3,
}


static func generate(rng: RandomNumberGenerator, depth: int, biome_id: String, half_w: float) -> Dictionary:
	var kinds: Array = []
	for d in range(0, mini(depth, UNLOCK.size() - 1) + 1):
		kinds.append_array(UNLOCK[d])

	var events: Array = []
	var duration: float = 52.0 + 5.0 * depth
	var t: float = 3.5
	var pace: float = maxf(0.55, 1.0 - 0.075 * depth)
	while t < duration:
		_add_wave(events, rng, _pick(rng, kinds), t, depth, half_w)
		if rng.randf() < 0.13 * depth:
			_add_wave(events, rng, _pick(rng, kinds), t + 0.9, depth, half_w)
		t += rng.randf_range(2.6, 4.2) * pace
	events.sort_custom(func(a, b): return a["t"] < b["t"])

	var biome: Dictionary = BIOMES[biome_id]
	return {
		"biome_id": biome_id,
		"biome": biome,
		"title": biome["title"],
		"duration": duration,
		"events": events,
	}


static func _pick(rng: RandomNumberGenerator, kinds: Array) -> String:
	var total: float = 0.0
	for k in kinds:
		total += float(WEIGHT[k])
	var roll: float = rng.randf() * total
	for k in kinds:
		roll -= float(WEIGHT[k])
		if roll <= 0.0:
			return k
	return kinds[0]


static func _ev(events: Array, t: float, kind: String, x: float, extra: Dictionary = {}) -> void:
	var e: Dictionary = {"t": t, "kind": kind, "x": x}
	e.merge(extra)
	events.append(e)


static func _add_wave(events: Array, rng: RandomNumberGenerator, kind: String, t: float, depth: int, hw: float) -> void:
	var half: int = depth >> 1
	match kind:
		"drone":
			var form: int = rng.randi_range(0, 2)
			if form == 0:  # line abreast
				var n: int = mini(4 + rng.randi_range(0, 2) + half, 8)
				var cx: float = rng.randf_range(-hw * 0.35, hw * 0.35)
				for i in n:
					_ev(events, t, kind, clampf(cx + (i - (n - 1) * 0.5) * 3.0, -hw, hw), {"phase": i * 0.6})
			elif form == 1:  # vee
				var cx2: float = rng.randf_range(-hw * 0.5, hw * 0.5)
				for i in range(-2, 3):
					_ev(events, t + absf(i) * 0.28, kind, clampf(cx2 + i * 2.4, -hw, hw), {"phase": 0.0})
			else:  # column
				var x: float = rng.randf_range(-hw * 0.8, hw * 0.8)
				for i in 5 + rng.randi_range(0, 3):
					_ev(events, t + i * 0.32, kind, x, {"phase": 0.0})
		"fighter":
			var n2: int = 2 + (1 if depth >= 2 and rng.randf() < 0.6 else 0)
			for i in n2:
				_ev(events, t + i * 0.45, kind, rng.randf_range(-hw * 0.85, hw * 0.85))
		"weaver":
			var x2: float = rng.randf_range(-hw * 0.4, hw * 0.4)
			for i in 4 + rng.randi_range(0, 2):
				_ev(events, t + i * 0.5, kind, x2)
		"sweeper":
			var dir: float = 1.0 if rng.randf() < 0.5 else -1.0
			var zf: float = rng.randf_range(0.08, 0.4)
			for i in 3 + rng.randi_range(0, 2):
				_ev(events, t + i * 0.5, kind, 0.0, {"dir": dir, "zfrac": zf})
		"kamikaze":
			for i in mini(2 + half, 5):
				_ev(events, t + i * 0.5, kind, rng.randf_range(-hw, hw))
		"mine":
			for i in 2 + rng.randi_range(0, 1):
				_ev(events, t + i * 0.7, kind, rng.randf_range(-hw * 0.9, hw * 0.9))
		"bomber":
			for i in (2 if depth >= 4 else 1):
				_ev(events, t + i * 1.5, kind, rng.randf_range(-hw * 0.6, hw * 0.6))
		"lancer":
			for i in (2 if depth >= 4 else 1):
				_ev(events, t + i * 1.0, kind, rng.randf_range(-hw * 0.8, hw * 0.8))
