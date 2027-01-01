extends "res://shore/shore_feeding.gd"
## Manger et boire dans le monde ouvert : le geste de la rive, sur les plantes semées et l'eau
## dessinée. `_shore` est `open_life.gd`, qui répond aux mêmes noms.

## Caps essayés autour de la bouche pour trouver l'eau, au moins.
const WAYS := 12


## La gueule mord, ou tient une carcasse : la bouche ne mime pas une plante à côté.
func drive(delta: float, acting: bool, push: Vector2) -> void:
	super(delta, acting and not _shore.has_jaws_taken(), push)


## Une bouchée de carcasse a ses sons, et ne se dit jamais « trop loin » (`open_flesh.gd`).
func _on_fed(step: StringName, at: Vector3) -> void:
	var feeding: RefCounted = _shore.player._feeding
	if feeding == null or feeding._kind == &"chair":
		return
	super(step, at)


func _food() -> Array:
	return _shore.food_at_hand()


## Le seuil de la règle : le geste ne vise pas une eau qu'elle refuse.
func _film() -> float:
	return _shore._sim.call("film")


## La règle fait boire à la surface : un petit corps perd pied au milieu des vasques les plus profondes,
## et tous dans un lac.
func _drinks_afloat() -> bool:
	return _shore.now.get("target", 0) == DRINK


## L'eau dessinée la plus proche de la bouche, sinon autour du corps, aussi loin que la règle fait
## boire ; `INF`, donc aucun geste, s'il n'y en a pas. À distance égale, celle du côté du repère.
func _water() -> Vector3:
	var found := _water_around(_ideal(), 0.3, FAR_WATER / 10.0)
	if found != Vector3.INF:
		return found
	return _water_around(_shore.player.motor.position, 0.6, _shore._sim.call("mouth_reach"))


## Un nageur ne se place pas par petits pas : on vise juste sous sa bouche, là où elle descend sans
## qu'il bouge. Trop haut perché pour toucher l'eau, il boit sans le geste, au son seul.
func _reachable_water(at: Vector3) -> Vector3:
	if at == Vector3.INF or not _shore.player.motor.swimming:
		return super(at)
	for i in 2:
		var shift: Vector2 = _shore.player._feed_shift(at)
		if not shift.is_finite():
			_gave_up = true
			return Vector3.INF
		at -= Vector3(shift.x, 0.0, shift.y)
	return at if _shore.land.depth_at(Vector2(at.x, at.z)) > _film() else Vector3.INF


func _water_around(at: Vector2, step: float, far: float) -> Vector3:
	var land: Node3D = _shore.land
	var film := _film()
	var aimed: Vector2 = _shore.spring_place()
	var first := (aimed - at).angle() if aimed.is_finite() else 0.0
	for ring in ceili(far / step) + 1:
		# Assez de caps pour ne pas passer à côté d'un bord en anse, loin d'un grand corps.
		var ways := maxi(WAYS, ceili(TAU * minf(ring * step, far) / 0.6))
		for k in ways if ring > 0 else 1:
			# Le cap de l'eau visée, puis de part et d'autre.
			var turn := ceilf(k / 2.0) * (1.0 if k % 2 == 0 else -1.0)
			var spot := at + Vector2.from_angle(first + TAU * turn / ways) * minf(ring * step, far)
			if land.depth_at(spot) > film:
				return Vector3(spot.x, land.level_at(spot) - DIP, spot.y)
	return Vector3.INF
