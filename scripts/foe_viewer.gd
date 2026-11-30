extends Node3D
## Line-up of the clockwork enemy models: `-- --start=foes`. An overview,
## then a slow pass round each one in turn, with their parts moving.

const Foes = preload("res://scripts/clockwork_foes.gd")
const Ship = preload("res://scripts/clockwork_ship.gd")
const Viewer = preload("res://scripts/ship_viewer.gd")

const OVERVIEW := 5.0
const EACH := 3.6
## Where each model stands, and how far back the camera sits for it.
const SPOTS := {
	"drone": [Vector3(-6.4, 0, -2.6), 1.0], "fighter": [Vector3(-3.2, 0, -2.6), 1.25],
	"weaver": [Vector3(0.0, 0, -2.6), 1.2], "sweeper": [Vector3(3.2, 0, -2.6), 1.25],
	"kamikaze": [Vector3(6.4, 0, -2.6), 0.9], "mine": [Vector3(-6.4, 0, 2.2), 1.0],
	"bomber": [Vector3(-2.8, 0, 2.2), 1.9], "lancer": [Vector3(1.0, 0, 2.2), 1.3],
	"turret": [Vector3(4.4, 0, 2.2), 1.15],
	"flak": [Vector3(-6.0, -1.1, 10.5), 2.7], "crawler": [Vector3(0.5, -1.1, 10.5), 2.3],
	"gunboat": [Vector3(7.0, -1.1, 10.5), 2.7],
}

const ALL := Foes.KINDS + Foes.GROUND_KINDS
const NAMES := {"flak": "Flak tower", "crawler": "Crawler tank"}

var models: Dictionary = {}
var cam: Camera3D
var t: float = 0.0
var _beat: int = -1


func _ready() -> void:
	Viewer.studio(self)
	for kind: String in ALL:
		var m: Node3D = Foes.new(kind)
		m.position = SPOTS[kind][0]
		# Enemies face the player in the game, so they face the camera here.
		m.rotation.y = PI
		add_child(m)
		models[kind] = m
		_label(NAMES.get(kind, kind.capitalize()), Vector3(m.position.x, -0.9, m.position.z + (3.6 if m.position.y < 0.0 else 1.9)))
	var ship := Ship.new()
	ship.position = Vector3(8.4, 0, 2.2)
	add_child(ship)
	_label("Your ship", ship.position + Vector3(0, -0.9, 2.6))
	cam = Camera3D.new()
	cam.fov = 38.0
	add_child(cam)
	cam.make_current()
	_frame(0.0)


func _label(text: String, at: Vector3) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 72
	l.pixel_size = 0.006
	l.modulate = Color(0.95, 0.75, 0.4)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position = at
	add_child(l)


func _process(delta: float) -> void:
	t = fmod(t + delta, OVERVIEW + EACH * ALL.size())
	_frame(delta)


func _frame(delta: float) -> void:
	if t < OVERVIEW:
		var u := t / OVERVIEW
		cam.look_at_from_position(Vector3(lerpf(-1.5, 3.5, u), 16.0, 25.5), Vector3(lerpf(0.6, 1.4, u), 0, 4.4), Vector3.UP)
	else:
		var i := int((t - OVERVIEW) / EACH)
		var u := fmod(t - OVERVIEW, EACH) / EACH
		var kind: String = ALL[i]
		var at: Vector3 = SPOTS[kind][0]
		var far: float = SPOTS[kind][1]
		var a := lerpf(0.5, 2.4, u)
		cam.look_at_from_position(Vector3(at.x, 0, at.z) + Vector3(cos(a) * 2.6 * far, 1.7 * far, sin(a) * 2.6 * far), Vector3(at.x, maxf(at.y, 0.0) + 0.1, at.z), Vector3.UP)

	# Keep everything busy: eyes sweep, the lancer charges and fires, guns
	# fire on a beat.
	var beat := int(t / 0.5)
	var shot := beat != _beat
	_beat = beat
	for kind: String in models:
		var m = models[kind]
		m.aim = sin(t * 1.3) * 0.9
		if kind == "lancer":
			var c := fmod(t, 2.5) / 2.5
			if c < m.charge:
				m.fired()
			m.charge = c
		elif shot:
			m.fired()
