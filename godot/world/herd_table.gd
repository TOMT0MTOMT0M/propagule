extends RefCounted
## Les bêtes à table, à l'écran (spec 054, D2) : lit ce que la règle dit de leur repas
## (`HerdSim.meal`, `HerdSim.grips`) et mène le geste de chacune (`herd_meal.gd`). Aucune règle ici.
## Un pont d'avant le repas n'a pas ces appels : rien ne bouge.
##
## `HerdSim.ends()` se vide à la lecture et n'a qu'un lecteur, `open_flesh.gd` : il rend ici, par
## `end`, les lignes des bêtes.

const Creature := preload("res://locomotion/creature.gd")
const HerdMeal := preload("res://world/herd_meal.gd")
const HerdStance := preload("res://world/herd_stance.gd")

## Posture d'une bête à table (`Posture::Feed`).
const FEED := 8
## Sans corps à montrer, la règle choisit la place ; refusée, on la redemande après ce temps (s).
const AGAIN := 1.0
## Plus vite que cette part de sa pointe, elle fuit ou charge : elle ne finit pas son morceau.
const HASTE := 0.5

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
			meal.rest(order["posture"] in HerdStance.DANGERS or order["pace"] > HASTE)
		_ask_for_any(id, told, delta)
		return
	_later.erase(id)
	if meal == null:
		meal = HerdMeal.new(body, id)
		_meals[id] = meal
	var row: Dictionary = _grip_of(id) if told["grips"] else {}
	meal.follow(sim, dead, told, row, delta)


## La même image, après `Creature.advance`.
func show(id: int, delta: float) -> void:
	var meal: HerdMeal = _meals.get(id)
	if meal != null:
		meal.show(delta)


## Une ligne de `HerdSim.ends()` dont le mangeur est une bête. Sans geste à l'écran, rien.
func end(row: Dictionary) -> void:
	var meal: HerdMeal = _meals.get(row["eater"])
	if meal != null:
		meal.end(row)


## Une image d'une bête que l'on ne voit pas : elle mange quand même, sans geste.
func follow_unseen(sim: RefCounted, order: Dictionary, delta: float) -> void:
	_sim = sim
	var id: int = order["id"]
	if _meals.has(id):
		forget(id)
	_ask_for_any(id, _plate(order), delta)


## Ce corps s'en va, meurt ou se cache.
func forget(id: int) -> void:
	var meal: HerdMeal = _meals.get(id)
	if meal != null:
		meal.leave()
	_meals.erase(id)
	_later.erase(id)


## `id` et `day` de la carcasse, `asks`, `grips` ; vide si elle n'est pas à table.
func _plate(order: Dictionary) -> Dictionary:
	if order["posture"] != FEED or not _sim.has_method("meal"):
		return {}
	return _sim.call("meal", order["id"])


## Sa prise en cours ; vide quand elle vient de finir.
func _grip_of(id: int) -> Dictionary:
	for row: Dictionary in _sim.call("grips"):
		if row["eater"] == id:
			return row
	return {}


func _ask_for_any(id: int, told: Dictionary, delta: float) -> void:
	if not told.get("asks", false):
		_later.erase(id)
		return
	var left: float = _later.get(id, 0.0) - delta
	if left <= 0.0:
		left = AGAIN
		_sim.call("serve", id, true, {})
	_later[id] = left
