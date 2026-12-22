extends "res://locomotion/locomotion_proof.gd"
## Film du vol et de la nage : pilote et caméra scénarisés par-dessus la scène de preuve.
## Lancer avec `--write-movie` et `--fixed-fps 30` ; la scène se ferme seule à la fin.
## Options de `locomotion_proof`, plus `--shots=dossier` : une image toutes les demi-secondes.
## Option `--cut=flight` : l'éventail seul, du décollage au repli des ailes, en 21 s.

## début, corps, caméra (angle depuis le cap, hauteur, distance), titre.
const SHOTS := [
	[0.0, 3, 1.25, -0.10, 4.6, "Course et envol"],
	[6.0, 3, 1.75, -0.02, 6.0, "Vol battu"],
	[12.5, 3, 2.55, -0.30, 6.5, "Plané"],
	[16.0, 3, 2.80, -0.14, 6.5, "Virage"],
	[20.5, 3, 1.45, -0.06, 6.5, "Descente et atterrissage"],
	[30.0, 4, 1.30, -0.16, 6.0, "La dalle entre dans l'eau"],
	[34.0, 4, 2.30, -0.45, 6.0, "Plongée"],
	[38.0, 4, 1.35, -0.12, 5.5, "Remontée"],
]
const FLIGHT := [
	[0.0, 3, 1.45, -0.08, 3.6, "Course et envol"],
	[4.5, 3, 1.80, -0.16, 4.6, "Croisière"],
	[9.0, 3, 2.25, -0.18, 4.2, "Approche et atterrissage"],
	[17.4, 3, 1.30, -0.12, 3.2, "Repli"],
]

var _shots := SHOTS
var _end := 43.0
## Fin des battements, puis fin de la montée.
var _flap_until := 12.5
var _climb_until := 11.5
var _shot := -1
var _angle := 0.0
var _side := 1.0
var _folder := ""
var _taken := 0
var _landed := -1.0
## Le corps qui va à l'eau : la dalle, ou un autre avec `--swimmer=N` (traces de la rame).
var _swimmer := 4


func _ready() -> void:
	_demo = true
	_current = 3
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			_folder = argument.get_slice("=", 1)
		elif argument.begins_with("--swimmer="):
			_swimmer = int(argument.get_slice("=", 1))
		elif argument == "--cut=flight":
			_shots = FLIGHT
			_end = 21.0
			_flap_until = 8.0
			_climb_until = 7.0
	await super._ready()
	# L'envol part du sud, face au nord ; la dalle attend au bord de la mare.
	_creatures[3].move_to(Vector2(-55.0, -88.0), 0.35)
	var shore := Ground.POND + Vector2(-1.0, 0.25).normalized() * (Ground.POND_RADIUS + 3.0)
	_creatures[_swimmer].move_to(shore, PI * 0.5)
	_label.position = Vector2(56, 44)
	_label.add_theme_font_size_override("font_size", 34)


func _process(delta: float) -> void:
	for i in _shots.size():
		if _time + delta >= _shots[i][0]:
			# Les plans de la mare suivent le nageur choisi.
			_current = _swimmer if _shots[i][1] == 4 else _shots[i][1]
	super._process(delta)
	if not _folder.is_empty() and _time >= _taken * 0.5:
		_taken += 1
		_save(_folder.path_join("%03d.jpg" % _taken))
	if _time >= _end:
		get_tree().quit()


func _save(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(path, 0.9)


func _drive(creature: Creature, _delta: float) -> void:
	_act(creature, _current)


func _roam(index: int, _delta: float) -> void:
	_creatures[index].wish = Vector2.ZERO
	if index == 3:
		_act(_creatures[index], index)


func _act(creature: Creature, index: int) -> void:
	var t := _time
	var heading := creature.motor.heading
	creature.flap = false
	creature.climb = 0.0
	creature.brake = false
	creature.wish_speed = creature.motor.top_speed
	if index == _swimmer:
		if t < 29.0:
			creature.wish = Vector2.ZERO
			return
		creature.wish_speed = creature.motor.cruise_speed
		var away := Ground.POND - creature.motor.position
		heading = PI * 0.5 if t < 35.0 else heading + 0.7
		if t < 33.0:
			heading = atan2(away.x, away.y)
		if t > 34.0:
			creature.climb = -0.8 if t < 37.0 else (0.0 if t < 39.5 else 1.0)
	else:
		if t > 2.6 and t < 2.7 and creature.motor.air == Creature.Motor.Air.GROUND:
			creature.jump()
		creature.flap = t > 2.6 and (t < _flap_until or (_shots == SHOTS and t > 17.5 and t < 19.5))
		creature.climb = 1.0 if t < _climb_until else 0.0
		if t < 4.0:
			heading = 0.35
		elif _shots == SHOTS and t > 16.0 and t < 20.0:
			heading += 1.2
		if t > 20.5 and t < 21.3:
			creature.climb = -0.5
		if t > 5.0 and creature.motor.air == Creature.Motor.Air.GROUND:
			creature.wish_speed = creature.motor.walk_speed * 0.8
			if _shots == FLIGHT and _landed > 0.0 and t > _landed + 1.0:
				creature.wish_speed = 0.0
			if _landed < 0.0:
				_landed = t
				print(
					(
						"VOL2 landed at %.1f, stumble %.2f, speed %.1f"
						% [t, creature.motor.stumble, creature.motor.speed]
					)
				)
	creature.wish = Vector2(sin(heading), cos(heading))


func _look_around(index: int, _delta: float) -> void:
	var creature := _creatures[index]
	var way := creature.motor.forward() * 8.0
	creature.rig.look_target = creature.eye_point() + Vector3(way.x, -0.6, way.y)


func _move_camera(delta: float) -> void:
	var creature := _creatures[_current]
	var shot := 0
	for i in _shots.size():
		if _time >= _shots[i][0]:
			shot = i
	var data: Array = _shots[shot]
	var cut: bool = _shot < 0 or _shots[_shot][1] != data[1]
	_shot = shot
	var ease_in := 1.0 if cut else 1.0 - exp(-1.6 * delta)
	_angle = lerpf(_angle, data[2], ease_in)
	_tilt = lerpf(_tilt, data[3], ease_in)
	_distance = lerpf(_distance, data[4], ease_in)
	if cut:
		_side = _sunny_side(creature)
	var middle := creature.rig.pose[0].origin.lerp(creature.eye_point(), 0.5)
	_focus = (
		middle
		if cut
		else Vector3(middle.x, lerpf(_focus.y, middle.y, 1.0 - exp(-6.0 * delta)), middle.z)
	)
	var behind := creature.motor.heading + _angle * _side
	_yaw = behind if cut else lerp_angle(_yaw, behind, 1.0 - exp(-3.0 * delta))
	var turn := Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _tilt)
	var at := _focus + turn * Vector3.BACK * _distance
	at.y = maxf(at.y, _ground.height_at(at.x, at.z) + 0.4)
	_camera.position = at
	_camera.look_at(_focus)


func _update_label() -> void:
	var creature := _creatures[_current]
	_label.text = (
		"%s\n%s, %.1f m/s, souffle %d %%, air %d %%"
		% [
			_shots[maxi(_shot, 0)][5],
			_state_name(creature),
			maxf(creature.motor.speed, creature.motor.airspeed if creature.motor.flying else 0.0),
			roundi(creature.motor.breath * 100.0),
			roundi(creature.motor.lungs * 100.0),
		]
	)
