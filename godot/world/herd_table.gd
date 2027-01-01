extends RefCounted
## Les bêtes à table, à l'écran (spec 054, D2) : lit ce que la règle dit de leur repas
## (`HerdSim.meal`), mène le geste de chacune (`herd_meal.gd`) et rend la réponse de sa gueule
## (`HerdSim.serve`). Aucune règle ici. Un pont d'avant le repas n'a pas ces appels : rien ne bouge.

const Creature := preload("res://locomotion/creature.gd")
const HerdMeal := preload("res://world/herd_meal.gd")

## Posture d'une bête à table (`Posture::Feed`).
const FEED := 8
## Sans corps à montrer, la règle choisit la place ; refusée, on la redemande après ce temps (s).
const AGAIN := 1.0

var _sim: RefCounted
## Numéro de bête -> son geste, et secondes avant de redemander une place.
var _meals := {}
var _later := {}


## Une image d'une bête que l'on voit, entre `HerdStance.take` et `Creature.advance`. `laid` : d'un
## numéro et d'un jour, rend le corps couché que l'on voit, ou nul.
func follow(
	sim: RefCounted, order: Dictionary, body: Creature, laid: Callable, delta: float
) -> void:
	_sim = sim
	var id: int = order["id"]
	var told := _plate(order)
	var dead: Creature = null
	if not told.is_empty():
		dead = laid.call(told["id"], told["day"])
	var meal: HerdMeal = _meals.get(id)
	if dead == null:
		if meal != null:
			meal.rest(delta)
		_ask_for_any(id, told, delta)
		return
	_later.erase(id)
	if meal == null:
		meal = HerdMeal.new(body)
		meal.touched.connect(_on_touched.bind(id))
		meal.missed.connect(_on_missed.bind(id))
		_meals[id] = meal
	meal.follow(dead, told["asks"], delta)


## Une image d'une bête que l'on ne voit pas : elle mange quand même, sans geste.
func follow_unseen(sim: RefCounted, order: Dictionary, delta: float) -> void:
	_sim = sim
	_ask_for_any(order["id"], _plate(order), delta)


## Ce corps s'en va, ou meurt.
func forget(id: int) -> void:
	_meals.erase(id)
	_later.erase(id)


## `id` et `day` de la carcasse, `asks`, `grips` ; vide si elle n'est pas à table.
func _plate(order: Dictionary) -> Dictionary:
	if order["posture"] != FEED or not _sim.has_method("meal"):
		return {}
	return _sim.call("meal", order["id"])


func _ask_for_any(id: int, told: Dictionary, delta: float) -> void:
	if not told.get("asks", false):
		_later.erase(id)
		return
	var left: float = _later.get(id, 0.0) - delta
	if left <= 0.0:
		left = AGAIN
		_serve(id, true)
	_later[id] = left


## Ses dents touchent. Le point touché n'est pas encore rendu en place du corps : la règle prend la
## plus charnue de son côté.
func _on_touched(_at: Vector3, id: int) -> void:
	_serve(id, true)


func _on_missed(_at: Vector3, id: int) -> void:
	_serve(id, false)


func _serve(id: int, touched: bool) -> void:
	_sim.call("serve", id, touched, {})
