extends RefCounted
## Les corps ne se traversent pas : mesure chaque corps sur ses os, demande son pas à la règle
## (`HerdSim.part`, en Rust) et l'applique avant la pose, à cet endroit seulement. Aucune règle ici
## (`docs/systemes/collisions-des-corps.md`).

const Creature := preload("res://locomotion/creature.gd")
const Plan := preload("res://locomotion/body_plan.gd")
const OpenGround := preload("res://world/open_ground.gd")
const Rule := preload("res://shore/obstacle_rule.gd")

const STEP_MM := int(OpenGround.STEP) * 1000
## Numéro du joueur, et nombres par corps dans la réponse.
const HERO := -1
const ANSWER := 8
## Signes d'un corps.
const ALOFT := 1
const FIXED := 2
const HOUSED := 4
## Un corps qui cède moins que cela tourne la poussée du joueur le long de son flanc ; sous cette
## part de poussée le long du flanc, il s'arrête (comme contre un tronc).
const FIRM := 0.6
const HEAD_ON := 0.25
## Un décor retient une bête poussée s'il est à moins de ceci (m), plus ce qu'elle peut faire en une
## image : la plus forte poussée de la règle, 6 m/s.
const BESIDE := 0.02
const HARDEST := 6.0
## Un autre corps à moins de tant (m), en plus des deux longueurs : on cherche le décor autour.
const CLOSE := 1.0
## Demi-largeur d'un corps sans pattes (m), au moins ; ses pattes pour l'eau et la pente.
const THIN := 0.05
## Une bête poussée d'autant de hauteurs de hanche change de touffe.
const SHOVED := 0.3
## Aucun couple de corps ne se touche de si loin (m).
const FAR := 30.0
## Un écart plus petit n'est que l'arrondi des nombres (m).
const LEAST := 0.0005
## Décor tout près, sans qu'elle le touche : la règle le lit à la longueur de sa direction.
const NEARBY := 0.5
## Ce que `Creature._feed_walk` ôte à la vitesse qu'on lui donne, avant de s'en servir (m/s²), et la
## vitesse sous laquelle il l'annule : trop lente pour que les pieds suivent (m/s).
const DRAG := 2.5
const CRAWL := 0.151


## Un corps tel que ses os le donnent (m, kg).
class Frame:
	var front := 0.0
	var back := 0.0
	var girth := 0.0
	var tall := 0.0
	var mass := 1.0
	var leg := 1.0
	## Ce qu'une tête sans cou dépasse du poitrail : elle ne se penche pas, elle avance.
	var snout := 0.0

	func reach() -> float:
		return maxf(front, back)


## Une bête parmi les autres : ce qu'on en sait d'une image à l'autre.
class Guest:
	var body: Creature
	var frame: Frame
	## Poussée à l'image d'avant ; et de combien elle a bougé ainsi depuis qu'elle broute là (m).
	var pushed := false
	var shoved := 0.0
	## Sa glissade à cette image, lue une fois par `_tell` : rien ne la change avant qu'elle n'avance.
	var slide := Vector2.ZERO
	## Au dernier pas, pour les preuves : enfoncement (m, -1 : personne près d'elle), corps traversés,
	## et le plus profond enfoncement avec ceux-là.
	var depth := -1.0
	var crossing := 0
	var crossed := -1.0

	## Assez poussée pour quitter sa touffe.
	func is_off() -> bool:
		return shoved > SHOVED * body.plan.hip_height


## Le dernier pas, pour les preuves : ce qui arrête le joueur (nul : rien).
var against := Vector2.ZERO
## Le joueur, comme `Guest` ; puis le pire de l'image, joueur et bêtes, traversées à part.
var depth := -1.0
var crossing := 0
var crossed := -1.0
var deepest := -1.0
var most_crossing := 0
var most_crossed := -1.0

var _land: Node3D
var _hero: Creature
var _hero_frame: Frame
## La part de sa poussée que les pieds du joueur suivront à cette image (m/s) ; nulle : aucune.
var _hero_flow := Vector2.ZERO
var _hero_pushed := false
var _hero_slide := Vector2.ZERO
var _places := PackedInt32Array()
var _shapes := PackedFloat32Array()


func _init(land: Node3D) -> void:
	_land = land


## Le corps, mesuré sur ses os : le tronc et ce qui y est soudé (carapace, flancs), et la tête si
## elle descend plus bas que le dos.
static func measure(body: Creature) -> Frame:
	var plan := body.plan
	var frame := Frame.new()
	var middle: float = plan.center.z
	var front := middle
	var rear := middle
	var top := 0.0
	for i in plan.trunk:
		var bone := plan.bones[i]
		front = maxf(front, maxf(bone.head.z + bone.radius_head, bone.tail.z + bone.radius_tail))
		rear = minf(rear, minf(bone.head.z - bone.radius_head, bone.tail.z - bone.radius_tail))
		top = maxf(top, maxf(bone.head.y + bone.radius_head, bone.tail.y + bone.radius_tail))
		frame.girth = maxf(frame.girth, maxf(bone.radius_head, bone.radius_tail))
	for i in welded(plan):
		var bone := plan.bones[i]
		front = maxf(front, bone.tail.z + bone.radius_tail)
		rear = minf(rear, bone.tail.z - bone.radius_tail)
		frame.girth = maxf(frame.girth, absf(bone.tail.x) + bone.radius_tail)
	var chest := front
	front = maxf(front, head_front(plan, top))
	if plan.neck.is_empty():
		frame.snout = front - chest
	var hip: float = plan.hip_height
	# Une recette peut n'avoir aucune patte : alors la hanche est à zéro.
	if hip > THIN:
		frame.girth = maxf(frame.girth, hip * 0.15)
	frame.girth = maxf(frame.girth, THIN)
	frame.front = front - middle
	frame.back = middle - rear
	frame.tall = maxf(top, hip)
	var able := body.body.capabilities()
	frame.mass = able["mass"]
	frame.leg = maxf(able["leg_length"], THIN)
	return frame


## L'avant de la tête : son museau, pas le bout de son os. Rien si elle est toute au-dessus de `top`.
static func head_front(plan: Plan, top: float) -> float:
	var skull := plan.bones[plan.head]
	var nose := plan.muzzle
	if minf(skull.head.y - skull.radius_head, nose.y - skull.radius_tail) >= top:
		return -INF
	return maxf(skull.head.z + skull.radius_head, nose.z + skull.radius_tail)


## Les os que le tronc porte sans jamais les bouger : lobes de carapace, flancs, épaules, épines. Ni
## pattes, ni ailes, ni ce que portent la tête et la queue.
static func welded(plan: RefCounted) -> PackedInt32Array:
	var found := PackedInt32Array()
	for i: int in plan.carried:
		var on: int = plan.bones[i].parent
		if plan.bones[i].fused and (on in plan.trunk or on in found):
			found.append(i)
	return found


## La place est libre pour ce corps : il n'y naîtrait pas sur le joueur. `frame` : ses mesures, si
## on les a déjà.
func is_free(hero: Creature, body: Creature, at: Vector2, frame: Frame = null) -> bool:
	var gap := hero.motor.position.distance_to(at)
	if gap > FAR:
		return true
	if frame == null:
		frame = measure(body)
	return gap > _frame_of(hero).reach() + frame.reach()


func _frame_of(hero: Creature) -> Frame:
	if hero != _hero:
		_hero = hero
		_hero_frame = measure(hero)
	return _hero_frame


## Une image, avant que les corps n'avancent. `guests` : numéro -> `Guest`. `signs` : ceux du
## joueur ; `wall` : dehors du décor qu'il touche.
func part(
	sim: RefCounted,
	hero: Creature,
	guests: Dictionary,
	signs: int,
	wall: Vector2,
	still: bool,
	delta: float
) -> void:
	against = Vector2.ZERO
	depth = -1.0
	crossing = 0
	crossed = -1.0
	deepest = -1.0
	most_crossing = 0
	most_crossed = -1.0
	let_go(hero)
	if delta <= 0.0:
		return
	_places.clear()
	_shapes.clear()
	for id: int in guests:
		var guest: Guest = guests[id]
		if guest.pushed and not still:
			# Ce que ses pieds ont vraiment suivi à l'image d'avant.
			guest.shoved += guest.body._feed_flow.length() * delta
		var beside := Vector2.ZERO
		if _is_close(guest, guests, hero):
			beside = _wall_by(guest, delta)
		guest.slide = _tell(id, guest.body, guest.frame, FIXED if still else 0, beside, delta)
	_hero_slide = _tell(HERO, hero, _frame_of(hero), signs, wall, delta)
	# Seul aussi, le joueur se dit : c'est sur ce corps que la règle lit sa morsure et sa prise.
	var told: PackedFloat32Array = sim.call("part", delta, _places, _shapes)
	if told.is_empty() or guests.is_empty():
		return
	var k := 0
	for id: int in guests:
		var guest: Guest = guests[id]
		# La règle ne connaît pas encore toutes les bêtes : sans réponse, rien à lire.
		var known := told[k] > 0.0
		guest.depth = told[k + 5] if known else -1.0
		guest.crossing = int(told[k + 6]) if known else 0
		guest.crossed = told[k + 7] if known else -1.0
		_note(guest.depth, guest.crossing, guest.crossed)
		if known and not still:
			_push(guest, _pair(told, k + 1), delta)
		k += ANSWER
	if told[k] <= 0.0:
		return
	depth = told[k + 5]
	crossing = int(told[k + 6])
	crossed = told[k + 7]
	_note(depth, crossing, crossed)
	if not signs & FIXED:
		against = _pair(told, k + 3)
		_stop(hero, _pair(told, k + 1), delta)


## Le joueur n'est plus poussé par personne.
func let_go(hero: Creature) -> void:
	_hero_flow = Vector2.ZERO
	if _hero_pushed:
		_hero_pushed = false
		hero._feed_flow = Vector2.ZERO


func _note(deep: float, count: int, through: float) -> void:
	deepest = maxf(deepest, deep)
	most_crossing = maxi(most_crossing, count)
	most_crossed = maxf(most_crossed, through)


func _pair(told: PackedFloat32Array, k: int) -> Vector2:
	return Vector2(told[k], told[k + 1])


## La vitesse à laquelle la pente emporte un corps, en plus de sa course.
func _slide_of(body: Creature) -> Vector2:
	return body.body.footing().get("slide", Vector2.ZERO)


## Dit ce corps à la règle ; rend sa glissade.
func _tell(
	id: int, body: Creature, frame: Frame, signs: int, wall: Vector2, delta: float
) -> Vector2:
	var motor := body.motor
	var slide := Vector2.ZERO if signs & FIXED else _slide_of(body)
	var ground: float = _land.ground.height(motor.position.x, motor.position.y)
	var at: Vector2i = _land.ground.anchor * STEP_MM + Vector2i((motor.position * 1000.0).round())
	if motor.flying:
		signs |= ALOFT
	var speed := 0.0 if signs & FIXED else motor.speed
	var will := body.wish * body.wish_speed
	_places.append_array([id, at.x, at.y, signs])
	(
		_shapes
		. append_array(
			[
				motor.heading + motor.turn_rate * delta,
				speed,
				will.x,
				will.y,
				frame.front,
				frame.back,
				frame.girth,
				motor.height,
				frame.tall,
				frame.mass,
				frame.leg,
				wall.x,
				wall.y,
				motor.height - ground,
				slide.x,
				slide.y,
			]
		)
	)
	return slide


## Un autre corps est assez près pour la pousser bientôt.
func _is_close(guest: Guest, guests: Dictionary, hero: Creature) -> bool:
	var at := guest.body.motor.position
	var own := guest.frame.reach() + CLOSE
	if at.distance_to(hero.motor.position) < own + _frame_of(hero).reach():
		return true
	for other: Guest in guests.values():
		if other != guest and at.distance_to(other.body.motor.position) < own + other.frame.reach():
			return true
	return false


## Vers le dehors du tronc ou de la paroi que touche une bête, du poitrail à la croupe ; plus court
## (`NEARBY`) s'il n'est que tout près ; nul s'il n'y en a pas.
func _wall_by(guest: Guest, delta: float) -> Vector2:
	var motor := guest.body.motor
	var frame := guest.frame
	var ahead := motor.forward()
	var touch := frame.girth + BESIDE
	var room := touch + HARDEST * delta
	var found := Vector2.ZERO
	var ends: Array[float] = [
		0.0, maxf(frame.front - frame.girth, 0.0), minf(frame.girth - frame.back, 0.0)
	]
	for solid in _land._remains.obstacles.near(motor.position, frame.reach() + room):
		for far in ends:
			var edge: Vector3 = Rule.edge(solid, motor.position + ahead * far)
			if edge.z < room:
				room = edge.z
				found = Vector2(edge.x, edge.y)
	return found if room < touch else found * NEARBY


## Retient l'élan à ce que le corps avance vraiment ; rend la vitesse qu'il garde.
func _hold(body: Creature, by: Vector2, ahead: Vector2, delta: float) -> float:
	var motor := body.motor
	var goal := clampf(by.dot(ahead) / delta, 0.0, motor.speed)
	if goal < motor.speed - 0.05:
		motor.speed = body.body.call("hold_back", goal)
	return motor.speed


func _ahead(motor: Creature.Motor, delta: float) -> Vector2:
	var heading := motor.heading + motor.turn_rate * delta
	return Vector2(sin(heading), cos(heading))


## La vitesse à donner aux petits pas du repas pour que les pieds suivent ce décalage ; nulle s'il
## est trop lent pour eux.
func _flow_of(body: Creature, off: Vector2, delta: float) -> Vector2:
	var flow := off / delta
	if flow.length() < CRAWL:
		return Vector2.ZERO
	return flow + flow.normalized() * DRAG * sqrt(body.plan.hip_height) * delta


## Ce que ce décalage a retenu d'une glissade : on l'arrête, on ne le fait pas marcher à rebours.
func _held(slide: Vector2, off: Vector2, delta: float) -> Vector2:
	var way := slide.normalized()
	return way * clampf(-off.dot(way), 0.0, slide.length() * delta)


## Le joueur : son départ est décalé pour que l'arrivée soit celle de la règle. Les troncs, après,
## gardent le dernier mot ; puis `step_aside` rend ce décalage à ses pieds.
func _stop(hero: Creature, by: Vector2, delta: float) -> void:
	var motor := hero.motor
	var ahead := _ahead(motor, delta)
	# La glissade se fera d'elle-même, comme la course : elles ne se comptent pas deux fois.
	var slide := _hero_slide
	var run := by - slide * delta
	if run.distance_to(ahead * motor.speed * delta) > LEAST:
		var off := run - ahead * _hold(hero, run, ahead, delta) * delta
		motor.position += off
		hero.body.shift_to(motor.position)
		_hero_flow = _flow_of(hero, off + _held(slide, off, delta), delta)
	if _hero_flow != Vector2.ZERO:
		_hero_pushed = true
		hero._feed_flow = _hero_flow
	if against.length() < FIRM:
		return
	var normal := against.normalized()
	var press := -hero.wish.dot(normal)
	if press <= 0.05:
		return
	var along := hero.wish + normal * press
	if along.length() < HEAD_ON * hero.wish.length():
		hero.wish_speed = 0.0
	else:
		hero.wish_speed *= along.length() / hero.wish.length()
		hero.wish = along


## Après les troncs, juste avant que le joueur n'avance : il fera de ses pas le décalage que `part`
## lui a donné, et arrivera au même endroit.
func step_aside(hero: Creature, delta: float) -> void:
	if _hero_flow == Vector2.ZERO:
		return
	var drag := DRAG * sqrt(hero.plan.hip_height) * delta
	hero.motor.position -= _hero_flow.limit_length(_hero_flow.length() - drag) * delta
	hero.body.shift_to(hero.motor.position)
	_hero_flow = Vector2.ZERO


## Une bête : l'écart passe par les petits pas du repas, que ses pieds suivent.
func _push(guest: Guest, by: Vector2, delta: float) -> void:
	var body := guest.body
	var ahead := _ahead(body.motor, delta)
	# Comme pour le joueur, sa glissade se fera d'elle-même.
	var slide := guest.slide
	by -= slide * delta
	if by.distance_to(ahead * body.motor.speed * delta) <= LEAST:
		if guest.pushed:
			guest.pushed = false
			body._feed_flow = Vector2.ZERO
		return
	var off := by - ahead * _hold(body, by, ahead, delta) * delta
	var held := _held(slide, off, delta)
	if held != Vector2.ZERO:
		body.motor.position -= held
		body.body.shift_to(body.motor.position)
	# Sans rien à faire de ses pieds, elle garde les petits pas de sa bouchée.
	var flow := _flow_of(body, off + held, delta)
	if guest.pushed or flow != Vector2.ZERO:
		body._feed_flow = flow
	guest.pushed = flow != Vector2.ZERO
