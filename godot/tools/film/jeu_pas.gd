extends SceneTree
## Le joueur suivi de près dans le monde ouvert : le vrai jeu, ses vraies commandes, la règle de
## pente ; seule la caméra est à nous. Le corps est celui de `corps_film.gd`, dans une vie neuve.
## À lancer comme le dit `docs/technique/cameras-et-bancs.md` : par le jeton de fenêtre et avec un
## `APPDATA` à part, jamais celui de Tom.
##
##   godot --path godot --windowed --resolution 960x540 --fixed-fps 60 \
##     --script res://tools/film/jeu_pas.gd -- --plan=course --no-music --no-herds
##
##   --plan=depart      arrêté, puis ses premiers pas (7,3 s)
##   --plan=course      au pas dans l'herbe, puis lancé (défaut, 10,7 s)
##   --plan=sous-bois   en course vers les arbres, puis au pas dessous (10,7 s)
##   --lieu=<est>,<sud> d'où part le corps (m)       --cap=<boussole>  où il court (0 nord, 90 est)
##   --cote=1|-1        caméra à sa gauche (1) ou à sa droite (-1)      --hour=0.15
##   --blanc            essai sans fenêtre (`--headless`), sur le vrai sol et les vraies plantes,
##                      avec le vrai moteur du corps mais sans monde : il mesure tout ce qui n'est
##                      pas l'image, en quelques secondes. À faire avant de changer de lieu.
##
## Le plan est refusé (`FILM: FAIL <raison>`) si l'œil touche le sol ou une plante, si le corps
## n'avance pas, tombe à l'eau ou meurt. Écrit aussi `MARK <repère> <image>` : gestes, coupes.

const Take := preload("res://tools/film/prise.gd")
const Corps := preload("res://tools/film/corps_film.gd")
const WORLD := "res://world/open_world.tscn"
const RECORD := "user://film-joueur.sav.monde"
const STEP := 1536.0
const DT := 1.0 / 60.0
## Images entre l'ouverture du monde et `DEBUT` : lumière, exposition et étoffes se posent.
const SETTLE := 90
## Pause par image tant que le monde charge (ms) : moins de film perdu avant `DEBUT`.
const LOAD_PAUSE := 60
## Temps accordé à une répétition sans fenêtre (s) ; elle en prend 20 à 40.
const REHEARSAL := 100.0
## Marge avant et après l'utile (images).
const EDGE := 120
## Rayon au pied des arbustes (m, à l'échelle 1), par rang d'essence ; les autres sont des arbres.
const SHRUBS := {7: 1.0, 8: 0.4, 9: 1.6, 10: 1.4, 11: 1.3, 12: 0.6, 13: 1.6, 14: 0.5, 15: 0.4}

## `useful` : images entre les deux coupes ; `least` : chemin exigé (m) ; `fast`, `wooded` : il doit
## courir, passer sous les arbres.
## `deeds` : [instant (s, depuis DEBUT), allure (0 arrêt, 1 pas vif, 2 course), repère].
## `keys` : [instant, recul, écart à gauche, hauteur sur le sol, visée devant, visée haute, champ].
const PLANS := {
	"depart":
	{
		"at": Vector2(810.0, 24740.0),
		"cap": 240.0,
		"useful": 200,
		"least": 2.0,
		"deeds": [[4.0, 1, "marche"]],
		"keys":
		[
			[0.0, 2.2, 1.6, 0.78, 0.4, 0.50, 42.0],
			[2.0, 1.9, 1.4, 0.82, 0.4, 0.50, 42.0],
			[3.6, 2.0, 1.6, 1.00, 0.6, 0.50, 43.0],
			[5.4, 2.1, 1.9, 1.25, 0.7, 0.52, 41.0],
			[7.4, 2.2, 2.0, 1.45, 0.8, 0.55, 40.0],
		],
	},
	"course":
	{
		"at": Vector2(804.0, 24743.0),
		"cap": 240.0,
		"useful": 400,
		"least": 30.0,
		"fast": true,
		"deeds": [[-0.9, 1, ""], [3.4, 2, "course"]],
		"keys":
		[
			[0.0, 1.7, 3.3, 0.70, 0.2, 0.50, 41.0],
			[2.0, 1.8, 3.2, 0.68, 0.3, 0.50, 41.0],
			[4.2, 1.9, 2.6, 0.78, 0.6, 0.50, 42.0],
			[6.5, 1.9, 2.4, 0.95, 0.7, 0.50, 39.0],
			[8.7, 1.8, 2.2, 1.05, 0.7, 0.50, 38.0],
			[10.7, 1.8, 2.1, 1.10, 0.7, 0.50, 38.0],
		],
	},
	"sous-bois":
	{
		"at": Vector2(915.0, 24841.0),
		"cap": 235.0,
		"useful": 400,
		"least": 20.0,
		"fast": true,
		"wooded": true,
		"deeds": [[-1.2, 2, ""], [2.9, 1, "ralenti"]],
		"keys":
		[
			[0.0, 1.9, 1.9, 0.85, 0.6, 0.50, 40.0],
			[2.0, 1.9, 1.8, 0.85, 0.6, 0.50, 40.0],
			# Au-dessus des fougères (0,9 m) : plus bas, elles bouchent l'image.
			[3.4, 1.9, 1.6, 1.10, 0.7, 0.45, 41.0],
			[4.6, 1.8, 1.4, 1.40, 0.7, 0.40, 42.0],
			[8.7, 1.8, 1.4, 1.40, 0.7, 0.45, 43.0],
			[10.7, 1.8, 1.4, 1.35, 0.7, 0.50, 43.0],
		],
	},
}


## Où est l'œil à chaque image, à partir de la place du corps. Le cap est celui de la course, pas
## celui du corps : ses écarts ne font pas trembler l'image.
class Frame:
	var keys: Array
	var ahead := Vector2.UP
	var left := Vector2.LEFT
	var ground := Callable()
	var _eye_at := Vector2.INF
	var _aim_at := Vector2.INF
	var _floor := 0.0
	var _under := 0.0

	func look(t: float, body: Vector2, delta: float) -> Array:
		var k := along(t)
		var low: float = ground.call(body)
		if not _eye_at.is_finite():
			_eye_at = body
			_aim_at = body
			_floor = low
			_under = low
		# L'œil traîne un peu derrière l'élan, le regard moins.
		_eye_at = _eye_at.lerp(body, 1.0 - exp(-6.0 * delta))
		_aim_at = _aim_at.lerp(body, 1.0 - exp(-10.0 * delta))
		_floor = lerpf(_floor, low, 1.0 - exp(-4.0 * delta))
		var flat: Vector2 = _eye_at - ahead * k[1] + left * k[2]
		_under = lerpf(_under, maxf(_floor, ground.call(flat)), 1.0 - exp(-5.0 * delta))
		# Une main, pas un rail : un centimètre ou deux, très lent.
		var sway := Vector2(sin(t * 1.3), sin(t * 0.9 + 1.0)) * 0.015
		flat += left * sway.x
		var high := maxf(_under + k[3] + sway.y, ground.call(flat) + 0.3)
		var aim: Vector2 = _aim_at + ahead * k[4]
		return [Vector3(flat.x, high, flat.y), Vector3(aim.x, _floor + k[5], aim.y), k[6]]

	## La courbe passe par chaque clé, sans à-coup, arrêtée aux deux bouts.
	func along(t: float) -> Array:
		var last := keys.size() - 1
		if t <= keys[0][0]:
			return keys[0]
		if t >= keys[last][0]:
			return keys[last]
		var i := 0
		while keys[i + 1][0] < t:
			i += 1
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		var before: Array = keys[maxi(i - 1, 0)]
		var after: Array = keys[mini(i + 2, last)]
		var span: float = b[0] - a[0]
		var u: float = (t - a[0]) / span
		var out := [t]
		for n in range(1, 7):
			var from: float = (b[n] - before[n]) / (b[0] - before[0]) * span if i > 0 else 0.0
			var to: float = (after[n] - a[n]) / (after[0] - a[0]) * span if i + 1 < last else 0.0
			out.append(
				(
					(2.0 * u ** 3 - 3.0 * u * u + 1.0) * a[n]
					+ (u ** 3 - 2.0 * u * u + u) * from
					+ (3.0 * u * u - 2.0 * u ** 3) * b[n]
					+ (u ** 3 - u * u) * to
				)
			)
		return out


## Prend la place de la caméra du jeu : tout ce qui la lit après elle (herbe, bois, son, mise au
## point) voit donc notre œil, dans la même image.
class FilmCamera:
	extends "res://world/open_camera.gd"
	var frame: Frame
	var t := 0.0
	var course := 0.0
	var seen := []

	func follow(
		delta: float, player: Creature, _r: bool, _b: bool, _a: bool, _c: float, _j: float
	) -> void:
		yaw = course + PI
		var at := player.motor.position
		seen = frame.look(t, at, delta)
		_land.walker.global_position = Vector3(at.x, _land.ground.height(at.x, at.y), at.y)
		var camera: Camera3D = _land.walker.camera
		camera.global_transform = Transform3D(Basis.looking_at(seen[1] - seen[0]), seen[0])
		camera.fov = seen[2]


var _take: Take
var _options := {}
var _plan := {}
var _title := ""
var _frame := Frame.new()
var _ahead := Vector2.UP
var _course := 0.0
var _pace := 0
var _start := Vector2.ZERO
var _failed := false
## Relevés : vitesse la plus vive, garde de l'œil la plus courte au sol et aux plantes, instants.
var _fastest := 0.0
var _floor_gap := INF
var _plant_gap := INF
var _plant_when := 0.0
var _between := INF
var _between_when := 0.0
var _rush := 0.0
var _last_eye := Vector3.INF
var _wooded := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Ni graine ni lieu de naissance ici : la vie d'essai les porte.
	var rules := {
		"plan": ["choix"] + PLANS.keys(),
		"lieu": ["suite", 2, -1.0e6, 1.0e6],
		"cap": ["nombre", -360, 360],
		"cote": ["choix", "1", "-1"],
		"hour": Take.HOUR,
		"blanc": ["drapeau"],
	}
	_take = Take.new(self, rules.merged(Take.SCENERY))
	if _take.failed:
		return
	_options = _take.options
	_title = str(_options.get("plan", "course"))
	_plan = PLANS[_title]
	var at: Vector2 = _plan["at"]
	if _options.has("lieu"):
		var told := _take.numbers("lieu", [])
		at = Vector2(told[0], told[1])
	var cap := float(_options.get("cap", _plan["cap"]))
	_ahead = Vector2(sin(deg_to_rad(cap)), -cos(deg_to_rad(cap)))
	_course = atan2(_ahead.x, _ahead.y)
	_frame.keys = _plan["keys"]
	_frame.ahead = _ahead
	# À la gauche de qui court : l'est est à droite de l'image, le sud vers nous.
	_frame.left = Vector2(_ahead.y, -_ahead.x) * float(_options.get("cote", "1"))
	if _options.has("blanc"):
		_take.patience = REHEARSAL
		await _rehearse(at)
	else:
		await _shoot(at, cap)


# --- Le plan, dans le vrai monde ---


func _shoot(at: Vector2, cap: float) -> void:
	if not Corps.vie(RECORD, 1, [at.x, at.y, cap]):
		_fail("la vie d'essai ne s'écrit pas")
		return
	load("res://world/open_world.gd").launch = {"record": RECORD}
	change_scene_to_file(WORLD)
	var waited := 0
	while current_scene == null or current_scene.get("is_open") != true:
		waited += 1
		if waited > 20000:
			_fail("le monde ne s'ouvre pas")
			return
		# Chaque image du chargement est filmée : on en fait moins, les fils de calcul avancent
		# pareil.
		OS.delay_msec(LOAD_PAUSE)
		await process_frame
	var world := current_scene
	print("FILM: monde ouvert à l'image %d" % Engine.get_process_frames())
	# La vie d'essai ne s'enregistre pas pendant la prise.
	world._since_save = -INF
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	root.gui_disable_input = true
	world._life._layer.visible = false
	for bus: StringName in [&"Score", &"Music"]:
		if AudioServer.get_bus_index(bus) >= 0:
			AudioServer.set_bus_mute(AudioServer.get_bus_index(bus), true)
	if world._life._sim == null:
		_fail("la vie ne s'est pas ouverte")
		return
	world._life._sim.call("force_hour", float(_options.get("hour", "0.15")))
	# Une vie neuve se tourne vers son premier repas : le corps regarde de nouveau où il va courir.
	world.player.move_to(world.player.motor.position, _course)
	world.player.rig._hiring = false
	world._moves.settle()
	var anchor := Vector2(world.land.ground.anchor) * STEP
	_start = world.player.motor.position + anchor
	if _start.distance_to(at) > 3.0:
		_fail("le corps est à %.1f m de sa place" % _start.distance_to(at))
		return
	var ours := FilmCamera.new(world.land, world._den)
	ours.lakes = world._lakes
	ours.fit(world.player)
	ours.frame = _frame
	ours.course = _course
	_frame.ground = func(p: Vector2) -> float: return world.land.ground.height(p.x, p.y)
	world._camera = ours
	var plants := func(p: Vector2, r: float) -> Array: return _near_in(world, p, r)
	var whole := -SETTLE
	var length: int = _plan["useful"] + 2 * EDGE
	for i in range(whole, length + 1):
		ours.t = i * DT
		_act(i)
		if i == 0:
			if not world.land.ground.is_whole():
				print("FILM: attention, le sol n'est pas entier à DEBUT")
			_take.expect(length)
			print("FILM: DEBUT %d" % Engine.get_process_frames())
		_tell(i)
		await process_frame
		if ours.seen.is_empty():
			continue
		var motor: RefCounted = world.player.motor
		if world._life.now.get("over", false) or motor.swimming or motor.flying:
			_fail("mort, à l'eau ou en l'air à %.2f s" % ours.t)
			return
		if i >= 0:
			_note(ours.t, motor, ours.seen, plants)
		if _failed:
			return
	_let_go()
	if _judge(world.player.motor.position + Vector2(world.land.ground.anchor) * STEP):
		print("FILM: FIN %d" % Engine.get_process_frames())
		_shut()
		quit()


## Arbres et arbustes autour d'une place du repère de Godot : Vector3(x, z, rayon au pied).
func _near_in(world: Node3D, at: Vector2, radius: float) -> Array:
	var out := []
	var woods: Node3D = world.land.woods
	if woods == null:
		return out
	var shift := Vector2(woods.pool.position.x, woods.pool.position.z)
	for key: Variant in woods.pool.around(at - shift, radius):
		var data: PackedFloat32Array = woods.pool.buckets[key]
		var corner: Vector2 = woods.pool.corner(key) + shift
		for i in range(0, data.size(), woods.Pool.STRIDE):
			var p := corner + Vector2(data[i], data[i + 2])
			if p.distance_to(at) < radius:
				var species: int = woods.stock.rows[int(data[i + 5])].species
				var foot: float = data[i + 7]
				if SHRUBS.has(species):
					foot = SHRUBS[species] * data[i + 4]
				out.append(Vector3(p.x, p.y, foot))
	return out


# --- Les mains du joueur ---


func _act(i: int) -> void:
	for deed: Array in _plan["deeds"]:
		if i == roundi(deed[0] * 60.0):
			_pace = deed[1]
			if not str(deed[2]).is_empty():
				print("MARK %s %d" % [deed[2], Engine.get_process_frames()])
	# Redit à chaque image : une fenêtre qui perd le regard relâche tout.
	_hold("swim_up", _pace > 0)
	_hold("creature_run", _pace > 1)


func _hold(action: String, down: bool) -> void:
	if not InputMap.has_action(action):
		return
	if down:
		Input.action_press(action)
	elif Input.is_action_pressed(action):
		Input.action_release(action)


func _let_go() -> void:
	_pace = 0
	_hold("swim_up", false)
	_hold("creature_run", false)


func _tell(i: int) -> void:
	if i == EDGE:
		print("MARK coupe-entree %d" % Engine.get_process_frames())
	elif i == EDGE + int(_plan["useful"]):
		print("MARK coupe-sortie %d" % Engine.get_process_frames())


# --- Ce qui se mesure ---


func _note(t: float, motor: RefCounted, seen: Array, plants: Callable) -> void:
	var eye: Vector3 = seen[0]
	var flat := Vector2(eye.x, eye.z)
	_fastest = maxf(_fastest, motor.speed)
	_floor_gap = minf(_floor_gap, eye.y - float(_frame.ground.call(flat)))
	if _last_eye.is_finite():
		_rush = maxf(_rush, eye.distance_to(_last_eye) / DT)
	_last_eye = eye
	for plant: Vector3 in plants.call(flat, 8.0):
		var foot := Vector2(plant.x, plant.y)
		var gap := foot.distance_to(flat) - plant.z
		if gap < _plant_gap:
			_plant_gap = gap
			_plant_when = t
		var on := Geometry2D.get_closest_point_to_segment(foot, flat, motor.position)
		var veil := foot.distance_to(on) - plant.z
		if veil < _between:
			_between = veil
			_between_when = t
		if not _wooded and foot.distance_to(motor.position) < 4.0 and plant.z < 0.6:
			_wooded = true
			print("MARK premier-tronc %d" % Engine.get_process_frames())
	if _plant_gap < 0.12:
		_fail("l'œil entre dans une plante à %.2f s" % t)
	elif _floor_gap < 0.2:
		_fail("l'œil touche le sol à %.2f s" % t)


## Le plan montre-t-il ce qu'il promet ? `at` : où le corps finit, dans le monde.
func _judge(at: Vector2) -> bool:
	var gone := at.distance_to(_start)
	print(
		(
			"FILM: %s, %.1f m faits, pointe %.1f m/s ; œil : sol %.2f m, plante %.2f m (%.2f s), %.1f m/s"
			% [_title, gone, _fastest, _floor_gap, _plant_gap, _plant_when, _rush]
		)
	)
	print(
		(
			"FILM: entre l'œil et le corps, plante la plus proche à %.2f m (%.2f s)"
			% [_between, _between_when]
		)
	)
	if gone < _plan["least"]:
		_fail("le corps n'a fait que %.1f m" % gone)
	elif _plan.has("fast") and _fastest < 5.0:
		_fail("il ne court pas (%.1f m/s)" % _fastest)
	elif _plan.has("wooded") and not _wooded:
		_fail("il n'est pas entré sous les arbres")
	return not _failed


## Un monde ouvert s'enregistre en se fermant : pas celui-ci.
func _shut() -> void:
	if current_scene != null and current_scene.get("is_open") == true:
		current_scene.is_open = false


func _fail(why: String) -> void:
	_failed = true
	_shut()
	_take.fail(why)


# --- À blanc : le sol, les plantes et le moteur du corps, sans monde ni image ---


func _rehearse(at: Vector2) -> void:
	load("res://shore/controls.gd").ensure()
	var ground: RefCounted = ClassDB.instantiate("WorldGround")
	ground.configure(1)
	while not ground.is_ready() or ground.lakes().is_empty():
		await create_timer(0.1).timeout
	ground.plant(true, ground.home_mm("white_lagoon"))
	var anchor := Vector2i((at / STEP).round())
	var origin := Vector2(anchor) * STEP
	var trees := await _sown(ground, at, origin)
	var body := CreatureBody.new()
	body.load(Corps.recette())
	body.walk_on(ground, anchor)
	var motor: RefCounted = load("res://locomotion/creature.gd").Motor.new()
	motor.setup(body, at - origin, _course)
	_start = at
	_frame.ground = func(p: Vector2) -> float:
		var w := (p + origin) * 1000.0
		return ground.height_mm(roundi(w.x), roundi(w.y)) / 1000.0
	var plants := func(p: Vector2, r: float) -> Array:
		return trees.filter(func(q: Vector3) -> bool: return Vector2(q.x, q.y).distance_to(p) < r)
	for i in range(-SETTLE, int(_plan["useful"]) + 2 * EDGE + 1):
		_act(i)
		_tell(i)
		var pace: float = [0.0, lerpf(motor.walk_speed, motor.cruise_speed, 0.5), motor.top_speed][_pace]
		motor.floor_height = _frame.ground.call(motor.position)
		body.steer(0.0, false, false)
		motor.advance(_ahead if _pace > 0 else Vector2.ZERO, pace, DT)
		var seen := _frame.look(i * DT, motor.position, DT)
		if i < 0:
			continue
		_note(i * DT, motor, seen, plants)
		if _failed:
			return
		if i % 60 == 0:
			_report(i * DT, motor, seen)
	if _judge(motor.position + origin):
		print("FILM: BLANC BON %s" % _title)
		quit()


## Où le corps tombe dans l'image : 0 au centre, 1 au bord.
func _report(t: float, motor: RefCounted, seen: Array) -> void:
	var view := Transform3D(Basis.looking_at(seen[1] - seen[0]), seen[0])
	var at: Vector2 = motor.position
	var spot := view.affine_inverse() * Vector3(at.x, _frame.ground.call(at) + 0.45, at.y)
	var half := tan(deg_to_rad(seen[2]) * 0.5)
	var place := Vector2(spot.x / 1.7778, spot.y) / (-spot.z * half)
	print(
		(
			"  %4.1f s : %.1f m/s, fait %.1f m, corps à %.1f m, dans l'image %.2f, %.2f"
			% [
				t,
				motor.speed,
				at.distance_to(_start - Vector2((_start / STEP).round()) * STEP),
				-spot.z,
				place.x,
				place.y
			]
		)
	)


func _sown(ground: RefCounted, at: Vector2, origin: Vector2) -> Array:
	var need := {}
	for corner: Vector2 in [Vector2(-90, -90), Vector2(90, -90), Vector2(-90, 90), Vector2(90, 90)]:
		need[Vector2i(((at + corner) / 768.0).floor())] = true
	for c: Vector2i in need:
		ground.request(1, c.x, c.y, 0)
	var out := []
	var left := need.size()
	while left > 0:
		for part: Dictionary in ground.poll(4):
			if part["ring"] != 1:
				continue
			left -= 1
			var data: PackedFloat32Array = ground.plants(part["cx"], part["cy"])
			for i in range(0, data.size(), 6):
				var p := Vector2(data[i] + part["cx"] * 768.0, data[i + 2] + part["cy"] * 768.0)
				if p.distance_to(at) < 90.0:
					var foot: float = SHRUBS.get(int(data[i + 5]) / 16, 0.3) * data[i + 4]
					out.append(Vector3(p.x - origin.x, p.y - origin.y, foot))
		await create_timer(0.05).timeout
	return out
