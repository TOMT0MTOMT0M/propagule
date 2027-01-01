extends RefCounted
## Ce que la caméra du monde ouvert fait pour que l'on voie sa propre gueule (spec 054, morceau C) :
## au repas, elle glisse vers un trois quarts avant, bas et proche ; devant une proie, elle se
## décale d'une épaule. Posé sur la vue ordinaire (`open_camera.gd`), qui n'en sait rien : hors de
## ces deux moments, l'image est la même qu'avant. Aucune règle
## (`docs/systemes/mordre-et-manger.md`).
##
## Le joueur garde la main : tourner la caméra pendant un repas la lui rend, du côté que l'image
## montre, jusqu'au prochain repas ; devant une proie, elle tourne comme d'habitude.

const Creature := preload("res://locomotion/creature.gd")
const Settings := preload("res://ui/settings.gd")

## Le repas : secondes pour venir, pour revenir, et pour revenir quand le joueur s'en va. « Réduire
## les secousses » les allonge d'autant.
const COME := 1.2
const BACK := 0.9
const AWAY := 0.45
const CALMER := 1.8
## Côtés essayés, depuis le cap du mangeur (degrés), du meilleur au moins bon.
const TURNS: Array[float] = [55.0, 75.0, 95.0, 120.0]
## Hauteur de l'œil : pente vers la plaie (radians).
const SLOPE := 0.38
## Ce que l'image doit contenir : tant de la hanche du mangeur, tant de l'épaisseur de la morte (une
## hanche au plus), qui prennent cette part de sa hauteur. Jamais à moins de tant de têtes.
const SUBJECT := Vector2(0.75, 0.6)
const SHARE := 0.5
const HEADS := 2.4
const NEAREST := 0.35
## La plaie tient sous le milieu, à cette part de la demi-hauteur ; visée un peu au-dessus d'elle et
## vers le corps (hanches).
const LOW := 0.3
const ABOVE := 0.12
const TOWARD := 0.15
## Ce que coûte un côté : par radian loin du premier, par radian à tourner, et ce qui bouche la vue.
const FRONT := 0.6
const SWING := 0.15
const WALLED := 4.0
const STEEP := 3.0
const HIDDEN := 2.0
## La place visée ne suit la bouchée suivante que si elle s'éloigne d'autant (hanches) ; par
## seconde.
const SAME := 0.45
const FOLLOW := 1.5
## Passé cet écart, l'œil garde le sens où il tournait (radians).
const ROUND := 2.6
## La main a tourné la vue d'autant (radians) : elle la prend. Un frémissement s'oublie, par
## seconde.
const GRASPED := 0.04
const FORGOTTEN := 0.05
const GIVEN := 0.6

## Devant une proie : décalage de côté et vers le haut (hanches du joueur), moindre devant une bête
## plus haute que lui ; secondes pour venir, pour revenir, et pour croire qu'elle est partie.
const SIDE := 1.3
const UP := 0.7
const TALLER := 0.6
const SHOWS := 0.6
const LEAVES := 0.9
const GONE := 0.9
## Le décalage ne dépasse pas cette part du recul : tout près du corps, l'image partirait de côté.
const ARM := 0.42

## Garde autour d'un corps, le joueur comme la morte (hanches du joueur, puis mètres) : l'œil n'y
## entre jamais.
const CLEAR := Vector2(0.25, 0.08)
## Hauteur du point d'où l'on juge si la vue est libre, au-dessus de ce qu'on vise (m).
const SIGHT := 0.15


## Un corps à ne pas traverser, vu de dessus : ses deux bouts, sa demi-largeur et son dessus.
class Bulk:
	var rear := Vector3.ZERO
	var front := Vector3.ZERO
	var girth := 0.1
	var top := 0.0


## Le repas : en cours à cette image, rendu à la main, et où en est la vue (0 à 1).
var _kept := false
var _hand := false
var _in := 0.0
## La plaie, telle que le repas la donne ; celle que la vue suit ; d'où l'œil la regarde (cap et
## recul), et ce qu'il tourne encore pour y venir.
var _place := Vector3.INF
var _focus := Vector3.ZERO
var _course := 0.0
var _far := 1.0
var _spin := 0.0
var _pull := 0.0
var _lift := 0.0
var _tall := 0.0
var _dead: Bulk
var _turned := 0.0
## La vue rendue à la main : ce qu'il reste de l'écart, dans le repère du regard.
var _takes := false
var _gift := Vector3.ZERO
var _giving := 0.0
## L'image d'avant.
var _shown := Transform3D.IDENTITY

## La proie : vue à cette image, secondes depuis, où en est le décalage, son côté, et sa place
## libre.
var _spotted := false
var _since := INF
var _out := 0.0
var _side := 0.0
var _room := 1.0
var _share := 0.0
var _beast := Vector3.ZERO
var _high := 1.0

## Le joueur au repos, mesuré une fois : devant et derrière son milieu, demi-largeur, dessus (m).
var _whose: Creature
var _long := Vector2.ZERO
var _wide := 0.1
var _top := 0.0


# --- Ce que le jeu dit ---


## La tête descend à cette place d'une morte. Une fois par descente.
func eat_at(place: Vector3, dead: Creature) -> void:
	_place = place
	var laid := dead.lying_frame()
	_tall = laid.get("tall", 0.0)
	_dead = Bulk.new()
	var at := Vector3(dead.motor.position.x, dead.motor.floor_height, dead.motor.position.y)
	var ahead := dead.motor.forward()
	var way := Vector3(ahead.x, 0.0, ahead.y)
	var front: float = laid.get("front", 0.0)
	var rear: float = laid.get("back", 0.0)
	_dead.girth = laid.get("girth", 0.1)
	_dead.front = at + way * maxf(front - _dead.girth, 0.0)
	_dead.rear = at - way * maxf(rear - _dead.girth, 0.0)
	_dead.top = at.y + _tall


## À chaque image d'un repas, les pauses entre deux bouchées comprises.
func keep_meal() -> void:
	_kept = true


## Touche relâchée, ou le joueur part : le prochain repas reprendra la vue.
func end_meal() -> void:
	_place = Vector3.INF
	_hand = false
	_turned = 0.0


## À chaque image où cette bête est devant la gueule.
func watch_beast(beast: Creature) -> void:
	_spotted = true
	var able := beast.motor
	_beast = Vector3(able.position.x, able.height, able.position.y)
	_high = beast.plan.hip_height


## La main a tourné la vue de tant (radians).
func turned(by: float) -> void:
	if _hand or not _place.is_finite():
		return
	_turned += by
	if _turned > GRASPED:
		_hand = true
		_takes = _in > 0.05


## Corps posé ailleurs, ou changé : rien ne glisse depuis l'ancienne place.
func reset() -> void:
	_in = 0.0
	_out = 0.0
	_giving = 0.0
	_takes = false
	_since = INF
	_place = Vector3.INF
	_whose = null


# --- À chaque image ---


## Avant la vue ordinaire : celle-ci repart de ce que l'image montre, si la main vient de la
## prendre.
func hand_over(eye: RefCounted) -> void:
	if not _takes:
		return
	var back := _shown.basis.z
	eye.yaw = atan2(back.x, back.z)
	eye.pitch = clampf(asin(clampf(-back.y, -1.0, 1.0)), -1.1, 0.4)


## Après la vue ordinaire.
func follow(eye: RefCounted, player: Creature, delta: float) -> void:
	_count(eye, player, delta)
	if _in <= 0.0 and _out <= 0.0 and _giving <= 0.0 and not _takes:
		return
	var camera: Camera3D = eye._land.walker.camera
	var view := camera.global_transform
	if _out > 0.0:
		view.origin += _shoulder(eye, player, view, delta)
	if _takes:
		_takes = false
		_in = 0.0
		_giving = 1.0
		_gift = _flat(eye).inverse() * (_shown.origin - view.origin)
	if _in > 0.0:
		view = _at_table(eye, player, view, delta)
	if _giving > 0.0:
		view.origin += _flat(eye) * _gift * smoothstep(0.0, 1.0, _giving)
	var hip: float = player.plan.hip_height
	var mine := _bulk_of(player)
	# Deux passes : s'écarter de l'un peut rapprocher de l'autre.
	for k in 2:
		view.origin = _outside(view.origin, mine, hip)
		if _dead != null and (_in > 0.0 or _giving > 0.0):
			view.origin = _outside(view.origin, _dead, hip)
	view.origin = eye._above_ground(view.origin, 0.0)
	camera.global_transform = view
	_shown = view


func _flat(eye: RefCounted) -> Basis:
	var yaw: float = eye.yaw
	return Basis(Vector3.UP, yaw)


func _ease(rate: float, delta: float) -> float:
	return 1.0 - exp(-rate * delta)


## Où en sont les deux cadrages. Au gîte, endormi ou sous l'eau, aucun des deux.
func _count(eye: RefCounted, player: Creature, delta: float) -> void:
	var slow: float = CALMER if Settings.value("calm_shake") else 1.0
	var open: bool = eye._nest <= 0.0 and eye._still <= 0.0 and eye._sunk <= 0.0
	var able := player.motor
	_turned = maxf(_turned - FORGOTTEN * delta, 0.0)
	_giving = maxf(_giving - delta / (GIVEN * slow), 0.0)
	if _kept and not _hand and open and _place.is_finite():
		if _in <= 0.0:
			_choose(eye, player)
		_in = minf(_in + delta / (COME * slow), 1.0)
		var aim := _aim_at(player)
		if aim.distance_to(_focus) > SAME * player.plan.hip_height:
			_focus = _focus.lerp(aim, _ease(FOLLOW, delta))
	elif not _takes:
		var leaves := player.wish.length() > 0.2 or able.speed > able.walk_speed * 0.5
		_in = maxf(_in - delta / ((AWAY if leaves else BACK) * slow), 0.0)
	_kept = false
	_since = 0.0 if _spotted else _since + delta
	_spotted = false
	if _out <= 0.0 and _since <= 0.0:
		_side = 0.0
	var shows := _since < GONE and _in <= 0.0 and not _takes and open
	var step := delta / (SHOWS * slow) if shows else -delta / (LEAVES * slow)
	_out = clampf(_out + step, 0.0, 1.0)


# --- Le repas ---


func _aim_at(player: Creature) -> Vector3:
	var hip: float = player.plan.hip_height
	var ahead := player.motor.forward()
	return _place + Vector3.UP * ABOVE * hip - Vector3(ahead.x, 0.0, ahead.y) * TOWARD * hip


## Le recul et le côté d'un repas, choisis une fois : la vue ne change pas de place d'une bouchée à
## l'autre.
func _choose(eye: RefCounted, player: Creature) -> void:
	var plan := player.plan
	var hip: float = plan.hip_height
	var fov: float = eye._fov
	var usual: float = eye.yaw
	var reach: float = eye.reach
	var subject := SUBJECT.x * hip + SUBJECT.y * clampf(_tall, 0.15 * hip, hip)
	_far = subject / (2.0 * SHARE * tan(deg_to_rad(fov) * 0.5))
	_far = maxf(_far, HEADS * plan.bones[plan.head].length())
	_far = clampf(_far, NEAREST, maxf(reach, NEAREST))
	_focus = _aim_at(player)
	_spin = 0.0
	_pull = 0.0
	_lift = 0.0
	var from := _focus + Vector3.UP * SIGHT
	var least := INF
	for turn: float in TURNS:
		for way: float in [turn, -turn]:
			var course := wrapf(player.motor.heading + deg_to_rad(way), -PI, PI)
			var seat := _seat(course)
			var open: float = eye._open_part(from, seat)
			var over: float = eye._rise_over(from, seat)
			var cost := FRONT * deg_to_rad(turn - TURNS[0])
			cost += SWING * absf(angle_difference(usual, course))
			cost += WALLED * (1.0 - open) + STEEP * over / _far
			cost += HIDDEN * _hides(seat)
			if cost < least:
				least = cost
				_course = course


## La place de l'œil pour ce cap, vu de la plaie.
func _seat(course: float) -> Vector3:
	var out := Vector3(sin(course) * cos(SLOPE), sin(SLOPE), cos(course) * cos(SLOPE))
	return _focus + out * _far


## Part de la vue, de cette place à la plaie, que la morte elle-même bouche.
func _hides(seat: Vector3) -> float:
	var hidden := 0.0
	for part: float in [0.25, 0.4, 0.55, 0.7, 0.85, 1.0]:
		var spot := _focus.lerp(seat, part)
		if spot.y < _dead.top and _gap(spot, _dead) < 0.0:
			hidden += 1.0 / 6.0
	return hidden


## De la vue ordinaire à celle du repas, en tournant autour du corps, jamais au travers.
func _at_table(
	eye: RefCounted, player: Creature, usual: Transform3D, delta: float
) -> Transform3D:
	var part := smoothstep(0.0, 1.0, _in)
	var at := player.motor.position
	var body := Vector3(at.x, _focus.y, at.y)
	var seat := _seat(_course)
	var from := usual.origin - body
	var to := seat - body
	var spin := angle_difference(atan2(from.x, from.z), atan2(to.x, to.z))
	if absf(spin) > ROUND and _spin != 0.0 and signf(spin) != signf(_spin):
		spin += TAU * signf(_spin)
	_spin = spin
	var course := atan2(from.x, from.z) + spin * part
	var wide := lerpf(Vector2(from.x, from.z).length(), Vector2(to.x, to.z).length(), part)
	var spot := body + Vector3(sin(course) * wide, lerpf(from.y, to.y, part), cos(course) * wide)
	# Troncs et talus, comme la vue ordinaire : plus près, puis un peu plus haut.
	var sight := body.lerp(_focus, part) + Vector3.UP * SIGHT
	var open: float = eye._open_part(sight, spot)
	var pull := 1.0 - maxf(open, 0.5)
	_pull = lerpf(_pull, pull, _ease(10.0 if pull > _pull else 1.8, delta))
	spot = spot.lerp(sight, _pull * part)
	var lift: float = eye._rise_over(sight, spot)
	_lift = lerpf(_lift, minf(lift, _far), _ease(10.0 if lift > _lift else 2.0, delta))
	spot.y += _lift * part
	# Le point regardé glisse de ce que l'on voyait à la plaie, tenue dans le bas de l'image.
	var fov: float = eye._fov
	var tilt := Basis(Vector3.RIGHT, atan(LOW * tan(deg_to_rad(fov) * 0.5)))
	var way := Basis.looking_at(_focus - seat) * tilt
	var seen := usual.origin - usual.basis.z * from.length()
	var aim := seen.lerp(seat - way.z * _far, part)
	return Transform3D(Basis.looking_at(aim - spot), spot)


# --- Devant une proie ---


## De côté et plus haut, sans tourner : le cap du joueur, sa visée et la vitesse de sa caméra
## restent les siens. Rien si on le voit de face : la proie n'est pas derrière lui.
func _shoulder(
	eye: RefCounted, player: Creature, view: Transform3D, delta: float
) -> Vector3:
	var hip: float = player.plan.hip_height
	var able := player.motor
	var head: Vector3 = player.rig.mouth_at
	var body := Vector3(able.position.x, head.y, able.position.y)
	var right := view.basis.x
	var ahead := -Vector3(view.basis.z.x, 0.0, view.basis.z.z).normalized()
	var to := _beast - body
	to.y = 0.0
	var behind := smoothstep(0.2, 0.7, ahead.dot(to.normalized())) if to.length() > 0.01 else 0.0
	_share = behind if _side == 0.0 else lerpf(_share, behind, _ease(4.0, delta))
	var size := lerpf(1.0, TALLER, smoothstep(0.8, 1.6, _high / maxf(hip, 0.01)))
	var arm := view.origin.distance_to(body)
	var aside := right * minf(SIDE * hip * size, ARM * arm)
	var up := Vector3.UP * minf(UP * hip * size, ARM * arm)
	if _side == 0.0:
		# Du côté où est la bête : elle s'écarte d'autant plus de lui à l'image.
		_side = 1.0 if right.dot(to) >= 0.0 else -1.0
		_room = 1.0
		if not _is_open(eye, head, view.origin + aside * _side + up):
			if _is_open(eye, head, view.origin - aside * _side + up):
				_side = -_side
			else:
				_room = 0.0
	var free := _is_open(eye, head, view.origin + aside * _side + up)
	_room = move_toward(_room, 1.0 if free else 0.0, delta * (3.0 if free else 6.0))
	var part := smoothstep(0.0, 1.0, _out) * smoothstep(0.0, 1.0, _room) * _share
	return (aside * _side + up) * part


## Ni tronc ni talus entre la tête et cette place.
func _is_open(eye: RefCounted, head: Vector3, spot: Vector3) -> bool:
	var open: float = eye._open_part(head, spot)
	var over: float = eye._rise_over(head + Vector3.UP * SIGHT, spot)
	return open >= 1.0 and over < SIGHT * 2.0


# --- Les corps ---


## Tronc et tête, sur les os.
func _measure(player: Creature) -> void:
	_whose = player
	_long = Vector2.ZERO
	_wide = 0.05
	_top = player.plan.hip_height
	var middle: float = player.plan.center.z
	for i: int in Array(player.plan.trunk) + [player.plan.head]:
		var bone := player.plan.bones[i]
		var thick := maxf(bone.radius_head, bone.radius_tail)
		_long.x = maxf(_long.x, maxf(bone.head.z, bone.tail.z) + thick - middle)
		_long.y = maxf(_long.y, middle - minf(bone.head.z, bone.tail.z) + thick)
		_wide = maxf(_wide, thick)
		_top = maxf(_top, maxf(bone.head.y, bone.tail.y) + thick)


## Le joueur, là où il est.
func _bulk_of(player: Creature) -> Bulk:
	if _whose != player:
		_measure(player)
	var able := player.motor
	var at := Vector3(able.position.x, able.floor_height, able.position.y)
	var ahead := able.forward()
	var way := Vector3(ahead.x, 0.0, ahead.y)
	var bulk := Bulk.new()
	bulk.girth = _wide
	bulk.front = at + way * maxf(_long.x - _wide, 0.0)
	bulk.rear = at - way * maxf(_long.y - _wide, 0.0)
	bulk.top = maxf(able.height, able.floor_height) + _top
	return bulk


## Mètres à plat entre ce point et ce corps ; négatif dedans.
func _gap(spot: Vector3, bulk: Bulk) -> float:
	var near := Geometry2D.get_closest_point_to_segment(
		_plan(spot), _plan(bulk.rear), _plan(bulk.front)
	)
	return _plan(spot).distance_to(near) - bulk.girth


## Dernier rempart : trop près d'un corps et pas au-dessus de lui, l'œil s'en écarte à plat.
func _outside(spot: Vector3, bulk: Bulk, hip: float) -> Vector3:
	var keep := CLEAR.x * hip + CLEAR.y
	var lack := keep - _gap(spot, bulk)
	if lack <= 0.0 or spot.y > bulk.top + keep:
		return spot
	var near := Geometry2D.get_closest_point_to_segment(
		_plan(spot), _plan(bulk.rear), _plan(bulk.front)
	)
	var out := _plan(spot) - near
	if out.length() < 0.001:
		out = (_plan(bulk.front) - _plan(bulk.rear)).orthogonal()
	out = out.normalized() if out.length() > 0.001 else Vector2.RIGHT
	return spot + Vector3(out.x, 0.0, out.y) * lack


func _plan(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)
