extends RefCounted
## La règle des solides du décor (`docs/systemes/collisions-du-decor.md`) : ce qu'un solide fait à
## un corps ne dépend que du rapport entre les deux. Fonctions pures, aucune liste d'objets.

enum Case { IGNORED, STEPPED, CLIMBED, STOPPED }

const Obstacles := preload("res://landscape/obstacles.gd")
## Parts de la hauteur de hanche : le pied se pose dessus, on enjambe, on monte.
const UNDERFOOT := 0.15
const STRIDE := 0.6
const CLIMB := 1.5
## Griffes ou ventouses.
const CLAWS := 3.0
## Part de dessus plat à partir de laquelle on tient debout.
const STAND := 0.3


## `high` : du sol au dessus du solide ; `across` : son emprise dans le sens de la marche ; `flat` :
## sa part plate ; `hip` et `length` : la hanche et la longueur du corps ; `leap` : hauteur du saut
## en cours ; `reach` : `CLIMB` ou `CLAWS`.
static func case_of(
	high: float, across: float, flat: float, hip: float, length: float, leap := 0.0, reach := CLIMB
) -> Case:
	var tall := hip + leap
	if high < UNDERFOOT * tall:
		return Case.IGNORED
	if high < STRIDE * tall and across < length:
		return Case.STEPPED
	if high < reach * tall and flat >= STAND:
		return Case.CLIMBED
	return Case.STOPPED


## Longueur de l'ovale traversée dans la direction `way` (unitaire), par son milieu.
static func across(solid: Obstacles.Solid, way: Vector2) -> float:
	var here := Vector2(way.dot(solid.axis), way.dot(solid.axis.orthogonal())) / solid.half
	return 2.0 / maxf(here.length(), 0.001)


## Du point au bord du solide : direction qui en éloigne (x, y) et distance (z, négative dedans).
static func edge(solid: Obstacles.Solid, at: Vector2) -> Vector3:
	var away := at - solid.at
	var side := Vector2(-solid.axis.y, solid.axis.x)
	var here := Vector2(away.dot(solid.axis), away.dot(side))
	var level := (here / solid.half).length()
	var out: Vector3
	if solid.hollow > 0.0:
		out = _wall(solid, here, level)
	else:
		out = _from(here, Obstacles._rim(solid.half, here), level <= 1.0)
	var way := solid.axis * out.x + side * out.y
	return Vector3(way.x, way.y, out.z)


static func _from(here: Vector2, rim: Vector2, inside: bool) -> Vector3:
	var gap := here - rim
	var far := gap.length()
	if far < 0.0001:
		var out := rim.normalized()
		return Vector3(out.x, out.y, 0.0)
	var way := gap / far * (-1.0 if inside else 1.0)
	return Vector3(way.x, way.y, -far if inside else far)


## Paroi creuse, dans le repère de l'ovale : l'arc du dehors ou du dedans, et les deux montants.
static func _wall(solid: Obstacles.Solid, here: Vector2, level: float) -> Vector3:
	var door := solid.open_at - solid.turn
	var facing := absf(angle_difference(here.angle(), door)) < solid.open_half
	if not facing and level <= 1.0 and level >= solid.hollow:
		var outer := _from(here, Obstacles._rim(solid.half, here), true)
		var inner_rim := Obstacles._rim(solid.half * solid.hollow, here)
		var inner := _from(here, inner_rim, false)
		return outer if -outer.z < inner.z else Vector3(-inner.x, -inner.y, -inner.z)
	var best := Vector3(1.0, 0.0, INF)
	var half := solid.half * (1.0 if level > 1.0 else solid.hollow)
	var arc := Obstacles._rim(half, here)
	if absf(angle_difference(arc.angle(), door)) >= solid.open_half:
		best = _from(here, arc, false)
	for hand: float in [-1.0, 1.0] if solid.open_half > 0.0 else []:
		var way := Vector2.from_angle(door + hand * solid.open_half)
		var end := way / (way / solid.half).length()
		var post := Geometry2D.get_closest_point_to_segment(here, end * solid.hollow, end)
		var jamb := _from(here, post, false)
		if jamb.z < best.z:
			best = jamb
	return best


## La matière qu'on entend. Tuyaux, rails et montants d'acier : les seuls longs corps des ruines.
static func matter(solid: Obstacles.Solid) -> StringName:
	if solid.kind == &"bois":
		return &"bois"
	var pipe := is_equal_approx(solid.flat, 0.35) or solid.flat <= 0.0
	if solid.kind == &"ruine" and pipe and minf(solid.half.x, solid.half.y) < 0.4:
		return &"metal"
	return &"pierre"
