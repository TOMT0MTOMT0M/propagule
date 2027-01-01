extends RefCounted
## Ce que la caméra du monde ouvert fait pour que l'on voie sa propre gueule (spec 054, morceau C) :
## au repas, elle glisse vers un trois quarts avant, bas et proche ; devant une proie, ou la morte
## qu'on peut manger, elle montre les deux corps par-dessus le dos du joueur. Posé sur la vue
## ordinaire (`open_camera.gd`), qui n'en sait rien : hors de ces moments, l'image est la même
## qu'avant. Aucune règle (`docs/systemes/mordre-et-manger.md`).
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

## Devant une proie, ou la morte qu'on peut manger : de combien l'œil se met de côté, et sa pente
## vers le sol (radians : de, à). Un corps bas laisse voir la bête par-dessus son dos : l'œil reste
## presque derrière. Un corps haut la cache : plutôt que de plonger sur son dos, l'œil passe de
## trois quarts, tout à fait quand il faudrait plonger de `HIDES`. La main penche la vue en plus.
const SIDE := Vector2(0.2, 0.75)
const OVER := Vector2(0.45, 0.52)
const HIDES := 1.0
const LEAST_OVER := 0.05
const MOST_OVER := 1.3
## Les deux corps entiers tiennent dans cette part de la demi-image (largeur, hauteur). L'œil ne
## recule pas de plus que tant de fois le bras ordinaire.
const ROOM := Vector2(0.6, 0.68)
const FARTHEST := 1.6
## Une bête immense ne compte que pour tant de longueurs du joueur ; une queue, que pour la longueur
## du tronc et de la tête.
const BIGGEST := 2.0
## Le cadre suit les deux corps, par seconde ; secondes pour venir, pour revenir, et pour croire la
## bête partie.
const KEEPS := 4.0
const SHOWS := 0.6
const LEAVES := 0.9
const GONE := 0.9

## Garde autour d'un corps, le joueur comme la morte (hanches du joueur, puis mètres) : l'œil n'y
## entre jamais.
const CLEAR := Vector2(0.25, 0.08)
## Hauteur du point d'où l'on juge si la vue est libre, au-dessus de ce qu'on vise (m).
const SIGHT := 0.15


## Un corps mesuré sur ses os, au repos, depuis son milieu (m) : devant et derrière, tronc et tête ;
## jusqu'au bout de tout ce qu'il porte ; demi-largeur, et dessus.
class Shape:
	var front := 0.0
	var back := 0.0
	var nose := 0.0
	var tail := 0.0
	var girth := 0.05
	var top := 0.0


## Un corps à sa place : les deux bouts à ne pas traverser, ceux à montrer, sa demi-largeur, son sol
## (la hauteur des quatre bouts) et son dessus.
class Bulk:
	var rear := Vector3.ZERO
	var front := Vector3.ZERO
	var tail := Vector3.ZERO
	var nose := Vector3.ZERO
	var girth := 0.1
	var top := 0.0


## La plongée tient l'image (`open_camera.gd`) : ni le repas ni la proie ne la prennent, et ce qui était en cours
## s'efface dessous.
var yields := false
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

## La proie : vue à cette image, secondes depuis, et où en est la vue qui la montre (0 à 1). La
## main a pris la vue d'un repas : elle la garde devant cette morte-là.
var _spotted := false
var _since := INF
var _out := 0.0
var _own := false
var _beast: Bulk
## Son cadre : le côté de l'œil (1, à droite ; -1) et son écart, le milieu des deux corps compté du
## joueur, le recul, la pente ; et ce que troncs et talus en changent.
var _side := 0.0
var _aside := 0.2
var _middle := Vector3.ZERO
var _arm := 1.0
var _over := 0.5
var _hug := 0.0
var _climb := 0.0

## Le joueur et la bête, mesurés une fois chacun.
var _whose: Creature
var _mine: Shape
var _other: Creature
var _its: Shape


# --- Ce que le jeu dit ---


## La tête descend à cette place d'une morte. Une fois par descente.
func eat_at(place: Vector3, dead: Creature) -> void:
	_place = place
	var laid := _lying(dead)
	_tall = laid.top
	_dead = _bulk(dead, laid, dead.motor.floor_height)


## À chaque image d'un repas, les pauses entre deux bouchées comprises.
func keep_meal() -> void:
	_kept = true


## Touche relâchée, ou le joueur part : le prochain repas reprendra la vue.
func end_meal() -> void:
	_place = Vector3.INF
	_hand = false
	_turned = 0.0


## À chaque image où cette bête est devant la gueule : à mordre, qui tombe, ou à manger.
func watch_beast(beast: Creature) -> void:
	_spotted = true
	var able := beast.motor
	if beast.lying_frame().is_empty():
		_own = false
		if _other != beast or _its == null:
			_other = beast
			_its = shape_of(beast)
		_beast = _bulk(beast, _its, maxf(able.height, able.floor_height))
	else:
		_beast = _bulk(beast, _lying(beast), able.floor_height)


## La main a tourné la vue de tant (radians).
func turned(by: float) -> void:
	if yields or _hand or not _place.is_finite():
		return
	_turned += by
	if _turned > GRASPED:
		_hand = true
		_own = true
		_takes = _in > 0.05


## Corps posé ailleurs, ou changé : rien ne glisse depuis l'ancienne place.
func reset() -> void:
	_in = 0.0
	_out = 0.0
	_giving = 0.0
	_takes = false
	_since = INF
	_own = false
	_side = 0.0
	_place = Vector3.INF
	_whose = null
	_other = null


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
	if _out > 0.0 and not _takes:
		view = _shoulder(eye, player, view, delta)
	if _takes:
		_takes = false
		_in = 0.0
		_out = 0.0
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
		elif _beast != null and _out > 0.0:
			view.origin = _outside(view.origin, _beast, hip)
	view.origin = eye._above_ground(view.origin, 0.0)
	camera.global_transform = view
	_shown = view


func _flat(eye: RefCounted) -> Basis:
	var yaw: float = eye.yaw
	return Basis(Vector3.UP, yaw)


func _ease(rate: float, delta: float) -> float:
	return 1.0 - exp(-rate * delta)


## Où en sont les deux cadrages. Au gîte, endormi, sous l'eau ou aux yeux, aucun des deux.
func _count(eye: RefCounted, player: Creature, delta: float) -> void:
	var slow: float = CALMER if Settings.value("calm_shake") else 1.0
	var open: bool = eye._nest <= 0.0 and eye._still <= 0.0 and eye._sunk <= 0.0 and not yields
	var able := player.motor
	_turned = maxf(_turned - FORGOTTEN * delta, 0.0)
	_giving = maxf(_giving - delta / (GIVEN * slow), 0.0)
	if _kept and not _hand and open and _place.is_finite():
		if _in <= 0.0:
			_own = false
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
	if _since >= GONE:
		_own = false
	if _out <= 0.0:
		_side = 0.0
	# Pendant le repas elle reste prête dessous : il la prend là, et la rend là.
	var shows := _since < GONE and not _own and not _takes and open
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


## Les deux corps entiers, de trois quarts arrière, le regard entre eux. Le cap des commandes reste
## `eye.yaw` : seule l'image penche et se décale.
func _shoulder(
	eye: RefCounted, player: Creature, view: Transform3D, delta: float
) -> Transform3D:
	var body: Vector3 = eye._stance(player)
	var yaw: float = eye.yaw
	var fresh := _side == 0.0
	if fresh:
		_hug = 0.0
		_climb = 0.0
	# Perdue de vue, le cadre garde sa forme et suit le joueur seul.
	if fresh or _since <= 0.0:
		_frame_both(eye, player, body, fresh, delta)
	var nod: float = eye.PITCH_REST - eye.pitch
	var rise := clampf(_over + nod, LEAST_OVER, MOST_OVER)
	var course := yaw + _side * _aside
	var out := Vector3(sin(course) * cos(rise), sin(rise), cos(course) * cos(rise))
	var anchor: Vector3 = eye._anchor
	var focus := anchor + _middle
	var spot := focus + out * _arm
	# Troncs et talus, comme la vue ordinaire : plus près, puis un peu plus haut.
	var sight := focus + Vector3.UP * SIGHT
	var open: float = eye._open_part(sight, spot)
	var pull := 1.0 - maxf(open, 0.5)
	_hug = lerpf(_hug, pull, _ease(10.0 if pull > _hug else 1.8, delta))
	spot = spot.lerp(sight, _hug)
	var lift: float = eye._rise_over(sight, spot)
	_climb = lerpf(_climb, minf(lift, _arm), _ease(10.0 if lift > _climb else 2.0, delta))
	spot.y += _climb
	# Le regard vers un chasseur passe devant.
	var peek: float = eye._peek_in
	var part := smoothstep(0.0, 1.0, _out) * (1.0 - smoothstep(0.0, 1.0, peek))
	if part <= 0.0:
		return view
	var way := (-view.basis.z).slerp((focus - spot).normalized(), part)
	return Transform3D(Basis.looking_at(way), view.origin.lerp(spot, part))


## Le milieu, la pente, le côté et le recul qui montrent les deux corps, des pattes au dos.
func _frame_both(
	eye: RefCounted, player: Creature, body: Vector3, fresh: bool, delta: float
) -> void:
	var hip: float = player.plan.hip_height
	var yaw: float = eye.yaw
	var mine := _bulk_of(player)
	var far := Vector3(sin(yaw), 0.0, cos(yaw)) * -1.0
	var between := (_beast.front + _beast.rear) * 0.5 - mine.front
	if fresh:
		# Du côté où est la bête : elle s'écarte d'autant plus de lui à l'image.
		_side = 1.0 if Vector3(cos(yaw), 0.0, -sin(yaw)).dot(between) >= 0.0 else -1.0
	# De derrière, la ligne qui passe sur sa tête et tombe au milieu de la bête : ce qu'elle a de
	# trop raide, l'œil le prend de côté.
	var drop := mine.top - (_beast.front.y + _beast.top) * 0.5
	var steep := atan2(drop, maxf(between.dot(far), 0.3 * hip))
	var over := clampf(steep, OVER.x, OVER.y)
	var aside := lerpf(SIDE.x, SIDE.y, smoothstep(OVER.x, HIDES, steep))
	var long := mine.nose.distance_to(mine.tail) * BIGGEST
	var points := PackedVector3Array()
	for bulk: Bulk in [mine, _beast]:
		var tall := minf(bulk.top - bulk.front.y, long)
		for end: Vector3 in [bulk.nose, bulk.tail]:
			var near := mine.front + (end - mine.front).limit_length(long)
			points.append(near)
			points.append(near + Vector3.UP * tall)
	var box := AABB(points[0], Vector3.ZERO)
	for point in points:
		box = box.expand(point)
	var middle := box.get_center()
	var course := yaw + _side * aside
	var out := Vector3(sin(course) * cos(over), sin(over), cos(course) * cos(over))
	var look := Basis.looking_at(-out).inverse()
	var fov: float = eye._fov
	var screen: Vector2 = eye._land.walker.camera.get_viewport().get_visible_rect().size
	var half := tan(deg_to_rad(fov) * 0.5)
	var wide := half * maxf(screen.x / maxf(screen.y, 1.0), 1.0) * ROOM.x
	var high := half * ROOM.y
	var arm := NEAREST
	for point in points:
		var at := look * (point - middle)
		arm = maxf(arm, at.z + absf(at.y) / high)
		arm = maxf(arm, at.z + (absf(at.x) + mine.girth) / wide)
	var reach: float = eye.reach
	arm = minf(arm, maxf(reach * FARTHEST, NEAREST))
	var follow := 1.0 if fresh else _ease(KEEPS, delta)
	_middle = _middle.lerp(middle - body, follow)
	_over = lerpf(_over, over, follow)
	_aside = lerpf(_aside, aside, follow)
	_arm = lerpf(_arm, arm, follow)


# --- Les corps ---


## Tronc et tête, sur les os, et jusqu'où va le reste.
static func shape_of(body: Creature) -> Shape:
	var plan := body.plan
	var shape := Shape.new()
	var middle: float = plan.center.z
	shape.top = plan.hip_height
	for i: int in Array(plan.trunk) + [plan.head]:
		var bone := plan.bones[i]
		var thick := maxf(bone.radius_head, bone.radius_tail)
		shape.front = maxf(shape.front, maxf(bone.head.z, bone.tail.z) + thick - middle)
		shape.back = maxf(shape.back, middle - minf(bone.head.z, bone.tail.z) + thick)
		shape.girth = maxf(shape.girth, thick)
		shape.top = maxf(shape.top, maxf(bone.head.y, bone.tail.y) + thick)
	shape.nose = shape.front
	shape.tail = shape.back
	for bone in plan.bones:
		shape.nose = maxf(shape.nose, maxf(bone.head.z, bone.tail.z) - middle)
		shape.tail = maxf(shape.tail, middle - minf(bone.head.z, bone.tail.z))
	var whole := shape.front + shape.back
	shape.nose = minf(shape.nose, shape.front + whole)
	shape.tail = minf(shape.tail, shape.back + whole)
	return shape


## Une morte, comme elle est couchée ou tombe.
func _lying(dead: Creature) -> Shape:
	var laid := dead.lying_frame()
	var shape := Shape.new()
	shape.front = laid.get("front", 0.0)
	shape.back = laid.get("back", 0.0)
	shape.girth = laid.get("girth", 0.1)
	shape.top = laid.get("tall", 0.0)
	shape.nose = shape.front
	shape.tail = shape.back
	return shape


## Ce corps, là où il est ; `high` : d'où compter son dessus.
func _bulk(body: Creature, shape: Shape, high: float) -> Bulk:
	var able := body.motor
	var at := Vector3(able.position.x, able.floor_height, able.position.y)
	var ahead := able.forward()
	var way := Vector3(ahead.x, 0.0, ahead.y)
	var bulk := Bulk.new()
	bulk.girth = shape.girth
	bulk.front = at + way * maxf(shape.front - shape.girth, 0.0)
	bulk.rear = at - way * maxf(shape.back - shape.girth, 0.0)
	bulk.nose = at + way * shape.nose
	bulk.tail = at - way * shape.tail
	bulk.top = high + shape.top
	return bulk


func _bulk_of(player: Creature) -> Bulk:
	if _whose != player or _mine == null:
		_whose = player
		_mine = shape_of(player)
	return _bulk(player, _mine, maxf(player.motor.height, player.motor.floor_height))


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
