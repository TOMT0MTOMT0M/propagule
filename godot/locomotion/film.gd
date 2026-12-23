extends "res://locomotion/locomotion_proof.gd"
## Film de la créature reliée : pilote et caméra scénarisés par-dessus la scène de preuve.
## Lancer avec `--write-movie` et `--fixed-fps 30` ; la scène se ferme seule à la fin.
## Option `--cut=gaits` : le quadrupède seul, de profil, 4 s au pas, 4 s au trot, 4 s au galop.
## Option `--cut=others` : échasses, chapelet et dalle, que le film ne montre pas.
## Option `--cut=rest` : quadrupède, dalle et échasses qui s'arrêtent, attendent, se retournent ; le
## titre compte les pas entendus (`footfall`) du corps filmé.
## Option `--cut=meal` : quadrupède, échasses et dalle mangent puis boivent, tête de profil puis
## corps entier, puis le quadrupède recule vers une cible sous lui et renonce à une trop haute ;
## le titre donne le dernier signal `fed` et l'écart de la bouche à sa cible. Le journal (`MESURE`)
## donne genou, segments et glissement des pattes avant, et ce qui sépare les organes de la tête de
## la vue sur la bouche.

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

## début, corps, nourriture, caméra (0 tête de profil, 1 corps entier), titre, place de la cible
## (devant la bouche, sous le corps, trop haut) ; un repas commence quand le corps, la nourriture ou
## la place change.
const MEAL := [
	[0.0, 0, &"tendre", 0, "Quadrupède, broute", "ahead"],
	[4.5, 0, &"tendre", 1, "Quadrupède, broute", "ahead"],
	[7.0, 0, &"eau", 0, "Quadrupède, boit", "ahead"],
	[10.5, 0, &"eau", 1, "Quadrupède, boit", "ahead"],
	[13.0, 5, &"chair", 0, "Échasses, arrachent", "ahead"],
	[18.5, 5, &"chair", 1, "Échasses, arrachent", "ahead"],
	[23.0, 5, &"eau", 1, "Échasses, boivent", "ahead"],
	[28.3, 5, &"eau", 0, "Échasses, boivent", "ahead"],
	[34.0, 4, &"dur", 0, "Dalle, mâche dur", "ahead"],
	[38.5, 4, &"dur", 1, "Dalle, mâche dur", "ahead"],
	[41.0, 4, &"eau", 0, "Dalle, boit", "ahead"],
	[44.5, 4, &"eau", 1, "Dalle, boit", "ahead"],
	[47.0, 0, &"tendre", 1, "Quadrupède, cible sous le corps", "under"],
	[55.0, 0, &"dur", 1, "Quadrupède, cible inaccessible", "high"],
]
## Gros plan de chaque corps : angle depuis le cap, hauteur de la caméra. La dalle se voit de trois
## quarts avant et d'en haut, sinon sa patte cache la bouche.
const MEAL_CLOSE := {0: [1.45, -0.08], 5: [1.25, -0.06], 4: [0.55, -0.4]}
## Secondes avant la fin d'un repas où le geste est arrêté.
const MEAL_STOP := 0.7

var _shots := SHOTS
var _end := 30.0
var _shot := -1
var _side := 1.0
var _angle := 0.0
var _along := 0.5
var _jumped := -1
var _heard := 0
var _meal := -1
var _meal_spot := Vector3.ZERO
var _last_fed := "-"
## Mesures du repas en cours.
var _tally := {}
var _food := MeshInstance3D.new()
var _puddle := MeshInstance3D.new()
## Ce qui porte une cible trop haute.
var _post := MeshInstance3D.new()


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
	elif OS.get_cmdline_user_args().has("--cut=meal"):
		_shots = MEAL
		_end = 63.0
	await super._ready()
	for creature in _creatures:
		creature.rig.footfall.connect(_hear.bind(creature))
		creature.fed.connect(_on_fed.bind(creature))
	if _shots == MEAL:
		_build_food()
	_camera.fov = 40.0
	_label.position = Vector2(56, 44)
	_label.add_theme_font_size_override("font_size", 34)


func _hear(_at: Vector3, _up: Vector3, _heading: float, _size: float, creature: Creature) -> void:
	_heard += int(creature == _creatures[_current])


func _on_fed(step: StringName, _at: Vector3, creature: Creature) -> void:
	if creature == _creatures[_current]:
		_last_fed = step
		print("MEAL %5.2f %s %s gap=%.3f" % [_time, creature.title, step, creature.rig.mouth_gap])


## Une touffe de brins et une petite plaque d'eau : des cibles qui se voient.
func _build_food() -> void:
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.10, 0.22, 0.26, 0.85)
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.roughness = 0.05
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.02
	disc.material = water
	_puddle.mesh = disc
	add_child(_puddle)
	add_child(_food)
	var post := CylinderMesh.new()
	post.top_radius = 0.03
	post.bottom_radius = 0.03
	post.height = 1.0
	_post.mesh = post
	_post.visible = false
	add_child(_post)


## La touffe (ou le morceau de chair), à l'échelle du corps ; sa cible est aux deux tiers.
func _grow_food(kind: StringName, high: float) -> Mesh:
	var matter := StandardMaterial3D.new()
	matter.albedo_color = Color(0.42, 0.07, 0.05) if kind == &"chair" else Color(0.30, 0.62, 0.10)
	if kind == &"dur":
		matter.albedo_color = Color(0.45, 0.33, 0.12)
	matter.roughness = 0.7
	if kind == &"chair":
		var lump := SphereMesh.new()
		lump.radius = high * 0.8
		lump.height = high * 1.3
		lump.material = matter
		return lump
	var tuft := SurfaceTool.new()
	tuft.begin(Mesh.PRIMITIVE_TRIANGLES)
	matter.cull_mode = BaseMaterial3D.CULL_DISABLED
	tuft.set_material(matter)
	var random := RandomNumberGenerator.new()
	random.seed = 5
	for i in 90:
		var root := Vector3(random.randfn(), 0.0, random.randfn()) * high * 0.3
		var tip := root + Vector3(random.randfn() * 0.4, 1.0, random.randfn() * 0.4) * high
		var wide := Vector3.RIGHT.rotated(Vector3.UP, random.randf() * PI) * high * 0.09
		for corner: Vector3 in [root - wide, root + wide, tip]:
			tuft.set_normal(Vector3.UP)
			tuft.add_vertex(corner)
	return tuft.commit()


## Le repas du corps filmé : la cible est posée, et le corps s'y place seul.
func _serve(creature: Creature) -> void:
	var shot := _shot_at(_time)
	var kind: StringName = _shots[shot][2]
	var meal := _first_shot(shot)
	if meal != _meal:
		_report()
		_meal = meal
		_lay(creature, kind, _shots[shot][5])
	# La première image est posée en GDScript, avant que la pose Rust ne prenne le relais.
	if _frames > 2:
		_measure(creature)
	var over := _end
	for i in range(shot, _shots.size()):
		if _first_shot(i) != meal:
			over = _shots[i][0]
			break
	if _time < over - MEAL_STOP:
		creature.feed(kind, _meal_spot)
	else:
		creature.stop_feeding()
	creature.wish = creature.feed_step()
	creature.wish_speed = pace_of(creature, "slow")


## Le premier plan du repas dont `shot` fait partie.
func _first_shot(shot: int) -> int:
	var same := func(i: int) -> bool:
		return [1, 2, 5].all(func(k: int) -> bool: return _shots[i][k] == _shots[shot][k])
	while shot > 0 and same.call(shot - 1):
		shot -= 1
	return shot


func _lay(creature: Creature, kind: StringName, place: String) -> void:
	var drinking := kind == &"eau"
	var hip := creature.plan.hip_height
	var high := hip * 0.28
	var rest := creature.rig.mouth_rest - creature.plan.center
	var off := rest.z + hip * (0.1 if place == "ahead" else 0.25)
	if place == "under":
		off = 0.1 * hip
	var spot := Basis(Vector3.UP, creature.motor.heading) * Vector3(0.0, 0.0, off)
	spot += Vector3(creature.motor.position.x, 0.0, creature.motor.position.y)
	spot.y = _ground.height_at(spot.x, spot.z)
	_food.visible = not drinking
	_puddle.visible = drinking
	_post.visible = place == "high"
	if place == "high":
		_post.position = spot + Vector3.UP * hip * 1.3
		_post.scale = Vector3(1.0, hip * 2.6, 1.0)
		spot.y += hip * 2.6
	if drinking:
		_puddle.position = spot + Vector3.UP * 0.012
		_puddle.scale = Vector3(1.0, 1.0, 1.0) * hip * 0.35
		_puddle.scale.y = 1.0
		_meal_spot = spot + Vector3.UP * 0.025
	else:
		_food.mesh = _grow_food(kind, high)
		_food.position = spot
		_meal_spot = spot + Vector3.UP * high * 0.7
	_tally = {
		"title": "%s (%s)" % [creature.title, kind],
		"from": creature.motor.position,
		"far": 0.0,
		"heard": _heard,
		"knee": INF,
		"held": INF,
		"transit": INF,
		"ankle": INF,
		"slip": 0.0,
		"ray": INF,
		"sight": INF,
		"spots": {},
	}
	print("MEAL %5.2f %s %s %s target=%s" % [_time, creature.title, kind, place, _meal_spot])
	print("MEAL feed_spot=%s" % creature.feed_spot(_meal_spot))


## Ce que montre la pose affichée : pattes avant, pieds, organes de la tête.
func _measure(creature: Creature) -> void:
	var plan := creature.plan
	var shown := creature.rig.shown
	if shown.is_empty():
		return
	_tally.far = maxf(_tally.far, creature.motor.position.distance_to(_tally.from))
	var weight := creature.rig.mouth_weight
	for i in plan.legs.size():
		var leg := plan.legs[i]
		var paw := shown[leg.paw].origin
		var old: Vector3 = _tally.spots.get(i, Vector3.INF)
		var down := _planted(creature, i)
		if down and old != Vector3.INF:
			_tally.slip = maxf(_tally.slip, paw.distance_to(old))
		_tally.spots[i] = paw if down else Vector3.INF
		if leg.girdle != plan.girdles.size() - 1 or plan.girdles.size() < 2:
			continue
		var floor_at := _ground.height_at(paw.x, paw.z)
		var joints := [shown[leg.upper].origin, shown[leg.lower].origin]
		if leg.metapod >= 0:
			joints.append(shown[leg.metapod].origin)
			_tally.ankle = minf(_tally.ankle, (joints[2].y - floor_at) / plan.hip_height)
		joints.append(paw)
		_tally.knee = minf(_tally.knee, (joints[1].y - floor_at) / plan.hip_height)
		for k in joints.size() - 1:
			var bone: Vector3 = joints[k] - joints[k + 1]
			var angle := rad_to_deg(atan2(absf(bone.y), Vector2(bone.x, bone.z).length()))
			if weight >= 0.99:
				_tally.held = minf(_tally.held, angle)
			elif weight > 0.0:
				_tally.transit = minf(_tally.transit, angle)
	# Tête basse avant la descente, un organe au repos peut déjà frôler une pente : à part.
	if weight <= 0.05:
		return
	var mouth := creature.rig.mouth_at
	for i in plan.carried:
		if plan.bones[i].parent != plan.head or i == plan.mast:
			continue
		var bone := plan.bones[i]
		var from := shown[i].origin
		var tip := from + shown[i].basis.y.normalized() * bone.length()
		_tally.ray = minf(_tally.ray, tip.y - bone.radius_tail - _ground.height_at(tip.x, tip.z))
		if weight >= 0.99:
			var near := Geometry3D.get_closest_points_between_segments(
				mouth, _camera.position, from.lerp(tip, 0.1), tip
			)
			_tally.sight = minf(_tally.sight, near[0].distance_to(near[1]) - bone.radius_tail)


func _planted(creature: Creature, leg: int) -> bool:
	if creature.rig.rust == null:
		return creature.rig.feet[leg].planted
	var feet: Array = creature.rig.rust.call("feet")
	return feet[leg]["planted"]


func _report() -> void:
	if _tally.is_empty():
		return
	print(
		(
			"MESURE %s : genou avant %.0f %% et cheville %.0f %% de la hanche, segment avant %.0f° tenu"
			% [_tally.title, _tally.knee * 100.0, _tally.ankle * 100.0, _tally.held]
		),
		(
			" (%.0f° en chemin), glissement %.1f mm par image,"
			% [_tally.transit, _tally.slip * 1000.0]
		),
		" %d pas, déplacement %.2f m," % [_heard - _tally.heard, _tally.far],
		" organe au sol %.3f m, organe à la vue %.3f m" % [_tally.ray, _tally.sight]
	)


func _meal_camera(delta: float) -> void:
	var creature := _creatures[_current]
	var shot := _shot_at(_time)
	var cut := _shot != shot
	if _shot < 0 or _shots[_shot][1] != _shots[shot][1]:
		_side = _sunny_side(creature)
		_last_fed = "-"
	_shot = shot
	var plan := creature.plan
	var skull := plan.bones[plan.head].length()
	var close: bool = _shots[shot][3] == 0
	# Une pose qui ne dit pas encore où est la bouche : on cadre sur les yeux.
	var mouth := creature.rig.mouth_at
	if mouth == Vector3.ZERO:
		mouth = creature.eye_point()
	var goal := mouth.lerp(creature.eye_point(), 0.5)
	if not close:
		goal = creature.rig.pose[0].origin.lerp(_meal_spot, 0.4)
	_focus = goal if cut else _focus.lerp(goal, 1.0 - exp(-4.0 * delta))
	var far := (
		maxf(skull * 4.5, plan.hip_height * 1.7) if close else maxf(plan.hip_height * 3.6, 3.6)
	)
	var view: Array = MEAL_CLOSE[_shots[shot][1]] if close else [1.25, -0.16]
	_yaw = creature.motor.heading + _side * view[0]
	var turn := Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, view[1])
	var at := _focus + turn * Vector3.BACK * far
	at.y = maxf(at.y, _ground.height_at(at.x, at.z) + 0.25)
	_camera.position = at
	_camera.look_at(_focus)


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
		_report()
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
	if _shots == MEAL:
		_serve(creature)
		return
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
	if _shots == MEAL:
		creature.stop_feeding()
		return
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
	if _shots == MEAL:
		_meal_camera(delta)
		return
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
	if _shots == MEAL:
		var gap := _creatures[_current].rig.mouth_gap
		var shown := "-" if not is_finite(gap) else "%.1f cm" % (gap * 100.0)
		_label.text = (
			"%s\nfed : %s, écart de la bouche : %s" % [_shots[_shot_at(_time)][4], _last_fed, shown]
		)
		return
	var able := _creatures[_current].motor
	_label.text = (
		"%s\n%.1f m/s, souffle %d %%"
		% [_shots[_shot_at(_time)][7], able.speed, roundi(able.breath * 100.0)]
	)
	if _shots == REST:
		_label.text += "\npas entendus : %d" % _heard
