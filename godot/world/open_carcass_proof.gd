extends SceneTree
## Preuve du pont de la morsure et du repas (spec 054, morceau B) : deux morsures, une prise, un
## repas, par les seuls appels que le jeu fera. Aucune image : ni corps dessiné, ni décor.
##
##   godot --headless --path godot --script res://world/open_carcass_proof.gd
##
## Rend `CARCASS: PASS` ; un contrôle qui n'a pas pu se faire est un échec.

const SITE := "meltwater_pool"
const FRAME := 1.0 / 60.0
const PLAYER := 4294967295
const EAT := 1
const FLESH := 6
const WOUNDED := 2
const KILLED := 3
## Omnivore, dans `capabilities.senses`.
const OMNIVORE := 2
## La proie, devant le museau du joueur (mm).
const BESIDE := Vector2i(0, 1300)

var _bad: Array[String] = []
var _ground: Object
var _country: Object
var _herds: Object
var _wild: Object
var _hero: CreatureBody
var _at := Vector2i.ZERO
## La proie, tenue sur place : numéro et place.
var _prey := -1
var _prey_at := Vector2i.ZERO
var _state := {}
var _ends: Array = []
var _bites: Array = []
var _flying := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _play()
	print("CARCASS: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	quit()


func _check(title: String, good: bool) -> bool:
	print("CARCASS: %s: %s" % ["ok" if good else "NO", title])
	if not good:
		_bad.append(title)
	return good


func _play() -> void:
	_ground = ClassDB.instantiate("WorldGround")
	_ground.call("configure", 1)
	while not _ground.call("is_ready"):
		await process_frame
	_country = ClassDB.instantiate("CountrySim")
	_country.call("open", 1, PackedByteArray(), 1, false)
	_herds = ClassDB.instantiate("HerdSim")
	if not _check("a fauna", _open_herds(CreatureBody.sample(4))):
		return
	var recipe := _omnivore()
	if not _check("an omnivore", not recipe.is_empty()):
		return
	_hero = CreatureBody.new()
	_hero.load(recipe)
	_check("a body without its skin gives no mouth", not _herds.call("set_player_body", _hero))
	await _grow(_hero, false)
	_check("a whole skin gives one", _herds.call("set_player_body", _hero))
	# La faune se mesure à ce corps ; les bêtes neuves gardent la bouche donnée avant.
	_check("a fauna for this body", _open_herds(recipe))
	_at = _ground.call("home_mm", SITE) + Vector2i(60000, 0)
	_open_life()
	var species := await _embody_prey()
	if not _check("a prey with flesh stands there", species >= 0):
		return
	if _check("two bites kill it", _kill()):
		_eat(species)


func _open_herds(recipe: PackedByteArray) -> bool:
	return _herds.call("open", _ground, _country, SITE, recipe, false, PackedByteArray())


## Un corps qui mange de la chair : un corps de départ, sinon une bête de la faune.
func _omnivore() -> PackedByteArray:
	var recipes: Array[PackedByteArray] = []
	for k in 24:
		recipes.append(CreatureBody.sample(k))
	for k: int in _herds.call("species_count"):
		recipes.append(_herds.call("body", k).get("recipe", PackedByteArray()))
	for recipe in recipes:
		var body := CreatureBody.new()
		if recipe.is_empty() or not body.load(recipe):
			continue
		if body.capabilities()["senses"]["diet"] == OMNIVORE:
			return recipe
	return PackedByteArray()


func _grow(body: CreatureBody, levels: bool) -> void:
	body.grow_skin({"steps": 40, "levels": levels})
	while not body.skin_ready():
		await process_frame
	body.take_skin()


func _open_life() -> void:
	var able: Dictionary = _hero.capabilities()
	var place := {
		"home": _ground.call("home_mm", SITE),
		"walk": able["walk"],
		"cruise": able["cruise"],
		"safe_fall": 3.0,
		"senses": able["senses"],
	}
	_wild = ClassDB.instantiate("WildSim")
	_check("a life", _wild.call("open", _ground, _country, place, PackedByteArray()))
	_check("no bite before the herds are known", not _wild.call("provoke"))
	_wild.call("follow_herds", _herds)


## La première espèce plus faible que nous, avec sa peau et sa table.
func _embody_prey() -> int:
	for k: int in _herds.call("species_count"):
		var entry: Dictionary = _herds.call("body", k)
		if entry.is_empty() or entry["gap"] > -1:
			continue
		var body := CreatureBody.new()
		body.load(entry["recipe"])
		await _grow(body, true)
		_herds.call("summon", k, _at, 1)
		_herds.call("embody", k)
		if not _herds.call("set_body", k, body):
			continue
		for i in 240:
			_frame()
			if _prey >= 0:
				return k
		return -1
	return -1


## Une image, dans l'ordre d'`open_world.gd`. `gesture` : ce que fait le joueur, entre sa vie et
## les bêtes.
func _frame(gesture := Callable(), flying := false) -> void:
	var places := PackedInt32Array([-1, _at.x, _at.y, int(flying)])
	var shapes := _shape(PI, _at)
	if _prey >= 0:
		places.append_array(PackedInt32Array([_prey, _prey_at.x, _prey_at.y, 2]))
		shapes.append_array(_shape(0.0, _prey_at))
	_herds.call("part", FRAME, places, shapes)
	var senses := {"player": _at, "acting": true, "airborne": flying, "flying": flying}
	_state = _wild.call("tick", senses, FRAME)
	_herds.call(
		"set_prey", _state["safe"], _state["wounded"], _state["in_water"], _state["water_mm"]
	)
	if gesture.is_valid():
		gesture.call()
	if _prey >= 0:
		_herds.call("moved", _prey, _prey_at, 0.0, 0.0)
	for beast: Dictionary in _herds.call("step", FRAME, _at, 0.0, true):
		if _prey < 0 and Vector2(beast["at"] - _at).length() < 8000.0:
			_prey = beast["id"]
			_prey_at = beast["at"]
			_at = _prey_at + BESIDE
	_bites.append_array(_herds.call("bites"))
	_ends.append_array(_herds.call("ends"))


func _shape(heading: float, at: Vector2i) -> PackedFloat32Array:
	var feet: float = _ground.call("height_mm", at.x, at.y) / 1000.0
	return PackedFloat32Array(
		[heading, 0.0, 0.0, 0.0, 0.6, 0.6, 0.2, feet, 0.8, 60.0, 0.5, 0.0, 0.0, 0.0, 0.0, 0.0]
	)


func _kill() -> bool:
	_herds.call("set_deadly", true)
	var bite := func() -> void:
		if _wild.call("provoke"):
			_herds.call("bite")
	for i in 600:
		_frame(bite)
		if not _bites.is_empty() and _bites[-1]["outcome"] == KILLED:
			break
	print("CARCASS: bites %s" % [_bites])
	if _bites.is_empty():
		return false
	var last: Dictionary = _bites[-1]
	_check("the bites name who bit", last["by"] == PLAYER and last["on"] == _prey)
	_check(
		"a wound came first",
		_bites.any(func(b: Dictionary) -> bool: return b["outcome"] == WOUNDED)
	)
	return last["outcome"] == KILLED


func _eat(species: int) -> void:
	_prey = -1
	_frame()
	var count: int = _herds.call("flesh_count")
	var lying: Array = _herds.call("carcasses")
	if not _check("one carcass", lying.size() == 1):
		return
	var dead: Dictionary = lying[0]
	print("CARCASS: %s" % [dead])
	_check("whole, of this species", dead["species"] == species and dead["left_pm"] == 1000)
	_check("its table came", dead["lean_pm"].size() > 0 and dead["bites"].is_empty())
	_check("the same list while nothing moves", is_same(lying, _herds.call("carcasses")))
	var near: Dictionary = _herds.call("nearest_flesh", 10.0)
	print("CARCASS: near %s" % [near])
	if not _check("in reach", near.get("in_reach", false)):
		return
	_check("eating it is offered", _state["target"] == EAT and _state["meal"] == FLESH)
	var place: Dictionary = _herds.call("any_place", near["id"], near["day"])
	var aimed: Dictionary = _herds.call("aim", near["id"], near["day"], place)
	print("CARCASS: place %s, aimed %s" % [place, aimed])
	if not _check("a place, and the same once aimed", place["why"] == -1 and aimed == place):
		return
	_check("the jaws are still busy with the kill", not _herds.call("can_grip"))
	for i in 120:
		if not _herds.call("can_grip"):
			_frame()
	_wild.call("events")
	_ends.clear()
	var hunger: float = _state["hunger"]
	var grip: int = _grip(near, aimed)
	_check("it holds", grip > 0 and _herds.call("grips").size() == 1)
	print("CARCASS: grip %s" % [_herds.call("grips")])
	_check("a grip that starts moves no list", _herds.call("flesh_count") == count)
	for i in 300:
		_frame()
	_fed(grip, hunger, count)
	_refused_then_dropped(near, aimed)
	_herds.call("show_only_peaceful", _at, 4)
	_frame()
	_check("new beasts: an empty list", _herds.call("carcasses").is_empty())
	_check("and its count moved on", _herds.call("flesh_count") > count)


func _grip(near: Dictionary, place: Dictionary) -> int:
	var got := [0]
	_frame(func() -> void: got[0] = _herds.call("grip", near["id"], near["day"], place))
	return got[0]


func _fed(grip: int, hunger: float, count: int) -> void:
	print("CARCASS: ends %s" % [_ends])
	if not _check("one end, and it gave", _ends.size() == 1 and _ends[0]["gave"]):
		return
	var end: Dictionary = _ends[0]
	_check("this very grip", end["grip_no"] == grip and not end["refused"] and end["why"] == -1)
	_check("its masses are told", end["eater_g"] > 0 and end["carcass_g"] > 0)
	var ate: Array = _wild.call("events").filter(
		func(e: Dictionary) -> bool: return e["type"] == 0 and e["detail"] == FLESH
	)
	_check("the life is fed once", ate.size() == 1 and _state["hunger"] >= hunger)
	_check("the list moved", _herds.call("flesh_count") > count)
	var bites: Array = _herds.call("carcasses")[0]["bites"]
	_check("one bite on the body", bites.size() == 1 and bites[0]["deep_mm"] > 0)


func _refused_then_dropped(near: Dictionary, aimed: Dictionary) -> void:
	_ends.clear()
	_check("an unreadable place starts nothing", _grip(near, {"bone": 0}) == 0)
	_check("nor ends anything", _ends.is_empty())
	var place: Dictionary = _herds.call("aim", near["id"], near["day"], aimed)
	_grip(near, place)
	_frame(Callable(), true)
	_frame()
	_check("taking off lets go", _ends.size() == 1 and not _ends[0]["gave"])
	_check("a true grip, not a refusal", _ends.size() == 1 and not _ends[0]["refused"])
	_ends.clear()
	_check("the jaws are full", not _herds.call("can_grip"))
	_grip(near, place)
	_check("still swallowing: refused", _ends.size() == 1 and _ends[0]["refused"])
