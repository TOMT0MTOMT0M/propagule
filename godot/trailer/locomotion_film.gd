extends "res://locomotion/locomotion_proof.gd"
## Film de la marche procédurale : pilote et caméra scénarisés par-dessus la scène de preuve.
## Lancer avec `--write-movie` et `--fixed-fps 30` ; la scène se ferme seule à la fin.

const END := 33.0
const WARMUP := 2.0
const JUMP_SHOT := 4
## début, corps, nombre de Froude, caméra (angle depuis le cap, hauteur, distance), titre.
const SHOTS := [
	[0.0, 1, 0.16, 1.85, -0.27, 4.3, "Quadrupède, au pas"],
	[6.0, 1, 0.75, 2.05, -0.25, 4.5, "Quadrupède, au trot"],
	[10.5, 1, 9.0, 1.75, -0.24, 5.0, "Quadrupède, au galop"],
	[15.0, 1, 9.0, 2.45, -0.36, 5.4, "Quadrupède, virage"],
	[19.0, 1, 0.8, 1.35, -0.16, 5.0, "Quadrupède, saut"],
	[22.0, 0, 0.16, 2.1, -0.22, 4.4, "Bipède, à la marche"],
	[25.0, 0, 9.0, 1.8, -0.22, 4.8, "Bipède, à la course"],
	[28.0, 2, 0.035, 2.3, -0.46, 4.6, "Six pattes, lentement"],
	[30.5, 2, 9.0, 1.95, -0.42, 4.8, "Six pattes, vite"],
]
const SPAWN_HEADING := [2.4, 0.4, -1.9]

var _shot := -1
var _side := 1.0
var _angle := 0.0
var _jumped := false


func _ready() -> void:
	_demo = true
	_current = 1
	await super._ready()
	_camera.fov = 40.0


func _shot_at(time: float) -> int:
	var found := 0
	for i in SHOTS.size():
		if time >= SHOTS[i][0]:
			found = i
	return found


func _process(delta: float) -> void:
	if _creatures.size() < 3:
		return
	_current = SHOTS[_shot_at(_time + delta)][1]
	super._process(delta)
	if _time >= END:
		get_tree().quit()


func _pilot(creature: Creature, index: int, shot: int) -> void:
	var froude: float = SHOTS[shot][2]
	creature.wish_speed = minf(creature.rig.gait.speed_at(froude), creature.motor.top_speed)
	var heading: float = SPAWN_HEADING[index] + 0.04 * _time
	if index == 1:
		# Virage : un peu plus d'un demi-tour, qui ramène aussi vers le centre du terrain.
		heading += 3.4 * clampf((_time - 14.8) / 3.6, 0.0, 1.0)
	creature.wish = Vector2(sin(heading), cos(heading))


func _drive(creature: Creature, _delta: float) -> void:
	_pilot(creature, _current, _shot_at(_time))
	if not _jumped and _time > 20.0:
		_jumped = true
		creature.motor.jump()


## Les corps hors champ attendent, puis s'élancent un peu avant leur tour.
func _roam(index: int, _delta: float) -> void:
	var creature := _creatures[index]
	creature.wish = Vector2.ZERO
	var soon := _shot_at(_time + WARMUP)
	if SHOTS[soon][1] == index:
		_pilot(creature, index, soon)


func _look_around(index: int, _delta: float) -> void:
	var creature := _creatures[index]
	var way := creature.motor.forward().rotated(0.35 * sin(_time * 0.7 + index)) * 6.0
	creature.rig.look_target = creature.eye_point() + Vector3(way.x, -0.5, way.y)


func _move_camera(delta: float) -> void:
	var creature := _creatures[_current]
	for other in _creatures:
		other.visible = other == creature
	var shot := _shot_at(_time)
	var data: Array = SHOTS[shot]
	var middle := creature.rig.pose[0].origin.lerp(creature.eye_point(), 0.4)
	var jump_cut: bool = shot != _shot and shot == JUMP_SHOT
	var cut: bool = _shot < 0 or SHOTS[_shot][1] != data[1] or jump_cut
	if cut:
		_side = _sunny_side(creature)
		if jump_cut:
			# Jamais à contre-jour pendant le saut : le flanc vu est celui que le soleil éclaire.
			var lit := func(side: float) -> float:
				return cos(creature.motor.heading + data[3] * side - SUN_YAW)
			_side = 1.0 if lit.call(1.0) > lit.call(-1.0) else -1.0
		_angle = data[3]
		_tilt = data[4]
		_distance = data[5]
		_focus = middle
	_shot = shot
	var ease := 1.0 - exp(-1.6 * delta)
	_angle = lerpf(_angle, data[3], ease)
	_tilt = lerpf(_tilt, data[4], ease)
	_distance = lerpf(_distance, data[5], ease)
	# Au sol la caméra colle au corps ; en hauteur elle amortit, pour que le saut se lise.
	_focus.x = middle.x
	_focus.z = middle.z
	_focus.y = lerpf(_focus.y, middle.y, 1.0 - exp(-2.5 * delta))
	var goal := creature.motor.heading + _angle * _side
	_yaw = goal if cut else lerp_angle(_yaw, goal, 1.0 - exp(-2.2 * delta))
	var turn := Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _tilt)
	var at := _focus + turn * Vector3.BACK * _distance
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 6.0, at + Vector3.DOWN * 0.4)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit:
		at.y = maxf(at.y, hit.position.y + 0.5)
	_camera.position = at
	_camera.look_at(_focus)


func _build_label() -> void:
	super._build_label()
	_label.position = Vector2(56, 44)
	_label.add_theme_font_size_override("font_size", 38)


func _update_label() -> void:
	var creature := _creatures[_current]
	_label.text = "%s\n%.1f m/s" % [SHOTS[_shot_at(_time)][6], creature.motor.speed]
