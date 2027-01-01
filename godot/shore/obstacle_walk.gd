extends Node3D
## Le déplacement des corps de la rive parmi les solides du décor : `obstacle_rule.gd` dit le cas,
## ici on glisse le long de ce qui arrête, on ralentit pour monter, et on pose sous les pas des
## surfaces que les rayons de la créature touchent. Le corps n'est jamais corrigé après coup : son
## pas est prévu, puis son départ décalé pour que l'arrivée soit libre.

const Rule := preload("res://shore/obstacle_rule.gd")
const Obstacles := preload("res://landscape/obstacles.gd")
const Creature := preload("res://locomotion/creature.gd")

const GRAVITY := 9.81
## Pas de temps d'un freinage : le mouvement d'un corps en accepte au plus autant d'un coup.
const BRAKE_STEP := 0.1
const BRAKES := 5
const TURNS := 5
## Vitesse à laquelle un corps pris dans un solide en ressort (m/s), et temps avant de l'en sortir
## d'un coup.
const WAY_OUT := 2.5
const TRAPPED := 0.8
## Écart toléré, garde laissée (m).
const TOUCH := 0.001
const SKIN := 0.012
## La liste des solides proches se refait après tant de mètres.
const DRIFT := 0.7
## Un cas acquis tient jusqu'à ce que sa limite soit dépassée d'autant : pas d'hésitation au bord.
const HOLD := 1.25
## Sous cette part de vitesse le long d'une paroi, on s'y arrête.
const HEAD_ON := 0.25
## Longer une paroi n'est utile que si l'on peut y faire tant de mètres : sinon c'est un coin.
const CORNER := 0.04
const TREADS := 40
const TREADS_A_FRAME := 1
## Points d'une surface à fouler ; au plus ce que le moteur physique admet d'une coque.
const HULL := 48


## Un corps vu par la règle.
class Walk:
	var motor: RefCounted
	var hip := 1.0
	var length := 1.0
	var girth := 0.3
	## Du centre au poitrail, au museau, à la croupe (m), et hauteur du museau au repos.
	var chest := 0.0
	var snout := 0.0
	var rump := 0.0
	var brow := 1.0
	var reach := Rule.CLIMB
	var leap := 0.0
	## Solides proches, et où et quand on les a cherchés.
	var solids: Array[Obstacles.Solid] = []
	var looked := Vector2.INF
	var revision := -1
	var aloft := false
	var room := 0.0
	## Solides déjà franchis ou montés, tant qu'on les touche : identifiant -> cas.
	var held := {}
	var hand := 0.0
	var hand_left := 0.0
	var trapped := 0.0
	## Le dernier pas : où il menait, où il a mené, ce qui l'a arrêté.
	var aim := Vector2.ZERO
	var clear := Vector2.ZERO
	## D'où il part vraiment, décalé pour que l'arrivée soit libre.
	var start := Vector2.ZERO
	var by: Obstacles.Solid
	var normal := Vector2.ZERO
	var climbing := false
	var speed := 0.0

	## Où le corps finit, écarté d'un rien de son but s'il touche : `aim` seulement sans contact.
	func touched() -> Vector2:
		if by == null:
			return aim
		return clear if clear != aim else clear + normal * 0.001


## Un solide qui arrête, prêt à être mesuré.
class Stop:
	var solid: Obstacles.Solid
	var front := 0.0
	var back := 0.0


var land: Node3D
## Temps passé (µs) : en tout, et l'image la plus chère. Pour les mesures.
var spent := 0
var worst_frame := 0

var _walks := {}
var _treads := {}
var _wanted := {}
var _solids: Obstacles
var _mark := 0
var _normal := Vector2.ZERO
var _by: Obstacles.Solid


func _init(landscape: Node3D) -> void:
	land = landscape
	_solids = land._remains.obstacles


func forget(body: Creature) -> void:
	_walks.erase(body)
	_wanted.erase(body)


## Ce que le corps vient de rencontrer (`aim`, `clear`, `by`, `climbing`, `speed`).
func walk_of(body: Creature) -> Walk:
	var walk: Walk = _walks.get(body)
	if walk == null:
		walk = _measure(body)
		_walks[body] = walk
	return walk


func _measure(body: Creature) -> Walk:
	var walk := Walk.new()
	var plan := body.plan
	var able := body.body.capabilities()
	walk.hip = plan.hip_height
	if float(able.get("climb", 0.0)) > 0.0:
		walk.reach = Rule.CLAWS
	walk.leap = pow(float(able["jump_speed"]), 2.0) / (2.0 * GRAVITY)
	var middle: float = plan.center.z
	var chest := -INF
	var rump := INF
	for i in plan.trunk:
		var bone := plan.bones[i]
		chest = maxf(chest, maxf(bone.head.z, bone.tail.z) - middle)
		rump = minf(rump, minf(bone.head.z, bone.tail.z) - middle)
		walk.girth = (
			maxf(bone.radius_head, bone.radius_tail)
			if i == 0
			else maxf(walk.girth, maxf(bone.radius_head, bone.radius_tail))
		)
	for girdle in plan.girdles:
		chest = maxf(chest, girdle.point.z - middle)
		rump = minf(rump, girdle.point.z - middle)
	var wide := 0.0
	for leg in plan.legs:
		wide = maxf(wide, absf(leg.contact.x))
	walk.girth = clampf(maxf(walk.girth, wide * 0.8), walk.hip * 0.15, walk.hip * 0.9)
	var skull := plan.bones[plan.head]
	var nose := maxf(skull.head.z, skull.tail.z) + skull.radius_tail - middle
	walk.length = maxf(nose - rump, walk.hip)
	walk.brow = minf(skull.head.y, skull.tail.y) - skull.radius_tail
	walk.chest = maxf(chest + walk.girth * 0.5 - walk.girth, 0.0)
	walk.snout = maxf(nose - walk.girth, walk.chest)
	walk.rump = minf(rump - walk.girth * 0.5 + walk.girth, 0.0)
	return walk


# --- Un pas ---


## À appeler juste avant `body.advance`. `seeks` : le corps contourne de lui-même ce qui l'arrête ;
## sinon il s'arrête contre ce qu'il prend de front.
func guide(body: Creature, delta: float, seeks := false) -> Walk:
	var began := Time.get_ticks_usec()
	var walk := walk_of(body)
	var motor := body.motor
	var at := motor.position
	if walk.motor != motor:
		# Posé ailleurs : rien de ce qu'on savait ne tient.
		walk.motor = motor
		walk.looked = Vector2.INF
		walk.held.clear()
		motor.height = maxf(motor.height, land.ground.height(at.x, at.y))
	var heading := motor.heading + motor.turn_rate * delta
	var ahead := Vector2(sin(heading), cos(heading))
	walk.speed = motor.speed
	_look_around(walk, body, at)
	walk.climbing = false
	walk.by = null
	walk.start = at
	var step := ahead * motor.speed * delta
	var stops := _sort(walk, motor, at, ahead, step.length())
	var aim := at + step
	var limit: float = land.ground.NEAR_SIZE * 0.5 - 30.0
	var bounds := Vector2.ONE * limit
	if walk.climbing:
		body.wish_speed = minf(body.wish_speed, body.wish_speed * 0.5)
		if motor.speed > body.wish_speed * 1.2:
			step = ahead * _brake(body, maxf(body.wish_speed, 0.3)) * delta
			aim = at + step
	var clear := aim
	if not stops.is_empty():
		clear = _slide(walk, stops, at, aim, ahead, delta)
	clear = clear.clamp(-bounds, bounds)
	walk.aim = aim
	walk.clear = clear
	if walk.by != null and not motor.flying:
		step = _turn_aside(walk, body, stops, ahead, delta, seeks)
	elif clear != aim and walk.by != null:
		body.body.bump(0.9, motor.height)
	if clear != aim or walk.by != null:
		walk.start = clear - step
		body.body.shift_to(walk.start)
	walk.hand_left = maxf(walk.hand_left - delta, 0.0)
	spent += Time.get_ticks_usec() - began
	return walk


## Pour un corps que la règle place elle-même (l'Affût) : le même glissement, de `at` vers `aim`.
func slip(body: Creature, at: Vector2, aim: Vector2, delta: float) -> Vector2:
	var walk := walk_of(body)
	var motor := body.motor
	if walk.motor != motor:
		walk.motor = motor
		walk.looked = Vector2.INF
		walk.held.clear()
	_look_around(walk, body, at)
	walk.climbing = false
	var stops := _sort(walk, motor, at, motor.forward(), at.distance_to(aim))
	return aim if stops.is_empty() else _slide(walk, stops, at, aim, motor.forward(), delta)


## Les cas des solides à portée : rend ceux qui arrêtent, note ceux qu'on franchit ou monte.
func _sort(
	walk: Walk, motor: Creature.Motor, at: Vector2, ahead: Vector2, step: float
) -> Array[Stop]:
	var stops: Array[Stop] = []
	var leap := 0.0
	var feet := motor.height
	if motor.air == Creature.Motor.Air.FLIGHT and not motor.flying:
		leap = maxf(motor.height - motor.floor_height, 0.0)
	var ground := feet - leap
	var near := maxf(walk.snout, -walk.rump) + walk.girth + step + 0.05
	var held := {}
	for solid in walk.solids:
		var room := solid.reach + near
		if at.distance_squared_to(solid.at) > room * room:
			continue
		# En l'air, ce qui est sous les pieds n'arrête rien ; à la nage, sous le ventre non plus.
		if (motor.flying or motor.swimming or motor.under) and solid.top < feet:
			continue
		var high := solid.top - ground
		var front := walk.snout if solid.top - feet > walk.brow * 0.8 else walk.chest
		var case := Rule.Case.STOPPED
		if solid.hollow <= 0.0:
			case = Rule.case_of(
				high, Rule.across(solid, ahead), solid.flat, walk.hip, walk.length, leap, walk.reach
			)
			var kept: Variant = walk.held.get(solid.id)
			if kept != null and case != kept:
				case = _hold(walk, solid, kept, case, high, leap)
		elif high <= 0.0:
			continue
		if case == Rule.Case.STOPPED:
			var stop := Stop.new()
			stop.solid = solid
			stop.front = front
			stop.back = walk.rump
			if solid.hollow > 0.0:
				# Au gîte, un corps long doit pouvoir se tourner.
				var free := minf(solid.half.x, solid.half.y) * solid.hollow - walk.girth
				stop.front = minf(front, maxf(free * 0.6, 0.0))
				stop.back = maxf(walk.rump, -maxf(free * 0.6, 0.0))
			stops.append(stop)
			continue
		if case == Rule.Case.IGNORED:
			continue
		var chest := Rule.edge(solid, at + ahead * walk.chest)
		var gap := minf(chest.z, Rule.edge(solid, at).z)
		if gap > walk.girth:
			continue
		held[solid.id] = case
		if case != Rule.Case.CLIMBED or motor.air != Creature.Motor.Air.GROUND:
			continue
		var facing := -Vector2(chest.x, chest.y).dot(ahead)
		if gap < 0.03 and feet < solid.top - walk.hip * 0.3 and (chest.z < 0.0 or facing > 0.3):
			walk.climbing = Rule.edge(solid, at).z > -0.05
	walk.held = held
	return stops


## Un solide entamé garde son cas tant que sa hauteur ne le dément pas franchement.
func _hold(
	walk: Walk, solid: Obstacles.Solid, kept: Rule.Case, fresh: Rule.Case, high: float, leap: float
) -> Rule.Case:
	var tall := (walk.hip + leap) * HOLD
	if fresh != Rule.Case.STOPPED:
		return fresh
	if kept == Rule.Case.STEPPED and high < Rule.STRIDE * tall:
		return kept
	if kept == Rule.Case.CLIMBED and high < walk.reach * tall and solid.flat >= Rule.STAND:
		return kept
	return fresh


## Mène le corps de `at` à `aim` sans entrer dans ce qui arrête : par petits pas, chacun repoussé
## du plus profond des contacts. Deux solides qui se contredisent : on reste où on est.
func _slide(
	walk: Walk, stops: Array[Stop], at: Vector2, aim: Vector2, ahead: Vector2, delta: float
) -> Vector2:
	var move := aim - at
	var count := clampi(ceili(move.length() / (walk.girth * 0.5)), 1, 12)
	var part := move / count
	var spot := at
	var before := _worst(walk, stops, spot, ahead)
	var deep := before > walk.girth
	walk.trapped = walk.trapped + delta if deep else 0.0
	if walk.trapped > TRAPPED:
		walk.trapped = 0.0
		return _nearest_free(walk, stops, spot, ahead)
	var most := part.length() + WAY_OUT * delta / count
	for k in count:
		var next := spot + part
		var gap := _worst(walk, stops, next, ahead)
		if gap <= TOUCH:
			spot = next
			before = gap
			if gap > -SKIN and part.dot(_normal) <= 0.0:
				# Appuyé contre la paroi sans y entrer : c'est encore un contact.
				walk.by = _by
				walk.normal = _normal
			continue
		var pushed := next
		for turn in TURNS:
			walk.by = _by
			walk.normal = _normal
			# Ce qui reste du pas ne pousse plus dans la paroi.
			part -= _normal * minf(part.dot(_normal), 0.0)
			pushed += _normal * gap
			gap = _worst(walk, stops, pushed, ahead)
			if gap <= TOUCH:
				break
		# Un corps qu'on dégage sort sans bond.
		if pushed.distance_to(spot) > most:
			pushed = spot + (pushed - spot).normalized() * most
			gap = _worst(walk, stops, pushed, ahead)
		if gap <= maxf(before, TOUCH):
			spot = pushed
			before = gap
		else:
			part = Vector2.ZERO
	return spot


## Enfoncement du plus profond des contacts (négatif : aucun) ; `_normal` et `_by` le décrivent.
func _worst(walk: Walk, stops: Array[Stop], at: Vector2, ahead: Vector2) -> float:
	var worst := -INF
	for stop in stops:
		var solid := stop.solid
		var room := solid.reach + walk.girth
		for k in 3:
			var off := 0.0 if k == 0 else (stop.front if k == 1 else stop.back)
			if k > 0 and off == 0.0:
				continue
			var spot := at + ahead * off
			if spot.distance_squared_to(solid.at) > room * room:
				continue
			var edge := Rule.edge(solid, spot)
			var gap := walk.girth - edge.z
			if gap > worst:
				worst = gap
				_normal = Vector2(edge.x, edge.y)
				_by = solid
	return worst


## La place libre la plus proche, par cercles de plus en plus larges.
func _nearest_free(walk: Walk, stops: Array[Stop], at: Vector2, ahead: Vector2) -> Vector2:
	for ring in range(1, 40):
		for k in 12:
			var spot := at + Vector2.from_angle(TAU * (k + 0.5 * (ring % 2)) / 12.0) * ring * 0.15
			if _worst(walk, stops, spot, ahead) <= 0.0:
				return spot
	return at


## La vitesse vers la paroi s'annule, celle qui la longe reste. Rend le pas que fera le corps.
func _turn_aside(
	walk: Walk, body: Creature, stops: Array[Stop], ahead: Vector2, delta: float, seeks: bool
) -> Vector2:
	var motor := body.motor
	var normal := walk.normal
	var into := -ahead.dot(normal)
	var speed := motor.speed
	if into > 0.05 and motor.air == Creature.Motor.Air.GROUND:
		speed = _brake(body, motor.speed * sqrt(maxf(1.0 - into * into, 0.0)))
	var wish := body.wish
	var press := -wish.dot(normal)
	if press > 0.05:
		var along := wish + normal * press
		if not seeks and along.length() > 0.01:
			var further := walk.clear + along.normalized() * CORNER
			if _worst(walk, stops, further, ahead) > CORNER * 0.3 and along.dot(_normal) < 0.0:
				# Au fond d'un coin, longer l'une mène dans l'autre : on s'y tient.
				body.wish_speed = 0.0
				return ahead * _brake(body, 0.0) * delta
		var side := normal.orthogonal()
		if seeks:
			if walk.hand_left <= 0.0:
				walk.hand = 1.0 if along.dot(side) >= 0.0 else -1.0
			walk.hand_left = 2.0
			body.wish = side * walk.hand
		elif along.length() < HEAD_ON * wish.length():
			body.wish_speed = 0.0
		else:
			body.wish_speed *= along.length() / wish.length()
			body.wish = along
	return ahead * speed * delta


## Ramène la vitesse d'un corps à terre vers `goal`. Le pont ne donne que l'avance : on lui fait
## faire, sur place, quelques pas sans élan. Rend la vitesse atteinte.
func _brake(body: Creature, goal: float) -> float:
	var motor := body.motor
	var speed := motor.speed
	if motor.swimming or motor.under or motor.air != Creature.Motor.Air.GROUND:
		return speed
	for k in BRAKES:
		if speed <= goal + 0.05:
			break
		var state := body.body.advance(Vector2.ZERO, goal, motor.floor_height, BRAKE_STEP)
		speed = state["speed"]
	if speed != motor.speed:
		body.body.place_at(motor.position, motor.heading)
	return speed


# --- Voir devant ---


## Un corps de cette taille serait-il arrêté en `spot` ? Pour qui choisit son chemin.
func blocks(body: Creature, spot: Vector2, wide := 0.0) -> bool:
	var walk := walk_of(body)
	var stand := maxf(body.motor.height, land.ground.height(spot.x, spot.y))
	var way := (spot - body.motor.position).normalized()
	return stopper(spot, maxf(wide, walk.girth), walk.hip, walk.length, stand, way) != null


## Le premier solide qui arrête en `spot` un corps de rayon `wide`.
func stopper(
	spot: Vector2, wide: float, hip: float, length: float, stand: float, way: Vector2
) -> Obstacles.Solid:
	for solid: Obstacles.Solid in land.solids_by(spot, wide):
		if Rule.edge(solid, spot).z > wide:
			continue
		if solid.hollow > 0.0:
			return solid
		var across := Rule.across(solid, way) if way != Vector2.ZERO else INF
		var case := Rule.case_of(solid.top - stand, across, solid.flat, hip, length)
		if case == Rule.Case.STOPPED:
			return solid
	return null


## Place libre la plus proche de `at` pour y poser le corps.
func room_for(body: Creature, at: Vector2) -> Vector2:
	var walk := walk_of(body)
	var level: float = land.ground.height(at.x, at.y)
	if stopper(at, walk.girth, walk.hip, walk.length, level, Vector2.ZERO) == null:
		return at
	return land.free_near(at, maxf(walk.girth, walk.length * 0.5))


## Hauteur au-dessus du relief de ce qui porte le corps.
func lift(body: Creature) -> float:
	var walk: Walk = _walks.get(body)
	var motor := body.motor
	if walk == null or walk.motor != motor or motor.swimming or motor.under:
		return 0.0
	for solid in walk.solids:
		if _treads.has(solid.id) and Rule.edge(solid, motor.position).z < 0.0:
			return maxf(
				motor.floor_height - land.ground.height(motor.position.x, motor.position.y), 0.0
			)
	return 0.0


# --- Les surfaces à fouler ---


func _look_around(walk: Walk, body: Creature, at: Vector2) -> void:
	var motor := body.motor
	var aloft := motor.air != Creature.Motor.Air.GROUND
	var stale: bool = (
		walk.revision != _solids.revision
		or walk.aloft != aloft
		or at.distance_to(walk.looked) > minf(DRIFT, walk.room * 0.4)
	)
	if not stale:
		return
	walk.revision = _solids.revision
	walk.aloft = aloft
	walk.looked = at
	walk.room = clampf(0.6 + motor.speed * 0.35, 0.9, 4.0)
	walk.solids = _solids.near(at, maxf(walk.snout, -walk.rump) + walk.girth + walk.room)
	_choose(walk, body, at, aloft)


## Ceux sur lesquels ce corps peut poser le pied d'ici à la prochaine recherche.
func _choose(walk: Walk, body: Creature, at: Vector2, aloft: bool) -> void:
	var stand := body.motor.height
	var most := walk.hip + (walk.leap if aloft else 0.0)
	var list := []
	for solid in walk.solids:
		if solid.hollow > 0.0:
			continue
		var high := solid.top - stand
		var out: float = solid.top - land.ground.height(solid.at.x, solid.at.y)
		if out < 0.05 * walk.hip:
			continue
		var firm := solid.flat >= Rule.STAND and high < walk.reach * most
		if firm or high < Rule.STRIDE * walk.hip:
			list.append([at.distance_squared_to(solid.at), solid.id])
	list.sort()
	var ids := {}
	for entry: Array in list.slice(0, TREADS / 2):
		ids[entry[1]] = true
	_wanted[body] = ids


## Une fois par image, après les corps : pose ce qui manque, retire ce qui ne sert plus.
func lay() -> void:
	var began := Time.get_ticks_usec()
	var made := 0
	for body: Variant in _wanted.keys():
		if not is_instance_valid(body):
			_walks.erase(body)
			_wanted.erase(body)
			continue
		for id: int in _wanted[body]:
			if made >= TREADS_A_FRAME:
				break
			if not _treads.has(id) and _treads.size() < TREADS:
				var solid := _solids.find(id)
				if solid != null:
					_treads[id] = _tread(solid)
					made += 1
	if made == 0:
		# Une image calme : on range.
		for id: int in _treads.keys():
			if not _is_wanted(id):
				(_treads[id] as Node).queue_free()
				_treads.erase(id)
	spent += Time.get_ticks_usec() - began
	worst_frame = maxi(worst_frame, spent - _mark)
	_mark = spent


func _is_wanted(id: int) -> bool:
	for ids: Dictionary in _wanted.values():
		if ids.has(id):
			return true
	return false


func _tread(solid: Obstacles.Solid) -> StaticBody3D:
	var points := _surface(solid)
	var middle := Vector3(solid.at.x, solid.base, solid.at.y)
	for i in points.size():
		points[i] -= middle
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	var node := CollisionShape3D.new()
	node.shape = shape
	var body := StaticBody3D.new()
	body.position = middle
	body.add_child(node)
	add_child(body)
	return body


## Le dessus du solide : les vrais points de son objet quand le décor les a gardés, sinon un dôme.
func _surface(solid: Obstacles.Solid) -> PackedVector3Array:
	var out := PackedVector3Array()
	var node := instance_from_id(solid.source) as MeshInstance3D if solid.source != 0 else null
	if node != null and solid.kind != &"bois":
		var shape: Variant = _solids._shapes.get(node.mesh)
		if shape is Array and shape[1] is PackedVector3Array:
			out = _real(solid, node.global_transform * (shape[1] as PackedVector3Array))
	if out.size() >= 12:
		return out
	out.clear()
	var foot := solid.base - 0.05
	var side := solid.axis.orthogonal()
	for ring: float in [0.0, 0.5, 0.8, 0.985]:
		var count := 1 if ring == 0.0 else 10
		for k in count:
			var way := Vector2.from_angle(TAU * (k + ring) / count) * ring * solid.half
			var flat := solid.at + solid.axis * way.x + side * way.y
			out.append(Vector3(flat.x, _solids.height_over(solid, flat), flat.y))
			if ring > 0.9:
				out.append(Vector3(flat.x, foot, flat.y))
	return out


func _real(solid: Obstacles.Solid, points: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	var side := solid.axis.orthogonal()
	for p in points:
		var away := Vector2(p.x, p.z) - solid.at
		var here := Vector2(away.dot(solid.axis), away.dot(side)) / solid.half
		if p.y > solid.base - 0.1 and p.y < solid.top + 0.02 and here.length() < 1.12:
			out.append(p)
	if out.size() <= HULL:
		return out
	var thin := PackedVector3Array()
	for k in HULL:
		thin.append(out[k * out.size() / HULL])
	return thin
