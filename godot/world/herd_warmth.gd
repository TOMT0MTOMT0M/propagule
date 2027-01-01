extends Node
## Ce que la première bête d'une partie paie une fois pour toutes (image des touffes, shaders du
## poil et de l'aile, mémoires de son espèce), payé derrière le rideau du chargement
## (`docs/systemes/troupeaux.md`, « La première bête du monde »).
##
## `seek` choisit, autour de la naissance, l'espèce la plus proche, puis la plus proche à poil et la
## plus proche ailée si elle n'est ni l'une ni l'autre, et fait pousser leur peau pendant que le sol
## se pose. `warm`, à la fin du chargement, les dessine quelques images. Les vraies bêtes naissent
## ensuite comme avant, sur des mémoires déjà pleines.
##
## Le choix se lit dans une règle à part (`HerdSim`), jetée ensuite : celle de la partie ne sait
## rien de ces corps, qui ne sont ni gardés avec elle, ni entendus, ni suivis par les traces.

const Creature := preload("res://locomotion/creature.gd")
const Fur := preload("res://creature/scripts/fur.gd")
const LivingSkin := preload("res://creature/scripts/living_skin.gd")
const Wounds := preload("res://creature/scripts/wounds.gd")
const WoundSpill := preload("res://creature/scripts/wound_spill.gd")
const OpenHerds := preload("res://world/open_herds.gd")

## Carrés semés d'un coup autour de la naissance : tous ceux où la règle cherche ses espèces.
const SQUARES := 64
## Attente la plus longue des corps pas encore prêts, derrière le rideau (ms) : passé cela, leur
## coût revient en jeu, comme avant.
const PATIENCE := 850
## Images dessinées avec les corps devant l'œil ; et leur distance, en hauteurs de hanche.
const SHOWN := 3
const AHEAD := 6.0

var _hero: Creature
var _scout: RefCounted
## La place de la naissance, dans le repère de l'écran.
var _at := Vector2.ZERO
var _growing: Array[Creature] = []
## Celui dont la peau est finie, à poser dès que son maillage est prêt. La plus proche espèce n'est
## pas toujours la première : une peau prend de deux à sept secondes.
var _ripe: Creature
var _dressed: Array[Creature] = []
## La plus proche espèce est choisie, même si son corps est déjà posé.
var _has_nearest := false
var _has_furred := false
var _has_winged := false
## Prochaine espèce à regarder, quand aucune de celles des environs n'a d'ailes ; -1 : plus rien.
var _next := -1


## Le moteur rallume `_process` à l'entrée dans l'arbre : c'est donc ici, et pas dans `_init`.
func _ready() -> void:
	set_process(false)


## Le sol doit savoir répondre (`is_ready`) et le pays être ouvert ; les autres arguments sont ceux
## d'`OpenHerds.open`. `at` : la naissance ; `at_mm` : la même, dans le monde.
func seek(
	hero: Creature,
	source: Object,
	country: RefCounted,
	site: String,
	recipe: PackedByteArray,
	kept_before: String,
	at: Vector2,
	at_mm: Vector2i
) -> void:
	if not OpenHerds.are_wanted() or country == null or DisplayServer.get_name() == "headless":
		return
	_hero = hero
	_at = at
	_scout = ClassDB.instantiate("HerdSim")
	var known := OpenHerds.bytes_of(kept_before)
	if not _scout.call("open", source, country, site, recipe, OpenHerds.is_peaceful(), known):
		_scout = null
		return
	var from := Time.get_ticks_usec()
	# Un carré par pas. Aucun corps n'est donné : rien ne s'éveille.
	for i in SQUARES:
		_scout.call("step", 0.0, at_mm, 0.0, false, false)
	for species: int in _scout.call("wanted", at_mm):
		_meet(species)
	if not _has_winged:
		_next = 0
	set_process(true)
	print("HERDS: warming sought in %.1f ms" % ((Time.get_ticks_usec() - from) * 0.001))


## Fait pousser cette espèce si elle apporte quelque chose.
func _meet(species: int) -> void:
	var entry: Dictionary = _scout.call("body", species)
	if entry.is_empty():
		return
	var furred: bool = entry["cover"] == "down"
	var winged: bool = entry["stature"] == "winged"
	var brings := (furred and not _has_furred) or (winged and not _has_winged)
	if not brings and _has_nearest:
		return
	var body := Creature.new()
	body.species_seed = entry["seed"]
	if not body.grow(entry["recipe"], OpenHerds.look_of(entry, _hero)):
		body.free()
		return
	_has_nearest = true
	_has_furred = _has_furred or furred
	_has_winged = _has_winged or winged
	_growing.append(body)
	print("HERDS: warming with species %d, %s, %s" % [species, entry["stature"], entry["cover"]])


func _process(_delta: float) -> void:
	if _next >= 0:
		_meet(_next)
		_next += 1
		if _has_winged or _next >= int(_scout.call("species_count")):
			_next = -1
	# La peau du joueur d'abord, puis une à la fois : chaque script fait ainsi son premier passage
	# sur un seul fil (`docs/technique/gdscript-et-fils.md`).
	if not _hero.is_grown() or not LivingSkin.down_ready():
		return
	if _ripe == null:
		for body in _growing:
			if body.body.skin_ready():
				_ripe = body
				break
	if _ripe != null and _ripe.is_grown():
		_growing.erase(_ripe)
		if _ripe.has_failed:
			push_warning("HERDS: a warming body has no skin, left out")
			_ripe.free()
		else:
			_dress(_ripe)
		_ripe = null


## Posé comme en jeu, à la naissance, mais caché et immobile. Son duvet se sème alors dans un fil.
func _dress(body: Creature) -> void:
	body.visible = false
	add_child(body)
	body.setup(_at, 0.0)
	body.process_mode = Node.PROCESS_MODE_DISABLED
	_dressed.append(body)


func _is_done() -> bool:
	return _next < 0 and _growing.is_empty() and LivingSkin.down_ready()


## Derrière le rideau, le monde et sa lumière en place : montre les corps, puis les rend.
func warm() -> void:
	if _scout == null:
		return
	var from := Time.get_ticks_msec()
	while not _is_done() and Time.get_ticks_msec() - from < PATIENCE:
		await get_tree().process_frame
	set_process(false)
	var waited := Time.get_ticks_msec() - from
	_paint()
	var eye := get_viewport().get_camera_3d()
	for body in _dressed:
		body.visible = true
		if eye != null:
			var away := body.plan.hip_height * AHEAD
			body.global_position = eye.global_position - eye.global_basis.z * away
	for i in SHOWN:
		await get_tree().process_frame
	await _wound(eye)
	var late := _growing.size()
	_leave_out()
	print(
		(
			"HERDS: %d bodies warmed, %d left out, in %d ms, %d of them waiting"
			% [_dressed.size(), late, Time.get_ticks_msec() - from, waited]
		)
	)


## Les mêmes corps, entamés (spec 054, règle 24) : peau, duvet et leurs ombres, os, lambeau, tache et fragments. Sans
## cela, la première bouchée de la partie les compile sous les yeux du joueur.
func _wound(eye: Camera3D) -> void:
	if eye == null or _dressed.is_empty():
		return
	var spill := WoundSpill.new()
	add_child(spill)
	for body in _dressed:
		Wounds.rehearse(body._skin)
		var at := body.global_position
		spill.spill(at, at + Vector3(0.1, -0.2, 0.0), 0.05)
	for i in SHOWN:
		await get_tree().process_frame
	spill.queue_free()


## L'image des touffes et le shader du poil ; déjà là si une bête à poil était prête.
func _paint() -> void:
	var fluff := ShaderMaterial.new()
	fluff.shader = LivingSkin.DOWN
	Fur.tint(fluff, {"skin": {}}, {"mouth": Vector4.ZERO})


## Rend les corps dont la peau n'est pas venue à temps. Chacun arrête son fil et l'attend : sous le
## rideau, et pas une fois le monde ouvert.
func _leave_out() -> void:
	for body in _growing:
		body.free()
	_growing.clear()
	_ripe = null


## Un monde quitté avant `warm` les rend ici.
func _exit_tree() -> void:
	_leave_out()
