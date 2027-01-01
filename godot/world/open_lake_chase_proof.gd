extends SceneTree
## Un joueur de taille ordinaire, poursuivi, entre de lui-même dans un lac, puis dans une vasque :
## le monde ouvert entier, par de vraies touches (spec 026, règle 11). En fenêtre : sans carte
## graphique, le monde ne s'ouvre pas.
##
##   godot --path godot --script res://world/open_lake_chase_proof.gd -- --out=<dossier>
##
## Au lac : mordu au bord, lâché dès qu'il nage, et pas de va-et-vient quand il ressort. À la
## vasque : lâché s'il y nage ou si la chasseuse y perdrait pied, chassé sinon. Puis une image d'une
## bête qui nage dans le lac. Rend `LAKE CHASE: PASS` ou `LAKE CHASE: FAIL …`. La vie d'essai est
## `RECORD`.

const OpenHerds := preload("res://world/open_herds.gd")
const OpenLakes := preload("res://world/open_lakes.gd")
const WaterBanks := preload("res://world/water_banks.gd")
const WORLD := "res://world/open_world.tscn"
const RECORD := "user://essai-lac.sav.monde"
const SITE := "two_water_lake"
## Le corps d'essai, de taille ordinaire : il perd pied vers 40 cm.
const HERO := 4
const HUNTING := 2
const HUNT := 6
## L'événement de la vie : une morsure.
const BITTEN := 5
## Une chasseuse d'écart 0 n'ose que la nuit.
const NIGHT := 23.0
const PATIENCE := 200.0
## Le temps laissé à la chasseuse pour partir, puis pour mordre ; et au joueur pour rejoindre l'eau.
const STARTS := 40.0
## La nuit, une chasseuse ne voit qu'à 17,5 m, et n'entend qu'à 4 m un joueur immobile.
const APART := 12.0
const BITES := 25.0
const REACHES := 15.0
## Ce que l'on regarde une fois à l'eau, puis une fois ressorti (s).
const WATCHED := 8.0
const ASHORE := 15.0
## Vasques et lacs essayés, du plus proche au plus loin.
const TRIED := 6

var _open_world: Variant
var _out := ""
var _bad: Array[String] = []
var _held := {}
var _world: Node3D
var _banks: WaterBanks
var _species := -1
## Le numéro de la chasseuse suivie.
var _chaser := -1


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
	if _out.is_empty():
		print("LAKE CHASE: FAIL no --out=<folder>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	_open_world = load("res://world/open_world.gd")
	_run.call_deferred()


func _run() -> void:
	if await _enter():
		_species = _hunter()
		_check("a hunter that water stops (species %d)" % _species, _species >= 0)
		if _species >= 0:
			var bank := await _lake_bank()
			_check("a lake shore", bank != null)
			if bank != null:
				await _into_the_lake(bank)
				await _picture(bank)
			await _into_a_pool()
	_let_go()
	print("LAKE CHASE: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	quit(0 if _bad.is_empty() else 1)


# --- Les trois scènes ---


func _into_the_lake(bank: WaterBanks.Bank) -> void:
	if not await _is_hunted(bank):
		return
	var bites := _bites()
	await _until(func() -> bool: return _bites() > bites, BITES)
	_check("bitten on the shore", _bites() > bites)
	_down("creature_run")
	_down("swim_up")
	await _until(_swims, REACHES)
	_let_go()
	if not _check("it reaches water where it swims, alive", _swims() and not _is_over()):
		return
	var seen := await _watch(WATCHED)
	_check("let go once it swims, %s" % [seen], seen.late == 0 and seen.bites == 0)
	# Il ressort à reculons, la caméra toujours vers le large.
	_down("swim_down")
	await _until(func() -> bool: return _deep() < 0.05, REACHES * 2.0)
	_let_go()
	var out := _deep() < 0.05
	seen = await _watch(ASHORE)
	_check("out of the water again", out)
	var calm: bool = seen.starts <= 1 and seen.told <= 1
	_check("no to and fro on the shore, %s" % [seen], calm)


func _into_a_pool() -> void:
	var bank := await _pool_bank()
	if not _check("a pool with open ground beside it", bank != null):
		return
	if not await _is_hunted(bank):
		return
	var middle := bank.deep
	_down("creature_run")
	_down("swim_up")
	await _until(func() -> bool: return _swims() or _place().distance_to(middle) < 0.4, REACHES)
	_let_go()
	var seen := await _watch(WATCHED)
	# Hors d'atteinte : il nage, ou l'eau y est trop haute pour la patte de celle-ci.
	var refuge: bool = not _world._herds._sim.call("can_reach", _species)
	var words := (
		"in a pool, %.2f m deep, %s: %s"
		% [_deep(), "swimming" if _swims() else "on its feet", seen]
	)
	_check("it is in the pool, alive", _deep() > 0.1 and not _is_over())
	# À l'abri, plus une image de chasse ; sinon, elle continue.
	_check(words, (seen.late == 0 and seen.bites == 0) == refuge)


## Une bête du monde, à la nage dans le lac, de profil, le jour.
func _picture(bank: WaterBanks.Bank) -> void:
	_world._life._sim.call("force_hour", 10.0)
	await _travel(bank.dry, -bank.inland)
	await _wait(3.0)
	var beast: OpenHerds.Beast = null
	_call_up(bank)
	await _until(func() -> bool: return _first() != null, STARTS)
	beast = _first()
	if not _check("a beast for the picture", beast != null):
		return
	var out := bank.out - bank.inland * 2.0
	beast.body.move_to(_local(out), atan2(bank.inland.y, -bank.inland.x))
	beast.stance.fit(beast.body)
	await _wait(1.5)
	_check("she swims for the picture", beast.body.motor.swimming)
	await RenderingServer.frame_post_draw
	var title := "bete-nage-%s.png" % Time.get_time_string_from_system().replace(":", "h").left(5)
	root.get_texture().get_image().save_png(_out.path_join(title))


# --- La poursuite ---


## Posé au bord, face à l'eau, la nuit ; vrai quand la chasseuse est partie.
func _is_hunted(bank: WaterBanks.Bank) -> bool:
	_world._life._sim.call("refill")
	_world._life._sim.call("force_hour", NIGHT)
	await _travel(bank.dry, -bank.inland)
	await _wait(1.0)
	_call_up(bank)
	_chaser = -1
	await _until(_has_chaser, STARTS)
	return _check("a hunter starts", _chaser >= 0)


## Le carré peut déjà porter un groupe éveillé : ses corps, d'une autre espèce, sont rendus d'abord.
func _call_up(bank: WaterBanks.Bank) -> void:
	_world._herds.clear()
	var at := Vector2i((bank.dry + bank.inland * APART) * 1000.0)
	_check("the group is called up", _world._herds._sim.call("summon", _species, at, 1))
	_world._herds.at_once = 60.0


func _has_chaser() -> bool:
	for id: int in _world._herds._beasts:
		var beast: OpenHerds.Beast = _world._herds._beasts[id]
		if beast.told.get("species", -1) == _species and _is_hunting(beast):
			_chaser = id
			return true
	return false


func _first() -> OpenHerds.Beast:
	for beast: OpenHerds.Beast in _world._herds._beasts.values():
		if beast.placed and beast.told.get("species", -1) == _species:
			return beast
	return null


func _is_hunting(beast: OpenHerds.Beast) -> bool:
	return beast.placed and not beast.unseen and beast.told.get("posture", 0) == HUNT


## Ce qui se passe pendant ce temps : `late`, images où une bête chasse encore après la première
## seconde ; `starts`, départs en chasse de la chasseuse ; `told`, fois où la règle change d'avis
## sur l'eau ; `bites`, morsures.
func _watch(seconds: float) -> Dictionary:
	var seen := {"late": 0, "starts": 0, "told": 0, "bites": 0}
	var bites := _bites()
	var since := Time.get_ticks_msec()
	var wet: bool = _world._life.now["in_water"]
	var hunted := true
	while Time.get_ticks_msec() - since < seconds * 1000.0:
		await process_frame
		var hunters := 0
		for beast: OpenHerds.Beast in _world._herds._beasts.values():
			hunters += int(_is_hunting(beast))
		if Time.get_ticks_msec() - since > 1000:
			seen.late += int(hunters > 0)
		var chaser: OpenHerds.Beast = _world._herds._beasts.get(_chaser)
		var hunts := chaser != null and _is_hunting(chaser)
		seen.starts += int(hunts and not hunted)
		hunted = hunts
		var now_wet: bool = _world._life.now["in_water"]
		seen.told += int(now_wet != wet)
		wet = now_wet
	seen.bites = _bites() - bites
	return seen


func _bites() -> int:
	return _world._life.heard.get(BITTEN, 0)


func _is_over() -> bool:
	return _world._life.now["over"]


func _swims() -> bool:
	return _world.player.motor.swimming


## Une chasseuse d'écart 0 ou 1, la plus légère ; -1 sinon.
func _hunter() -> int:
	var best := Vector2i(-1, 1 << 30)
	for k: int in _world._herds._sim.call("species_count"):
		var entry: Dictionary = _world._herds._sim.call("body", k)
		if entry.is_empty() or int(entry["temperament"]) != HUNTING:
			continue
		if int(entry["gap"]) in [0, 1] and int(entry["mass_g"]) < best.y:
			best = Vector2i(k, entry["mass_g"])
	return best.x


# --- Les lieux ---


func _place() -> Vector2:
	return Vector2(_world.place_mm()) / 1000.0


func _local(place: Vector2) -> Vector2:
	return place - Vector2(_world.land.ground.anchor) * _world.STEP


func _high(place: Vector2) -> float:
	var at := Vector2i((place * 1000.0).round())
	return _world.land.ground.source.call("height_mm", at.x, at.y) / 1000.0


func _depth(place: Vector2) -> float:
	var at := _local(place)
	return maxf(_world.land.water_level(at.y), _world._lakes.level_at(at)) - _high(place)


func _deep() -> float:
	return maxf(_depth(_place()), 0.0)


func _travel(place: Vector2, way: Vector2) -> void:
	await _world.travel(place, atan2(way.x, way.y))


func _lake_bank() -> WaterBanks.Bank:
	var here := _place()
	var near: Array = _world._lakes.lakes.duplicate()
	near.sort_custom(
		func(a: OpenLakes.Lake, b: OpenLakes.Lake) -> bool:
			return _middle(a).distance_to(here) < _middle(b).distance_to(here)
	)
	for lake: OpenLakes.Lake in near.slice(0, TRIED):
		await _travel(_middle(lake), Vector2.DOWN)
		await _until(func() -> bool: return lake.node != null, 30.0)
		var bank := _banks.in_lake(lake) if lake.node != null else null
		print("LAKE CHASE: lake %d: %s" % [lake.number, "a bank" if bank else "no bank"])
		if bank != null:
			return bank
	return null


func _middle(lake: OpenLakes.Lake) -> Vector2:
	return Vector2(lake.corner) + lake.size * 0.5


## Une vasque au bord libre : autour d'ici, puis de chaque eau douce trouvée de proche en proche.
func _pool_bank() -> WaterBanks.Bank:
	var here := _world.place_mm() as Vector2i
	var bank := _pool_near()
	var tried := 0
	for ring in range(1, 5):
		for k in 8:
			if bank != null or tried >= TRIED:
				return bank
			var from := here + Vector2i(Vector2.from_angle(TAU * k / 8.0) * ring * 500000.0)
			var water: Dictionary = _world._life._sim.call("nearest_water", from, 1000.0)
			if water.is_empty():
				continue
			tried += 1
			await _travel(Vector2(water["at"]) / 1000.0, Vector2.DOWN)
			await _wait(1.0)
			bank = _pool_near()
	return bank


func _pool_near() -> WaterBanks.Bank:
	var here := _place()
	var found: Array[Vector3] = []
	for key: Vector2i in _world._lakes._nooks:
		for pool: Array in _world._lakes._nooks[key]:
			var at: Vector2 = Vector2(key) * OpenLakes.NOOK + pool[1]
			found.append(Vector3(at.x, at.y, pool[3]))
	found.sort_custom(
		func(a: Vector3, b: Vector3) -> bool:
			return Vector2(a.x, a.y).distance_to(here) < Vector2(b.x, b.y).distance_to(here)
	)
	for pool in found:
		var middle := Vector2(pool.x, pool.y)
		var bank := _banks.by_pool(middle, pool.z) if _depth(middle) > 0.3 else null
		if bank != null:
			print("LAKE CHASE: pool at %s, %.2f m deep" % [middle, _depth(middle)])
			return bank
	print("LAKE CHASE: none of %d pools here has open ground beside it" % found.size())
	return null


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
	await _until(
		func() -> bool: return current_scene != null and current_scene.get("is_open") == true,
		PATIENCE
	)
	if current_scene == null or current_scene.get("is_open") != true:
		return _check("the world opens", false)
	_world = current_scene
	_banks = WaterBanks.new(_depth, _high)
	var motor: RefCounted = _world.player.motor
	return _check("an ordinary body, afloat in %.2f m" % motor.draft, motor.draft < 0.55)


# --- Mains ---


func _down(action: String) -> void:
	if not _held.has(action):
		_held[action] = true
		_send(action, true)


func _let_go() -> void:
	for action: String in _held.keys():
		_send(action, false)
	_held.clear()


func _send(action: String, down: bool) -> void:
	for bound: InputEvent in InputMap.action_get_events(action):
		if bound is InputEventKey:
			var event: InputEventKey = bound.duplicate()
			event.pressed = down
			Input.parse_input_event(event)
			return


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _until(done: Callable, patience: float) -> void:
	var since := Time.get_ticks_msec()
	while not done.call() and Time.get_ticks_msec() - since < patience * 1000.0:
		await process_frame


func _check(what: String, good: bool) -> bool:
	print("  %s  %s" % ["ok  " if good else "FAIL", what])
	if not good:
		_bad.append(what)
	return good
