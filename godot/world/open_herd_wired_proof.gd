extends SceneTree
## Preuve que le monde ouvert donne bien ses bois aux troupeaux (spec 048), dans le vrai monde :
## `open_herd_wood_proof.gd` les branche lui-même, et passerait encore si `open_world.gd` ne le
## faisait plus. En fenêtre, petite : sans carte graphique, le monde ne s'ouvre pas.
##
##   godot --path godot --windowed --resolution 480x270 --script
##     res://world/open_herd_wired_proof.gd -- --fresh --no-music --seed=1 --quality=0
##
## Le monde tourne seul, par son propre `_process` ; une bête s'éveille près du joueur. Rend
## `HERD WIRED: PASS` ou `HERD WIRED: FAIL …`. Sans la ligne `_herds.trunks = _trunks`
## d'`open_world.gd`, les deux contrôles échouent.

const Take := preload("res://tools/film/prise.gd")
## Ce que l'on attend du monde, d'une peau prête, puis d'une bête (s).
const OPENS := 240.0
const GROWS := 90.0
const COMES := 30.0
const LED := 3.0
## Où elle s'éveille : à portée de la règle, hors du joueur (m).
const AWAY := 12.0

var _take: Take
var _world: Node3D
var _bad: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_take = Take.new(self, Take.SCENERY.merged(Take.PLACE))
	if _take.failed:
		return
	_world = _take.open_world()
	await _until(func() -> bool: return _world.is_open, OPENS)
	if _check("the world opens", _world.is_open):
		await _wired()
	print("HERD WIRED: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	quit(0 if _bad.is_empty() else 1)


func _wired() -> void:
	var herds: Node3D = _world._herds
	var trunks: Node3D = _world._trunks
	_check("the herds read the woods of the world", trunks != null and herds.trunks == trunks)
	await _until(func() -> bool: return _ready_species() >= 0, GROWS)
	var species := _ready_species()
	if not _check("a species with its skin", species >= 0) or trunks == null:
		return
	var hero: RefCounted = _world.player.motor
	var at: Vector2 = hero.position - hero.forward() * AWAY
	herds._sim.call("summon", species, herds._to_world(at), 1)
	herds.at_once = COMES
	await _until(func() -> bool: return _beast(species) != null, COMES)
	var beast: RefCounted = _beast(species)
	if not _check("a beast of species %d by the player" % species, beast != null):
		return
	# Seule la règle (`lead`, puis `guide`) note le moteur du corps qu'elle mène.
	var led := func() -> bool:
		return is_instance_valid(beast.body) and trunks.walk_of(beast.body).motor != null
	await _until(led, LED)
	_check("the rule of the woods leads her", led.call())


## Une espèce dont la peau est prête, la moins hardie d'abord.
func _ready_species() -> int:
	var found := -1
	var least := INF
	for species: int in _world._herds._kinds:
		var kind: RefCounted = _world._herds._kinds[species]
		var gap: float = kind.entry.get("gap", 0)
		if kind.ready and gap < least:
			least = gap
			found = species
	return found


func _beast(species: int) -> RefCounted:
	var hero: Vector2 = _world.player.motor.position
	for beast: RefCounted in _world._herds._beasts.values():
		if not beast.placed or beast.unseen or beast.told.get("species", -1) != species:
			continue
		if beast.body.motor.position.distance_to(hero) < _world._trunks.EVERY * 4.0:
			return beast
	return null


func _until(done: Callable, patience: float) -> void:
	var since := Time.get_ticks_msec()
	while not done.call() and Time.get_ticks_msec() - since < patience * 1000.0:
		await process_frame


func _check(what: String, good: bool) -> bool:
	print("  %s  %s" % ["ok  " if good else "FAIL", what])
	if not good:
		_bad.append(what)
	return good
