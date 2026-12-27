extends Node
## Le repère du monde ouvert (`open_life.gd` dit où il mène, `shore_hud.gd` le dessine) : un seul
## à la fois, posé juste au-dessus de ce qu'il montre, d'après sa taille ; une flèche au bord quand
## le but est hors champ. Il se tait pendant la noyade, puis mène à la rive. Il passe après
## `open_world.gd`, donc après la caméra : posé avant elle, il sautait d'une image à chaque
## recentrage du monde.

const Creature := preload("res://locomotion/creature.gd")
## Hauteur prêtée à ce qu'on ne mesure pas : une plante déjà rendue, un gîte pas encore posé (m).
const LOW_TOP := 0.4
const DEN_TOP := 2.0
## Plus loin que tant de l'axe du regard, un but hors champ se montre sur le côté, du plus court à
## tourner (degrés), et la flèche ne penche pas plus que tant (hauteur sur largeur).
const ASIDE := 45.0
const SLOPE := 0.2
## Pile derrière, à tant près, elle garde son côté (degrés).
const BACK := 30.0
## Bien plus haut ou plus bas que loin, tant de fois : c'est dessus ou dessous, pas de côté.
const STEEP := 2.0
## La rive cherchée dès la noyade, à tant au plus (m), et l'attente entre deux recherches (s).
const SHORE := "Rive"
const SHORE_WITHIN := 1000.0
const AGAIN := 1.0
## L'anneau de l'eau reste encore ce temps-là après la gorgée (s).
const LINGER := 2.5

## La noyade redescend : jusqu'à avoir pied, le repère mène à la rive.
var rescue := false

var _life: Node3D
## La noyade à l'image d'avant.
var _drowned := 0.0
## Hauteur du sol ou de l'eau à la place du but, lue une fois.
var _level := 0.0
## Ce que le gîte dépasse du sol, mesuré à chaque nouveau but (m).
var _den_rise := 0.0
## Le côté de la flèche : 1 à droite, -1 à gauche, 0 pour un nouveau but.
var _side := 0.0
## La rive la plus proche (mm), si l'on en connaît une ; une recherche court ; son départ.
var _shore := Vector2i.ZERO
var _ashore := false
var _asking := false
var _asked_at := -INF
var _sipped_at := -INF


func _init(life: Node3D) -> void:
	_life = life
	process_priority = 1


func _process(_delta: float) -> void:
	if _life._sim == null or _life._opening or _life.now.is_empty():
		return
	if _life._outrun():
		_life._lead = &""
	var sight := _wanted()
	# « À manger » demande un geste : il s'efface devant une autre action ou une leçon.
	if not sight.is_empty() and sight[1] == _life.FOOD:
		if _life.offered() != 0 or not _life._hud._lesson.is_empty():
			sight = []
	_show_thirst(not sight.is_empty() and sight[1] == _life.SPRING)
	if sight.is_empty():
		_life._hud.point(Vector2.INF, "")
	else:
		_point(sight[0], sight[1])


## Avant tout affichage : la noyade monte-t-elle, ou le corps reprend-il souffle ? Montrer la rive à
## qui se noie le ferait nager, donc couler.
func heed() -> void:
	var able: Creature.Motor = _life.player.motor
	var drowning: float = _life.now["drowning"]
	var over: bool = _life.now["over"]
	if drowning != _drowned:
		if drowning > _drowned and not _life.sinking:
			_life.unsay(_life._told)
		_life.sinking = drowning > _drowned
		_drowned = drowning
	_life.sinking = _life.sinking and not over
	_life.peril = drowning > 0.0 and not over
	if _life.sinking:
		rescue = true
	elif over or not (able.swimming or able.under):
		rescue = false


## Rien pendant la noyade ; la rive ensuite, jusqu'à avoir pied ; sinon ce que la vie demande. La
## rive se cherche dès la noyade : elle est prête quand le souffle revient.
func _wanted() -> Array:
	if not rescue:
		_ashore = false
		_asking = false
		_asked_at = -INF
		return _life._sight()
	var shore := _to_shore()
	if _life.sinking:
		return []
	return _life._sight() if shore.is_empty() and _drowned == 0.0 else shore


## L'anneau de l'eau, même sans soif : tant que le repère y mène, et pendant toute la gorgée.
func _show_thirst(sought: bool) -> void:
	if _life.acting() and _life.offered() == _life.OpenTable.DRINK:
		_sipped_at = _life._time
	_life._hud.keep(&"thirst", sought or _life._time - _sipped_at < LINGER)


## La rive où l'on a pied, demandée au fil du pont et redemandée en route ; vide tant qu'il n'en a
## pas rendu : le repère se tait.
func _to_shore() -> Array:
	var sim: RefCounted = _life._sim
	# Un pont d'avant la rive ne la cherche pas.
	if not sim.has_method("seek_shore"):
		return []
	if _asking:
		var found: Variant = sim.call("shore")
		_asking = found == null
		if found is Dictionary:
			_keep_shore(found)
	elif _life._time - _asked_at >= AGAIN:
		_asked_at = _life._time
		_asking = sim.call("seek_shore", _life._world.place_mm(), SHORE_WITHIN)
	return [_shore, SHORE] if _ashore else []


## Comme l'eau, elle ne change que pour une autre bien plus proche.
func _keep_shore(found: Dictionary) -> void:
	var gap: float = found.get("gap", INF)
	if _ashore and is_finite(gap):
		var kept := Vector2(_shore - _life._world.place_mm()).length() / 1000.0
		if kept <= gap * _life.STEADY + _life.STEADY_ROOM:
			return
	_ashore = is_finite(gap)
	_shore = found.get("at", Vector2i.ZERO)


func _point(goal: Vector2i, what: String) -> void:
	var local: Vector2 = _life._den.to_local_place(goal)
	var gap := roundi(_life.player.motor.position.distance_to(local))
	if goal != _life._goal:
		_life._goal = goal
		_side = 0.0
		_den_rise = 0.0
		_level = _life.land.ground.source.call("height_mm", goal.x, goal.y) / 1000.0
		_level = maxf(_level, _life.land.level_at(local))
	var top := Vector3(local.x, _level + _rise(what), local.y)
	var camera := get_viewport().get_camera_3d()
	var seen := camera.global_transform.affine_inverse() * top
	var spot := Vector2.INF
	if seen.z < -camera.near:
		spot = camera.unproject_position(top) / _life._root.scale
	var way := _aside(top - camera.global_position, camera.global_basis.x, seen)
	if way == Vector2.ZERO and not spot.is_finite():
		way = Vector2.DOWN if top.y < camera.global_position.y else Vector2.UP
	_life._hud.point(spot, "%s, %d m" % [what, gap], way)


## Vers le bord gauche ou droit, du côté le plus court à tourner ; nul si le but est devant, ou
## presque à l'aplomb. Une flèche vers le bas se lirait « par terre, ici ».
func _aside(off: Vector3, right: Vector3, seen: Vector3) -> Vector2:
	var turn := atan2(off.dot(right), off.dot(Vector3.UP.cross(right)))
	if _side == 0.0 or absf(turn) < PI - deg_to_rad(BACK):
		_side = 1.0 if turn >= 0.0 else -1.0
	var steep := absf(off.y) > STEEP * Vector2(off.x, off.z).length()
	if absf(turn) <= deg_to_rad(ASIDE) or steep:
		return Vector2.ZERO
	var lean := (2.0 * maxf(seen.z, 0.0) - seen.y) / maxf(absf(seen.x), 0.001)
	return Vector2(_side, clampf(lean, -SLOPE, SLOPE))


## De combien la chose montrée dépasse du sol (m) : la plante d'après sa taille, le gîte d'après ses
## parois, l'eau de rien.
func _rise(what: String) -> float:
	if what == _life.FOOD:
		var plant: MeshInstance3D = _life._plants.get(_life._sought)
		if plant == null:
			return LOW_TOP
		return plant.position.y - _level + plant.mesh.get_aabb().end.y * plant.scale.y
	if what != _life.HOME:
		return 0.0
	var den: Node3D = _life._den.den
	if _den_rise == 0.0 and den.is_inside_tree():
		_den_rise = DEN_TOP
		for wall: Node in den.find_children("*", "MeshInstance3D", true, false):
			var end: float = (wall.global_transform * wall.get_aabb()).end.y
			_den_rise = maxf(_den_rise, end - _level)
	return maxf(_den_rise, DEN_TOP)
