extends RefCounted
## Le repas d'une bête sur une carcasse, à l'écran (spec 054, règles 12 à 12 quater). Le geste est
## celui du joueur (`locomotion/mouthful.gd`) : la gueule descend, tient la chair tant que la règle
## tient, tire à chaque à-coup, et se relève avec son morceau quand la chair cède. Aucune règle
## ici : qui mange, quand et combien se décident en Rust.
##
## Le joueur vise par `HerdSim.aim` et prend par `HerdSim.grip` ; une bête n'a que `HerdSim.serve`.
## Ce script se donne donc lui-même à `Mouthful` comme règle : `aim`, `any_place` et `grip`.
##
## À chaque image d'une bête visible, avant `Creature.advance` : `follow` à table, `rest` ailleurs.
## Après : `show`. Et `end` pour chaque prise finie, que lit `open_flesh.gd`.

const Creature := preload("res://locomotion/creature.gd")
const Feeding := preload("res://locomotion/feeding.gd")
const Mouthful := preload("res://locomotion/mouthful.gd")

## Dire un raté à la règle la fait renoncer pour toute la sortie : on ne le dit qu'après tant de
## descentes ratées de suite, ou tant de recherches sans place.
const TRIES := 3
const VAIN := 10
## La prise n'est plus là et personne n'a dit sa fin : elle lâche après ce temps (s).
const ADRIFT := 0.2
## Ses petits pas n'avancent plus d'une part de sa hauteur de hanche en tant de secondes : un autre
## corps l'arrête (la morte, une voisine). Bien avant que le geste renonce (`Feeding.GIVE_UP`).
const STALLED := 0.4
const NEARER := 0.01
## Arrêtée, elle ne vise plus que ce qu'elle atteint presque sans bouger (hauteurs de hanche).
const ROOTED := 0.04

var _body: Creature
var _number := 0
var _sim: RefCounted
var _mouth := Mouthful.new()
var _failed := 0
var _vain := 0
var _adrift := 0.0
## Ses petits pas : vers où, le plus près qu'elle en ait été, depuis quand elle n'avance plus.
var _goal := Vector2.INF
var _closest := INF
var _stalled := 0.0
## Un corps l'a arrêtée, et d'ici sa bouche n'atteignait pas.
var _rooted := false


## `number` : la bête, telle que la règle la nomme.
func _init(body: Creature, number: int) -> void:
	_body = body
	_number = number
	_mouth.setup(body, number)
	body.fed.connect(_on_fed)


## Une image à table. `dead` : le corps couché ; `told` : `HerdSim.meal` ; `row` : la prise de cette
## bête dans `HerdSim.grips`, vide sans elle.
func follow(
	sim: RefCounted, dead: Creature, told: Dictionary, row: Dictionary, delta: float
) -> void:
	_sim = sim
	if not row.is_empty():
		_adrift = 0.0
		_mouth.pull(dead, row)
	elif _mouth.is_pulling():
		_adrift += delta
		if _adrift > ADRIFT:
			_mouth.drop()
	elif _mouth.touches():
		_mouth.grip(self)
	elif told["asks"]:
		_look_for(dead, told["id"], told["day"])
	if _eats():
		# Le corps fait seul les petits pas de la prise : aucun ordre de marche pendant ce temps.
		_body.wish = Vector2.ZERO
		_body.wish_speed = 0.0
		_get_by(delta)


## Une image ailleurs qu'à table. Elle lâche ce qu'elle tient dans l'image ; un morceau déjà en
## bouche, elle le finit, sauf `hurried` : elle menace, charge ou fuit.
func rest(hurried: bool) -> void:
	_failed = 0
	_vain = 0
	_rooted = false
	if _mouth.is_pulling() or (_eats() and (hurried or not _body.jaws_full())):
		_mouth.drop()
	# Une touffe manquée en broutant compterait comme un raté de la carcasse.
	_mouth._misses = 0


## Après que le corps a avancé : la peau suit les dents, le morceau suit la gueule.
func show(delta: float) -> void:
	_mouth.show(delta)


## Une ligne de `HerdSim.ends()` pour cette bête : cédé, lâché ou refusé.
func end(row: Dictionary) -> void:
	_adrift = 0.0
	_mouth.end(row)


## Ce corps s'en va, meurt ou se cache.
func leave() -> void:
	if _body.is_inside_tree():
		_mouth.drop()


# --- Ce que `Mouthful` demande à la règle ---


## Le pont n'a pas d'`aim` pour une bête : la place sous sa gueule est gardée telle quelle, et c'est
## `serve` qui la juge. Arrêtée par un corps, elle refuse ce qui demande encore des pas.
func aim(_id: int, _day: int, place: Dictionary) -> Dictionary:
	var at: Vector3 = place["point"]
	if _rooted and _body.flesh_away(at) > ROOTED * _body.plan.hip_height:
		return {}
	var told := place.duplicate()
	told["why"] = -1
	return told


func any_place(_id: int, _day: int) -> Dictionary:
	return {}


## Ses dents touchent, là. Rend le numéro de la prise, même refusée ; 0 : rien n'est parti.
func grip(_id: int, _day: int, place: Dictionary) -> int:
	return _sim.call("serve", _number, true, place)


# --- Chercher ---


func _look_for(dead: Creature, id: int, day: int) -> void:
	if not _body.jaws_free():
		# Elle mâche, ou finit l'herbe qu'elle avait en bouche.
		return
	if _failed >= TRIES:
		_renounce()
		return
	if _mouth.is_out_of_reach():
		# `Mouthful` se tait après deux ratés ; oubliés, il cherche encore, un cran plus loin.
		_mouth.drop()
		return
	if not _mouth.wants_place() or _mouth.seek(dead, self, id, day):
		return
	if not _mouth.wants_place():
		# Tout essayé d'ici, et rien : elle se repose avant de chercher de nouveau, avec ses pas.
		_vain += 1
		_rooted = false
		if _vain >= VAIN:
			_renounce()


## Les corps ne se traversent pas : la place où le geste veut ses pieds peut être prise, à quelques
## centimètres près. La règle des corps l'en repousse à mesure, et elle y piétinerait jusqu'à
## renoncer. Elle mange alors d'où elle est ; sinon, elle cherche plus près.
func _get_by(delta: float) -> void:
	if not _body._feeding.placing() or _body._feed_turning:
		_goal = Vector2.INF
		return
	var goal := _body._feed_place
	var left := goal.distance_to(_body.motor.position)
	if goal != _goal or left < _closest - NEARER * _body.plan.hip_height:
		_goal = goal
		_closest = left
		_stalled = 0.0
		return
	_stalled += delta
	if _stalled < STALLED:
		return
	_goal = Vector2.INF
	if _reaches_from_here():
		_body._feed_for = _body._feed_at
		_body._feed_place = _body.motor.position
		_body._feed_flow = Vector2.ZERO
	elif not _mouth.is_pulling():
		_rooted = true
		_mouth.drop()
		_mouth._tries += 1


## Sa bouche atteint la prise sans un pas de plus : la mesure de `Creature._feed_reaches`.
func _reaches_from_here() -> bool:
	var at := _body._feed_at
	var off := 0.0
	if _body._feeds_whole():
		off = _body._feed_lacks(at)
	else:
		off = _body.rig.foresee(_body.motor, at).distance_to(at)
	return off < 0.6 * Feeding.contact_of(_body.plan.hip_height)


func _renounce() -> void:
	_failed = 0
	_vain = 0
	_mouth.drop()
	_sim.call("serve", _number, false, {})


## Sa gueule est à de la chair, pas à une touffe.
func _eats() -> bool:
	return _body.is_feeding() and _body._feeding._kind == &"chair"


func _on_fed(step: StringName, _at: Vector3) -> void:
	if step == &"miss" and _eats():
		_failed += 1
	elif step == &"touch":
		_failed = 0
		_vain = 0
		_rooted = false
