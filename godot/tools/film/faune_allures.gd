extends SceneTree
## Une bête d'une espèce de la faune, dans le monde ouvert et dans sa vraie allure, suivie de côté.
## À lancer comme le dit `docs/technique/cameras-et-bancs.md` : par le jeton de fenêtre et avec un
## `APPDATA` à part, jamais celui de Tom.
##
##   godot --path godot --windowed --resolution 960x540 --fixed-fps 60 \
##     --script res://tools/film/faune_allures.gd -- --fresh --no-music --off=dof \
##     --seed=1 --site=meltwater_pool --at=36517,24566 --place=36566,24574 --autour=45 \
##     --espece=7 --allure=pas --haut=0.8 --utile=1 --marge=1
##
## `--off=dof` est à garder : le flou suit le joueur, caché ici, et brouillerait la bête.
##   --espece=<n>       numéro d'espèce dans la faune de cette graine et de ce lieu ; défaut 7
##   --allure=pas|trot|course|galop|fuite     défaut pas
##   --voie=A|B         défaut B, voir plus bas       --suite=<n>  compagnes (voie B), défaut 2
##   --cap=<deg> --cote=1|-1            course imposée, sinon cherchée autour de `--at`
##   --recul= (m) --haut= (m) --champ= (degrés, vertical) --hour=0.88 --utile=3 (s) --marge=1.5 (s)
##   --place=<x>,<y> --autour= (m)      où chercher la course ; sinon autour du joueur
##   --rail=<x>,<y>     voie B, avec --cap et --cote : la course part de là, et la caméra glisse sur
##                      une droite calée sur le relief de toute la course, à `RAIL_UP` m, sans
##                      suivre les bosses
##   --betes=<n>,<n>,…  essai de choix : ces espèces l'une après l'autre, seules, --chacune=1.5 (s)
## Voie A : un vrai groupe, mené par les règles (`HerdSim`) ; le joueur, caché, court vers lui et il
## fuit. Aucune allure ne s'y commande. S'il ne part pas, le script passe seul à la voie B.
## Voie B : une vraie espèce de cette faune, posée par `open_herds.gd` et menée par lui (`_obey`) :
## même corps, même pose, même sol, mêmes voix, mêmes pas. Seule la fiche (cap, allure) est écrite
## ici, à la place des règles.

const TOOLS := "res://tools/film/faune_outils.gd"
const Take := preload("res://tools/film/prise.gd")
const USUAL := {"voie": "B", "allure": "pas", "espece": 7, "suite": 2, "hour": 0.88}
const WATCH := 1
const WALK := 2
const FLEE := 3
## Images entre le départ de la bête et le début du fichier : l'allure est alors établie.
const RUN_UP := 110
## Numéros des bêtes de la voie B, loin de ceux du semis.
const FIRST_ID := 900000001
## `--rail` : hauteur au-dessus de la droite (m), visée (degrés, vers le haut), bout de la course
## compté (m).
const RAIL_UP := 0.75
const RAIL_TILT := 0.8
const RAIL_LONG := 56
const RAIL_FROM := 10.5
## `--betes` : écart sur la ligne (m). La voisine reste hors du champ (54 degrés de large).
const APART := 20.0

var kit: Variant = null
var _plan := {}
## Ce que lit la caméra : la bête suivie et le cadre (voir `_frame_on`).
var _star: Variant = null
var _film := {}
## Voie B : les fiches écrites ici, et la course {from, way, side}.
var _orders: Array[Dictionary] = []
var _course := {}
var _pace := 0.0
var _posture := WATCH


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	kit = load(TOOLS).new(self, _rules())
	if kit.take.failed:
		return
	if kit.options.has("rail") and str(kit.options.get("voie", "B")) == "A":
		kit.fail("--rail ne va qu'avec la voie B")
		return
	_plan = USUAL.duplicate()
	for key: String in ["voie", "allure"]:
		_plan[key] = str(kit.options.get(key, _plan[key]))
	for key: String in ["espece", "suite"]:
		_plan[key] = int(kit.number(key, _plan[key]))
	kit.hour = kit.number("hour", _plan["hour"])
	if not await kit.open():
		return
	if kit.options.has("betes"):
		await _line_up()
		return
	if _plan["voie"] == "A" and not await _follow_the_wild():
		kit.say("voie A abandonnée, passage à la voie B")
		_plan["voie"] = "B"
	if _plan["voie"] == "B" and not await _lead_ours():
		return
	await _shoot()


## Les options admises et leur forme (`prise.gd`). Pas de `--no-herds` : il faut des bêtes.
func _rules() -> Dictionary:
	var out := {
		"espece": ["entier", 0, 999],
		"allure": ["choix", "pas", "trot", "course", "galop", "fuite"],
		"voie": ["choix", "A", "B"],
		"suite": ["entier", 0, 12],
		"cap": ["nombre", -360, 360],
		"cote": ["choix", "1", "-1"],
		"recul": ["nombre", 0.5, 200],
		"haut": ["nombre", 0, 100],
		"champ": ["nombre", 5, 120],
		"hour": Take.HOUR,
		"utile": ["nombre", 0.1, 600],
		"marge": ["nombre", 0, 60],
		"place": ["suite", 2, -1.0e6, 1.0e6],
		"autour": ["nombre", 0, 1000],
		"rail": ["suite", 2, -1.0e6, 1.0e6],
		"betes": ["entiers", 0, 999],
		"chacune": ["nombre", 0.1, 60],
	}
	out = out.merged(Take.SCENERY).merged(Take.PLACE)
	out.erase("no-herds")
	return out


## Marge, utile, marge : la caméra et la bête sont déjà lancées.
func _shoot() -> void:
	var margin := roundi(kit.number("marge", 1.5) * 60.0)
	var useful := roundi(kit.number("utile", 3.0) * 60.0)
	var total := margin * 2 + useful
	_film["rate"] = 1.0 / total
	_film["clock"] = 0.0
	var start: int = kit.mark_start(total)
	var slowest := INF
	for i in total:
		# Voie B, lancée : la fiche passe à la fuite, et l'espèce pousse son cri de fuite dans
		# l'utile.
		if i == margin and _plan["allure"] in ["course", "galop", "fuite"]:
			_posture = FLEE
		await kit.beat()
		if not is_instance_valid(_star.body):
			kit.fail("la bête suivie a disparu à l'image %d" % i)
			return
		slowest = minf(slowest, _star.body.motor.speed)
		_watch_the_lens(i)
		if i % 45 == 0 or i == total - 1:
			_tell(i)
	if slowest < 0.6 * _star.body.motor.walk_speed:
		kit.say("ATTENTION : la bête a ralenti à %.1f m/s pendant le plan" % slowest)
	kit.mark_end(start, start + margin, useful)
	quit()


func _tell(i: int) -> void:
	var body: Variant = _star.body
	var camera: Camera3D = kit.world.land.walker.camera
	var at: Vector2 = body.motor.position
	var middle := Vector3(at.x, kit.height(at) + 0.5 * _film["tall"], at.y)
	var seen := camera.unproject_position(middle) / root.get_visible_rect().size
	if _course.has("lean"):
		var foot := Vector3(at.x, kit.height(at), at.y)
		(
			kit
			. say(
				(
					"rail, à %.1f m du départ : œil à %.2f m au-dessus du sol de la bête, pieds à %.2f, tête à %.2f, horizon à %.2f de la hauteur"
					% [
						_along(at),
						camera.global_position.y - foot.y,
						camera.unproject_position(foot).y / root.get_visible_rect().size.y,
						(
							camera.unproject_position(foot + Vector3.UP * _film["tall"]).y
							/ root.get_visible_rect().size.y
						),
						(
							(
								camera
								. unproject_position(
									(
										camera.global_position
										- (
											Vector3(
												camera.global_basis.z.x,
												0.0,
												camera.global_basis.z.z
											)
											* 1000.0
										)
									)
								)
								. y
							)
							/ root.get_visible_rect().size.y
						)
					]
				)
			)
		)
	kit.say(
		(
			"image %d : %s, %.1f m/s, au point %s, à %.1f m, milieu du corps à %.2f,%.2f de l'image"
			% [
				i,
				body.rig.gait.name(),
				body.motor.speed,
				kit.place_of(at),
				camera.global_position.distance_to(middle),
				seen.x,
				seen.y
			]
		)
	)


## Dit au journal toute plante contre l'objectif ou entre lui et la bête.
func _watch_the_lens(i: int) -> void:
	if i % 15 != 0:
		return
	var camera: Camera3D = kit.world.land.walker.camera
	var eye := Vector2(camera.global_position.x, camera.global_position.z)
	var beast: Vector2 = _star.body.motor.position
	for plant in _plants(eye, eye.distance_to(beast) + 12.0):
		var spot := Vector2(plant.x, plant.y)
		var near := Geometry2D.get_closest_point_to_segment(spot, eye, beast)
		if plant.z > 0.4 and spot.distance_to(near) < _spread(plant.z):
			kit.say(
				(
					"ATTENTION image %d : plante de %.1f m devant l'objectif, à %.1f m de lui"
					% [i, plant.z, spot.distance_to(eye)]
				)
			)
			return


# --- Voie A : un vrai groupe en fuite ---


func _follow_the_wild() -> bool:
	var group: int = await kit.gather({"espece": _plan["espece"], "moins": 1}, 1500)
	if group < 0:
		kit.say("aucun groupe de l'espèce %d posé ici" % _plan["espece"])
		return false
	kit.say(kit.describe(group))
	var now: Dictionary = kit.state(group)
	var size := _size_of(kit.members(group)[0].body)
	var speed: float = 0.95 * kit.members(group)[0].body.motor.top_speed
	var found := _find_course(now["at"], 0.0, speed * 8.0, _room_for(size))
	_course = found
	var way: Vector2 = found["way"]
	# Derrière elles, hors de portée d'oreille ; puis il court vers elles.
	await kit.send_hero(now["at"] - way * (now["wide"] + 34.0), now["at"], 30.0)
	kit.hero_pace = 100.0
	var going := 0
	for i in 480:
		now = kit.state(group)
		if now["count"] == 0:
			return false
		var hero: Vector2 = kit.world.player.motor.position
		kit.hero_way = (now["at"] - hero).normalized()
		await kit.beat()
		var fast: bool = now["flee"] * 2 >= now["count"] and now["flow"].length() > 0.45 * speed
		going = going + 1 if fast else 0
		if going == 30:
			break
	if going < 30:
		kit.say("le groupe ne fuit pas : caractère %d" % _nature("temperament"))
		return false
	# La plus proche de la caméra : aucune autre ne passe devant elle.
	var side: Vector2 = found["side"]
	var flow: Vector2 = now["flow"].normalized()
	side = flow.orthogonal() * signf(flow.orthogonal().dot(side) + 0.001)
	var most := -INF
	for beast: Variant in kit.members(group):
		var out: float = beast.body.motor.position.dot(side)
		if out > most:
			most = out
			_star = beast
	_frame_on(_star.body, flow, side)
	kit.lens = _track_wild.bind(group)
	for i in 50:
		if i == 20:
			kit.show_picture(true)
		await kit.beat()
	return true


func _track_wild(delta: float, group: int) -> void:
	var now: Dictionary = kit.state(group)
	if now["count"] > 0:
		kit.hero_way = (now["at"] - kit.world.player.motor.position).normalized()
	_track(delta)


func _nature(key: String) -> int:
	return int(kit.world._herds._kinds[_plan["espece"]].entry.get(key, -1))


# --- Voie B : une vraie espèce, menée par nous ---


## Les règles se taisent ; `_obey` reçoit nos fiches et rend les bêtes du semis.
func _hush() -> void:
	kit.world._herds.off = true
	kit.hero_pace = 0.0
	kit.show_picture(false)
	kit.lens = Callable()
	# Les plantes ne sont connues qu'autour de la caméra : au milieu de la recherche d'abord.
	if kit.options.has("place"):
		await kit.send_hero(_middle())
	await kit.settle(2)


## L'espèce, sa peau poussée et un corps libre dans `first` ; nul si elle ne vient pas.
func _grown(species: int) -> Variant:
	var herds: Node3D = kit.world._herds
	if not herds._kinds.has(species):
		herds._grow_kind(species)
	var kind: Variant = herds._kinds[species]
	if kind.entry.is_empty():
		kit.fail("l'espèce %d n'a pas de corps" % species)
		return null
	var waited := 0
	# L'image est noire : la 3D attend aussi, chaque image compte dans la durée du tournage.
	root.disable_3d = true
	while kind.first != null and not kind.first.is_grown():
		await kit.beat()
		waited += 1
		if waited > 3000:
			kit.fail("la peau de l'espèce %d ne vient pas" % species)
			return null
	if not kind.ready:
		kind.ready = true
		herds._voices.species(species, kind.entry)
	# Le premier corps est déjà pris par une bête du semis : un autre, que `_raise` reprendra.
	if kind.first == null:
		kind.first = herds._grow(kind)
	return kind


## Le milieu où chercher la course.
func _middle() -> Vector2:
	if not kit.options.has("place"):
		return kit.world.player.motor.position
	return _local(str(kit.options["place"]))


## `<x>,<y>` du monde, en mètres d'ici.
func _local(told: String) -> Vector2:
	var there := told.split_floats(",")
	return Vector2(there[0], there[1]) - Vector2(kit.world.land.ground.anchor) * kit.world.STEP


## `--betes` : toutes marchent sur la même ligne, à `APART` m ; la caméra passe de l'une à l'autre.
func _line_up() -> void:
	await _hush()
	var each := roundi(kit.number("chacune", 1.5) * 60.0)
	var cast: Array[Dictionary] = []
	var far := 0.0
	var fastest := 0.0
	for told in str(kit.options["betes"]).split(","):
		var species := int(told)
		var kind: Variant = await _grown(species)
		if kind == null:
			return
		var model: Variant = kind.first
		var size := _size_of(model)
		var speed := _speed_for(model.body.capabilities(), model.plan.hip_height)
		cast.append({"species": species, "size": size, "speed": speed})
		far = maxf(far, _room_for(size))
		fastest = maxf(fastest, speed)
		(
			kit
			. say(
				(
					"espèce %d, %s, %s, %d pattes, %.0f kg, %.1f m de haut, %.1f m de long, hanche %.2f m, os portés %d, %s à %.1f m/s"
					% [
						species,
						kind.entry["habitat"],
						kind.entry["stature"],
						kind.entry["legs"],
						kind.entry["mass_g"] / 1000.0,
						size["tall"],
						size["long"],
						size["hip"],
						model.plan.carried.size(),
						_plan["allure"],
						speed
					]
				)
			)
		)
	var length := (
		APART * (cast.size() - 1) + fastest * (RUN_UP + (each + 60) * cast.size()) / 60.0 + 4.0
	)
	_course = _find_course(_middle(), kit.number("autour", 90.0), length, far)
	var way: Vector2 = _course["way"]
	await kit.send_hero(_course["from"] + _course["side"] * (far + 40.0))
	for k in cast.size():
		_orders.append(_order(k, cast[k]["species"], _course["from"] + way * APART * k))
	kit.lens = _wait_there.bind(cast[0]["size"])
	if not await _until_dressed():
		return
	root.disable_3d = false
	_star = kit.world._herds._beasts[FIRST_ID]
	_frame_on(_star.body, way, _course["side"])
	kit.lens = _track_ours
	await kit.settle(20, 900)
	for k in cast.size():
		_orders[k]["own"] = (
			cast[k]["speed"] / kit.world._herds._beasts[FIRST_ID + k].body.motor.top_speed
		)
	_pace = 1.0
	_posture = WALK
	for i in RUN_UP:
		if i == RUN_UP - 30:
			kit.show_picture(true)
		await kit.beat()
	var start: int = kit.mark_start(cast.size() * (each + 62))
	for k in cast.size():
		if k > 0:
			# Coupe : noir le temps que le sol se pose à la nouvelle place, une seconde au plus.
			kit.show_picture(false)
			_star = kit.world._herds._beasts[FIRST_ID + k]
			_frame_on(_star.body, way, _course["side"])
			await kit.settle(12, 60)
			kit.show_picture(true)
		_film["rate"] = 1.0 / each
		_film["clock"] = 0.0
		kit.say(
			(
				"espèce %d, dans le fichier à %.2f s"
				% [cast[k]["species"], (Engine.get_process_frames() - start) / 60.0]
			)
		)
		for i in each:
			await kit.beat()
			_watch_the_lens(i)
			if i % 45 == 0 or i == each - 1:
				_tell(i)
	kit.mark_end(start, start, Engine.get_process_frames() - start)
	quit()


func _lead_ours() -> bool:
	var species: int = _plan["espece"]
	await _hush()
	var kind: Variant = await _grown(species)
	if kind == null:
		return false
	var model: Variant = kind.first
	var size := _size_of(model)
	var able: Dictionary = model.body.capabilities()
	var speed := _speed_for(able, model.plan.hip_height)
	var length := speed * (RUN_UP / 60.0 + 9.0) + 4.0
	if kit.options.has("rail"):
		if not _lay_rail():
			return false
	else:
		_course = _find_course(_middle(), kit.number("autour", 90.0), length, _room_for(size))
	(
		kit
		. say(
			(
				"voie B : graine %d, lieu %s, espèce %d, %s, %s, %d pattes, %.0f kg, %.1f m de haut, %.1f m de long, %s à %.1f m/s"
				% [
					kit.world._seed,
					kit.world._site,
					species,
					kind.entry["habitat"],
					kind.entry["stature"],
					kind.entry["legs"],
					kind.entry["mass_g"] / 1000.0,
					size["tall"],
					size["long"],
					_plan["allure"],
					speed
				]
			)
		)
	)
	# Loin derrière la caméra : une bête s'arrête contre le joueur, même caché.
	var start: Vector2 = _course["from"]
	await kit.send_hero(start + _course["side"] * (_room_for(size) + 40.0))
	_muster(species, size)
	kit.lens = _wait_there.bind(size)
	if not await _until_dressed():
		return false
	root.disable_3d = false
	_star = kit.world._herds._beasts[FIRST_ID]
	_frame_on(_star.body, _course["way"], _course["side"])
	kit.lens = _track_ours
	await kit.settle(20, 900)
	_pace = speed / _star.body.motor.top_speed
	_posture = WALK
	for i in RUN_UP:
		if i == RUN_UP - 30:
			kit.show_picture(true)
		await kit.beat()
	# Le rail est calé à partir de 11 m : la prise commence toujours au même endroit.
	for i in 240:
		if not _course.has("lean") or _along(_star.body.motor.position) >= RAIL_FROM:
			return true
		await kit.beat()
	return kit.fail("la bête n'atteint pas le départ du rail")


## Mètres parcourus sur la course.
func _along(at: Vector2) -> float:
	return (at - _course["from"]).dot(_course["way"])


## La course imposée, et la droite `base + lean * m` la plus proche de son relief, passé le départ.
func _lay_rail() -> bool:
	var way: Vector2 = kit.way_of(kit.number("cap", 180.0))
	var from := _local(str(kit.options["rail"]))
	_course = {"from": from, "way": way, "side": way.orthogonal() * signf(kit.number("cote", 1.0))}
	var many := 0
	var sums := [0.0, 0.0, 0.0, 0.0]
	var tall := PackedFloat32Array()
	for k in range(11, RAIL_LONG + 1):
		var y: float = kit.height(from + way * k)
		tall.append(y)
		many += 1
		sums[0] += k
		sums[1] += y
		sums[2] += k * k
		sums[3] += k * y
	var lean: float = (many * sums[3] - sums[0] * sums[1]) / (many * sums[2] - sums[0] * sums[0])
	_course["lean"] = lean
	_course["base"] = (sums[1] - lean * sums[0]) / many
	var bump := 0.0
	for k in many:
		bump = maxf(bump, absf(tall[k] - _course["base"] - lean * (k + 11)))
	(
		kit
		. say(
			(
				"rail depuis %s, cap %.0f, caméra au cap %.0f, pente %.1f %%, relief à %.2f m au plus de la droite"
				% [
					kit.place_of(from),
					kit.cap_of(way),
					kit.cap_of(_course["side"]),
					lean * 100.0,
					bump
				]
			)
		)
	)
	# Au-delà, la caméra passerait sous une bosse ou flotterait au-dessus d'un creux.
	return bump < 0.3 or kit.fail("sol trop bosselé pour un rail : autre place ou autre cap")


## Vitesse de l'allure demandée (m/s), lue sur les capacités du corps.
func _speed_for(able: Dictionary, hip: float) -> float:
	var top: float = able["sprint"]
	var gallop: float = able["gallop_from"]
	match _plan["allure"]:
		"pas":
			return able["walk"]
		"trot":
			# Froude 0,75 : assez vite pour le trot ; toujours sous le galop.
			var trot := maxf(sqrt(0.75 * 9.81 * hip), able["run_from"])
			return minf(minf(trot, 0.78 * gallop), top)
		"galop":
			return minf(1.15 * gallop, 0.95 * top) if gallop < top else 0.85 * top
		"fuite":
			# Celle des règles (`HerdSim`) quand un groupe fuit.
			return 0.95 * top
	return clampf(sqrt(1.6 * 9.81 * hip), able["run_from"], 0.9 * top)


## Les fiches : la vedette, puis ses compagnes derrière elle, du côté opposé à la caméra.
func _muster(species: int, size: Dictionary) -> void:
	var way: Vector2 = _course["way"]
	var side: Vector2 = _course["side"]
	_orders.clear()
	for k in _plan["suite"] + 1:
		var back: float = size["long"] * [0.0, 1.5, 0.35, 2.4][mini(k, 3)] + 2.0 * maxi(k - 3, 0)
		var off: float = (size["wide"] + 0.9 * size["long"]) * [0.0, 1.0, 2.1, 2.6][mini(k, 3)]
		if kit.options.has("rail") and k > 0:
			# Le plan est large : en retrait et bien derrière, entières dans l'image.
			back = 2.0 + 2.2 * (k - 1)
			off = 3.5 + 3.0 * (k - 1)
		var spot: Vector2 = _course["from"] - way * back - side * off
		var order := _order(k, species, spot)
		order["back"] = back
		order["off"] = off
		_orders.append(order)


## Une fiche comme celles de `HerdSim.step`, à l'arrêt. `back`, `off` : retard et écart sur la
## vedette.
func _order(k: int, species: int, spot: Vector2) -> Dictionary:
	var way: Vector2 = _course["way"]
	return {
		"id": FIRST_ID + k,
		"group": FIRST_ID,
		"species": species,
		"seed": 7001 + 13 * k,
		"at": kit.world._herds._to_world(spot),
		"heading": atan2(way.x, way.y),
		"pace": 0.0,
		"posture": WATCH,
		"strikes": false,
		"wary": false,
		"back": 0.0,
		"off": 0.0,
	}


## Toutes posées, dessinées, duvet et voix prêts.
func _until_dressed() -> bool:
	var herds: Node3D = kit.world._herds
	for i in 2400:
		await kit.beat()
		var ready := _orders.all(
			func(order: Dictionary) -> bool:
				var beast: Variant = herds._beasts.get(order["id"])
				return beast != null and beast.placed and not beast.unseen and not beast.downy
		)
		if ready and (i > 900 or (herds._voices.is_ready() and kit.world._sound.is_ready())):
			if i > 900:
				kit.say("ATTENTION : des sons ne sont peut-être pas prêts")
			return true
	return kit.fail("les bêtes de la voie B ne se posent pas")


## Une image de nos bêtes, comme `open_herds.gd` la ferait avec des fiches des règles.
func _lead(delta: float) -> void:
	var herds: Node3D = kit.world._herds
	var way: Vector2 = _course["way"]
	var side: Vector2 = _course["side"]
	var lead := 0.0
	for order in _orders:
		var beast: Variant = herds._beasts.get(order["id"])
		if beast == null or not beast.placed:
			continue
		var from: Vector2 = beast.body.motor.position - _course["from"]
		var along := from.dot(way)
		if order["id"] == FIRST_ID:
			lead = along
		# Rester sur sa ligne, et les compagnes à leur distance.
		var drift: float = from.dot(side) + order["off"]
		var behind: float = lead - order["back"] - along
		var goal := way - side * clampf(drift * 0.12, -0.25, 0.25)
		order["heading"] = atan2(goal.x, goal.y)
		order["pace"] = clampf(_pace * (1.0 + clampf(behind * 0.08, -0.12, 0.12)), 0.0, 1.0)
		if order.has("own"):
			# `--betes` : chacune à son allure à elle, sans attendre les autres.
			order["pace"] = _pace * order["own"]
		order["posture"] = _posture
	herds.at_once = 1.0
	herds._obey(_orders, delta)
	herds._speak(_orders, delta)


## Avant que les bêtes soient là : la caméra les attend à sa place, le sol se pose autour.
func _wait_there(delta: float, size: Dictionary) -> void:
	_lead(delta)
	var from: Vector2 = _course["from"]
	var eye: Vector2 = from + _course["side"] * _room_for(size)
	var target := Vector3(from.x, kit.height(from) + size["tall"] * 0.5, from.y)
	kit.aim(Vector3(eye.x, kit.height(eye) + size["hip"], eye.y), target, 32.0)


func _track_ours(delta: float) -> void:
	_lead(delta)
	_track(delta)


# --- La caméra ---


## Taille au repos, chair comprise (m), lue sur les os.
func _size_of(body: Variant) -> Dictionary:
	var low := Vector3.INF
	var high := -Vector3.INF
	for bone: Variant in body.plan.bones:
		var thick := maxf(bone.radius_head, bone.radius_tail)
		if bone.veil > 0:
			continue
		for end: Vector3 in [bone.head, bone.tail]:
			low = low.min(end - Vector3.ONE * thick)
			high = high.max(end + Vector3.ONE * thick)
	var span := high - low
	return {"tall": span.y, "long": span.z, "wide": span.x, "hip": body.plan.hip_height}


## Recul qui met la bête entière dans l'image, avec de l'air devant et dessous.
func _room_for(size: Dictionary) -> float:
	var half := tan(deg_to_rad(kit.number("champ", 32.0)) * 0.5)
	var by_long: float = size["long"] / (0.52 * 2.0 * half * 16.0 / 9.0)
	var by_tall: float = size["tall"] / (0.62 * 2.0 * half)
	return kit.number("recul", clampf(maxf(by_long, by_tall) + size["wide"] * 0.5, 2.2, 16.0))


func _frame_on(body: Variant, way: Vector2, side: Vector2) -> void:
	var size := _size_of(body)
	var at: Vector2 = body.motor.position
	var flow: Vector2 = body.motor.forward() * body.motor.speed
	_film = {
		"far": _room_for(size),
		"tall": size["tall"],
		"up": kit.number("haut", clampf(size["hip"] * 1.05, 0.55, 2.4)),
		"fov": kit.number("champ", 32.0),
		"hand": signf(way.orthogonal().dot(side)),
		"spot": kit.soft(at),
		"flow": kit.soft(flow),
		"way": kit.soft(way),
		"floor": kit.soft(kit.height(at)),
		"eye_y": null,
		"clock": 0.0,
		"rate": 0.0,
	}
	# En régime établi, `Soft` traîne : partir avec ce retard évite un rattrapage à la première
	# image.
	_film["spot"]._first = at - flow * 0.2
	_film["spot"].now = at - flow * 0.4
	kit.say(
		(
			"caméra à %.1f m, à %.1f m du sol, regarde au cap %.0f"
			% [_film["far"], _film["up"], kit.cap_of(-side)]
		)
	)


## Elle accompagne la bête à hauteur d'épaule. Un peu en retard au début, un peu en avance à la fin
## : le flanc d'abord, puis trois quarts avant, 20 degrés au plus.
func _track(delta: float) -> void:
	var body: Variant = _star.body
	if not is_instance_valid(body):
		return
	var motor: Variant = body.motor
	var pace: Vector2 = motor.forward() * motor.speed
	var flow: Vector2 = _film["flow"].to(pace, 0.25, delta)
	var spot: Vector2 = _film["spot"].to(motor.position, 0.2, delta) + flow * 0.4
	var wanted: Vector2 = flow.normalized() if flow.length() > 0.5 else _film["way"].now
	var way: Vector2 = _film["way"].to(wanted, 0.7, delta).normalized()
	var side: Vector2 = way.orthogonal() * _film["hand"]
	_film["clock"] = minf(_film["clock"] + _film["rate"], 1.0)
	if _course.has("lean"):
		_glide(spot)
		return
	var far: float = _film["far"]
	var lead := far * lerpf(-0.14, 0.34, smoothstep(0.0, 1.0, _film["clock"]))
	var eye: Vector2 = spot + side * far + way * lead
	var ground: float = _film["floor"].to(kit.height(spot), 0.3, delta)
	# De l'air devant elle, et ses pieds loin du bord bas.
	var target := Vector3(spot.x, ground + 0.47 * _film["tall"], spot.y)
	target += Vector3(way.x, 0.0, way.y) * far * 0.05
	var high: float = kit.eye_height(eye, target, _film["up"])
	if _film["eye_y"] == null:
		_film["eye_y"] = kit.soft(high)
	kit.aim(Vector3(eye.x, _film["eye_y"].to(high, 0.35, delta), eye.y), target, _film["fov"])


## `--rail` : même travelling, mais la hauteur ne vient que de la droite, et la visée ne penche pas.
func _glide(spot: Vector2) -> void:
	var way: Vector2 = _course["way"]
	var far: float = _film["far"]
	var lead := far * lerpf(-0.14, 0.24, smoothstep(0.0, 1.0, _film["clock"]))
	var flat: Vector2 = spot + _course["side"] * far + way * lead
	var along := _along(spot)
	var eye := Vector3(flat.x, _course["base"] + _course["lean"] * along + RAIL_UP, flat.y)
	var aim := (spot + way * far * 0.05 - flat).normalized()
	kit.aim(eye, eye + Vector3(aim.x, tan(deg_to_rad(RAIL_TILT)), aim.y), _film["fov"])


# --- Où la faire courir ---


## La meilleure ligne droite de `length` m qui part à moins de `reach` m de `middle` : plate, sèche,
## sans arbre ni buisson entre elle et la caméra (à `far` m), sol ras, soleil de côté.
func _find_course(middle: Vector2, reach: float, length: float, far: float) -> Dictionary:
	var plants := _plants(middle, reach + length + far + 30.0)
	var sun: Vector2 = kit.sun_way()
	var starts: Array[Vector2] = [middle]
	if reach > 0.0:
		for ring in 3:
			for k in 8:
				var out := Vector2.from_angle(TAU * (k + 0.5 * ring) / 8.0)
				starts.append(middle + out * reach * (ring + 1) / 3.0)
	var notes: Array[Dictionary] = []
	for from in starts:
		for k in 16:
			var way := Vector2.from_angle(TAU * k / 16.0)
			if kit.options.has("cap"):
				way = kit.way_of(kit.number("cap", 0.0))
			for hand: float in [1.0, -1.0]:
				if kit.options.has("cote") and hand != signf(kit.number("cote", 1.0)):
					continue
				var side := way.orthogonal() * hand
				var course := {"from": from, "way": way, "side": side}
				course["note"] = (
					_note(course, plants, sun, length, far) - from.distance_to(middle) * 0.01
				)
				notes.append(course)
			if kit.options.has("cap"):
				break
	notes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["note"] > b["note"])
	# Ce qui coûte plus cher à lire (eau, sol), sur les meilleures seulement.
	var best := notes[0]
	var top := -INF
	for course in notes.slice(0, 24):
		var note: float = course["note"] - _burden(course, length, far)
		if note > top:
			top = note
			best = course
	(
		kit
		. say(
			(
				"course notée %.1f (0 : parfaite) sur %.0f m, depuis %s au cap %.0f, caméra du côté %.0f, soleil au cap %.0f"
				% [
					top,
					length,
					kit.place_of(best["from"]),
					kit.cap_of(best["way"]),
					kit.cap_of(best["side"]),
					kit.cap_of(sun)
				]
			)
		)
	)
	return best


func _note(
	course: Dictionary, plants: PackedVector3Array, sun: Vector2, length: float, far: float
) -> float:
	var from: Vector2 = course["from"]
	var way: Vector2 = course["way"]
	var side: Vector2 = course["side"]
	var note := 0.0
	for plant in plants:
		var off := Vector2(plant.x, plant.y) - from
		var along := off.dot(way)
		var wide := _spread(plant.z)
		if along < -6.0 - wide or along > length + 6.0 + wide:
			continue
		var out := off.dot(side)
		if out > -1.5 - wide and out < far + 2.0 + wide:
			# Un arbre là est rédhibitoire ; une touffe basse gêne seulement.
			note -= 20.0 if plant.z > 0.4 else 0.5
		elif out > -11.0 and out <= -1.5 - wide:
			note -= 0.35
	var before: float = kit.height(from)
	for step in range(1, int(length / 4.0) + 1):
		var spot := from + way * step * 4.0
		var now: float = kit.height(spot)
		note -= 5.0 * maxf(absf(now - before) / 4.0 - 0.05, 0.0)
		note -= 0.3 * maxf(absf(kit.height(spot + side * far) - now) - 0.12 * far, 0.0)
		before = now
	# Le soleil à 60 degrés de l'axe entre la bête et la caméra, plutôt devant elle.
	note -= absf(absf(rad_to_deg(side.angle_to(sun))) - 60.0) / 25.0
	return note + 0.6 * way.dot(sun)


func _burden(course: Dictionary, length: float, far: float) -> float:
	var out := 0.0
	var soil: Object = kit.world.land.ground.soil
	for step in 9:
		var spot: Vector2 = course["from"] + course["way"] * length * step / 8.0
		var eye: Vector2 = spot + course["side"] * far
		out += 4.0 * float(kit.is_wet(spot)) + 4.0 * float(kit.is_wet(eye))
		# L'herbe debout cache les pattes : surtout celle qui est entre la caméra et la bête.
		var shares: PackedFloat32Array = soil.weights_at(spot.lerp(eye, 0.4))
		out += 1.2 * shares[soil.GRASS]
	return out


## Place que prend une plante de `tall` m autour de son pied : racines, tronc et branches basses.
func _spread(tall: float) -> float:
	return 0.5 + 0.35 * tall


## Arbres et buissons (les outils communs ne rendent que les troncs) : (x, z, hauteur).
func _plants(at: Vector2, radius: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var woods: Variant = kit.world.land.woods
	if woods == null:
		return out
	var pool: Variant = woods.pool
	var shift := Vector2(pool.position.x, pool.position.z)
	var stride: int = woods.Pool.STRIDE
	for key: Vector2i in pool.around(at - shift, radius):
		var data: PackedFloat32Array = pool.buckets[key]
		var corner: Vector2 = pool.corner(key) + shift
		for i in range(0, data.size(), stride):
			var spot := corner + Vector2(data[i], data[i + 2])
			out.append(Vector3(spot.x, spot.y, woods._tall[int(data[i + 5])] * data[i + 4]))
	return out
