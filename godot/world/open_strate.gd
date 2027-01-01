extends Node
## Ce que la vie du monde ouvert dépose dans la Strate (spec 049) : les faits dits par `WildSim`
## montent leur compteur dans le profil commun, et un dépôt s'annonce quand rien ne menace. Aucune
## règle ici. Un pont qui ne dit pas ces faits laisse tout en silence.
##
## Seule une partie tenue par un joueur écrit `strate.cfg`. Un pilote, une preuve ou `--debug`
## compte en mémoire, sauf `--strate-profil=<chemin>`. Preuve : `open_strate_proof.gd`.

const Announce := preload("res://ui/strate/announce.gd")
const Catalog := preload("res://game/progress/catalog.gd")
const OpenLife := preload("res://world/open_life.gd")
const Profile := preload("res://game/progress/profile.gd")
const Tracker := preload("res://game/progress/tracker.gd")

const BOOK := "user://strate.cfg"
## Événements de `WildSim` (`UNMARKED`, `WOKE`, `ESCAPED`, `CROSSED`) -> compteur du profil.
const COUNTERS := {22: "clean_night", 23: "den", 24: "fled", 25: "crossed"}
## Entre deux gouttes, en secondes de jeu, comme dans la cellule.
const SPACING := 15.0
## Une goutte effacée avant ce temps n'a pas été lue : elle reviendra (s).
const READ := 2.0
## Ce qui manque se dit à partir de là.
const NEAR := 2

var tracker: Tracker

var _world: Node3D
var _life: OpenLife
var _announce: Announce
var _queue: Array[Dictionary] = []
var _shown := {}
var _shown_for := 0.0
var _wait := 0.0
## Ce qui manque encore, à dire après les phrases de la vie, et à quel dépôt.
var _hint := ""
var _hint_of := ""


func _init(world: Node3D, life: OpenLife) -> void:
	_world = world
	_life = life


func _ready() -> void:
	if _life._sim == null:
		set_process(false)
		return
	var profile := Profile.new(path_of(_world.options, _world.watched))
	profile.load_file()
	tracker = Tracker.new(profile)
	tracker.unlocked.connect(_on_unlocked)
	tracker.advanced.connect(_on_advanced)
	_announce = Announce.new()
	_life._root.add_child(_announce)
	_life.happened.connect(_on_happened)


## Où s'écrit le profil ; vide : en mémoire. La partie du debug est à part, sa Strate aussi.
static func path_of(options: Dictionary, played: bool) -> String:
	var essay: bool = options.has("debug") or options.has("strate-echelle")
	return options.get("strate-profil", BOOK if played and not essay else "")


## Rien ne menace, rien ne couvre l'écran, et le joueur est éveillé.
func is_calm() -> bool:
	var now := _life.now
	var busy: bool = now.get("over", true) or _life.is_lying() or now["wounded"]
	var hidden: bool = not _world.is_open or _world.in_menu or _life._veil.visible
	return not (busy or hidden or _life.threatened or _life.peril)


func _process(delta: float) -> void:
	_wait -= delta
	if not is_calm():
		_withdraw()
		return
	if _announce.busy():
		_shown_for += delta
	elif not _queue.is_empty() and _wait <= 0.0:
		_shown = _queue.pop_front()
		_shown_for = 0.0
		_wait = SPACING
		_announce.say(_shown, _life._root.size)
	if not _hint.is_empty() and _life.say_last(_hint):
		_hint = ""


func _withdraw() -> void:
	if not _announce.busy():
		return
	_announce.dismiss()
	if _shown_for < READ:
		_queue.push_front(_shown)


## Relire d'abord : un autre jeu a pu compter, et c'est le total des deux qui dépose.
func _on_happened(event: Dictionary) -> void:
	var counter: String = COUNTERS.get(event["type"], "")
	if counter.is_empty():
		return
	tracker.profile.load_file()
	tracker.count(counter)
	tracker.profile.save()


func _on_unlocked(deposit: Dictionary) -> void:
	print("STRATE: unlocked %s" % deposit["id"])
	if _hint_of == deposit["id"]:
		_hint = ""
	_queue.append(deposit)


func _on_advanced(deposit: Dictionary, left: int) -> void:
	if left <= NEAR:
		_hint = "%s : %s" % [deposit["name"], Catalog.left_words(deposit, left)]
		_hint_of = deposit["id"]


## Ce qu'un fichier tenu ailleurs a retenu en mémoire s'écrit en partant.
func _exit_tree() -> void:
	if tracker != null:
		tracker.profile.save()
