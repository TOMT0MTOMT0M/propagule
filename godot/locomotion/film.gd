extends "res://locomotion/locomotion_proof.gd"
## Film de la créature reliée : pilote et caméra scénarisés par-dessus la scène de preuve.
## Lancer avec `--write-movie` et `--fixed-fps 30` ; la scène se ferme seule à la fin.
## Option `--cut=gaits` : le quadrupède seul, de profil, 4 s au pas, 4 s au trot, 4 s au galop.
## Option `--cut=others` : échasses, chapelet et dalle, que le film ne montre pas.
## Option `--cut=rest` : quadrupède, dalle et échasses qui s'arrêtent, attendent, se retournent ; le
## titre compte les pas entendus (`footfall`) du corps filmé.

const WARMUP := 2.0
## début, corps, allure, caméra (angle depuis le cap, hauteur, distance), point visé (0 croupe,
## 1 tête), titre. Un saut part `JUMP_AFTER` secondes après le début des plans « saut ».
const JUMP_AFTER := 0.7
const SHOTS := [
	[0.0, 0, "walk", 1.75, -0.16, 5.0, 0.45, "Quadrupède, au pas"],
	[3.5, 0, "walk", 1.15, -0.10, 2.3, 0.75, "Épaule et tête"],
	[6.0, 0, "walk", 2.35, -0.12, 2.4, 0.05, "Hanche et croupe"],
	[8.5, 0, "trot", 1.75, -0.16, 5.2, 0.45, "Quadrupède, au trot"],
	[11.0, 0, "gallop", 1.65, -0.16, 5.6, 0.45, "Quadrupède, au galop"],
	[14.0, 0, "trot", 1.45, -0.10, 5.6, 0.45, "Quadrupède, saut"],
	[16.0, 1, "walk", 1.60, -0.10, 5.2, 0.40, "Bipède, à la marche"],
	[18.5, 1, "gallop", 1.60, -0.12, 5.8, 0.40, "Bipède, à la course"],
	[21.0, 1, "trot", 1.30, -0.10, 5.8, 0.40, "Bipède, saut"],
	[23.0, 2, "walk", 1.10, -0.34, 4.4, 0.45, "Six pattes, lentement"],
	[25.5, 2, "gallop", 1.60, -0.28, 4.8, 0.45, "Six pattes, vite"],
	[28.0, 2, "trot", 1.30, -0.16, 5.0, 0.45, "Six pattes, saut"],
]
const GAITS := [
	[0.0, 0, "walk", 1.57, -0.07, 5.6, 0.45, "Quadrupède, au pas"],
	[4.0, 0, "trot", 1.57, -0.07, 5.8, 0.45, "Quadrupède, au trot"],
	[8.0, 0, "gallop", 1.57, -0.07, 6.2, 0.45, "Quadrupède, au galop"],
]
## Les corps que le film ne montre pas : échasses, chapelet, dalle (traces de la pose).
const OTHERS := [
	[0.0, 5, "walk", 1.60, -0.12, 6.0, 0.45, "Échasses, au pas"],
	[3.5, 5, "gallop", 1.60, -0.12, 6.5, 0.45, "Échasses, à la course"],
	[6.5, 5, "trot", 1.40, -0.10, 6.5, 0.45, "Échasses, saut"],
	[9.0, 6, "walk", 1.20, -0.30, 4.6, 0.45, "Chapelet, lentement"],
	[12.5, 6, "gallop", 1.60, -0.28, 5.0, 0.45, "Chapelet, vite"],
	[15.5, 6, "trot", 1.30, -0.16, 5.0, 0.45, "Chapelet, saut"],
	[18.0, 4, "walk", 1.60, -0.16, 5.2, 0.45, "Dalle, au pas"],
	[21.0, 4, "gallop", 1.60, -0.16, 5.6, 0.45, "Dalle, vite"],
]
## Arrêts et demi-tours : les pattes se rangent, puis ne bougent plus.
const REST := [
	[0.0, 0, "trot", 1.57, -0.07, 5.2, 0.45, "Quadrupède, au trot"],
	[2.0, 0, "stop", 1.57, -0.07, 4.2, 0.45, "Quadrupède, arrêté"],
	[7.0, 0, "slow", 1.30, -0.10, 4.6, 0.45, "Quadrupède, demi-tour"],
	[9.0, 0, "stop", 1.30, -0.10, 4.2, 0.45, "Quadrupède, arrêté"],
	[13.0, 4, "gallop", 1.57, -0.10, 5.0, 0.45, "Dalle, vite"],
	[15.0, 4, "stop", 1.57, -0.10, 4.2, 0.45, "Dalle, arrêtée"],
	[20.0, 5, "gallop", 1.57, -0.10, 6.0, 0.45, "Échasses, à la course"],
	[22.0, 5, "stop", 1.57, -0.10, 5.6, 0.45, "Échasses, arrêtées"],
]

var _shots := SHOTS
var _end := 30.0
var _shot := -1
var _side := 1.0
var _angle := 0.0
var _along := 0.5
var _jumped := -1
var _heard := 0


func _ready() -> void:
	_demo = true
	if OS.get_cmdline_user_args().has("--cut=gaits"):
		_shots = GAITS
		_end = 12.0
	elif OS.get_cmdline_user_args().has("--cut=others"):
		_shots = OTHERS
		_end = 24.0
	elif OS.get_cmdline_user_args().has("--cut=rest"):
		_shots = REST
		_end = 27.0
	await super._ready()
	for creature in _creatures:
		creature.rig.footfall.connect(_hear.bind(creature))
	_camera.fov = 40.0
	_label.position = Vector2(56, 44)
	_label.add_theme_font_size_override("font_size", 34)


func _hear(_at: Vector3, _up: Vector3, _heading: float, _size: float, creature: Creature) -> void:
	_heard += int(creature == _creatures[_current])


func _shot_at(time: float) -> int:
	var found := 0
	for i in _shots.size():
		if time >= _shots[i][0]:
			found = i
	return found


func _process(delta: float) -> void:
	_current = _shots[_shot_at(_time + delta)][1]
	super._process(delta)
	if _time >= _end:
		get_tree().quit()


func _pilot(creature: Creature, shot: int) -> void:
	creature.wish_speed = pace_of(creature, _shots[shot][2])
	var heading := 0.45 + 0.05 * _time
	if _shots == REST:
		heading = 0.45 + (PI if _shots[shot][7].ends_with("demi-tour") else 0.0)
	creature.wish = Vector2(sin(heading), cos(heading))
	if _shots[shot][2] == "stop":
		creature.wish = Vector2.ZERO


func _drive(creature: Creature, _delta: float) -> void:
	var shot := _shot_at(_time)
	_pilot(creature, shot)
	if _shots[shot][7].ends_with("saut") and _jumped != shot:
		if _time > _shots[shot][0] + JUMP_AFTER:
			_jumped = shot
			creature.jump()


## Les corps hors champ attendent, puis s'élancent un peu avant leur tour.
func _roam(index: int, _delta: float) -> void:
	var creature := _creatures[index]
	creature.wish = Vector2.ZERO
	var soon := _shot_at(_time + WARMUP)
	if _shots[soon][1] == index:
		_pilot(creature, soon)


func _look_around(index: int, _delta: float) -> void:
	var creature := _creatures[index]
	var way := creature.motor.forward().rotated(0.35 * sin(_time * 0.7 + index)) * 6.0
	creature.rig.look_target = creature.eye_point() + Vector3(way.x, -0.5, way.y)


func _move_camera(delta: float) -> void:
	var creature := _creatures[_current]
	for other in _creatures:
		other.visible = other == creature
	var shot := _shot_at(_time)
	var data: Array = _shots[shot]
	var cut: bool = _shot < 0 or _shots[_shot][1] != data[1]
	if cut:
		_side = _sunny_side(creature)
		creature.cry("call")
	var ease_in := 1.0 if cut else 1.0 - exp(-2.4 * delta)
	_shot = shot
	_angle = lerpf(_angle, data[3], ease_in)
	_tilt = lerpf(_tilt, data[4], ease_in)
	_distance = lerpf(_distance, data[5], ease_in)
	_along = lerpf(_along, data[6], ease_in)
	var middle := creature.rig.pose[0].origin.lerp(creature.eye_point(), _along)
	# Au sol la caméra colle au corps ; en hauteur elle amortit, pour que le saut se lise.
	_focus = Vector3(
		middle.x, middle.y if cut else lerpf(_focus.y, middle.y, 1.0 - exp(-2.5 * delta)), middle.z
	)
	_yaw = creature.motor.heading + _angle * _side
	var turn := Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _tilt)
	var at := _focus + Vector3.DOWN * 0.15 + turn * Vector3.BACK * _distance
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 6.0, at + Vector3.DOWN * 0.4)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit:
		at.y = maxf(at.y, hit.position.y + 0.5)
	_camera.position = at
	_camera.look_at(_focus + Vector3.DOWN * 0.15)


func _update_label() -> void:
	var able := _creatures[_current].motor
	_label.text = (
		"%s\n%.1f m/s, souffle %d %%"
		% [_shots[_shot_at(_time)][7], able.speed, roundi(able.breath * 100.0)]
	)
	if _shots == REST:
		_label.text += "\npas entendus : %d" % _heard
