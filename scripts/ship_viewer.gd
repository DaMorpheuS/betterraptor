extends Node3D
## A small studio that shows off a ship model: `-- --start=ship`. The camera
## runs through a fixed sequence (orbit, top view with banking and firing,
## close-ups), so the same shots can be filmed again after a change.

const Ship = preload("res://scripts/clockwork_ship.gd")
const F = preload("res://scripts/ship_factory.gd")

## Camera stops: [time, eye, look-at]. The camera glides from one to the next.
const SHOTS := [
	[0.0, Vector3(4.6, 3.0, -4.4), Vector3(0, 0.1, 0)],
	[5.0, Vector3(-4.8, 2.6, -3.6), Vector3(0, 0.1, 0)],
	[9.0, Vector3(0.01, 7.4, 2.6), Vector3(0, 0, 0.1)],
	[16.0, Vector3(0.01, 7.4, 2.6), Vector3(0, 0, 0.1)],
	[19.0, Vector3(2.5, 1.5, 1.9), Vector3(1.0, 0.1, 0.35)],
	[24.0, Vector3(1.9, 1.3, -0.9), Vector3(0.9, 0.1, 0.4)],
	[27.0, Vector3(1.1, 1.25, 2.0), Vector3(0, 0.45, 0.6)],
	[32.0, Vector3(-1.3, 1.2, 1.2), Vector3(0, 0.45, 0.3)],
	[35.0, Vector3(0.9, 0.7, -3.4), Vector3(0, 0.1, -1.6)],
	[39.0, Vector3(-1.2, 0.9, -3.0), Vector3(0, 0.15, -1.2)],
	[42.0, Vector3(3.4, 2.2, 4.0), Vector3(0, 0.2, 0.6)],
	[46.0, Vector3(4.6, 3.0, -4.4), Vector3(0, 0.1, 0)],
]
const LENGTH := 46.0

var ship: Node3D
var cam: Camera3D
var t: float = 0.0
var _fire: float = 0.0
var _beat: int = -1
## Weapons shown: all at top level by default.
var loadout: Dictionary = {"rivet": 5, "scatter": 4, "tesla": 4, "seeker": 4, "vents": 3, "lance": 4}


## Lights, sky reflections and a dark floor: the studio every model viewer
## uses.
static func studio(parent: Node3D) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.045, 0.035, 0.03)
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.3, 0.36, 0.46)
	sm.sky_horizon_color = Color(0.7, 0.62, 0.52)
	sm.ground_bottom_color = Color(0.12, 0.08, 0.06)
	sm.ground_horizon_color = Color(0.45, 0.36, 0.3)
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_hdr_threshold = 1.4
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	var we := WorldEnvironment.new()
	we.environment = env
	parent.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.9, 0.75)
	sun.light_energy = 1.7
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 30.0
	parent.add_child(sun)
	sun.look_at_from_position(Vector3(4, 8, -3), Vector3.ZERO, Vector3.UP)
	var rim := OmniLight3D.new()
	rim.position = Vector3(-4.0, 2.0, 4.0)
	rim.light_color = Color(0.45, 0.8, 1.0)
	rim.light_energy = 2.0
	rim.omni_range = 14.0
	parent.add_child(rim)

	# A dark workshop floor so the ship has something to cast a shadow on.
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.035, 0.03, 0.028)
	floor_mat.roughness = 0.85
	F.part(parent, F.cyl(), floor_mat, Vector3(0, -1.25, 0), Vector3.ZERO, Vector3(40.0, 0.3, 40.0))



func _ready() -> void:
	studio(self)
	ship = Ship.new()
	ship.set_weapons(loadout)
	add_child(ship)
	cam = Camera3D.new()
	cam.fov = 38.0
	add_child(cam)
	cam.make_current()
	_frame()


func _process(delta: float) -> void:
	t = fmod(t + delta, LENGTH)
	_frame()


func _frame() -> void:
	var i := 0
	while i < SHOTS.size() - 2 and t >= float(SHOTS[i + 1][0]):
		i += 1
	var a: Array = SHOTS[i]
	var b: Array = SHOTS[i + 1]
	var u := smoothstep(0.0, 1.0, (t - float(a[0])) / (float(b[0]) - float(a[0])))
	var eye: Vector3 = (a[1] as Vector3).lerp(b[1], u)
	var at: Vector3 = (a[2] as Vector3).lerp(b[2], u)
	cam.look_at_from_position(eye, at, Vector3.UP)

	# Seen from above, fly it like in the game: bank left and right and fire.
	var flying := t > 9.0 and t < 16.0
	var bank := sin((t - 9.0) * 1.5) if flying else 0.0
	ship.bank = bank
	var shooting := (t > 10.5 and t < 15.0) or (t > 35.0 and t < 39.0) or (t > 42.0 and t < 45.0)
	if shooting:
		_fire += get_process_delta_time()
		var beat := int(_fire / 0.16)
		if beat != _beat:
			_beat = beat
			ship.fired("rivet")
			if beat % 3 == 0:
				ship.fired("scatter")
				ship.fired("tesla")
				ship.fired("vents")
			if beat % 5 == 0:
				ship.fired("seeker", (beat / 5) % 2)
				ship.fired("lance", (beat / 5) % 2)
	ship.throttle = 0.55 + 0.45 * sin(t * 0.5) if t > 19.0 and t < 33.0 else 1.0
	ship.rotation.z = lerp_angle(ship.rotation.z, -bank * 0.5, 0.15)
	ship.position.x = lerpf(ship.position.x, bank * 1.4, 0.05)
