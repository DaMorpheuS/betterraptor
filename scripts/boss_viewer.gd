extends Node3D
## The clockwork boss hulls, one at a time: `-- --start=bosses`. Each is
## shown with turrets on every mount and the player ship beside it for scale.

const Bosses = preload("res://scripts/clockwork_bosses.gd")
const Foes = preload("res://scripts/clockwork_foes.gd")
const Ship = preload("res://scripts/clockwork_ship.gd")
const Viewer = preload("res://scripts/ship_viewer.gd")

const EACH := 8.0
const NAMES := ["1  Dreadnought", "2  Gearwheel", "3  Fortress", "4  Mantis", "5  Twin Coil", "6  Citadel"]
const ACCENTS := [Color(0.22, 0.48, 0.4), Color(0.5, 0.12, 0.1), Color(0.16, 0.22, 0.42), Color(0.36, 0.15, 0.36), Color(0.5, 0.12, 0.1), Color(0.16, 0.22, 0.42)]
const PAIRS := [1, 1, 2, 0, 3, 0]
const FAR := [1.0, 0.95, 1.2, 1.05, 1.05, 1.9]

var stages: Array = []
var movers: Array = []
var cam: Camera3D
var label: Label3D
var t: float = 0.0
var _beat: int = -1
var _shown: int = -1


func _ready() -> void:
	Viewer.studio(self)
	for i in Bosses.HULLS.size():
		var hull: String = Bosses.HULLS[i]
		var stage := Node3D.new()
		stage.rotation.y = PI
		stage.position.y = 0.4
		add_child(stage)
		var boss = Bosses.new(hull, ACCENTS[i])
		stage.add_child(boss)
		movers.append(boss)
		# As many turret pairs as that boss usually has in the game.
		var used: Array = Bosses.MOUNTS[hull].slice(0, PAIRS[i])
		boss.add_platforms(used)
		for pt: Vector3 in used:
			for s: float in [-1.0, 1.0]:
				_add(stage, Foes.new("turret"), Vector3(pt.x * s, pt.y, pt.z), 1.25)
		if hull == "citadel":
			for at: Vector3 in Bosses.BATTERY_AT:
				_add(stage, Bosses.new("battery", ACCENTS[i]), at, 1.0)
			for at: Vector3 in Bosses.BOILER_AT:
				_add(stage, Bosses.new("boiler", ACCENTS[i]), at, 1.0)
		stages.append(stage)
	var ship := Ship.new()
	ship.position = Vector3(0, 0.4, 10.5)
	add_child(ship)
	label = Label3D.new()
	label.font_size = 96
	label.pixel_size = 0.01
	label.modulate = Color(0.95, 0.75, 0.4)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	add_child(label)
	cam = Camera3D.new()
	cam.fov = 38.0
	add_child(cam)
	cam.make_current()
	_frame()


func _add(stage: Node3D, m: Node3D, at: Vector3, size: float) -> void:
	m.position = at
	m.scale = Vector3.ONE * size
	stage.add_child(m)
	movers.append(m)


func _process(delta: float) -> void:
	t = fmod(t + delta, EACH * stages.size())
	_frame()


func _frame() -> void:
	var i := int(t / EACH)
	var u := fmod(t, EACH) / EACH
	if i != _shown:
		_shown = i
		for j in stages.size():
			(stages[j] as Node3D).visible = j == i
		label.text = NAMES[i]
	var far: float = FAR[i]
	# First half: from above, as in the game. Second half: a low pass round.
	var a := lerpf(1.0, 2.5, u)
	var high := lerpf(21.0, 8.0, smoothstep(0.3, 0.6, u)) * far
	var out := lerpf(9.0, 17.0, smoothstep(0.3, 0.6, u)) * far
	cam.look_at_from_position(Vector3(cos(a) * out, high, sin(a) * out), Vector3(0, 0.6, 1.0), Vector3.UP)
	label.position = Vector3(0, 0.2, 14.5 * far)
	var beat := int(t / 0.6)
	var shot := beat != _beat
	_beat = beat
	for m in movers:
		m.aim = sin(t * 1.1) * 0.8
		m.charge = clampf(sin(t * 1.5) * 1.5, 0.0, 1.0)
		if shot:
			m.fired()
			if m.has_method("fired_leg"):
				m.fired_leg(beat % 6)
				m.fired_port(beat % 6)
