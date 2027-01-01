extends SceneTree
## Un vrai repas de troupeau dans le monde ouvert, avec la vraie règle (spec 054, D2), et ses
## images. En fenêtre : sans carte graphique, le monde ne s'ouvre pas.
##
##   godot --path godot --windowed --resolution 1920x1080 --script
##     res://world/open_herd_feast_shots.gd -- --out=<dossier> --peaceful --no-music --weather=sec
##     --quality=3
##
## Le jour, sur un sol ras s'il y en a : une proie tuée par de vraies morsures, un groupe de
## mangeuses appelé à 60 m, le joueur immobile à 20 m. Tout passe par le vrai pont. De la mise en
## scène : les groupes sont posés là (`summon`), la proie est tenue devant la gueule du joueur
## jusqu'à sa mort, et l'herbe est couchée entre l'œil de côté et la morte.
## `--peaceful`, exigé : les groupes du pays sont paisibles, aucun ne vient chasser le joueur ; ceux
## que l'on pose n'en dépendent pas. `--meadow=<x>,<y>` : un autre pré (m). `--within=360` :
## secondes en tout, ouverture du monde comprise ; le départ en prend cent et plus.
##
## Deux images de côté, du même œil, `2-cote-debut` et `5-cote-fin` : la morte, une tête dans la
## chair et la plaie qui grandit. Elles et `4-gueule` arrêtent toutes les bêtes (`OpenHerds.frozen`)
## quand les dents tirent. Le journal dit ce qui écarte les prés, chaque bouchée, les secondes de
## chaque temps du geste, et où il manque. Rend `HERD FEAST: PASS` ou `HERD FEAST: FAIL …`.

const Creature := preload("res://locomotion/creature.gd")
const Feeding := preload("res://locomotion/feeding.gd")
const OpenHerds := preload("res://world/open_herds.gd")
const FeastMeadow := preload("res://world/open_herd_feast_meadow.gd")
const WORLD := "res://world/open_world.tscn"
const RECORD := "user://essai-festin.sav.monde"
const SITE := "two_water_lake"
## Le corps d'essai, de taille ordinaire, et une prairie où un pré se trouve (m).
const HERO := 4
const MEADOW := Vector2(41472.0, 25500.0)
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
## Une bête posée se cherche à moins de tant de sa place : elle a pu marcher (m).
const STRAYS := 45.0
## Leur arrivée se prend à tant de la morte ; reparties, elles en sont toutes à tant (m).
const ARRIVING := 28.0
const LEFT := 10.0
## Images laissées au lissage avant chaque prise.
const SETTLE := 40
## Une gueule qui descend : il reste une demi-seconde et plus avant que ses dents tiennent.
const LOWERING: Array[int] = [Feeding.State.DOWN, Feeding.State.TOUCH, Feeding.State.GRAB]
## L'œil de côté : à tant de la bouchée, à tant du sol (m) ; l'herbe met tant à se coucher (ms).
const BESIDE := 3.5
const EYE_HIGH := 1.25
const GRASS_FALLS := 1500
## On tire au moins à cette part de l'à-coup (`pull_pm`) ; de côté, une image de la fin toutes les
## tant (ms), la dernière est gardée.
const TUGGING := 500
const EVERY := 10000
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
## Mangeuse -> la prise que ses dents tiennent ; et les prises quittées pendant que la règle tirait.
var _held := {}
var _slips := {}
## L'œil de côté et ce qu'il regarde ; vide avant la première bouchée.
var _side := PackedVector3Array()
## Ce que la règle laissait de la morte à chaque image de côté, sur mille.
var _left_then: Array[int] = []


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
	var meadow := FeastMeadow.new(_world)
	if not _check("an open meadow", await meadow.settle()):
		return
	_meat = meadow.meat
	_from = meadow.from
	_away = meadow.away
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
	var lowers := func() -> bool: return _lowering() != null
	if not await _wait("a mouth on its way down", lowers, 60.0):
		return
	_side = _side_of(_lowering())
	_check("the first bites, from the side", await _first_side())
	await _shoot("3-a-table", _still(_at_table()), 50.0)
	_check("a mouth seen in the flesh", await _mouth_picture())
	await _last_side()
	if _check("the group leaves", _has_left()):
		await _shoot("6-depart", _leaving, 50.0)


## Les dents qui tirent, vues de côté, toutes les bêtes arrêtées à cet instant.
func _first_side() -> bool:
	_eye.lens = 50.0
	_eye.pose = _still(_side)
	var since := Time.get_ticks_msec()
	var pulls := func() -> bool:
		return Time.get_ticks_msec() - since > GRASS_FALLS and _seen_pulling() != null
	if not await _wait("teeth pulling, seen from the side", pulls, 45.0):
		_eye.pose = Callable()
		return false
	_world._herds.frozen = true
	_tell_side()
	await _shoot("2-cote-debut", _still(_side), 50.0)
	_world._herds.frozen = false
	return true


## Du même œil jusqu'au départ : la dernière image où des dents tirent.
func _last_side() -> void:
	var last: Image = null
	var began := Time.get_ticks_msec()
	var since := began - EVERY + GRASS_FALLS
	_eye.lens = 50.0
	_eye.pose = _still(_side)
	while not _has_left() and Time.get_ticks_msec() - began < 150000 and _time_left() > 5.0:
		await process_frame
		if Time.get_ticks_msec() - since < EVERY or _seen_pulling() == null:
			continue
		_world._herds.frozen = true
		_tell_side()
		for i in SETTLE:
			await process_frame
		await RenderingServer.frame_post_draw
		last = root.get_texture().get_image()
		_world._herds.frozen = false
		since = Time.get_ticks_msec()
	_eye.pose = Callable()
	if not _check("the last bites, from the side", last != null):
		return
	var path := _out.path_join("festin-5-cote-fin.png")
	_check("picture %s" % path, last.save_png(path) == OK)
	var grown := _left_then.size() > 1 and _left_then[-1] < _left_then[0]
	_check("the wound grows between the two, left %s of 1000" % [_left_then], grown)


func _tell_side() -> void:
	var beast := _seen_pulling()
	var flesh := _flesh()
	var left: int = flesh.get("left_pm", -1)
	var bites: Array = flesh.get("bites", [])
	_left_then.append(left)
	print("HERD FEAST: from the side, %d left of 1000, %d hollows" % [left, bites.size()])
	if beast != null:
		_tell_mouth(beast)
	# L'herbe couchée sous une morte : `open_flesh.gd` l'a prise en charge, et la carte la garde.
	var grass: RefCounted = _world._life._flesh._grass
	var laid: bool = grass._ages.has(_dead["id"])
	var kept: bool = _world.land.trail.traces.covers(_local(_meat))
	_check("the grass is laid under the dead one", laid and kept)


## Les dents dans la chair de tout près, toutes les bêtes arrêtées à cet instant.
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
		var ends := func() -> bool: return _pulls(beast) or not (_lowers(beast) or _holds(beast))
		await _wait("its teeth", ends, 10.0)
		if _pulls(beast):
			_world._herds.frozen = true
			_tell_mouth(beast)
			await _shoot("4-gueule", _eye.pose, 50.0)
			_world._herds.frozen = false
			return true
		_eye.pose = Callable()
	return false


## À combien ses dents sont de la peau qu'elles tirent, et du flanc de la morte.
func _tell_mouth(beast: OpenHerds.Beast) -> void:
	var id: int = beast.told["id"]
	var rig := beast.body.rig
	var row := _row_of(id)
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
			(
				"HERD FEAST: grip %d, tug %d of %d, pulls %d of 1000"
				% [row["grip_no"], row["tug"] + 1, row["tugs"], row["pull_pm"]]
			)
			if not row.is_empty()
			else "HERD FEAST: the rule holds no grip for it"
		)
	)


func _judge() -> void:
	var left: int = _flesh().get("left_pm", -1)
	_check("a group out for the carcass (is_out)", _group >= 0)
	_check("at table, %d at once" % _most, _most > 0)
	_check("the bridge tells their meal: %s" % [_fed.keys()], not _fed.is_empty())
	_check("numbered grips of mouths on screen: %s" % [_grips], not _grips.is_empty())
	_check("no mouth leaves the skin while the rule pulls: %s" % [_slips.keys()], _slips.is_empty())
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
	var at := _local(_meat + _away * FeastMeadow.ASIDE)
	if _world._trunks != null:
		at = _world._trunks.free_place(_world.player, at)
	_world.player.move_to(at, _heading(-_away))


# --- Ce que dit le pont ---


## À chaque image depuis la mort. Une prise ne compte que si le corps la fait à l'écran, par son
## geste ; une fois les dents à la peau, elles y restent jusqu'à ce que la règle la finisse.
func _look() -> void:
	if not is_instance_valid(_world) or not _world.is_open:
		return
	var herds: Node3D = _world._herds
	var sim: RefCounted = herds._sim
	for beast: OpenHerds.Beast in herds._beasts.values():
		if beast.told.get("posture", 0) in DANGERS or beast.told.get("strikes", false):
			_angry["species %d, posture %d" % [beast.told["species"], beast.told["posture"]]] = true
	if not _side.is_empty() and Engine.get_process_frames() % 30 == 0:
		_press_grass()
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
			if eater.body.jaws_on_skin():
				_held[grip["eater"]] = grip["grip_no"]
			elif _held.get(grip["eater"], -1) == grip["grip_no"]:
				_slips["beast %d, grip %d" % [grip["eater"], grip["grip_no"]]] = true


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
	if not step in [&"touch", &"miss"] or beast.told.get("posture", 0) != OpenHerds.HerdTable.FEED:
		return
	var body := beast.body
	var spent: Array[String] = []
	var stages: Dictionary = _stages[id]
	for stage: int in stages:
		var title: String = Feeding.State.find_key(stage)
		spent.append("%s %.1f" % [title, float(stages[stage])])
	_stages[id] = {}
	if step == &"touch":
		_bites[id] = int(_bites.get(id, 0)) + 1
		print("HERD FEAST: beast %d bites, no %d, %s" % [id, _bites[id], ", ".join(spent)])
		return
	# `place` : ses pas n'avancent plus ; `contact` : la gueule est descendue sans toucher.
	var gesture: Feeding = body._feeding
	var to := Vector2(body._feed_at.x, body._feed_at.z) - body.motor.position
	var off := absf(angle_difference(body.motor.heading, atan2(to.x, to.y)))
	print(
		(
			"HERD FEAST: beast %d misses at %s by %.3f m, mouth %.2f m off, %s"
			% [id, gesture.lost_at, gesture.lost_by, body.rig.mouth_gap, ", ".join(spent)]
		)
	)
	print(
		(
			"HERD FEAST: it aims %.2f rad aside, turning %s, to be led %s, pushed %s, %d fps"
			% [
				off,
				body._feed_turning,
				body._feed_left,
				beast.pushed,
				Engine.get_frames_per_second(),
			]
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


## Ses dents sont à la peau.
func _holds(beast: OpenHerds.Beast) -> bool:
	return is_instance_valid(beast.body) and beast.body.jaws_on_skin()


## Sa prise sur la morte, telle que la règle la dit ; vide sans elle.
func _row_of(id: int) -> Dictionary:
	for row: Dictionary in _world._herds._sim.call("grips"):
		if row["eater"] == id and row["id"] == _dead["id"]:
			return row
	return {}


## Elles tiennent, et la règle tire fort.
func _pulls(beast: OpenHerds.Beast) -> bool:
	if not _holds(beast):
		return false
	var pull: int = _row_of(beast.told["id"]).get("pull_pm", 0)
	return pull >= TUGGING


## Une mangeuse qui tire, la gueule dans le champ de l'œil de côté et personne devant ; ou nul.
func _seen_pulling() -> OpenHerds.Beast:
	var eye := Vector2(_side[0].x, _side[0].z)
	for beast in _eaters():
		if beast.unseen or not _pulls(beast):
			continue
		var mouth := beast.body.rig.mouth_at
		if not _world.land.walker.camera.is_position_in_frustum(mouth):
			continue
		if _clear_of(eye, Vector2(mouth.x, mouth.z), beast) > 0.0:
			return beast
	return null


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


## De côté, à `BESIDE` de la bouchée de cette mangeuse : elle de profil, la morte et la plaie, sans
## autre corps devant. Choisi une fois, pour les deux images.
func _side_of(beast: OpenHerds.Beast) -> PackedVector3Array:
	var bite := Vector2(beast.body._feed_at.x, beast.body._feed_at.z)
	var across := beast.body.motor.forward().orthogonal()
	var best := across
	var most := -INF
	for turn: float in [0.0, 0.35, -0.35, 0.7, -0.7]:
		for side: float in [1.0, -1.0]:
			var way := (across * side).rotated(turn)
			var eye := bite + way * BESIDE
			var worth := minf(_clear_of(eye, bite, beast), 1.5) - absf(turn) * 0.5
			worth -= 0.0 if _hides_hero(eye, bite) else 1.0
			if worth > most:
				most = worth
				best = way
	print("HERD FEAST: the side eye, %.2f m of free sight" % most)
	var target := bite.lerp(_local(_meat), 0.35)
	return PackedVector3Array([_above(bite + best * BESIDE, EYE_HIGH), _above(target, 0.35)])


## De cette ligne de vue au corps le plus proche des autres mangeuses (m) ; négatif : il la coupe.
func _clear_of(eye: Vector2, to: Vector2, but: OpenHerds.Beast) -> float:
	var free := INF
	for other in _eaters():
		if other == but:
			continue
		var at := other.body.motor.position
		var ahead := other.body.motor.forward()
		var croup := at - ahead * other.frame.back
		var muzzle := at + ahead * other.frame.front
		var near := Geometry2D.get_closest_points_between_segments(eye, to, croup, muzzle)
		free = minf(free, near[0].distance_to(near[1]) - other.frame.girth)
	return free


## De la mise en scène : les brins se couchent de l'œil de côté à la morte.
func _press_grass() -> void:
	var eye := Vector2(_side[0].x, _side[0].z)
	var to := _local(_meat)
	for i in 5:
		_world.land.trail.body(eye.lerp(to, i / 5.0), 0.0, 1.0, 1.0)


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


# --- Places ---


func _local(place: Vector2) -> Vector2:
	return place - Vector2(_world.land.ground.anchor) * _world.STEP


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
