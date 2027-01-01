extends RefCounted
## Pour les preuves au bord de l'eau : des rives lues sur l'eau elle-même, mer, lac ou vasque.

const OpenLakes := preload("res://world/open_lakes.gd")

## Une rive se cherche à moins de tant du large (m), sur un sol libre et peu pentu derrière elle.
const BANK := 70
const LAND := 30


## Une rive : vers la terre, et des places dans le monde (m).
class Bank:
	var inland := Vector2.ZERO
	var dry := Vector2.ZERO
	## Dans 8 à 30 cm d'eau, juste sous le seuil, juste au-delà, puis à plus d'un mètre et demi et de
	## trois mètres.
	var foot := Vector2.INF
	var knee := Vector2.INF
	var waist := Vector2.INF
	var out := Vector2.INF
	var deep := Vector2.INF

	## Retient la première place, en venant de la terre, pour chaque profondeur.
	func note(at: Vector2, under: float) -> void:
		if under > 0.08 and under < 0.3 and not foot.is_finite():
			foot = at
		if under > 0.42 and under < 0.52 and not knee.is_finite():
			knee = at
		if under > 0.58 and under < 0.75 and not waist.is_finite():
			waist = at
		if under > 1.5 and not out.is_finite():
			out = at

	func is_whole() -> bool:
		var all := [foot, knee, waist, out]
		return all.all(func(at: Vector2) -> bool: return at.is_finite())


## Place du monde (m) -> ce qu'il y a d'eau, négatif ou `-INF` au sec ; et la hauteur du sol (m).
var _depth: Callable
var _high: Callable


func _init(depth: Callable, high: Callable) -> void:
	_depth = depth
	_high = high


func depth(place: Vector2) -> float:
	return _depth.call(place)


## La première rive entière de ce lac, dont la nappe est arrivée ; `null` s'il n'en a pas.
func in_lake(lake: OpenLakes.Lake) -> Bank:
	for y in range(0, int(lake.size.y), 8):
		for x in range(0, int(lake.size.x), 8):
			var at := Vector2(lake.corner) + Vector2(x, y)
			if depth(at) > 3.0:
				var bank := by(at)
				if bank != null:
					return bank
	return null


## La rive la plus proche de ce large, avec un sol libre derrière et toutes ses profondeurs.
func by(deep: Vector2) -> Bank:
	var best: Bank = null
	var least := BANK
	for k in 24:
		var way := Vector2.from_angle(TAU * k / 24.0)
		var edge := 1
		while edge < least and depth(deep + way * edge) > -0.1:
			edge += 1
		if edge >= least or not is_open_land(deep + way * edge, way):
			continue
		var bank := Bank.new()
		bank.inland = way
		bank.deep = deep
		bank.dry = deep + way * (edge + 3.0)
		for step in edge * 10:
			var at := deep + way * (edge - step * 0.1)
			bank.note(at, depth(at))
		if bank.is_whole() and bank.dry.distance_to(bank.out) < 20.0:
			best = bank
			least = edge
	return best


## Le bord de cette vasque, d'où le sol est libre ; `null` sinon. `foot`, `knee` et `deep` en sont
## le milieu.
func by_pool(middle: Vector2, reach: float) -> Bank:
	for k in 24:
		var way := Vector2.from_angle(TAU * k / 24.0)
		var edge := 0.0
		while edge < reach + 2.0 and depth(middle + way * edge) > -0.1:
			edge += 0.25
		if edge > reach + 1.0 or not is_open_land(middle + way * edge, way):
			continue
		var bank := Bank.new()
		bank.inland = way
		bank.dry = middle + way * (edge + 2.0)
		bank.foot = middle
		bank.knee = middle
		bank.deep = middle
		return bank
	return null


func is_open_land(edge: Vector2, way: Vector2) -> bool:
	var before: float = _high.call(edge)
	for step in range(2, LAND, 2):
		var now: float = _high.call(edge + way * step)
		if depth(edge + way * step) > -0.1 or absf(now - before) > 0.7:
			return false
		before = now
	return true
