extends Node
## Suite du parcours automatique (`--autoplay`) dans le monde ouvert, appelée par `_end_tour` de
## `open_world.gd` : une entrée dans l'eau et une plongée, une course à travers un recentrage, puis
## la nuit. Même fenêtre, même vie. Rien d'ici ne tourne pour un joueur.
##
## Une image n'est écrite qu'une fois son fait constaté dans le jeu (`moves`, profondeur du corps et
## de l'œil, heure). Sinon la ligne `OPEN TOUR: <image> MISSED` dit pourquoi, et `scripts/tour.sh`,
## qui attend ces noms (`STEPS`), rend l'étape « non vue ».
##
## Ce que ce pilote force, et rien d'autre : la place du corps (`travel`, au sec, comme au réveil),
## l'heure, vers l'avant (`force_hour`), et les besoins, qui ne baissent plus (`set_untouchable`).
## L'entrée dans l'eau, la nage, la plongée et la course passent par les touches.

const SHOTS: Array[String] = ["14-surface", "15-sous-l-eau", "16-recentrage", "17-nuit"]
## Au-delà, les étapes qui restent sont manquées (s).
const PATIENCE := 170.0
## Heures de la règle : 0 à 1 le jour, 1 à 2 le soir, 2 à 3 la nuit.
const DAY := 0.5
const NIGHTFALL := 1.97
const NIGHT := 2.3
## Le recentrage se joue sur cette course, moitié avant, moitié après (m).
const RUN := 90.0
## L'eau cherchée : à cette distance au plus (m), profonde de tant (m), à tant de nage du bord (m).
const FAR := 40000.0
const DEEP := 3.5
const SWIM := 45
## Départ à pied, avant le bord de l'eau (m).
const RUN_UP := 9
## Profondeur du corps sous la surface pour que la plongée compte (m).
const SUNK := 1.0

## D'où l'on regarde, en radians depuis le dos du corps, et la touche qui le mène alors tout droit.
const BACK: Array = [0.0, "swim_up"]
const SIDE: Array = [PI / 2.0, "swim_right"]

var _world: Node3D
var _folder := ""
var _began := 0
## La place au sec d'où l'on entre dans l'eau.
var _dry := Vector2.ZERO
var _heading := 0.0
var _view := BACK
var _pitch := -0.2
## La touche d'avancer est tenue.
var _going := false
## Les autres touches tenues.
var _keys := {}


func _init(world: Node3D, folder: String) -> void:
	_world = world
	_folder = folder


func run() -> void:
	_began = Time.get_ticks_msec()
	# L'image d'un parcours d'avant ne doit pas passer pour celle-ci.
	for title in SHOTS:
		if FileAccess.file_exists(_path(title)):
			DirAccess.remove_absolute(_path(title))
	_world._life._sim.call("set_untouchable", true)
	get_tree().process_frame.connect(_steer)
	await _swim()
	await _cross_origin()
	await _fall_night()
	get_tree().process_frame.disconnect(_steer)
	_let_go()
	print("OPEN TOUR: end, %.0f s" % _spent())


# --- Les étapes ---


## Une course qui passe la limite où le jeu rapproche l'origine. Compter l'origine un pas plus loin
## met cette limite à portée : c'est ensuite le jeu, et lui seul, qui recentre.
func _cross_origin() -> void:
	var title := SHOTS[2]
	var source: Object = _world.land.ground.source
	var line := crossing(source, _here(), _world.STEP, _world.LEASH)
	if line.is_empty():
		_miss(title, "no dry and even line across the edge")
		return
	var way: Vector2 = line["way"]
	await _go_to(line["at"], atan2(way.x, way.y))
	_world.shift_origin(Vector2i(-way))
	var before: int = _world.moves
	_going = true
	_press("creature_run", true)
	var last := _here()
	var leap := 0.0
	var since := Time.get_ticks_msec()
	while _world.moves == before and Time.get_ticks_msec() - since < 35000:
		await get_tree().process_frame
		leap = maxf(leap, _here().distance_to(last))
		last = _here()
	var moved: bool = _world.moves > before
	for i in 45:
		await get_tree().process_frame
		leap = maxf(leap, _here().distance_to(last))
		last = _here()
	var able: RefCounted = _world.player.motor
	var off: float = able.height - _world.land.ground.height(able.position.x, able.position.y)
	var told := (
		"%d move(s), longest step %.2f m, %.2f m off the ground"
		% [_world.moves - before, leap, off]
	)
	# Un corps court à moins de 1 m par image, même lente : au-delà, il a sauté avec l'origine.
	if not moved:
		_miss(title, "the origin never moved, " + told)
	elif leap > 3.0 or absf(off) > 3.0:
		_miss(title, "the body jumped with the origin, " + told)
	else:
		await _shot(title, told)
	_let_go()


## À pied jusque dans l'eau, puis à la nage, puis dessous.
func _swim() -> void:
	var shore := await _find_shore()
	if shore.is_empty():
		_miss(SHOTS[0], "no water to enter on foot within %.0f km" % (FAR / 1000.0))
		_miss(SHOTS[1], "no water")
		return
	_wait_for_hour(DAY)
	await _go_to(shore["at"], shore["heading"])
	var dry := _depth() <= 0.0
	_going = true
	_press("creature_run", true)
	var able: RefCounted = _world.player.motor
	await _until(func() -> bool: return able.swimming and _depth() > DEEP * 0.8, 30.0)
	_press("creature_run", false)
	_view = SIDE
	await _wait(1.6)
	var told := "%.1f m of water, swimming %s, hour %.2f" % [_depth(), able.swimming, _hour()]
	if not dry:
		_miss(SHOTS[0], "the body did not start on dry ground")
	elif not able.swimming or able.under:
		_miss(SHOTS[0], "not swimming at the surface, " + told)
	else:
		await _shot(SHOTS[0], told)
	_press("creature_crouch", true)
	await _until(func() -> bool: return able.under and _sunk() > SUNK, 12.0)
	# L'œil suit le corps sous l'eau en une demi-seconde.
	await _wait(1.0)
	var eye: Vector3 = _world.land.walker.camera.global_position
	var below: float = _top(Vector2(eye.x, eye.z)) - eye.y
	told = "body %.1f m under, eye %.1f m under, %.1f m of water" % [_sunk(), below, _depth()]
	if able.under and _sunk() > SUNK and below > 0.0:
		await _shot(SHOTS[1], told)
	else:
		_miss(SHOTS[1], told)
	_let_go()


## La nuit tombe d'elle-même là où la course a fini, un sol nu et sec, puis l'heure avance jusqu'à
## son milieu. L'œil bas, vers le ciel.
func _fall_night() -> void:
	var title := SHOTS[3]
	if _depth() > 0.0:
		await _go_to(_dry, _heading)
	_wait_for_hour(NIGHTFALL)
	await _until(func() -> bool: return _world._life.now.get("night", false), 8.0)
	var fell: bool = _world._life.now.get("night", false)
	_wait_for_hour(NIGHT)
	_view = SIDE
	_pitch = 0.3
	await _wait(4.0)
	var dark: float = _world._light.night
	var told := "hour %.2f, darkness %.2f, moon %.2f" % [_hour(), dark, _moon()]
	if not fell or _hour() < 2.05 or _hour() > 2.8 or dark < 0.9:
		_miss(title, "it is not night, " + told)
	else:
		await _shot(title, told)


# --- Où aller ---


## Une rive où entrer à pied, le plus près d'ici : `at` et `heading` du départ ; vide si aucune.
func _find_shore() -> Dictionary:
	var source: Object = _world.land.ground.source
	var here := _here()
	var lakes := by_distance(source.call("lakes"), here)
	for lake: Dictionary in lakes:
		if lake["gap"] > FAR or _spent() > PATIENCE:
			break
		var found := shore_of(source, lake)
		await get_tree().process_frame
		if not found.is_empty():
			print(
				(
					"OPEN TOUR: shore %.0f m away, %d m of swim"
					% [found["at"].distance_to(here), found["swim"]]
				)
			)
			_dry = found["at"]
			return found
	return {}


## Les lacs, le plus proche d'abord ; `gap` : du point à leur étendue (m).
static func by_distance(lakes: Array, from: Vector2) -> Array:
	for lake: Dictionary in lakes:
		var half := Vector2(lake["size"]) * 24.0
		var middle := Vector2(lake["corner"]) * 48.0 + half
		lake["gap"] = ((from - middle).abs() - half).max(Vector2.ZERO).length()
	lakes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["gap"] < b["gap"])
	return lakes


## Dans ce lac, l'eau profonde la plus proche d'un bord où l'on marche : du sec sans talus, puis une
## eau qui se creuse et reste profonde au-delà.
static func shore_of(source: Object, lake: Dictionary) -> Dictionary:
	var level: float = lake["level"]
	var best := {}
	var least := SWIM + 1
	var step := Vector2i.ONE * maxi(1, maxi(lake["size"].x, lake["size"].y) / 16)
	for y in range(0, lake["size"].y + 1, step.y):
		for x in range(0, lake["size"].x + 1, step.x):
			var spot := Vector2(Vector2i(lake["corner"]) + Vector2i(x, y)) * 48.0
			if level - _height(source, spot) < DEEP:
				continue
			for k in 12:
				var out := Vector2.from_angle(TAU * k / 12.0)
				var far := 1
				while far < least and _height(source, spot + out * far) < level:
					far += 1
				if far >= least or not _walkable(source, spot + out * far, out, level):
					continue
				if not _stays_deep(source, spot, -out, level):
					continue
				least = far
				best = {
					"at": spot + out * (far + RUN_UP), "heading": atan2(-out.x, -out.y), "swim": far
				}
	return best


static func _walkable(source: Object, edge: Vector2, out: Vector2, level: float) -> bool:
	var last := level
	for back in range(1, RUN_UP + 4):
		var tall := _height(source, edge + out * back)
		if tall < level + 0.02 or absf(tall - last) > 0.45:
			return false
		last = tall
	return true


static func _stays_deep(source: Object, spot: Vector2, way: Vector2, level: float) -> bool:
	for ahead in range(4, 32, 4):
		if level - _height(source, spot + way * ahead) < DEEP * 0.7:
			return false
	return true


## La course droite la plus unie, longue de `run`, qui coupe
## en son milieu une limite de recentrage : `at` et
## `way` (un axe). L'origine comptée un pas (`step`) derrière, le jeu recentre à `leash` mètres.
static func crossing(
	source: Object, from: Vector2, step: float, leash: float, run := RUN
) -> Dictionary:
	var lakes: Array = by_distance(source.call("lakes"), from)
	var near := lakes.filter(func(lake: Dictionary) -> bool: return lake["gap"] < 4000.0)
	var best := {}
	var least := 0.35
	for axis in 2:
		for sign: float in [-1.0, 1.0]:
			var way := Vector2.ZERO
			way[axis] = sign
			# À reculons de la limite : `at` est du côté dont `travel` fait l'origine la plus proche.
			var edge := roundf(from[axis] / step) * step - sign * (step - leash)
			for k in range(-20, 21):
				var middle := from
				middle[axis] = edge
				middle[1 - axis] += k * 30.0
				var rough := _roughness(source, middle, way, near, run)
				if rough < least:
					least = rough
					best = {"at": middle - way * run * 0.5, "way": way}
	return best


## Le plus fort dénivelé par mètre le long de la course ; infini si elle touche l'eau.
static func _roughness(
	source: Object, middle: Vector2, way: Vector2, lakes: Array, run: float
) -> float:
	var worst := 0.0
	var last := _height(source, middle - way * run * 0.5)
	var steps := ceili(run / 3.0)
	for i in range(1, steps + 1):
		var at := middle + way * run * (float(i) / steps - 0.5)
		var tall := _height(source, at)
		worst = maxf(worst, absf(tall - last) / (run / steps))
		last = tall
		if tall < 0.5:
			return INF
		for lake: Dictionary in lakes:
			var corner := Vector2(lake["corner"]) * 48.0
			if (
				Rect2(corner, Vector2(lake["size"]) * 48.0).has_point(at)
				and tall < lake["level"] + 0.3
			):
				return INF
	return worst


static func _height(source: Object, at: Vector2) -> float:
	return source.call("height_mm", int(at.x * 1000.0), int(at.y * 1000.0)) / 1000.0


# --- Le corps ---


## Pose le corps au repos, à une place du monde (m), les touches relâchées.
func _go_to(at: Vector2, heading: float) -> void:
	_let_go()
	_heading = heading
	_view = BACK
	_pitch = -0.2
	await _world.travel(at, heading)
	await _wait(1.0)


## Le regard et la marche, avant chaque image du jeu : le corps va tout droit, vu de `_view`.
func _steer() -> void:
	if not _world.is_open:
		return
	_world._camera.yaw = _heading + PI + _view[0]
	_world._camera.pitch = _pitch
	_world._camera._looked = 0.0
	for told: Array in [BACK, SIDE]:
		_press(told[1], _going and told[1] == _view[1])


func _press(action: String, down: bool) -> void:
	if _keys.get(action, false) == down:
		return
	_keys[action] = down
	if down:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _let_go() -> void:
	_going = false
	for action: String in _keys:
		_press(action, false)


## Place du corps dans le monde (m).
func _here() -> Vector2:
	return Vector2(_world.place_mm()) / 1000.0


func _top(at: Vector2) -> float:
	return _world._water_over(at)


## Eau sous le corps, du fond à la surface (m) ; 0 au sec.
func _depth() -> float:
	var at: Vector2 = _world.player.motor.position
	return maxf(_top(at) - _world.land.ground.height(at.x, at.y), 0.0)


## Du corps à la surface au-dessus de lui (m) ; négatif au sec.
func _sunk() -> float:
	var able: RefCounted = _world.player.motor
	return _top(able.position) - able.height


# --- L'heure et l'image ---


func _hour() -> float:
	return _world._life.hour()


func _moon() -> float:
	var sky: Node = _world._light.sky
	return (
		sky.moon_light(sky.moon_age(_world._seed, _world._light.day), _hour())
		if sky != null
		else -1.0
	)


## L'heure ne fait qu'avancer : passée, elle reste celle du jeu.
func _wait_for_hour(hour: float) -> void:
	if _hour() < hour:
		_world._life._sim.call("force_hour", hour)


func _spent() -> float:
	return (Time.get_ticks_msec() - _began) / 1000.0


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _until(done: Callable, patience: float) -> void:
	var since := Time.get_ticks_msec()
	while (
		not done.call()
		and Time.get_ticks_msec() - since < patience * 1000.0
		and _spent() < PATIENCE
	):
		await get_tree().process_frame


func _path(title: String) -> String:
	return _folder.path_join(title + ".png")


func _miss(title: String, why: String) -> void:
	print("OPEN TOUR: %s MISSED at %.0f s: %s" % [title, _spent(), why])


func _shot(title: String, told: String) -> void:
	if _world._life.now.get("over", false):
		_miss(title, "the body is dead")
		return
	await RenderingServer.frame_post_draw
	var code := get_viewport().get_texture().get_image().save_png(_path(title))
	print("OPEN TOUR: %s %s at %.0f s: %s" % [title, error_string(code), _spent(), told])
