extends "res://world/open_bodies.gd"
## Les corps qui ne se traversent pas (`open_bodies.gd`), et les morts parmi eux : couché, un mort
## arrête les autres et rien ne le déplace (spec 054, D1). Tué en pleine course, il glisse jusqu'à
## la place de sa carcasse : d'ici là, la règle le reçoit là où on le voit.

## Écart de cap (rad) au-delà duquel une bête n'est plus devant la gueule : celui de la morsure.
const ASIDE := deg_to_rad(50.0)


## Un corps couché, mesuré depuis la place de sa carcasse.
class Lying:
	extends Frame


## Ce qu'un corps tient au sol une fois couché : `laid`, de `Creature.lying_frame`, connu dès le
## coup, et ce qu'il pesait debout.
static func lay(laid: Dictionary, stood: Frame) -> Lying:
	var frame := Lying.new()
	for key: String in laid:
		frame.set(key, laid[key])
	frame.mass = stood.mass
	frame.leg = stood.leg
	return frame


## Le numéro du corps devant la gueule du joueur, le plus proche à `within` mètres au plus de son
## museau ; -1 : aucun. `guests` : numéro -> `Guest`, debout.
func ahead_of(hero: Creature, guests: Dictionary, within: float) -> int:
	var found := -1
	var least := within
	var ahead := hero.motor.forward()
	var muzzle: Vector2 = hero.motor.position + ahead * _frame_of(hero).front
	for id: int in guests:
		var guest: Guest = guests[id]
		var frame := guest.frame
		var at := guest.body.motor.position
		var way := guest.body.motor.forward()
		var near := Geometry2D.get_closest_point_to_segment(
			muzzle,
			at + way * maxf(frame.front - frame.girth, 0.0),
			at - way * maxf(frame.back - frame.girth, 0.0)
		)
		var gap := muzzle.distance_to(near) - frame.girth
		if gap <= least and (gap <= 0.0 or absf(ahead.angle_to(near - muzzle)) <= ASIDE):
			least = gap
			found = id
	return found


func _tell(
	id: int, body: Creature, frame: Frame, signs: int, wall: Vector2, delta: float
) -> Vector2:
	if not frame is Lying:
		return super(id, body, frame, signs, wall, delta)
	# Rien de ce que son mouvement dit encore (virage, hauteur, course) n'est vrai d'un mort.
	var at := body.motor.position
	var front := frame.front
	var back := frame.back
	if not body.is_settled():
		var shown := _shown(body)
		var slid := (shown.end.y - front + shown.position.y + back) * 0.5
		var way := body.motor.forward()
		at += way * slid + way.orthogonal() * shown.get_center().x
		front = shown.end.y - slid
		back = slid - shown.position.y
	var ground: float = _land.ground.height(at.x, at.y)
	var there: Vector2i = _land.ground.anchor * STEP_MM + Vector2i((at * 1000.0).round())
	_places.append_array([id, there.x, there.y, FIXED])
	_shapes.append_array([body.motor.heading, 0.0, 0.0, 0.0])
	_shapes.append_array([front, back, frame.girth, ground])
	_shapes.append_array([frame.tall, frame.mass, frame.leg, 0.0, 0.0, 0.0, 0.0, 0.0])
	return Vector2.ZERO


## Ce que le corps montré occupe, vu de dessus, depuis la place de sa carcasse (m) : en y le long de
## son cap, tronc et tête, mesurés comme `Carcass::frame`, donc égaux à la forme couchée une fois au
## sol ; en x de côté, le tronc seul.
func _shown(body: Creature) -> Rect2:
	var plan := body.plan
	var skeleton := body._skeleton
	var whole := body.global_transform * skeleton.transform
	var way := body.motor.forward()
	var low := Vector2(INF, INF)
	var high := -low
	for i: int in Array(plan.trunk) + [plan.head]:
		var bone := plan.bones[i]
		var pose := whole * skeleton.get_bone_global_pose(i)
		var tip: Vector3 = plan.muzzle if i == plan.head else bone.tail
		# Une pose porte l'orientation de repos de l'os : sans l'ôter, il pointe ailleurs.
		var tail := pose * (bone.rest.basis.inverse() * (tip - bone.head))
		for ball: Array in [[pose.origin, bone.radius_head], [tail, bone.radius_tail]]:
			var by := Vector2(ball[0].x, ball[0].z) - body.motor.position
			var along := by.dot(way)
			low.y = minf(low.y, along - ball[1])
			high.y = maxf(high.y, along + ball[1])
			# La tête, tournée, ne dit pas de quel côté est le corps.
			if i in plan.trunk:
				var aside := by.dot(way.orthogonal())
				low.x = minf(low.x, aside - ball[1])
				high.x = maxf(high.x, aside + ball[1])
	return Rect2(low, high - low)


## Rien ne le pousse : on ne cherche pas le décor autour de lui.
func _is_close(guest: Guest, guests: Dictionary, hero: Creature) -> bool:
	return not guest.frame is Lying and super(guest, guests, hero)


func _push(guest: Guest, by: Vector2, delta: float) -> void:
	if not guest.frame is Lying:
		super(guest, by, delta)
