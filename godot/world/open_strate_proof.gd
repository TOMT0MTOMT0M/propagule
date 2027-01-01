extends "res://world/open_mark_proof.gd"
## Ce que le monde ouvert dépose dans la Strate (spec 049), sans affichage et sans monde : les
## textes, le profil et qui l'écrit, la menace lue dans les fiches des bêtes, la goutte qui attend
## le calme, la phrase de ce qui manque ; puis les quatre faits dits par le vrai `WildSim`.
##
##   godot --headless --path godot --script res://world/open_strate_proof.gd [-- --screen]
##
## `--screen` : tout sauf le vrai `WildSim`, pour un pont qui ne dit pas encore ces faits. Le
## verdict le dit. `APPDATA` doit être un dossier d'essai : s'il porte une partie, rien ne se joue.
## Rend `OPEN STRATE: PASS`.

const Catalog := preload("res://game/progress/catalog.gd")
const Finds := preload("res://game/progress/finds.gd")
const OpenHerds := preload("res://world/open_herds.gd")
const OpenStrate := preload("res://world/open_strate.gd")
const Profile := preload("res://game/progress/profile.gd")
const FOLDER := "user://strate-preuve"
const BOOK := FOLDER + "/strate.cfg"
## Les faits, comme `WildSim.events` les numérote.
const UNMARKED := 22
const WOKE := 23
const ESCAPED := 24
const CROSSED := 25
const DAWN := 10
const BITTEN := 5
const MUD := "Boue de fuyarde"
const TICK := 1.0 / 30.0
## Attente la plus longue de la carte du monde (ms).
const MAP_WAIT := 200000

## Les compteurs dus par les faits joués jusqu'ici.
var _due := {}


class Pack:
	extends "res://world/open_mark_proof.gd".Herds
	var off := false
	var frozen := false
	var _beasts := {}


## La règle d'essai de `open_mark_proof.gd`, avec des événements à dire.
class Teller:
	extends "res://world/open_mark_proof.gd".Tale
	var due: Array = []

	func events() -> Array:
		var said := due
		due = []
		return said


class Stage:
	extends "res://world/open_mark_proof.gd".Moving
	var options := {}
	var watched := false
	var is_open := true
	var in_menu := false


func _run() -> void:
	await process_frame
	for name: String in DirAccess.get_files_at("user://"):
		if name.begins_with("partie") or name.begins_with("strate"):
			print("OPEN STRATE: FAIL, nothing touched: a player's folder (%s)" % name)
			quit(1)
			return
	root.size = Vector2i(1920, 1080)
	for action in ["creature_act", "creature_crouch"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	DirAccess.make_dir_recursive_absolute(FOLDER)
	_clean()
	_words()
	_books()
	var world := _stage(await _grown(4))
	_beasts_read(world)
	_pilot(world)
	_old_profile(world)
	_two_games(world)
	_calm(world)
	await _drop(world)
	await _missing(world)
	var screen := "--screen" in OS.get_cmdline_user_args()
	if not screen:
		await _rule(world)
	_strate(world, {})
	_clean()
	DirAccess.remove_absolute(FOLDER)
	var part := " (screen only, the rule was not tried)" if screen else ""
	print("OPEN STRATE: %s" % ("PASS" + part if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	quit(0 if _bad.is_empty() else 1)


## Comme `_staged` de `open_mark_proof.gd`, avec ce que la Strate lit du monde.
func _stage(body: Creature) -> Stage:
	var world := Stage.new()
	var life := Life.new()
	world.body = body
	world.life = life
	world.player = body
	world._life = life
	world._herds.free()
	world._herds = Pack.new()
	world._herds._sim = RefCounted.new()
	life.player = body
	life._world = world
	life._sim = Teller.new()
	life._sim.told["thirst"] = 0.9
	life._site = {"at": Vector2i.ZERO, "mouth": 0.0}
	life.land = Life.Scene.new(world.land, world._lakes)
	life._den = OpenDen.new(world.land, OpenDen.Den.new())
	life._den._walled = true
	life._ambience = Mouth.new()
	life._table = OpenTable.new(life)
	life.now = CALM.duplicate()
	life._since_look = -INF
	life._water_sought = true
	root.add_child(world)
	world.add_child(life)
	life._show_layer()
	return world


## Une Strate neuve sur cette vie ; la précédente s'en va.
func _strate(world: Stage, options: Dictionary) -> OpenStrate:
	for child in world.get_children():
		if child is OpenStrate:
			child._announce.free()
			child.free()
	world.options = options
	var strate := OpenStrate.new(world, world.life)
	world.add_child(strate)
	return strate


func _tell(world: Stage, kind: int) -> void:
	world.life._hear({"type": kind, "detail": 0, "by": -1})


func _read_book() -> Profile:
	var profile := Profile.new(BOOK)
	profile.load_file()
	return profile


func _clean() -> void:
	for name: String in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER.path_join(name))
	for name: String in DirAccess.get_directories_at(FOLDER):
		for lock: String in DirAccess.get_files_at(FOLDER.path_join(name)):
			DirAccess.remove_absolute(FOLDER.path_join(name).path_join(lock))
		DirAccess.remove_absolute(FOLDER.path_join(name))


# --- Les textes et le profil ---


func _words() -> void:
	var shore := RegEx.create_from_string("(?i)\\b(rives?|rivières?)\\b")
	var lines: Array = []
	for deposit in Catalog.DEPOSITS:
		lines.append_array([deposit["name"], deposit["how"], deposit["reward"], deposit["left"]])
	for rows: Array in Finds.LAYERS.values():
		for row: Array in rows:
			lines.append_array(row.slice(0, 3))
	var wrong := lines.filter(func(line: String) -> bool: return shore.search(line) != null)
	_check("no shore nor river in %d lines %s" % [lines.size(), wrong], wrong.is_empty())
	_check("the words looked for are found", shore.search("au-delà de la rivière") != null)
	var told: Array[String] = []
	for counter: String in OpenStrate.COUNTERS.values():
		for deposit in Catalog.DEPOSITS:
			if deposit["counter"] == counter:
				told.append(deposit["id"])
	_check("three deposits to win here %s" % [told], told == ["vigil", "runner", "riverside"])


## Qui écrit, et où.
func _books() -> void:
	var path := OpenStrate.path_of
	_check("a player writes the common profile", path.call({}, true) == "user://strate.cfg")
	_check("a pilot writes nowhere", path.call({}, false) == "")
	_check("the debug menu neither", path.call({"debug": ""}, true) == "")
	_check("lowered needs write nowhere", path.call({"strate-echelle": "0.3"}, true) == "")
	_check("a profile asked for", path.call({"strate-profil": BOOK}, false) == BOOK)


func _pilot(world: Stage) -> void:
	var strate := _strate(world, {})
	for kind: int in [UNMARKED, WOKE, ESCAPED, CROSSED]:
		_tell(world, kind)
	_check("a pilot counts", strate.tracker.profile.count("crossed") == 1)
	_strate(world, {})
	var files := Array(DirAccess.get_files_at("user://"))
	var wrote := files.any(func(name: String) -> bool: return name.begins_with("strate"))
	_check("and writes no file", not wrote and DirAccess.get_files_at(FOLDER).is_empty())


## Un profil d'avant, où « Limon d'en face » venait du gîte : il reste, et ne se regagne pas.
func _old_profile(world: Stage) -> void:
	var old := Profile.new(BOOK)
	old.add("den")
	old.unlocked.append("riverside")
	old.save()
	var strate := _strate(world, {"strate-profil": BOOK})
	_check("old profile: kept", strate.tracker.profile.unlocked == ["riverside"])
	_tell(world, CROSSED)
	_check("old profile: not won again", strate._queue.is_empty())
	var next := _read_book()
	_check("old profile: the crossing is written", next.count("crossed") == 1)
	_check("old profile: still one deposit", next.unlocked == ["riverside"])
	strate = _strate(world, {})
	_tell(world, WOKE)
	_check("a night at the den is no other bank", strate.tracker.profile.unlocked.is_empty())
	_clean()


## Deux jeux ouverts : deux fuites dans l'un, une dans l'autre, et le dépôt est là.
func _two_games(world: Stage) -> void:
	var strate := _strate(world, {"strate-profil": BOOK})
	_tell(world, ESCAPED)
	var other := _read_book()
	other.add("fled")
	other.save()
	_check("two games: nothing yet", strate.tracker.profile.unlocked.is_empty())
	_tell(world, ESCAPED)
	_check("two games: three flights in all", strate.tracker.profile.count("fled") == 3)
	_check("two games: the deposit", strate._queue.size() == 1)
	var kept := _read_book()
	_check("two games: written", kept.count("fled") == 3 and kept.unlocked == ["runner"])
	_strate(world, {})
	_clean()


# --- Le calme ---


func _beast(posture: int, placed := true, unseen := false) -> RefCounted:
	var beast := OpenHerds.Beast.new()
	beast.told = {"posture": posture}
	beast.placed = placed
	beast.unseen = unseen
	return beast


func _beasts_read(world: Stage) -> void:
	var herds: Pack = world._herds
	_check("no beast: no threat", _pressed(world) == [false, false])
	for posture in 7:
		herds._beasts = {1: _beast(0), 2: _beast(posture)}
		var due := [posture >= 4, posture >= 5]
		_check("posture %d: threatened, chased %s" % [posture, due], _pressed(world) == due)
	for hidden: Array in [[false, false], [true, true]]:
		herds._beasts = {1: _beast(6, hidden[0], hidden[1])}
		_check("placed, unseen %s: no threat" % [hidden], _pressed(world) == [false, false])
	herds._beasts = {1: _beast(6)}
	for key: StringName in [&"off", &"frozen"]:
		herds.set(key, true)
		_check("herds %s: no threat" % key, _pressed(world) == [false, false])
		herds.set(key, false)
	herds._beasts = {}
	_pressed(world)


func _pressed(world: Stage) -> Array:
	var senses: Dictionary = world.life._senses()
	return [senses["threatened"], senses["chased"]]


func _calm(world: Stage) -> void:
	var life: Life = world.life
	var strate := _strate(world, {})
	life.now = CALM.duplicate()
	_check("calm by day", strate.is_calm())
	for key: String in ["over", "resting", "wounded"]:
		life.now[key] = true
		_check("not calm: %s" % key, not strate.is_calm())
		life.now[key] = false
	for what: StringName in [&"peril", &"threatened"]:
		life.set(what, true)
		_check("not calm: %s" % what, not strate.is_calm())
		life.set(what, false)
	life._veil.show()
	_check("not calm: under the veil", not strate.is_calm())
	life._veil.hide()
	world.in_menu = true
	_check("not calm: a menu", not strate.is_calm())
	world.in_menu = false
	world.is_open = false
	_check("not calm: on the way", not strate.is_calm())
	world.is_open = true
	_check("calm again", strate.is_calm())


## La goutte attend la fin du danger et s'efface s'il revient ; à peine vue, elle se redira, quinze
## secondes après.
func _drop(world: Stage) -> void:
	var strate := _strate(world, {"strate-profil": BOOK})
	var herds: Pack = world._herds
	herds._beasts = {1: _beast(4)}
	for i in 3:
		world.life._sim.due = [{"type": ESCAPED, "detail": 0, "by": -1}]
		await _frames(3)
	_check("three flights, each counted once", strate.tracker.profile.count("fled") == 3)
	_check("the third one deposits", strate.tracker.profile.unlocked == ["runner"])
	var kept := _read_book()
	_check("written at once", kept.count("fled") == 3 and kept.unlocked == ["runner"])
	await create_timer(0.5).timeout
	_check("threatened: the drop waits", not strate._announce.busy())
	herds._beasts = {}
	await _frames(3)
	_check("calm: it comes", strate._announce.busy() and strate._announce._name.text == MUD)
	herds._beasts = {1: _beast(6)}
	await _frames(3)
	_check("hunted: it leaves", not strate._announce.busy() and not strate._announce.visible)
	herds._beasts = {}
	_tell(world, CROSSED)
	await _frames(3)
	_check("not yet again", not strate._announce.busy())
	_check("fifteen seconds between two", strate._wait > OpenStrate.SPACING - 3.0)
	strate._wait = 0.0
	await _frames(3)
	_check("then the one cut short", strate._announce.busy() and strate._announce._name.text == MUD)
	# Lue cette fois : effacée, elle ne revient pas.
	strate._shown_for = OpenStrate.READ
	herds._beasts = {1: _beast(5)}
	await _frames(3)
	herds._beasts = {}
	strate._wait = 0.0
	await _frames(3)
	_check("then the next", strate._announce._name.text == "Limon d'en face")
	_check("nothing left", strate._queue.is_empty())
	_strate(world, {})
	_clean()


## Ce qui manque ne se dit que dans le silence, et cède la place à une phrase de survie.
func _missing(world: Stage) -> void:
	var life: Life = world.life
	life._queue.clear()
	life._told_until = -INF
	await _frames(3)
	life._say_words("Le soir tombe.")
	await _frames(2)
	_tell(world, ESCAPED)
	await _frames(5)
	_check("the danger keeps its words", _said(life)[0] == "Le soir tombe.")
	_check("nothing waits behind it", life._queue.is_empty())
	var words := MUD + " : encore 2 fuites"
	_check("then '%s'" % words, await _heard(life, words))
	life._say_words("La nuit est là.")
	_check("a danger takes its place", await _heard(life, "La nuit est là."))
	_tell(world, ESCAPED)
	words = MUD + " : encore 1 fuite"
	_check("then '%s'" % words, await _heard(life, words))


func _heard(life: Life, words: String) -> bool:
	for i in 1500:
		if _said(life)[0] == words:
			return true
		await process_frame
	return false


# --- Le vrai `WildSim` ---


## Chaque fait, joué dans la règle du pont, monte son compteur une fois et dépose.
func _rule(world: Stage) -> void:
	if not ClassDB.class_has_integer_constant("WildSim", "UNMARKED"):
		_check("the bridge tells the deeds", false)
		return
	var ground: RefCounted = ClassDB.instantiate("WorldGround")
	ground.call("configure", 1)
	var since := Time.get_ticks_msec()
	while not ground.call("is_ready") and Time.get_ticks_msec() - since < MAP_WAIT:
		await process_frame
	_check("the map is there", ground.call("is_ready"))
	if not ground.call("is_ready"):
		return
	var sim: RefCounted = ClassDB.instantiate("WildSim")
	var land: RefCounted = ClassDB.instantiate("CountrySim")
	land.call("open", 1, PackedByteArray(), 1, false)
	var home: Vector2i = ground.call("home_mm", "meltwater_pool")
	world.life._site = sim.call("den_site", ground, home)
	var place: Dictionary = world.life._body_told()
	_check("a life opens", sim.call("open", ground, land, place, PackedByteArray()))
	var strate := _strate(world, {"strate-profil": BOOK})
	var den: Vector2i = sim.call("den")
	_night(world, sim, strate, den)
	_flights(world, sim, strate, den + Vector2i(60000, 0))
	_crossing(world, sim, strate, den + Vector2i(60000, 0))
	var kept := _read_book()
	var due := ["vigil", "runner", "riverside"]
	_check("all written %s" % [kept.unlocked], kept.unlocked == due)


## Couchée bien avant l'aube : une minute de l'heure du pays au moins se dort au gîte.
func _night(world: Stage, sim: RefCounted, strate: OpenStrate, den: Vector2i) -> void:
	sim.call("force_hour", 2.0)
	var asleep := {"player": den, "acting": true, "spring": true}
	for i in 600:
		if _play(world, sim, asleep, 1.0).has(DAWN):
			break
	_play(world, sim, {"player": den, "spring": true}, 1.0)
	_counted(strate, "a night slept at the den", {"clean_night": 1, "den": 1})
	# Mordue de jour, puis endormie jusqu'à l'aube : la nuit au gîte compte, le jour intact non.
	# Au gîte, aucune bête ne la touche : c'est dehors.
	var outside := {"player": den + Vector2i(60000, 0), "spring": true}
	sim.call("force_hour", 0.5)
	_play(world, sim, outside, 1.0)
	sim.call("strike", 1, 0)
	var day := _play(world, sim, outside, 20.0)
	_check("a beast bites %s" % [day], day.has(BITTEN))
	sim.call("force_hour", 2.0)
	for i in 600:
		if _play(world, sim, asleep, 1.0).has(DAWN):
			break
	_play(world, sim, {"player": den, "spring": true}, 1.0)
	_counted(strate, "a bitten day, a night slept", {"den": 2})


## Chaque fois, la bête menace encore une seconde après sa charge : une seule fuite.
func _flights(world: Stage, sim: RefCounted, strate: OpenStrate, at: Vector2i) -> void:
	var still := {"player": at, "spring": true}
	_play(world, sim, still.merged({"threatened": true}), 2.0)
	_play(world, sim, still, 3.0)
	_counted(strate, "a threat alone is no flight", {})
	for turn in 3:
		_play(world, sim, still.merged({"chased": true, "threatened": true}), 1.5)
		_play(world, sim, still.merged({"threatened": true}), 2.5)
		_counted(strate, "flight %d, still threatened" % (turn + 1), {})
		_play(world, sim, still, 3.0)
		_counted(strate, "flight %d" % (turn + 1), {"fled": turn + 1})


func _crossing(world: Stage, sim: RefCounted, strate: OpenStrate, at: Vector2i) -> void:
	_play(world, sim, {"player": at, "spring": true}, 0.5)
	for step in 64:
		var wet := {"player": at + Vector2i(500 * step, 0), "swimming": true, "depth": 2.0}
		_play(world, sim, wet, 0.1)
	_counted(strate, "still in the water", {})
	_play(world, sim, {"player": at + Vector2i(32000, 0), "spring": true}, 1.0)
	_counted(strate, "another bank", {"crossed": 1})


## Joue la règle tant de secondes, et donne ses faits à la vie ; rend les numéros entendus.
func _play(world: Stage, sim: RefCounted, senses: Dictionary, seconds: float) -> Array[int]:
	var heard: Array[int] = []
	for i in roundi(seconds / TICK):
		sim.call("tick", senses, TICK)
		for event: Dictionary in sim.call("events"):
			heard.append(event["type"])
			# Le signal seul : le reste de la vie (écrire, redessiner) n'est pas ici.
			world.life.happened.emit(event)
	return heard


## Les quatre compteurs, et rien de plus que ce qui est dû.
func _counted(strate: OpenStrate, what: String, more: Dictionary) -> void:
	_due.merge(more, true)
	var told := {}
	for counter: String in OpenStrate.COUNTERS.values():
		if strate.tracker.profile.count(counter) > 0:
			told[counter] = strate.tracker.profile.count(counter)
	_check("%s: %s" % [what, told], told == _due)


func _check(what: String, good: bool) -> void:
	print("OPEN STRATE: %s: %s" % [what, "yes" if good else "NO"])
	if not good:
		_bad.append(what)
