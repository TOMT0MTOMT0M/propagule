extends "res://shore/obstacle_walk.gd"
## Les arbres et le bois mort du monde ouvert devant le corps, par la règle de la rive
## (`obstacle_walk.gd`). Les bois tiennent des milliers d'arbres : seuls ceux qui entourent le corps
## sont rangés dans les solides du paysage, que la caméra lit aussi (`clear_of`), avec les troncs
## couchés, les souches et les galettes du sous-bois (`open_understory.gd`), à leur vraie hauteur.
## Un corps qui en franchit un est soulevé (`wood_bearer.gd`).

const WoodBearer := preload("res://world/wood_bearer.gd")
const WoodSolid := preload("res://world/wood_solid.gd")

## Troncs connus autour du corps (m) : au-delà du plus long recul de la caméra.
const AROUND := 24.0
## La liste se refait après tant de mètres, ou de secondes : un bois peut arriver après le corps.
const EVERY := 4.0
const AGAIN := 1.0
## Le pied s'évase : part du rayon à 1 m du sol que le flanc rencontre.
const FLARE := 1.35
## Un tronc est au moins si haut, en rayons : aucun ne s'enjambe à moins d'être une baguette.
const TALL := 50.0
## Place laissée autour d'un corps qu'on pose, en hauteurs de hanche.
const ROOM := 1.6
## Troncs gardés à part pour `shelters` : de quoi courir `EVERY` et une image de plus sans relire.
const CLOSE := 8.0
## À moins de tant de la limite, l'arrondi des grandes places déciderait : on demande aux bois (m).
const DOUBT := 0.05
## Aucun bois couché dans le gîte ni devant son entrée, que le semis ne connaît pas : autour de son
## milieu, et le long de son entrée (longueur, demi-largeur ; m).
const DEN := 2.8
const DOOR := Vector2(5.0, 1.3)

## Réponses de `shelters` lues dans la liste, et demandées aux bois. Pour la preuve.
var from_list := 0
var from_woods := 0
## Le gîte (`place`, `mouth`), s'il y en a un.
var den: Node3D

## Ce qui est rangé -> son numéro dans les solides. Clé : la place d'un arbre (cm), ou le morceau de
## bois couché lui-même.
var _known := {}
## Tels que les bois les rendent, à moins de `CLOSE` de `_seen_at`, et l'état des bois d'alors.
var _close := PackedVector3Array()
var _woods_then := Vector2i.ZERO
var _seen_at := Vector2.INF
var _left := 0.0
## Rien n'est encore posé sous les pieds : au départ, ou après un recentrage.
var _bare := true
var _resting := false
var _bearer := WoodBearer.new()


func _ready() -> void:
	add_child(_bearer)
	den = get_parent().get("_den") as Node3D


## À chaque image, juste avant `advance`.
func follow(body: Creature, delta: float) -> void:
	_left -= delta
	var at := body.motor.position
	if _left <= 0.0 or at.distance_to(_seen_at) > EVERY:
		look(at)
	land.sight_floor = body.motor.height + body.plan.hip_height * Rule.STRIDE
	guide(body, delta)
	if _resting:
		_resting = false
		for tread: StaticBody3D in _treads.values():
			tread.collision_layer = 1
	lay()
	# D'un coup : un corps debout sur un tronc ne doit pas y retomber le temps que tout revienne.
	var laid := 0
	while _bare and laid < _treads.size():
		laid = _treads.size()
		lay()
	_bare = false
	_bear(body, delta)


## À appeler dès que le corps a avancé : les surfaces à fouler ne sont que pour lui. Une bête, qui
## traverse ces bois, serait reposée d'un coup sur leur dessus.
func rest() -> void:
	_resting = true
	for tread: StaticBody3D in _treads.values():
		tread.collision_layer = 0
	_bearer.stow()


func _bear(body: Creature, delta: float) -> void:
	_bearer.bear(body, walk_of(body), _solids, land.ground, delta)


## Range les troncs et le bois couché autour de `at`, retire ceux qu'on a quittés.
func look(at: Vector2) -> void:
	_left = AGAIN
	_seen_at = at
	var here := {}
	_close.clear()
	_woods_then = _woods_now()
	for trunk: Vector3 in land.woods.obstacles(at, AROUND):
		var place := Vector2(trunk.x, trunk.y)
		if at.distance_to(place) < CLOSE:
			_close.append(trunk)
		var key := Vector2i((place * 100.0).round())
		here[key] = true
		if _known.has(key):
			continue
		var foot: float = land.ground.height(place.x, place.y)
		_known[key] = _solids.add(
			place, Vector2.ONE * trunk.z * FLARE, 0.0, foot, foot + trunk.z * TALL, 0.0, &"bois"
		)
	if land.woods.understory != null:
		var fallen: Dictionary = land.woods.understory.obstacles(at, AROUND)
		for lump: RefCounted in fallen:
			if _is_home(fallen[lump], maxf(lump.half.x, lump.half.y)):
				continue
			here[lump] = true
			if not _known.has(lump):
				_known[lump] = _solids._file(solid_of(fallen[lump], lump), 0, false)
	for key: Variant in _known.keys():
		if not here.has(key):
			_solids.remove(_known[key])
			_known.erase(key)


static func solid_of(at: Vector2, lump: RefCounted) -> WoodSolid:
	var solid := WoodSolid.new()
	solid.at = at
	solid.half = lump.half
	solid.turn = lump.turn
	solid.axis = Vector2.from_angle(lump.turn)
	solid.reach = maxf(lump.half.x, lump.half.y)
	solid.base = lump.base
	solid.top = lump.top
	solid.flat = lump.flat
	solid.rise = lump.rise
	solid.kind = &"bois"
	return solid


## Dans le gîte, ou devant son entrée.
func _is_home(at: Vector2, reach: float) -> bool:
	if den == null or at.distance_squared_to(den.place) > pow(DOOR.x + DOOR.y + reach, 2.0):
		return false
	var door: Vector2 = den.place + den.mouth * DOOR.x
	var by := Geometry2D.get_closest_point_to_segment(at, den.place, door)
	return at.distance_to(den.place) < DEN + reach or at.distance_to(by) < DOOR.y + reach


## La règle ne lit d'un solide que son dessus : celui d'un tronc penché, à côté du corps.
func _sort(
	walk: Walk, motor: Creature.Motor, at: Vector2, ahead: Vector2, step: float
) -> Array[Stop]:
	var tops := _level(walk, at)
	var stops := super(walk, motor, at, ahead, step)
	for solid: WoodSolid in tops:
		solid.top = tops[solid]
	return stops


func _choose(walk: Walk, body: Creature, at: Vector2, aloft: bool) -> void:
	var tops := _level(walk, at)
	var places := {}
	for solid: WoodSolid in tops:
		places[solid] = solid.at
		solid.at += solid.axis * solid.along(at)
	super(walk, body, at, aloft)
	for solid: WoodSolid in tops:
		solid.at = places[solid]
		solid.top = tops[solid]


## Met les troncs penchés à leur hauteur près de `at` ; rend celle d'avant.
func _level(walk: Walk, at: Vector2) -> Dictionary:
	var tops := {}
	for solid in walk.solids:
		if solid is WoodSolid and solid.rise != 0.0:
			tops[solid] = solid.top
			solid.top = solid.top_at(at)
	return tops


func _surface(solid: Obstacles.Solid) -> PackedVector3Array:
	var out := super(solid)
	if solid is WoodSolid:
		for i in out.size():
			out[i].y += solid.rise * solid.along(Vector2(out[i].x, out[i].z))
	return out


## Un arbre à moins de `reach` ? Exactement ce que disent les bois (`obstacles`), c'est une entrée de
## la règle ; la liste ne répond que là où elle ne peut pas s'en écarter.
func shelters(at: Vector2, reach: float) -> bool:
	var unsure := at.distance_to(_seen_at) + reach > CLOSE - DOUBT or _woods_now() != _woods_then
	if not unsure:
		for trunk in _close:
			var gap := at.distance_to(Vector2(trunk.x, trunk.y))
			if gap < reach - DOUBT:
				from_list += 1
				return true
			unsure = unsure or gap < reach + DOUBT
	if not unsure:
		from_list += 1
		return false
	from_woods += 1
	return not land.woods.obstacles(at, reach).is_empty()


## Change dès qu'un morceau de bois est planté ou s'en va.
func _woods_now() -> Vector2i:
	return Vector2i(land.woods.pool.buckets.size(), land.woods.stats.plants)


## L'origine a bougé : aucune place d'avant ne vaut plus.
func recentre() -> void:
	for id: int in _known.values():
		_solids.remove(id)
	_known.clear()
	for tread: Node in _treads.values():
		tread.queue_free()
	_treads.clear()
	_bearer.drop()
	_bare = true
	_seen_at = Vector2.INF


## La place la plus proche où le corps tient sans toucher un arbre ni un bois couché ; `at`
## s'il n'y en a pas.
func free_place(body: Creature, at: Vector2) -> Vector2:
	look(at)
	var room: float = body.plan.hip_height * ROOM
	for ring in 25:
		for k in maxi(ring * 6, 1):
			var spot := at + Vector2.from_angle(TAU * k / maxi(ring * 6, 1)) * ring * 0.4
			if land.is_free(spot, room):
				return spot
	return at


## Celui de la rive repose le corps sur place, ce qui, sous la règle de pente, lui rendrait tout son
## souffle.
func _brake(body: Creature, goal: float) -> float:
	var motor := body.motor
	if motor.speed <= goal + 0.05 or not body.body.has_method("hold_back"):
		return motor.speed
	return body.body.call("hold_back", goal)
