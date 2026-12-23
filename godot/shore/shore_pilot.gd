extends RefCounted
## Pilote de démonstration de la rive : boire, manger, fuir, gagner le gîte, dormir. Il ne fait
## qu'appuyer sur les commandes d'un joueur.

var wish := Vector2.ZERO
var run := false
var act := false
var jump := false
var flap := false
var climb := 0.0

## Tourne en rond tant de secondes, pour se faire trouver (`--prowl`).
var bait := 0.0

var _drunk := 0.0
var _side := 0.0
## Temps passé à chercher une motte : une seule est visée, et pas indéfiniment.
var _sought := 0.0


func steer(stage: Node, delta: float) -> void:
	var at: Vector2 = stage.player.motor.position
	var state: Dictionary = stage.now
	run = false
	act = false
	jump = false
	var hunter: Vector2 = stage.hunter.motor.position
	if state["mood"] == 4:
		run = true
		jump = at.distance_to(hunter) < 2.6
		_walk(stage, at, at + (at - hunter).normalized() * 6.0)
		return
	if bait > 0.0:
		bait -= delta
		wish = Vector2.from_angle(bait * 0.5)
		return
	if state["target"] == 2 and _drunk < 3.0:
		act = true
		_drunk += delta
		wish = Vector2.ZERO
		return
	if _drunk < 0.1:
		_walk(stage, at, Vector2(stage.land.ground.river_x(at.y), at.y))
		return
	var late: bool = state["hour"] > 0.8
	if not late and state["target"] in [1, 4]:
		act = true
		wish = Vector2.ZERO
		return
	if late:
		if at.distance_to(stage.den.place) < 1.0:
			act = true
			wish = Vector2.ZERO
			return
		run = stage.player.motor.breath > 0.35 and at.distance_to(stage.den.place) > 15.0
		var goal: Vector2 = stage.den.place
		if at.distance_to(goal) > 6.0:
			goal += stage.den.mouth * 5.0
		_walk(stage, at, goal)
		return
	_walk(stage, at, _forage(stage, at, delta))


## Une motte d'abord, pour éprouver le creusage ; les plantes ensuite.
func _forage(stage: Node, at: Vector2, delta: float) -> Vector2:
	var mounds: Node3D = stage._mounds
	if _sought < 20.0 and mounds.done.is_empty():
		var mound: Vector2 = mounds.nearest(at)
		if mound != at and at.distance_to(mound) < 25.0:
			_sought += delta
			return mound
	return stage.nearest_plant(at)


## Tout droit, en contournant un peu ce qui bloque.
func _walk(stage: Node, at: Vector2, goal: Vector2) -> void:
	var way := (goal - at).normalized()
	var ahead := at + way * 1.2
	if stage.land.clear_of(ahead, 0.3).distance_to(ahead) > 0.02:
		if _side == 0.0:
			_side = 1.0 if randf() < 0.5 else -1.0
		way = way.rotated(_side * 1.1)
	else:
		_side = 0.0
	wish = way
