extends SceneTree
## Un vrai repas de troupeau dans le monde ouvert, avec la vraie règle (spec 054, D2), et ses
## images. En fenêtre : sans carte graphique, le monde ne s'ouvre pas.
##
##   godot --path godot --windowed --resolution 1920x1080 --script
##     res://world/open_herd_feast_shots.gd -- --out=<dossier> --peaceful --no-music --weather=sec
##     --quality=3
##
## Le jour, sur un sol ras (la toundra), sans arbre ni arbuste à 12 m de la morte : une proie tuée
## par de vraies morsures, un groupe de mangeuses appelé à 60 m, le joueur immobile à 25 m. Tout
## passe par le vrai pont. De la mise en scène : les groupes sont posés là (`summon`), et la proie
## est tenue devant la gueule du joueur jusqu'à sa mort.
## `--peaceful`, exigé : les groupes du pays sont paisibles, aucun ne vient chasser le joueur ; ceux
## que l'on pose n'en dépendent pas. `--meadow=<x>,<y>` : un autre pré (m). `--within=360` :
## secondes en tout, ouverture du monde comprise ; le départ en prend cent et plus. L'image de la
## gueule arrête toutes les bêtes (`OpenHerds.frozen`) dès que les dents tiennent. Le journal dit
## chaque bouchée, les secondes de chaque temps du geste, et où il manque. Rend `HERD FEAST: PASS`
## ou `HERD FEAST: FAIL …`.

const Creature := preload("res://locomotion/creature.gd")
const Feeding := preload("res://locomotion/feeding.gd")
const OpenHerds := preload("res://world/open_herds.gd")
const WORLD := "res://world/open_world.tscn"
const RECORD := "user://essai-festin.sav.monde"
const SITE := "two_water_lake"
## Le corps d'essai, de taille ordinaire, et la toundra de `scripts/vue-monde.sh` (m).
const HERO := 4
const MEADOW := Vector2(48408.0, 27096.0)
## L'herbe est rase si son pays la fait au plus si haute (1 : le pré de la rive ; la prairie, 1,75),
## ou si rare. Troisième carte de `soil_maps.gd`.
const SHORT := 0.6
const SPARSE := 0.15
const LAWN := 2
const DAY := 0.4
## Régimes (`core_sim::fauna::Diet`) qui mangent de la chair, du préféré au dernier ; tempéraments.
const FLESH_EATERS: Array[int] = [3, 4, 2]
const FEARFUL := 0
const HUNTING := 2
const SOCIABLE := 3
## Issues d'une morsure (`OpenHerds.bitten`).
const SLIPPED := 1
const KILLED := 3
## Postures de `HerdSim.step` : menace, charge, chasse.
const DANGERS: Array[int] = [4, 5, 6]
const PREY_KG := Vector2(100.0, 400.0)
const EATERS := 3
## Un groupe par carré de tant (m).
const SQUARE := 128.0
## Les mangeuses, puis le joueur, à tant de la morte ; le pré, plat, sans arbre ni arbuste sur
## tant : aucun œil posé devant elle n'en est si loin (m).
const COMES_FROM := 60.0
const ASIDE := 25.0
const ROOM := 12.0
## Une bête posée se cherche à moins de tant de sa place : elle a pu marcher (m).
const STRAYS := 45.0
## Leur arrivée se prend à tant de la morte ; reparties, elles en sont toutes à tant (m).
const ARRIVING := 28.0
const LEFT := 10.0
## Images laissées au lissage avant chaque prise.
const SETTLE := 40
## Une gueule qui descend : il reste une demi-seconde et plus avant que ses dents tiennent.
const LOWERING: Array[int] = [Feeding.State.DOWN, Feeding.State.TOUCH, Feeding.State.GRAB]
## Sous tant de bouchées, une mangeuse a renoncé trop tôt.
const FEW := 3


## La caméra du jeu, qu'une prise peut mener : le monde, les peaux et les bois la lisent telle
## quelle.
class Eye:
	extends "res://world/open_camera.gd"
	## Rend l'œil, puis ce qu'il regarde ; vide, il reste où il est. Sans elle, la vue du jeu.
	var pose := Callable()
	var lens := 50.0

	func follow(
		delta: float,
		player: Creature,
		resting: bool,
		brooding: bool,
		autopilot: bool,
		clock: float,
		jolt: float
	) -> void:
		if not pose.is_valid():
			super(delta, player, resting, brooding, autopilot, clock, jolt)
			return
		var seen: PackedVector3Array = pose.call()
		if seen.size() < 2:
			return
		var at := seen[0]
		var bed: float = _land.ground.height(at.x, at.z)
		at.y = maxf(at.y, bed + 0.3)
		_land.walker.global_position = Vector3(at.x, bed, at.z)
		var camera: Camera3D = _land.walker.camera
		camera.look_at_from_position(at, seen[1])
		camera.fov = lens
		snap()


var _open_world: Variant
var _out := ""
var _meadow := MEADOW
var _within := 360.0
var _began := Time.get_ticks_msec()
var _bad: Array[String] = []
var _world: Node3D
var _eye: Eye
## La place de la morte, celle des mangeuses (m, dans le monde), et la direction du joueur.
var _meat := Vector2.ZERO
var _from := Vector2.ZERO
var _away := Vector2.ZERO
## Espèce -> sa fiche (`HerdSim.body`).
var _sheets := {}
var _outcome := -1
## La fiche de la carcasse, à la mort.
var _dead := {}
## Le groupe qui vient, -1 tant qu'aucun n'est parti ; puis ce que `_look` en a lu dans le pont.
var _group := -1
var _most := 0
var _fed := {}
var _grips := {}
var _angry := {}
## Mangeuse -> le corps écouté, ses bouchées, et les secondes de chaque temps depuis la dernière.
var _heard := {}
var _bites := {}
var _stages := {}


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
		elif argument.begins_with("--within="):
			_within = argument.trim_prefix("--within=").to_float()
		elif argument.begins_with("--meadow="):
			var place := argument.trim_prefix("--meadow=").split_floats(",")
			if place.size() == 2:
				_meadow = Vector2(place[0], place[1])
	if _out.is_empty() or not OpenHerds.is_peaceful():
		print("HERD FEAST: FAIL needs --out=<folder> and --peaceful")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	_open_world = load("res://world/open_world.gd")
	_run.call_deferred()


func _run() -> void:
	if await _enter():
		await _feast()
	print("HERD FEAST: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	quit(0 if _bad.is_empty() else 1)


func _feast() -> void:
	await _world.travel(_meadow, 0.0)
	if not _check("an open meadow", await _settle_meadow()):
		return
	var life: RefCounted = _world._life._sim
	life.call("refill")
	life.call("force_hour", DAY)
	# Le geste du joueur n'est pas encore branché dans le monde : la vie ne connaît pas les bêtes.
	life.call("follow_herds", _world._herds._sim)
	_world._herds.bitten.connect(_on_bitten)
	_read_sheets()
	var eater := _eater()
	if not _check("a species that eats flesh", eater >= 0):
		return
	_tell_species("eaters", eater)
	# Leur peau pousse pendant que l'on tue, et que la morte repose.
	_summon(eater, _from, EATERS)
	if not await _hunt(eater):
		return
	process_frame.connect(_look)
	_stand_aside()
	if not await _call_up(eater, _from, EATERS, "the eaters"):
		return
	if not await _wait("a group to set out, 20 s after the death", _sets_out, 45.0):
		return
	await _pictures()
	_judge()


## De l'arrivée au départ.
func _pictures() -> void:
	if await _wait("the eaters to come near", _is_near, 45.0):
		var first := _nearest()
		var side := _aside_of(first)
		await _shoot("1-arrivee", _arriving.bind(first, side), 50.0)
	if not await _wait("a grip on the flesh", func() -> bool: return not _grips.is_empty(), 45.0):
		return
	# Le temps que les autres s'installent.
	await _pause(5.0)
	await _shoot("2-a-table", _still(_at_table()), 50.0)
	_check("a mouth seen in the flesh", await _mouth_picture())
	await _shoot("4-ventre", _still(_by_belly()), 50.0)
	if await _wait("the group to leave", _has_left, 150.0):
		await _shoot("5-depart", _leaving, 50.0)


## Les dents dans la chair, toutes les bêtes arrêtées à cet instant.
func _mouth_picture() -> bool:
	for turn in 8:
		var lowers := func() -> bool: return _lowering() != null
		if not await _wait("a mouth on its way down", lowers, 30.0):
			return false
		var beast := _lowering()
		# L'œil d'abord : un corps hors du champ garde une vieille pose.
		_eye.lens = 50.0
		_eye.pose = _at_mouth.bind(beast, _beside(beast))
		for i in 3:
			await process_frame
		var ends := func() -> bool: return _holds(beast) or not _lowers(beast)
		await _wait("its teeth", ends, 10.0)
		if _holds(beast):
			_world._herds.frozen = true
			_tell_mouth(beast)
			await _shoot("3-gueule", _eye.pose, 50.0)
			_world._herds.frozen = false
			return true
		_eye.pose = Callable()
	return false


## À combien ses dents sont du point visé, et du flanc de la morte.
func _tell_mouth(beast: OpenHerds.Beast) -> void:
	var id: int = beast.told["id"]
	var rig := beast.body.rig
	var meal: Dictionary = _world._herds._sim.call("meal", id)
	var flank := INF
	var dead: Creature = _world._herds.lying_body(_dead["id"])
	if dead != null:
		flank = rig.mouth_at.distance_to(dead.feeding_point(rig.mouth_at))
	print(
		(
			"HERD FEAST: teeth of beast %d, %.1f cm from their aim, %.1f cm from the flank"
			% [id, rig.mouth_gap * 100.0, flank * 100.0]
		)
	)
	print(
		(
			"HERD FEAST: its mouth weighs %.2f, the rule says it grips: %s"
			% [rig.mouth_weight, meal.get("grips", false)]
		)
	)


func _judge() -> void:
	var left: int = _flesh().get("left_pm", -1)
	_check("a group out for the carcass (is_out)", _group >= 0)
	_check("at table, %d at once" % _most, _most > 0)
	_check("the bridge tells their meal: %s" % [_fed.keys()], not _fed.is_empty())
	_check("numbered grips of mouths on screen: %s" % [_grips], not _grips.is_empty())
	var fewest := FEW
	for id: int in _fed:
		fewest = mini(fewest, int(_bites.get(id, 0)))
	_check("no eater gives up after a bite or two: %s" % [_bites], fewest >= FEW)
	_check("the flesh goes down, %d left of 1000" % left, left >= 0 and left < 1000)
	_check("no threat, no charge, no hunt: %s" % [_angry.keys()], _angry.is_empty())


# --- Tuer ---


## Une proie d'une autre espèce que les mangeuses, tuée par nos morsures ; une plus faible si elle
## ne cède pas.
func _hunt(eater: int) -> bool:
	var left := _preys(eater)
	for turn in 3:
		if left.is_empty():
			break
		var species: int = left[0]
		_tell_species("prey", species)
		_summon(species, _meat, 1)
		if not await _call_up(species, _meat, 1, "the prey"):
			return false
		if await _kill(_first(species, _meat)):
			return _check("killed by a bite", true)
		var gap: int = _sheets[species]["gap"]
		left.assign(left.filter(func(k: int) -> bool: return int(_sheets[k]["gap"]) < gap))
	return _check("killed by a bite", false)


func _kill(beast: OpenHerds.Beast) -> bool:
	_outcome = -1
	var id: int = beast.told["id"]
	var hero: Creature = _world.player
	var spot := _local(_meat)
	# De flanc, à un souffle de la gueule.
	var heading := _heading(_away.orthogonal())
	beast.body.move_to(spot, heading)
	beast.stance.fit(beast.body)
	var reach := beast.frame.girth + OpenHerds.OpenBodies.measure(hero).front + 0.1
	hero.move_to(spot + _away * reach, _heading(-_away))
	await _wait("our bites", _bite_on.bind(beast, heading), 20.0)
	if _outcome != KILLED:
		return false
	for one: Dictionary in _world._herds._sim.call("carcasses"):
		if one["id"] == id:
			_dead = one
	if _dead.is_empty():
		return false
	_meat = Vector2(_dead["at"]) / 1000.0
	var laid := func() -> bool:
		var body: Creature = _world._herds.lying_body(id)
		return body != null and body.is_settled()
	return await _wait("the dead one to lie still", laid, 10.0)


## Une image : elle est tenue là, et l'on mord dès que la gueule est prête. Vrai quand c'est fini.
func _bite_on(beast: OpenHerds.Beast, heading: float) -> bool:
	if _outcome in [SLIPPED, KILLED] or beast.dead or not is_instance_valid(beast.body):
		return true
	var spot := _local(_meat)
	beast.body.motor.position = spot
	beast.body.motor.heading = heading
	beast.body.body.shift_to(spot)
	# Dans cet ordre, comme le demande le pont : le répit finit, puis la gueule s'ouvre.
	if _world._herds.can_bite() and _world._life._sim.call("provoke"):
		_world._herds.bite()
	return false


func _on_bitten(outcome: int, species: int, id: int) -> void:
	print("HERD FEAST: bite, outcome %d, species %d, beast %d" % [outcome, species, id])
	_outcome = outcome


func _stand_aside() -> void:
	var at := _local(_meat + _away * ASIDE)
	if _world._trunks != null:
		at = _world._trunks.free_place(_world.player, at)
	_world.player.move_to(at, _heading(-_away))


# --- Ce que dit le pont ---


## À chaque image depuis la mort. `HerdTable` appelle `serve` et n'en garde pas la réponse : c'est
## le `grip_no` de `grips`. Une prise ne compte que si le corps la fait à l'écran, par son geste.
func _look() -> void:
	if not is_instance_valid(_world) or not _world.is_open:
		return
	var herds: Node3D = _world._herds
	var sim: RefCounted = herds._sim
	for beast: OpenHerds.Beast in herds._beasts.values():
		if beast.told.get("posture", 0) in DANGERS or beast.told.get("strikes", false):
			_angry["species %d, posture %d" % [beast.told["species"], beast.told["posture"]]] = true
	if _group < 0:
		return
	var seated := 0
	for beast in _eaters():
		var id: int = beast.told["id"]
		_listen(id, beast)
		var meal: Dictionary = sim.call("meal", id)
		if beast.told["posture"] != OpenHerds.HerdTable.FEED:
			continue
		seated += 1
		if meal.get("id", -1) == _dead["id"] and meal.get("day", -1) == _dead["day"]:
			_fed[id] = true
	_most = maxi(_most, seated)
	for grip: Dictionary in sim.call("grips"):
		var eater: OpenHerds.Beast = herds._beasts.get(grip["eater"])
		if eater == null or eater.unseen or eater.told.get("group", -1) != _group:
			continue
		if grip["id"] == _dead["id"] and grip["grip_no"] > 0 and _has_gesture(grip["eater"]):
			_grips[grip["eater"]] = grip["grip_no"]


## Suit le geste de cette mangeuse : combien de temps dans chacun de ses temps.
func _listen(id: int, beast: OpenHerds.Beast) -> void:
	var body := beast.body
	if _heard.get(id, 0) != body.get_instance_id():
		_heard[id] = body.get_instance_id()
		_stages[id] = {}
		body.fed.connect(_on_fed.bind(id, beast))
	if not _world._herds.frozen and body._feeding != null and body._feeding.active():
		var stages: Dictionary = _stages[id]
		var stage := _stage_of(beast)
		stages[stage] = float(stages.get(stage, 0.0)) + root.get_process_delta_time()


func _on_fed(step: StringName, _at: Vector3, id: int, beast: OpenHerds.Beast) -> void:
	if not step in [&"bite", &"miss"] or beast.told.get("posture", 0) != OpenHerds.HerdTable.FEED:
		return
	var body := beast.body
	var spent: Array[String] = []
	var stages: Dictionary = _stages[id]
	for stage: int in stages:
		var title: String = Feeding.State.find_key(stage)
		spent.append("%s %.1f" % [title, float(stages[stage])])
	_stages[id] = {}
	if step == &"bite":
		_bites[id] = int(_bites.get(id, 0)) + 1
		print("HERD FEAST: beast %d bites, no %d, %s" % [id, _bites[id], ", ".join(spent)])
		return
	# PLACE : ses pas n'avancent plus ; RISE : la gueule est descendue sans toucher.
	var left := body._feed_place.distance_to(body.motor.position)
	var where: String = Feeding.State.find_key(_stage_of(beast))
	print(
		(
			"HERD FEAST: beast %d misses at %s, mouth %.2f m off, %.2f m to step, pushed %s, %s"
			% [id, where, body.rig.mouth_gap, left, beast.pushed, ", ".join(spent)]
		)
	)


func _stage_of(beast: OpenHerds.Beast) -> int:
	var gesture: Feeding = beast.body._feeding
	return Feeding.State.DONE if gesture == null else gesture.state


func _has_gesture(id: int) -> bool:
	return _world._herds._table._meals.has(id)


## Un groupe est parti pour la morte : le nôtre, ou un du pays qui l'a devancé.
func _sets_out() -> bool:
	for beast: OpenHerds.Beast in _world._herds._beasts.values():
		var group: int = beast.told.get("group", -1)
		if not beast.dead and group >= 0 and _world._herds._sim.call("is_out", group):
			_group = group
			print("HERD FEAST: group %d, species %d, is out" % [group, beast.told["species"]])
			return true
	return false


## La carcasse, telle que la règle la dit à cette image ; vide si elle n'y est plus.
func _flesh() -> Dictionary:
	for one: Dictionary in _world._herds._sim.call("carcasses"):
		if one["id"] == _dead["id"] and one["day"] == _dead["day"]:
			return one
	return {}


func _eaters() -> Array[OpenHerds.Beast]:
	var found: Array[OpenHerds.Beast] = []
	for beast: OpenHerds.Beast in _world._herds._beasts.values():
		if beast.placed and not beast.dead and beast.told.get("group", -1) == _group:
			found.append(beast)
	return found


func _gap(beast: OpenHerds.Beast) -> float:
	return beast.body.motor.position.distance_to(_local(_meat))


## La mangeuse la plus proche de la morte ; nul sans aucune à l'écran.
func _nearest() -> OpenHerds.Beast:
	var best: OpenHerds.Beast = null
	for beast in _eaters():
		if best == null or _gap(beast) < _gap(best):
			best = beast
	return best


func _is_near() -> bool:
	var first := _nearest()
	return first != null and _gap(first) < ARRIVING


func _has_left() -> bool:
	var first := _nearest()
	if first == null or _gap(first) < LEFT:
		return false
	var sits := func(beast: OpenHerds.Beast) -> bool:
		return beast.told["posture"] == OpenHerds.HerdTable.FEED
	return not _eaters().any(sits)


func _lowers(beast: OpenHerds.Beast) -> bool:
	return is_instance_valid(beast.body) and _stage_of(beast) in LOWERING


## Ses dents tiennent : le geste a pris et tire, la gueule toute à lui.
func _holds(beast: OpenHerds.Beast) -> bool:
	if not is_instance_valid(beast.body) or beast.body.rig.mouth_weight < 1.0:
		return false
	return _stage_of(beast) == Feeding.State.PULL


## Une mangeuse dont la gueule descend sur la morte, du côté du ventre d'abord.
func _lowering() -> OpenHerds.Beast:
	var found: OpenHerds.Beast = null
	for beast in _eaters():
		var sits: bool = beast.told["posture"] == OpenHerds.HerdTable.FEED
		if beast.unseen or not sits or not _lowers(beast):
			continue
		var from := beast.body.motor.position - _local(_meat)
		if found == null or from.dot(_belly()) > 0.0:
			found = beast
	return found


# --- Images ---


func _shoot(title: String, pose: Callable, lens: float) -> void:
	_eye.lens = lens
	_eye.pose = pose
	for i in SETTLE:
		await process_frame
	await RenderingServer.frame_post_draw
	var path := _out.path_join("festin-%s.png" % title)
	var error := root.get_texture().get_image().save_png(path)
	_check("picture %s" % path, error == OK)
	if _world.land.walker.camera.is_position_in_frustum(_above(_hero_at(), 0.5)):
		print("HERD FEAST: the player is in the field of %s" % title)
	_eye.pose = Callable()


func _still(seen: PackedVector3Array) -> Callable:
	return func() -> PackedVector3Array: return seen


## De trois quarts devant elle, qui vient.
func _arriving(beast: OpenHerds.Beast, side: float) -> PackedVector3Array:
	if not is_instance_valid(beast.body):
		return PackedVector3Array()
	var body := beast.body
	var at := body.motor.position
	var ahead := body.motor.forward()
	var far := maxf(4.5, body._length() * 1.6)
	var hip: float = body.plan.hip_height
	var eye := at + (ahead + ahead.orthogonal() * side) * far
	return PackedVector3Array([_above(eye, maxf(1.2, hip)), _above(at, hip * 0.8)])


## Le côté d'où la photographier sans voir le joueur.
func _aside_of(beast: OpenHerds.Beast) -> float:
	var at := beast.body.motor.position
	var ahead := beast.body.motor.forward()
	var eye := at + (ahead + ahead.orthogonal()) * 4.5
	return 1.0 if _hides_hero(eye, at) else -1.0


## À six mètres du bord de la morte, en travers de celles qui mangent.
func _at_table() -> PackedVector3Array:
	var at := _local(_meat)
	var ahead := _ahead()
	for beast in _eaters():
		if beast.told["posture"] == OpenHerds.HerdTable.FEED:
			ahead = beast.body.motor.forward().orthogonal()
			break
	var far := 6.0
	var body: Creature = _world._herds.lying_body(_dead["id"])
	if body != null:
		var laid := body.lying_frame()
		far += maxf(laid["front"], laid["back"])
	var way := ahead if _hides_hero(at + ahead * far, at) else -ahead
	return PackedVector3Array([_above(at + way * far, 1.3), _above(at, 0.5)])


## À deux mètres de sa gueule, de profil.
func _at_mouth(beast: OpenHerds.Beast, way: Vector2) -> PackedVector3Array:
	if not is_instance_valid(beast.body):
		return PackedVector3Array()
	var mouth := beast.body.rig.mouth_at
	var eye := mouth + Vector3(way.x, 0.25, way.y).normalized() * 2.0
	return PackedVector3Array([eye, mouth])


## Le flanc d'où sa gueule est la plus dégagée des autres mangeuses.
func _beside(beast: OpenHerds.Beast) -> Vector2:
	var mouth := beast.body.rig.mouth_at
	var best := Vector2.RIGHT
	var most := -INF
	for side: float in [1.0, -1.0]:
		var way := beast.body.motor.forward().orthogonal() * side
		var eye := Vector2(mouth.x, mouth.z) + way * 2.0
		var free := 0.5 if _hides_hero(eye, Vector2(mouth.x, mouth.z)) else 0.0
		var close := 10.0
		for other in _eaters():
			if other != beast:
				close = minf(close, other.body.motor.position.distance_to(eye))
		if close + free > most:
			most = close + free
			best = way
	return best


## En plongée, du côté des pattes de la morte.
func _by_belly() -> PackedVector3Array:
	var at := _local(_meat)
	var eye := at + _belly().rotated(0.6) * 5.5
	if not _hides_hero(eye, at):
		eye = at + _belly().rotated(-0.6) * 5.5
	return PackedVector3Array([_above(eye, 2.4), _above(at, 0.3)])


## Par-dessus la morte, vers celles qui s'en vont.
func _leaving() -> PackedVector3Array:
	var first := _nearest()
	if first == null:
		return PackedVector3Array()
	var at := _local(_meat)
	var to := first.body.motor.position
	var eye := at - (to - at).normalized() * 6.0
	return PackedVector3Array([_above(eye, 1.9), _above(to, 0.5)])


func _ahead() -> Vector2:
	var heading: float = _dead["heading"]
	return Vector2(sin(heading), cos(heading))


## Vers où vont ses pattes : couchée sur le flanc droit (1), vers sa gauche.
func _belly() -> Vector2:
	var side: int = _dead["side"]
	return _ahead().orthogonal() * side


## De cet œil, le joueur est hors du champ.
func _hides_hero(eye: Vector2, target: Vector2) -> bool:
	return absf((target - eye).angle_to(_hero_at() - eye)) > 0.95


func _hero_at() -> Vector2:
	return _world.player.motor.position


func _above(at: Vector2, high: float) -> Vector3:
	var bed: float = _world.land.ground.height(at.x, at.y)
	return Vector3(at.x, bed + high, at.y)


# --- Les espèces ---


func _read_sheets() -> void:
	var sim: RefCounted = _world._herds._sim
	for k: int in sim.call("species_count"):
		var sheet: Dictionary = sim.call("body", k)
		if not sheet.is_empty():
			_sheets[k] = sheet


func _kg(species: int) -> float:
	return int(_sheets[species]["mass_g"]) / 1000.0


## Écart à une masse, en doublements.
func _octaves(species: int, kg: float) -> float:
	return absf(log(_kg(species) / kg) / log(2.0))


## Une charognarde d'abord, ni chasseuse ni plus forte que nous si l'on peut ; -1 : aucune.
func _eater() -> int:
	var best := -1
	var least := INF
	for species: int in _sheets:
		var sheet: Dictionary = _sheets[species]
		var rank := FLESH_EATERS.find(int(sheet["diet"]))
		if rank < 0:
			continue
		var cost := rank * 10.0 + _octaves(species, 150.0)
		cost += 20.0 if int(sheet["temperament"]) == HUNTING else 0.0
		cost += 15.0 if int(sheet["gap"]) > 0 else 0.0
		if cost < least:
			least = cost
			best = species
	return best


## Les proies que nos morsures blessent, la meilleure d'abord : du poids voulu, puis qui ne nous
## attaque pas.
func _preys(eater: int) -> Array[int]:
	var costs := {}
	for species: int in _sheets:
		var sheet: Dictionary = _sheets[species]
		if species == eater or int(sheet["gap"]) > 1:
			continue
		var kg := _kg(species)
		var cost := _octaves(species, 200.0)
		cost += 0.0 if kg >= PREY_KG.x and kg <= PREY_KG.y else 20.0
		cost += 0.0 if int(sheet["temperament"]) in [FEARFUL, SOCIABLE] else 5.0
		cost += 5.0 if int(sheet["gap"]) > 0 else 0.0
		costs[species] = cost
	var found: Array[int] = []
	found.assign(costs.keys())
	found.sort_custom(func(a: int, b: int) -> bool: return costs[a] < costs[b])
	return found


func _tell_species(what: String, species: int) -> void:
	var sheet: Dictionary = _sheets[species]
	print(
		(
			"HERD FEAST: %s, species %d, %.0f kg, diet %d, temperament %d, gap %d"
			% [what, species, _kg(species), sheet["diet"], sheet["temperament"], sheet["gap"]]
		)
	)


# --- Poser un groupe ---


func _summon(species: int, at: Vector2, count: int) -> void:
	_world._herds.at_once = 60.0
	_world._herds._sim.call("summon", species, Vector2i((at * 1000.0).round()), count)


## Attend la peau, puis la première bête. Reposé si son éveil en vue a expiré entre-temps.
func _call_up(species: int, at: Vector2, count: int, what: String) -> bool:
	var grown := func() -> bool:
		var kind: OpenHerds.Kind = _world._herds._kinds.get(species)
		return kind != null and kind.ready
	if not await _wait("the skin of %s" % what, grown, 75.0):
		return false
	if _first(species, at) == null:
		_summon(species, at, count)
	var stands := func() -> bool: return _first(species, at) != null
	return await _wait("%s to stand there" % what, stands, 25.0)


## La plus proche de cette place ; une de même espèce, d'un groupe du pays, peut vivre plus loin.
func _first(species: int, at: Vector2) -> OpenHerds.Beast:
	var best: OpenHerds.Beast = null
	var least := STRAYS
	for beast: OpenHerds.Beast in _world._herds._beasts.values():
		if not beast.placed or beast.dead or beast.told.get("species", -1) != species:
			continue
		var far := beast.body.motor.position.distance_to(_local(at))
		if far < least:
			least = far
			best = beast
	return best


# --- Le pré ---


## Cherche le pré, y va, et le relit une fois ses bois arrivés ; trois essais.
func _settle_meadow() -> bool:
	for turn in 3:
		await _pause(1.5)
		if not _find_meadow():
			return false
		await _world.travel(_meat + _away * ASIDE, _heading(-_away))
		await _pause(1.5)
		if _is_flat(_meat):
			var lawn := _lawn(_meat)
			print("HERD FEAST: grass %.2f tall, on %.2f of the ground" % [lawn.y, lawn.x])
			return true
	return false


## Le plus proche pré plat et ras, d'où un chemin libre mène dans un autre carré ; sans sol ras
## alentour (`--meadow=`), le plus proche pré plat.
func _find_meadow() -> bool:
	return _seek_meadow(true) or _seek_meadow(false)


func _seek_meadow(short: bool) -> bool:
	var here := _place()
	for ring in 12:
		var count := maxi(ring * 6, 1)
		for k in count:
			var at := here + Vector2.from_angle(TAU * k / count) * ring * 20.0
			if short and not _is_short(at):
				continue
			if _is_flat(at) and _find_ways(at):
				print("HERD FEAST: meadow at %s, the eaters at %s" % [_meat, _from])
				return true
	return false


## L'herbe du pays : part du sol qu'elle couvre, puis sa taille.
func _lawn(at: Vector2) -> Vector4:
	return _world.land.ground.soil_maps.read_one(at, LAWN)


func _is_short(at: Vector2) -> bool:
	var lawn := _lawn(at)
	return lawn.x <= SPARSE or lawn.y <= SHORT


## Un arbre ou un arbuste à moins de tant : `woods.obstacles` ne dit pas les arbustes.
func _has_plants(at: Vector2, radius: float) -> bool:
	var pool: Node3D = _world.land.woods.pool
	var shift := Vector2(pool.position.x, pool.position.z)
	for key: Vector2i in pool.around(at - shift, radius):
		var data: PackedFloat32Array = pool.buckets[key]
		var from: Vector2 = pool.corner(key) + shift - at
		for i in range(0, data.size(), pool.STRIDE):
			if (from + Vector2(data[i], data[i + 2])).length() < radius:
				return true
	return false


func _is_flat(at: Vector2) -> bool:
	var high := _high(at)
	for k in 8:
		for far: float in [ROOM * 0.4, ROOM]:
			var by := at + Vector2.from_angle(TAU * k / 8.0) * far
			if _depth(by) > -0.1 or absf(_high(by) - high) > 0.15 + 0.06 * far:
				return false
	var woods: Node3D = _world.land.woods
	if woods == null:
		return true
	if _has_plants(_local(at), ROOM):
		return false
	return woods.understory == null or woods.understory.obstacles(_local(at), ROOM * 0.5).is_empty()


func _find_ways(at: Vector2) -> bool:
	for k in 24:
		var way := Vector2.from_angle(TAU * k / 24.0)
		var from := at + way * COMES_FROM
		if _square(from) == _square(at) or not _is_walked(at, way):
			continue
		for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0]:
			var back := (-way).rotated(turn)
			var stand := at + back * ASIDE
			if _depth(stand) < -0.1 and absf(_high(stand) - _high(at)) < 3.0:
				_meat = at
				_from = from
				_away = back
				return true
	return false


## Aucune eau ni talus jusqu'aux mangeuses.
func _is_walked(at: Vector2, way: Vector2) -> bool:
	var before := _high(at)
	for step in range(2, int(COMES_FROM) + 6, 2):
		var by := at + way * step
		var now := _high(by)
		if _depth(by) > -0.1 or absf(now - before) > 0.6:
			return false
		before = now
	return true


func _square(at: Vector2) -> Vector2i:
	return Vector2i((at / SQUARE).floor())


func _place() -> Vector2:
	return Vector2(_world.place_mm()) / 1000.0


func _local(place: Vector2) -> Vector2:
	return place - Vector2(_world.land.ground.anchor) * _world.STEP


func _high(place: Vector2) -> float:
	var at := Vector2i((place * 1000.0).round())
	return _world.land.ground.source.call("height_mm", at.x, at.y) / 1000.0


## Ce qu'il y a d'eau là ; négatif au sec.
func _depth(place: Vector2) -> float:
	var at := _local(place)
	return maxf(_world.land.water_level(at.y), _world._lakes.level_at(at)) - _high(place)


func _heading(way: Vector2) -> float:
	return atan2(way.x, way.y)


# --- Une vie d'essai ---


func _enter() -> bool:
	for end: String in ["", ".bak"]:
		if FileAccess.file_exists(RECORD + end):
			DirAccess.remove_absolute(RECORD + end)
	var body := Marshalls.raw_to_base64(CreatureBody.sample(HERO))
	var record := {
		"age": _open_world.AGE,
		"version": _open_world.SAVE_VERSION,
		"seed": "1",
		"site": SITE,
		"lineage": 0,
		"temper": 1,
		"cell": "",
		"born": body,
		"body": body,
		"trame": {},
	}
	_open_world.book(RECORD).write(record)
	_open_world.launch = {"record": RECORD}
	change_scene_to_file(WORLD)
	var opened := func() -> bool:
		return current_scene != null and current_scene.get("is_open") == true
	if not await _wait("the world to open", opened, 200.0):
		return false
	_world = current_scene
	_world._life._layer.visible = false
	_eye = Eye.new(_world.land, _world._den)
	_eye.lakes = _world._lakes
	_eye.fit(_world.player)
	_world._camera = _eye
	return _check("the world has its beasts", _world._herds._sim != null)


# --- Attendre et juger ---


func _time_left() -> float:
	return _within - (Time.get_ticks_msec() - _began) / 1000.0


## Attend au plus `most` secondes, et jamais au-delà de `--within` ; sinon, dit ce qu'on attendait.
func _wait(what: String, done: Callable, most: float) -> bool:
	var patience := minf(most, _time_left())
	var since := Time.get_ticks_msec()
	while not done.call():
		if Time.get_ticks_msec() - since >= patience * 1000.0:
			return _check("waited %.0f s for %s" % [maxf(patience, 0.0), what], false)
		await process_frame
	var took := (Time.get_ticks_msec() - since) / 1000.0
	print("HERD FEAST: %s, in %.1f s, %.0f s left" % [what, took, _time_left()])
	return true


func _pause(seconds: float) -> void:
	await create_timer(minf(seconds, maxf(_time_left(), 0.1))).timeout


func _check(what: String, good: bool) -> bool:
	print("  %s  %s" % ["ok  " if good else "FAIL", what])
	if not good:
		_bad.append(what)
	return good
