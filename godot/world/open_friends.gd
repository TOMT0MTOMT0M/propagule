extends Node3D
## Les amis dans le monde ouvert (spec 038, étape M4). Ce nœud tient le lien (`PartyLink`, en
## Rust), dit notre corps et notre place, et montre ceux des autres. Aucune règle ici : l'hôte et
## l'invité se parlent en Rust, on lit et on affiche (`docs/systemes/parties-entre-amis.md`).
##
## Enfant du monde ouvert, il avance seul à chaque image, après lui, en pause et pendant un
## chargement aussi. Le monde n'appelle que `host`, ou `join`, puis `born_of`. Un voyage se voit à
## `is_open` : la place n'est plus dite tant qu'il est faux, puis annoncée une fois comme une
## réapparition.
##
## Une visite n'écrit rien (règle 22) : `join` donne au monde un livre de visiteur, qui accepte tout
## et ne garde rien.

## La partie est finie, ou n'a pas commencé : `no_link`, ou la raison d'`EVENT_ENDED`. Les corps des
## amis sont déjà retirés ; un invité est seul dans le pays et n'y garde toujours rien.
signal ended(reason: String, detail: String)
## Une phrase pour le joueur, à montrer telle quelle ; jamais avant que le monde soit ouvert.
signal said(words: String)

const Creature := preload("res://locomotion/creature.gd")
const FriendMotor := preload("res://world/open_friend_motor.gd")
const OpenGround := preload("res://world/open_ground.gd")
const OpenHerds := preload("res://world/open_herds.gd")
const Place := preload("res://landscape/place.gd")
const Rebase := preload("res://world/rebase.gd")
const SaveFile := preload("res://game/save_file.gd")
const Sites := preload("res://globe/sites.gd")

const PASSAGE := "res://game/trame_passage.gd"
## Nom que porte la partie d'un visiteur ; ce fichier n'existe jamais.
const VISIT := "user://visite.sav"
const STEP_MM := int(OpenGround.STEP) * 1000
## L'invité naît à cette distance à l'est de l'hôte, tourné vers lui (mm).
const BESIDE := 5000
## Bande des pôles où l'on ne pose personne, comme le menu de debug (mm).
const EDGE := 200000
## Les événements de `PartyLink` ; leurs numéros se lisent dans le pont.
const EVENTS: Array[StringName] = [
	&"EVENT_ENTERED",
	&"EVENT_FOUNDER",
	&"EVENT_ARRIVED",
	&"EVENT_BODY",
	&"EVENT_DEPARTED",
	&"EVENT_BODY_REFUSED",
	&"EVENT_ENDED",
]
const LONGEST_STEP := 1.0 / 25.0
## Délai pour entrer (s) : trois fois le silence qui fait croire un ami perdu (10 s). Un hôte muet
## est donc dit avant ; ici, il répond mais son pays ou son corps fondateur n'arrive pas.
const PATIENCE := 30.0
## Ce qu'on lit dans le monde quand la partie finit, ou n'a pas pu s'ouvrir.
const WORDS := {
	"host_left": "Ton ami a fermé la partie. Tu es seul dans son pays.",
	"host_lost": "Ton ami ne répond plus. Tu es seul dans son pays.",
	"forgotten": "Le lien avec ton ami s'est rompu. Tu es seul dans son pays.",
	"no_link": "Ta partie n'a pas pu s'ouvrir à tes amis. Tu joues seul.",
}
## Ce qu'on lit au menu quand on n'a pas pu entrer. `given_up` : le joueur l'a voulu, rien à dire.
const REFUSALS := {
	"no_answer": "Pas de réponse. Vérifie l'adresse, et que ton ami a bien ouvert sa partie.",
	"other_version": "Vous n'avez pas la même version du jeu. Mettez-la à jour tous les deux.",
	"other_world": "Vos deux jeux ne font pas le même monde. Mettez-les à jour tous les deux.",
	"full": "La partie de ton ami est pleine.",
	"host_left": "Ton ami a fermé la partie pendant que tu entrais.",
	"host_lost": "Ton ami ne répond plus.",
	"forgotten": "Le lien avec ton ami s'est rompu pendant que tu entrais.",
	"too_long": "Ton ami répond, mais son pays n'arrive pas jusqu'à toi. Réessaie.",
	"no_link": "Le lien avec ton ami n'a pas pu s'ouvrir. Vérifie l'adresse.",
	"given_up": "",
}

## Pourquoi la dernière entrée a échoué, en clair, tant que le menu ne l'a pas dit ; vide sinon.
static var refusal := ""


## Le livre d'un visiteur : tout y réussit, rien ne va sur le disque.
class VisitorBook:
	extends SaveFile

	func hold() -> bool:
		return true

	func read() -> Dictionary:
		return {}

	func is_busy() -> bool:
		return false

	func write(_data: Dictionary) -> bool:
		return true

	func put_aside(_suffix := ASIDE, _end := "") -> bool:
		return true

	func forget(_suffix := ASIDE) -> bool:
		return true

	func bury() -> bool:
		return true


class Friend:
	## Le corps montré, et celui dont la peau pousse ; nuls tant qu'il n'y en a pas.
	var body: Creature
	var growing: Creature
	## Posé sur son sol, donc visible.
	var standing := false
	var leaps := 0


## Chez l'invité : ce que le monde lit comme une partie gardée (`seed`, `site`, et une place près
## de l'hôte s'il en a une).
var visit := {}
## Chez l'invité, le corps fondateur du pays : `recipe`, `cell`, `robe`.
var founder := {}
var patience := PATIENCE

var _world: Node3D
var _link: RefCounted
## Numéro d'événement -> son nom.
var _kinds := {}
var _visiting := false
var _entering := false
## La phrase de fin, gardée tant que le monde n'est pas ouvert pour la montrer.
var _unsaid := ""
var _over := false
## Numéro du joueur -> `Friend`.
var _friends := {}
## Le sol sous un ami loin de nous : les dalles que `open_herds.gd` sait poser, sans aucune bête.
var _floor: OpenHerds
var _anchor := Vector2i.ZERO
var _told_recipe := PackedByteArray()
var _told_place := false
var _away := false


func _init(world: Node3D) -> void:
	_world = world
	process_mode = Node.PROCESS_MODE_ALWAYS


## Ouvre notre pays aux amis, une fois sa graine et son lieu connus. `port` : 0, le système choisit
## (voir `port()`). Faux si le lien ne s'ouvre pas ; la partie continue seule.
func host(on_port := 0) -> bool:
	if not _make_link():
		return false
	var country := _own_body(CreatureBody.sample(3 + _world.FAMILY), "born")
	country["seed"] = _world._seed
	country["site"] = _site_keys().find(_world._site) + 1
	return _started(_link.call("host", on_port, _me(), country))


## Demande à entrer chez « adresse:port », et attend la réponse. Vrai : `visit` et `founder` sont
## là. Faux : `refusal` et `ended` disent pourquoi, il n'y a pas de pays à ouvrir. Échap (ou B)
## abandonne.
func join(address: String) -> bool:
	_visiting = true
	_entering = true
	_world._save = VISIT
	_world._file = VisitorBook.new(VISIT)
	for key: String in ["seed", "site", "at"]:
		_world.options.erase(key)
	if not _make_link() or not _started(_link.call("join", address, _me())):
		return false
	var since := Time.get_ticks_msec()
	while not _over and (visit.is_empty() or founder.is_empty()):
		# Lu à la source : le voile de chargement retient toutes les touches.
		if Input.is_action_pressed("ui_cancel"):
			_finish("given_up", "")
		elif Time.get_ticks_msec() - since > patience * 1000.0:
			_finish("too_long", "nothing more came in %.0f s" % patience)
		else:
			await get_tree().process_frame
	_entering = false
	return not _over


func is_visiting() -> bool:
	return _visiting


func port() -> int:
	return _link.call("port") if _link != null else 0


## Le corps de naissance qui règle la taille des espèces : celui du pays, pas celui du visiteur.
func born_of(own: PackedByteArray) -> PackedByteArray:
	return founder["recipe"] if _visiting and not founder.is_empty() else own


## Quitte la partie et le dit aux autres. Sans effet une seconde fois.
func stop() -> void:
	if _link != null:
		_link.call("close")
	_link = null
	for player: int in _friends.keys():
		_lose(player)
	# Plus personne ne déplacera ces dalles avec l'origine : elles partent aussi.
	if _floor != null:
		_floor._lay_slabs([])
		_floor.queue_free()
		_floor = null


func _exit_tree() -> void:
	stop()


func _process(delta: float) -> void:
	if not _unsaid.is_empty() and _world.is_open:
		said.emit(_unsaid)
		_unsaid = ""
	if _link == null:
		return
	_tell_body()
	_tell_place()
	for event: Dictionary in _link.call("update"):
		_heed(event)
		if _link == null:
			return
	_show(minf(delta, LONGEST_STEP))


# --- Le lien ---


func _make_link() -> bool:
	if ClassDB.class_exists("PartyLink"):
		_link = ClassDB.instantiate("PartyLink")
		for event in EVENTS:
			_kinds[ClassDB.class_get_integer_constant(&"PartyLink", event)] = event
		return true
	_finish("no_link", "PartyLink is missing from the bridge")
	return false


func _started(error: String) -> bool:
	if error.is_empty():
		return true
	_finish("no_link", error)
	return false


func _finish(reason: String, detail: String) -> void:
	print("FRIENDS: over, %s %s" % [reason, detail])
	_over = true
	stop()
	if _entering:
		refusal = REFUSALS.get(reason, REFUSALS["no_link"])
	else:
		_unsaid = WORDS.get(reason, WORDS["forgotten"])
	ended.emit(reason, detail)


## Steam donnera le vrai nom et la vraie identité (étape M7).
func _me() -> Dictionary:
	return {"name": str(_world.options.get("name", "Ami")), "identity": randi()}


## Les lieux dans l'ordre de `core_sim::sites` : ceux du globe, puis le lieu caché.
static func _site_keys() -> Array[String]:
	var keys: Array[String] = []
	for site: Dictionary in Sites.ALL:
		keys.append(str(site["id"]))
	keys.append(str(Place.HIDDEN))
	return keys


func _heed(event: Dictionary) -> void:
	match _kinds.get(event["type"], &""):
		&"EVENT_ENTERED":
			_enter(event)
		&"EVENT_FOUNDER":
			founder = event
		&"EVENT_ARRIVED":
			_friend(event["player"])
			print("FRIENDS: player %d arrived" % event["player"])
		&"EVENT_BODY":
			_grow(event)
		&"EVENT_DEPARTED":
			print("FRIENDS: player %d departed, %s" % [event["player"], event["reason"]])
			_lose(event["player"])
		&"EVENT_BODY_REFUSED":
			push_warning("FRIENDS: the host refused our body, the others do not see us")
		&"EVENT_ENDED":
			_finish(event["reason"], event["detail"])


func _enter(event: Dictionary) -> void:
	var keys := _site_keys()
	var rank: int = clampi(event["site"], 1, keys.size())
	visit = {"seed": event["seed"], "site": keys[rank - 1]}
	visit.merge(_birth_by(event["host_mm"]) if event.has("host_mm") else {})
	print("FRIENDS: entered as player %d, %s" % [event["player"], visit])


## Où naître près de l'hôte ; vide si sa place n'est pas dans le pays : on naît alors au lieu de
## naissance. La hauteur vient du sol d'ici, et `foothold` (`open_moves.gd`) écarte des versants.
static func _birth_by(host_mm: Vector2i) -> Dictionary:
	var size := Vector2.ZERO
	if ClassDB.class_exists("PlanetMap"):
		size = ClassDB.instantiate("PlanetMap").call("size_m") * 1000.0
	var inside := host_mm.x >= 0 and host_mm.x < size.x
	if not inside or host_mm.y < EDGE or host_mm.y > size.y - EDGE:
		push_warning("FRIENDS: the host's place is not in this country, born at the birthplace")
		return {}
	return {"x_mm": host_mm.x + BESIDE, "y_mm": host_mm.y, "heading": -PI * 0.5}


# --- Ce qu'on dit de nous ---


## `key` : la clé du corps dans la vie de la lignée ; sans lignée, `recipe`.
func _own_body(recipe: PackedByteArray, key: String) -> Dictionary:
	var life: Dictionary = _world._record
	if life.is_empty():
		return {"recipe": recipe, "cell": PackedByteArray(), "robe": {}}
	return {
		"recipe": SaveFile.unpack(life, key) if not key.is_empty() else recipe,
		"cell": SaveFile.unpack(life, "cell"),
		"robe": life["trame"].get("robe", {}),
	}


## Une fois né, puis à chaque changement de corps.
func _tell_body() -> void:
	var recipe: PackedByteArray = _world.player._recipe
	if recipe.is_empty() or recipe == _told_recipe:
		return
	_told_recipe = recipe
	var error: String = _link.call("set_body", _own_body(recipe, ""))
	if not error.is_empty():
		push_warning("FRIENDS: our body cannot be told, %s" % error)


func _tell_place() -> void:
	if not _world.is_open:
		_away = _told_place
		return
	var motor: Creature.Motor = _world.player.motor
	var aloft := motor.air == Creature.Motor.Air.FLIGHT
	var place := {
		"at": motor.position,
		"height": motor.height,
		"heading": motor.heading,
		"pitch": motor.pitch,
		"bank": motor.bank,
		"speed": motor.airspeed if motor.flying else motor.speed,
		"rise": motor.rise,
		"turn": motor.turn_rate,
		"swimming": motor.swimming,
		"under": motor.under,
		"flying": motor.flying,
		"coiling": motor.air == Creature.Motor.Air.COIL,
		"jumping": aloft and not motor.flying,
	}
	_link.call("reappear" if _away else "set_place", _origin(), place)
	_away = false
	_told_place = true


func _origin() -> Vector2i:
	return _world.land.ground.anchor * STEP_MM


# --- Ce qu'on montre des autres ---


func _friend(player: int) -> Friend:
	if not _friends.has(player):
		_friends[player] = Friend.new()
	return _friends[player]


## La peau pousse à côté : le corps d'avant reste montré jusqu'à ce que le neuf soit prêt.
func _grow(event: Dictionary) -> void:
	var friend := _friend(event["player"])
	var fresh := Creature.new()
	if not fresh.grow(event["recipe"], load(PASSAGE).coat_of(event["cell"], event["robe"])):
		fresh.free()
		return
	if friend.growing != null:
		friend.growing.free()
	friend.growing = fresh


func _lose(player: int) -> void:
	if not _friends.has(player):
		return
	var friend: Friend = _friends[player]
	_friends.erase(player)
	if friend.growing != null:
		friend.growing.free()
	_drop(friend.body)


func _drop(body: Creature) -> void:
	if body == null:
		return
	if not body.is_inside_tree():
		body.free()
		return
	if _world._stir != null:
		_world._stir.remove_body(body)
	# Hors de l'écran tout de suite, rendu à la fin de l'image.
	body.visible = false
	body.queue_free()


func _show(delta: float) -> void:
	if not _world.is_open:
		for friend: Friend in _friends.values():
			_put_away(friend)
		if _floor != null:
			_floor._lay_slabs([])
		return
	var ground: OpenGround = _world.land.ground
	if _floor == null:
		_floor = OpenHerds.new()
		_floor._land = _world.land
		add_child(_floor)
		_anchor = ground.anchor
	if _anchor != ground.anchor:
		_recentre(ground.anchor - _anchor)
	var places: Array[Dictionary] = _link.call("friend_places", _origin())
	var spots: Array[Vector2] = []
	for place in places:
		spots.append(place["at"])
	_floor._lay_slabs(spots)
	for place in places:
		if _friends.has(place["player"]):
			_lead(_friends[place["player"]], place, delta)


## Mène un corps à la place reçue ; caché tant que sa peau pousse, ou que le sol d'ici ne va pas
## jusqu'à lui.
func _lead(friend: Friend, place: Dictionary, delta: float) -> void:
	if friend.growing != null and friend.growing.is_grown():
		_drop(friend.body)
		friend.body = friend.growing
		friend.growing = null
		friend.standing = false
	var body := friend.body
	if body == null:
		return
	var at: Vector2 = place["at"]
	if not _floor._bears(at):
		_put_away(friend)
		return
	var bed: float = _world.land.ground.height(at.x, at.y)
	if not friend.standing or friend.leaps != place["leaps"]:
		friend.standing = true
		friend.leaps = place["leaps"]
		_set_down(body, at, place["heading"], bed)
	(body.motor as FriendMotor).place = place
	body.water_level = _world._water_over(at)
	body.bed_level = bed
	body.advance(delta)


## Pose un corps d'un coup, sans l'y faire marcher.
func _set_down(body: Creature, at: Vector2, heading: float, bed: float) -> void:
	if body.is_inside_tree():
		body.move_to(at, heading)
		body.motor = FriendMotor.new()
		body.motor.float_with(body.plan, body.rig.flesh)
		body.motor.setup(body.body, at, heading)
	else:
		body.motor = FriendMotor.new()
		add_child(body)
		body.setup(at, heading)
		if _world.land.trail != null:
			_world.land.trail.add_body(body)
		if _world._stir != null:
			_world._stir.add_body(body)
	body.motor.floor_height = bed
	body.motor.height = bed
	body.visible = true


func _put_away(friend: Friend) -> void:
	friend.standing = false
	if friend.body != null:
		friend.body.visible = false


## L'origine a bougé dans cette image : dalles et corps la suivent.
func _recentre(by: Vector2i) -> void:
	_anchor += by
	var shift := Vector3(by.x, 0.0, by.y) * OpenGround.STEP
	for slab: StaticBody3D in _floor._slabs.values():
		slab.position -= shift
		slab.force_update_transform()
	for friend: Friend in _friends.values():
		if not friend.standing:
			continue
		# Trop près de l'origine, `rebase.gd` prendrait une direction pour une place.
		if friend.body.motor.position.length() > 2.0 * Rebase.NEAR:
			Rebase.carry(friend.body, shift)
		else:
			friend.standing = false
