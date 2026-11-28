extends Node
## Autoload "Sfx": every sound effect is synthesised at startup, no audio files.

const RATE := 22050

var _streams: Dictionary = {}
var _players: Array = []
var _next: int = 0
var _last: Dictionary = {}
var _lp: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 16:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_build()


func play(id: String, vol_db: float = -6.0, pitch_var: float = 0.08, min_gap: float = 0.0) -> void:
	if not _streams.has(id):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if min_gap > 0.0 and now - float(_last.get(id, -10.0)) < min_gap:
		return
	_last[id] = now
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _streams[id]
	p.volume_db = vol_db
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()


func _make(id: String, dur: float, f: Callable) -> void:
	var n := int(dur * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	_lp = 0.0
	for i in n:
		var tt := float(i) / RATE
		var v: float = clampf(f.call(tt, tt / dur), -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	_streams[id] = s


## Phase of a linear frequency sweep from f0 to f1 over dur seconds.
func _sweep(tt: float, dur: float, f0: float, f1: float) -> float:
	return TAU * (f0 * tt + (f1 - f0) * tt * tt / (2.0 * dur))


func _sq(ph: float) -> float:
	return 1.0 if sin(ph) >= 0.0 else -1.0


func _saw(ph: float) -> float:
	return fposmod(ph / TAU, 1.0) * 2.0 - 1.0


## Low-passed white noise; k near 0 is dark, 1 is raw.
func _noise(k: float) -> float:
	_lp += (randf_range(-1.0, 1.0) - _lp) * k
	return _lp


func _build() -> void:
	_make("shoot", 0.08, func(tt, u): return _sq(_sweep(tt, 0.08, 900.0, 300.0)) * pow(1.0 - u, 2.0) * 0.3)
	_make("scatter", 0.16, func(tt, u): return (_noise(0.6) * 0.8 + _sq(_sweep(tt, 0.16, 300.0, 90.0)) * 0.3) * pow(1.0 - u, 2.0) * 0.6)
	_make("zap", 0.16, func(tt, u): return _noise(0.9) * _sq(tt * TAU * 70.0) * (1.0 - u) * 0.5 + sin(_sweep(tt, 0.16, 2400.0, 600.0)) * (1.0 - u) * 0.2)
	_make("rocket", 0.25, func(tt, u): return _noise(0.15 + 0.3 * u) * sin(u * PI) * 0.9)
	_make("lance", 0.22, func(tt, u): return sin(_sweep(tt, 0.22, 1900.0, 350.0)) * pow(1.0 - u, 1.5) * 0.45)
	_make("explode", 0.5, func(tt, u): return (_noise(0.22) * 1.6 + sin(_sweep(tt, 0.5, 95.0, 38.0)) * 0.6) * pow(1.0 - u, 2.0) * 0.8)
	_make("boom", 1.4, func(tt, u): return (_noise(0.12) * 2.2 + sin(_sweep(tt, 1.4, 70.0, 26.0)) * 0.8) * pow(1.0 - u, 1.6) * 0.9)
	_make("pickup", 0.09, func(tt, u): return sin(_sweep(tt, 0.09, 1200.0, 2000.0)) * (1.0 - u) * 0.35)
	_make("hurt", 0.28, func(tt, u): return (_saw(_sweep(tt, 0.28, 240.0, 70.0)) * 0.5 + _noise(0.5) * 0.4) * (1.0 - u) * 0.7)
	_make("shield", 0.16, func(tt, u): return sin(_sweep(tt, 0.16, 640.0, 300.0)) * (1.0 - u) * 0.4)
	_make("buy", 0.3, func(tt, u): return sin(tt * TAU * (660.0 if u < 0.4 else 990.0)) * pow(1.0 - u, 1.2) * 0.4)
	_make("deny", 0.16, func(tt, u): return _sq(tt * TAU * 130.0) * (1.0 - u) * 0.3)
	_make("alarm", 1.2, func(tt, u): return _sq(tt * TAU * (520.0 if fmod(tt, 0.4) < 0.2 else 390.0)) * 0.22 * minf(1.0, (1.0 - u) * 6.0))
	_make("bomb", 1.1, func(tt, u): return (_noise(0.08 + 0.5 * (1.0 - u)) * 1.6 + sin(_sweep(tt, 1.1, 140.0, 30.0)) * 0.7) * pow(1.0 - u, 1.3) * 0.9)
