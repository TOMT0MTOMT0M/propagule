extends "res://shore/shore_pilot.gd"
## Tournée de démonstration (`--flight`) : envol de la rive, vol, passage entre les arbres,
## piqué, plongée, sortie de l'eau, atterrissage. Comme l'autre pilote, il ne fait qu'appuyer
## sur les commandes d'un joueur.

const SHOT_EVERY := 0.8

var done := false
var _phase := ""
var _since := 0.0
var _time := 0.0
var _shots := 0
var _grove := Vector2.INF
var _deep := Vector2.INF
var _turn_side := 1.0


func steer(stage: Node, delta: float) -> void:
	_time += delta
	_since += delta
	var body: Node3D = stage.player
	var able = body.motor
	var at: Vector2 = able.position
	if _phase.is_empty():
		_grove = _find_grove(stage, at)
		_deep = _find_deep(stage, at)
		print("TOUR: grove %s, deep %s (%.2f m)" % [_grove, _deep, stage.land.depth_at(_deep)])
		_next("run")
	run = true
	jump = false
	act = false
	flap = false
	climb = 0.0
	match _phase:
		"run":
			wish = Vector2(0.45, 1.0).normalized()
			if _since > 2.0:
				jump = true
				_next("climb")
		"climb":
			flap = _since > 0.15
			climb = 1.0
			wish = Vector2(0.45, 1.0).normalized()
			if able.altitude > 16.0 or _since > 8.0:
				_next("glide")
		"glide":
			wish = able.forward().rotated(0.55)
			if _since > 3.5:
				_next("woods")
		"woods":
			# Au milieu des houppiers : ni trop haut pour les éviter, ni au sol.
			wish = (_grove - at).normalized()
			# Arrivé près du bosquet, on louvoie entre les houppiers.
			if at.distance_to(_grove) < 30.0:
				wish = wish.rotated(0.5 * sin(_since * 2.0))
			flap = able.altitude < 6.0 or able.airspeed < 6.0
			climb = 0.7 if able.altitude < 5.0 else (-0.5 if able.altitude > 8.0 else 0.0)
			if at.distance_to(_grove) < 8.0 or _since > 9.0:
				_next("rise")
		"rise":
			flap = true
			climb = 1.0
			wish = (_deep - at).normalized()
			if able.altitude > 13.0 or _since > 3.5 or able.breath < 0.15:
				_next("stoop")
		"stoop":
			var gap := at.distance_to(_deep)
			wish = (_deep - at).normalized()
			if gap < able.altitude * 0.9 + 2.0 and able.forward().dot(wish) > 0.85:
				climb = -1.0
			else:
				flap = able.altitude < 7.0
				climb = 0.5 if flap else 0.0
			if able.under or able.swimming:
				_next("under")
			elif (not able.flying and _since > 2.0) or _since > 16.0:
				_next("walk_in")
		"walk_in":
			wish = (_deep - at).normalized()
			climb = -1.0 if able.swimming else 0.0
			if able.under or _since > 25.0:
				_next("under")
		"under":
			run = false
			wish = _along_river(stage, at)
			climb = -0.7 if _since < 2.0 else (0.05 if _since < 5.5 else 1.0)
			if _since < 2.0 and not able.under:
				climb = -1.0
			if _since > 5.5 and not able.under:
				_next("out")
		"out":
			wish = _along_river(stage, at)
			flap = true
			climb = 1.0
			if _since < 0.1:
				jump = true
			if (able.flying and able.altitude > 6.0) or _since > 5.0:
				_next("home")
		"home":
			var ahead := at.y + 4.0 * _turn_side
			var bank := Vector2(stage.land.ground.river_x(ahead), ahead)
			bank.x += stage.land.ground.river_half(ahead) + 4.0
			wish = (bank - at).normalized()
			flap = able.altitude < 2.5 and able.flying and stage.land.depth_at(at) > 0.02
			climb = -0.35 if able.altitude > 4.0 else 0.0
			run = false
			if not able.flying and not able.swimming and _since > 1.0:
				_next("rest")
			elif _since > 16.0:
				_next("rest")
		"rest":
			run = false
			flap = false
			wish = able.forward() if _since < 1.5 else Vector2.ZERO
			if _since > 4.0:
				done = true
	if _time >= _shots * SHOT_EVERY:
		_shots += 1
		stage.shot_wanted.emit("v%03d" % _shots, 0.02)
		var t: Dictionary = body.travel()
		print(
			(
				"TOUR: v%03d %s %s alt %.1f speed %.1f breath %.2f lungs %.2f"
				% [_shots, _phase, t["mode"], t["altitude"], t["speed"], able.breath, able.lungs]
			)
		)


func _next(phase: String) -> void:
	_phase = phase
	_since = 0.0
	print("TOUR: %.1f s %s" % [_time, phase])


## Le bosquet le plus fourni à portée de vol.
func _find_grove(stage: Node, from: Vector2) -> Vector2:
	var trees: PackedVector2Array = stage.land._trees
	var best := from + Vector2(20.0, 40.0)
	var most := 0
	for tree in trees:
		var far := tree.distance_to(from)
		if far < 40.0 or far > 85.0 or tree.y < from.y:
			continue
		var count := 0
		for other in trees:
			if other.distance_to(tree) < 9.0:
				count += 1
		if count > most:
			most = count
			best = tree
	return best


func _find_deep(stage: Node, from: Vector2) -> Vector2:
	var best := from
	var deepest := 0.0
	for i in 200:
		var z := from.y - 20.0 + i * 0.6
		var spot := Vector2(stage.land.ground.river_x(z), z)
		var depth: float = stage.land.depth_at(spot)
		if depth > deepest:
			deepest = depth
			best = spot
	return best


## Suit le lit, et fait demi-tour quand l'eau manque.
func _along_river(stage: Node, at: Vector2) -> Vector2:
	var ahead := at.y + 5.0 * _turn_side
	if stage.land.depth_at(Vector2(stage.land.ground.river_x(ahead), ahead)) < 0.6:
		_turn_side = -_turn_side
		ahead = at.y + 5.0 * _turn_side
	return (Vector2(stage.land.ground.river_x(ahead), ahead) - at).normalized()
