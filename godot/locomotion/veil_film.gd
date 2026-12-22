extends "res://locomotion/locomotion_proof.gd"
## Banc d'essai des voiles et des chairs : l'éventail se repose, marche, court, s'envole, vire,
## pique, se pose, puis plonge. À chaque moment choisi le temps s'arrête et la caméra tourne autour
## du corps. Lancer avec `--fixed-fps 60`.
## Options : `--shots=dossier` (images), `--only=repos,vol` (moments gardés), `--film` (pas d'arrêt,
## pour `--write-movie`), `--end=secondes`, `--wind=x,z`, `--body=numéro`.

const FAN := 3
const CELL := Vector2i(960, 540)
## Angle depuis le cap (0 : derrière), hauteur, distance.
const VIEWS := {
	"dos": [PI, -0.30, 2.6],
	"quart": [PI - 0.85, -0.28, 2.6],
	"profil": [PI * 0.5, -0.06, 2.6],
	"face": [0.55, -0.12, 2.6],
	"dessus": [PI, -1.15, 2.8],
	"large": [PI - 0.6, -0.22, 4.6],
	"proche": [PI - 0.6, -0.30, 3.0],
	"derriere": [PI, -0.12, 4.6],
	"dessous": [0.8, 0.55, 4.2],
	"gros": [PI * 0.5 + 0.25, -0.05, 1.15],
	"ventre": [PI * 0.5 - 0.4, 0.12, 1.2],
	"cote": [PI * 0.5, -0.05, 4.4],
}
## Moment (s), nom, angles.
const MOMENTS := [
	[1.8, "repos", ["dos", "quart", "profil", "face", "dessus"]],
	[3.6, "marche", ["dos", "quart", "profil"]],
	[3.85, "marche-b", ["quart", "gros", "ventre"]],
	[6.0, "course", ["dos", "quart", "profil"]],
	[6.15, "course-b", ["quart", "gros", "ventre"]],
	[6.35, "course-c", ["dos", "gros"]],
	[9.0, "vol", ["large", "derriere", "cote", "dessous"]],
	[9.1, "vol-b", ["large", "cote"]],
	[9.2, "vol-c", ["large", "cote"]],
	[14.0, "plane", ["large", "dessous"]],
	[17.0, "virage", ["large", "derriere"]],
	[20.9, "pique", ["large", "cote"]],
	[42.2, "plonge", ["large", "cote", "quart"]],
]

var _folder := ""
var _only := PackedStringArray()
var _rolling := false
var _body := FAN
var _end := 45.0
var _wind := Vector3.INF
var _done := {}
var _busy := false
var _landed := -1.0
var _leapt := -1.0
var _worst := {}
var _crossed := 0


func _ready() -> void:
	_demo = true
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			_folder = argument.get_slice("=", 1)
		elif argument.begins_with("--only="):
			_only = argument.get_slice("=", 1).split(",")
		elif argument.begins_with("--body="):
			_body = int(argument.get_slice("=", 1))
		elif argument == "--film":
			_rolling = true
		elif argument.begins_with("--end="):
			_end = float(argument.get_slice("=", 1))
		elif argument.begins_with("--wind="):
			var parts := argument.get_slice("=", 1).split(",")
			_wind = Vector3(float(parts[0]), 0, float(parts[1]))
	_current = _body
	await super._ready()
	print("VEIL body %d: %d wings" % [_body, _creatures[_body].plan.wings.size()])
	_creatures[_body].move_to(Vector2(-55.0, -88.0), 0.35)
	for i in _creatures.size():
		_creatures[i].visible = i == _body
	if _wind != Vector3.INF:
		RenderingServer.global_shader_parameter_set("wx_wind", _wind)
		if "wind" in _creatures[_body]:
			_creatures[_body].wind = _wind
	_label.visible = _rolling
	_label.position = Vector2(56, 44)
	_label.add_theme_font_size_override("font_size", 34)


func _process(delta: float) -> void:
	if _busy:
		return
	super._process(delta)
	var creature := _creatures[_body]
	if creature.has_method("veil_faults"):
		var faults: Dictionary = creature.veil_faults()
		for key: String in faults:
			if faults[key] > _worst.get(key, [0.0, 0.0])[0]:
				_worst[key] = [faults[key], _time]
	if not _rolling and Engine.get_process_frames() % 6 == 0:
		var hits := creature.veil_crossings()
		if hits > 0:
			_crossed += 1
			print("VEIL crossed %d at %.2f open %.2f" % [hits, _time, creature.rig.wings.opened()])
	if not _folder.is_empty() and not _rolling:
		_look_for_moment()
	if _time >= _end:
		print("VEIL_FAULTS (m, seconde): ", _worst)
		get_tree().quit()


func _look_for_moment() -> void:
	var due := []
	for moment: Array in MOMENTS:
		if _time >= moment[0] and not _done.has(moment[1]):
			due = [moment[1], moment[2]]
			break
	for series: Array in [[_leapt, "envol"], [_landed, "pose"]]:
		for k in 6:
			var name := "%s-%d" % [series[1], k]
			if series[0] >= 0.0 and _time >= series[0] + 0.02 + k * 0.16 and not _done.has(name):
				due = [name, ["proche"]]
	if due.is_empty():
		return
	_done[due[0]] = true
	if not _only.is_empty() and not _only.has((due[0] as String).get_slice("-", 0)):
		return
	_busy = true
	for view: String in due[1]:
		_frame(VIEWS[view])
		for k in 2:
			await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		image.save_jpg(_folder.path_join("%s_%s.jpg" % [due[0], view]), 0.94)
	_busy = false


func _frame(view: Array) -> void:
	var creature := _creatures[_body]
	var middle := creature.rig.pose[0].origin.lerp(creature.eye_point(), 0.4)
	# Les vues de côté se prennent du côté du soleil.
	var yaw: float = creature.motor.heading + PI + wrapf(view[0] - PI, -PI, PI) * _sunny_side(creature)
	var turn := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, view[1])
	var at: Vector3 = middle + turn * Vector3.BACK * view[2]
	if not creature.motor.under:
		at.y = maxf(at.y, _ground.height_at(at.x, at.z) + 0.15)
	_camera.position = at
	_camera.look_at(middle)


func _drive(creature: Creature, _delta: float) -> void:
	_act(creature)


func _roam(index: int, _delta: float) -> void:
	_creatures[index].wish = Vector2.ZERO


func _look_around(index: int, _delta: float) -> void:
	var creature := _creatures[index]
	var turn := 0.9 * sin(_time * 0.9)
	var way := creature.motor.forward().rotated(turn) * 8.0
	creature.rig.look_target = creature.eye_point() + Vector3(way.x, -0.6, way.y)


func _act(creature: Creature) -> void:
	var t := _time
	var able := creature.motor
	var heading := able.heading
	creature.flap = false
	creature.climb = 0.0
	creature.brake = false
	creature.wish_speed = able.top_speed
	if t < 2.0:
		creature.wish = Vector2.ZERO
		return
	if t < 4.2:
		creature.wish_speed = able.walk_speed * 0.8
		heading = 0.35 + 0.5 * sin(t * 2.0)
	elif t < 7.0:
		heading = 0.35
	elif t < 33.0:
		if t < 7.1 and able.air == Creature.Motor.Air.GROUND:
			creature.jump()
		if _leapt < 0.0 and able.flying:
			_leapt = t
		creature.flap = t < 13.0 or (t > 17.5 and t < 20.0)
		creature.climb = 1.0 if t < 12.5 else 0.0
		if t < 8.4:
			heading = 0.35
		elif t > 16.0 and t < 20.0:
			heading += 1.2
		if t > 20.5 and t < 21.3:
			creature.climb = -0.9
		if t > 9.0 and able.air == Creature.Motor.Air.GROUND:
			creature.wish_speed = 0.0 if t > _landed + 2.5 else able.walk_speed * 0.8
			if _landed < 0.0:
				_landed = t
				print("VEIL landed at %.1f, stumble %.2f" % [t, able.stumble])
	else:
		if t < 33.05:
			var shore := Ground.POND + Vector2(-1.0, 0.25).normalized() * (Ground.POND_RADIUS + 3.0)
			if able.position.distance_to(shore) > 1.0:
				creature.move_to(shore, PI * 0.5)
				return
		creature.wish_speed = able.cruise_speed
		var away := Ground.POND - able.position
		heading = atan2(away.x, away.y) if t < 37.0 else heading + 0.7
		if t > 38.5:
			creature.climb = -0.9
	creature.wish = Vector2(sin(heading), cos(heading)) if creature.wish_speed > 0.0 else Vector2.ZERO


func _move_camera(delta: float) -> void:
	var creature := _creatures[_body]
	var t := _time
	var angle := 2.3 + 0.55 * t
	var far := 3.0
	if t > 4.2:
		angle = lerpf(1.45, 2.4, clampf((t - 5.0) / 6.0, 0.0, 1.0))
	if t > 7.0:
		far = lerpf(3.0, 5.2, smoothstep(7.0, 8.5, t))
	if _landed >= 0.0:
		far = lerpf(5.2, 2.8, smoothstep(0.0, 2.0, t - _landed))
		angle = 2.4 + 0.35 * maxf(t - _landed, 0.0)
	if t > 33.0:
		far = 3.6
		angle = 2.0
	var cut := t < 0.1 or absf(t - 33.1) < 0.1
	_distance = far if cut else lerpf(_distance, far, 1.0 - exp(-3.0 * delta))
	_yaw = lerp_angle(_yaw, creature.motor.heading + angle, 1.0 if cut else 1.0 - exp(-3.0 * delta))
	_tilt = -0.20 if t < 33.0 or t > 38.0 else -0.3
	var middle := creature.rig.pose[0].origin.lerp(creature.eye_point(), 0.4)
	_focus = middle if cut else _focus.lerp(middle, 1.0 - exp(-14.0 * delta))
	_focus = Vector3(middle.x, _focus.y, middle.z)
	var at := _focus + Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _tilt) * Vector3.BACK * _distance
	if not creature.motor.under:
		at.y = maxf(at.y, _ground.height_at(at.x, at.z) + 0.3)
	_camera.position = at
	_camera.look_at(_focus)


func _update_label() -> void:
	_label.text = _state_name(_creatures[_body]) if not _creatures.is_empty() else ""
