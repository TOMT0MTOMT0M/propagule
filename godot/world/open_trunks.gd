extends "res://shore/obstacle_walk.gd"
## Les troncs du monde ouvert arrêtent le corps et la caméra, par la règle de la rive
## (`obstacle_walk.gd`). Les bois tiennent des milliers d'arbres : seuls ceux qui entourent le corps
## sont rangés dans les solides du paysage, que la caméra lit aussi (`clear_of`).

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

## Réponses de `shelters` lues dans la liste, et demandées aux bois. Pour la preuve.
var from_list := 0
var from_woods := 0

var _known := {}
## Tels que les bois les rendent, à moins de `CLOSE` de `_seen_at`, et l'état des bois d'alors.
var _close := PackedVector3Array()
var _woods_then := Vector2i.ZERO
var _seen_at := Vector2.INF
var _left := 0.0


## À chaque image, juste avant `advance`.
func follow(body: Creature, delta: float) -> void:
	_left -= delta
	var at := body.motor.position
	if _left <= 0.0 or at.distance_to(_seen_at) > EVERY:
		look(at)
	land.sight_floor = body.motor.height + body.plan.hip_height * Rule.STRIDE
	guide(body, delta)


## Range les troncs autour de `at`, retire ceux qu'on a quittés.
func look(at: Vector2) -> void:
	_left = AGAIN
	_seen_at = at
	var here := {}
	_close.clear()
	_woods_then = _woods_now()
	for trunk: Vector3 in land.woods.obstacles(at, AROUND):
		if at.distance_to(Vector2(trunk.x, trunk.y)) < CLOSE:
			_close.append(trunk)
		var key := Vector2i((Vector2(trunk.x, trunk.y) * 100.0).round())
		here[key] = true
		if _known.has(key):
			continue
		var place := Vector2(trunk.x, trunk.y)
		var foot: float = land.ground.height(place.x, place.y)
		_known[key] = _solids.add(
			place, Vector2.ONE * trunk.z * FLARE, 0.0, foot, foot + trunk.z * TALL, 0.0, &"bois"
		)
	for key: Vector2i in _known.keys():
		if not here.has(key):
			_solids.remove(_known[key])
			_known.erase(key)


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
	_seen_at = Vector2.INF


## La place la plus proche où le corps tient sans toucher un tronc ; `at` s'il n'y en a pas.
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
