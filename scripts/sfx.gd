extends Node
## Autoload "Sfx": sound effects are synthesised at startup; voice lines are
## recorded clips in `sounds/`.

const RATE := 22050
const MUSIC_DIR := "res://music"
const MUSIC_DB := -5.0
const SILENT_DB := -50.0
## Kinds that wait for a victory jingle to finish; the others cut it short.
const AFTER_JINGLE := ["menu", "shop"]
const VOICE := {
	"title": preload("res://sounds/better_raptor.wav"),
}

var _streams: Dictionary = {}
var _players: Array = []
var _next: int = 0
var _last: Dictionary = {}
var _lp: float = 0.0
var _voice: AudioStreamPlayer
## Track lists by kind ("menu", "shop", "level", "boss", "jingle"): one folder each in `music/`.
var _tracks: Dictionary = {}
var _last_track: Dictionary = {}
var _music_key: String = ""
var _music: AudioStreamPlayer
var _jingle: AudioStreamPlayer
var _queued: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 16:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_voice = AudioStreamPlayer.new()
	add_child(_voice)
	_jingle = AudioStreamPlayer.new()
	_jingle.finished.connect(_jingle_done)
	add_child(_jingle)
	_find_music()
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


## Plays a recorded voice line from `sounds/`. One line at a time.
func say(id: String, vol_db: float = -2.0) -> void:
	if Run.autoplay or not VOICE.has(id):
		return
	_voice.stream = VOICE[id]
	_voice.volume_db = vol_db
	_voice.play()


## Every folder in `music/` is a kind; every audio file in it is a candidate.
func _find_music() -> void:
	for kind in ResourceLoader.list_directory(MUSIC_DIR):
		if not kind.ends_with("/"):
			continue
		var list: Array = []
		for file in ResourceLoader.list_directory(MUSIC_DIR.path_join(kind)):
			if file.get_extension() in ["mp3", "ogg", "wav"]:
				list.append(MUSIC_DIR.path_join(kind).path_join(file))
		list.sort()
		_tracks[kind.trim_suffix("/")] = list


## Crossfades to a track of this kind; "" fades to silence. With `number`, the
## track is the one named <kind><number> ("level3"); without it, or if that
## file is missing, a random one. Asking for what is already playing changes
## nothing, so music carries on between screens of the same kind.
func music(kind: String, fade: float = 0.25, number: int = 0) -> void:
	if _muted():
		return
	if _jingle.playing and kind in AFTER_JINGLE:
		# The shop or menu music starts when the jingle is over.
		_queued = kind
		return
	_queued = ""
	if _jingle.playing and kind != "":
		_jingle.stop()
	var key := "%s:%d" % [kind, number]
	if key == _music_key:
		return
	_music_key = key
	if _music != null:
		var old := _music
		_music = null
		var out := old.create_tween()
		out.tween_property(old, "volume_db", SILENT_DB, fade)
		out.tween_callback(old.queue_free)
	var list: Array = _tracks.get(kind, [])
	if list.is_empty():
		return
	var path := ""
	for p in list:
		if number > 0 and p.get_file().get_basename() == "%s%d" % [kind, number]:
			path = p
	if path == "":
		path = list.pick_random()
		if list.size() > 1:
			while path == _last_track.get(kind, ""):
				path = list.pick_random()
	_last_track[kind] = path
	if Run.music_log:
		print("MUSIC ", path)
	var stream: AudioStream = load(path)
	if stream is AudioStreamMP3 or stream is AudioStreamOggVorbis:
		stream.loop = true
	elif stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_music = AudioStreamPlayer.new()
	_music.stream = stream
	_music.volume_db = SILENT_DB
	add_child(_music)
	_music.play()
	# Fading in on a decibel scale sounds late, so most of the rise comes early.
	_music.create_tween().tween_property(_music, "volume_db", MUSIC_DB, fade).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


## Autoplay runs are silent, unless --music asks for the music to be logged.
func _muted() -> bool:
	return Run.autoplay and not Run.music_log


## Fades the music out and plays `music/jingle/<id>` once.
func jingle(id: String, fade: float = 0.6) -> void:
	if _muted():
		return
	music("", fade)
	for p in _tracks.get("jingle", []):
		if p.get_file().get_basename() == id:
			var stream: AudioStream = load(p)
			if stream is AudioStreamMP3 or stream is AudioStreamOggVorbis:
				stream.loop = false
			_jingle.stream = stream
			_jingle.volume_db = MUSIC_DB
			if Run.music_log:
				print("JINGLE ", p)
			_jingle.play()


func _jingle_done() -> void:
	if _queued != "":
		music(_queued, 1.0)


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
