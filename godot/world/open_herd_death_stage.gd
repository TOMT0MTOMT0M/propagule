extends "res://world/open_herd_wood_stage.gd"
## Le décor de la preuve de la mort dans les troupeaux (`open_herd_death_proof.gd`) : le relais
## devant le vrai pont, les fiches des mortes, tuer, attendre, mesurer des os.

const DOWN := 7
## Faune et rang des trois bêtes, et ce que chacune doit peser (kg).
const BEASTS := [
	[500, SMALLEST, Vector2(0.0, 40.0)],
	[1000, MIDDLING, Vector2(40.0, 1000.0)],
	[1000, LARGEST, Vector2(1000.0, 1.0e5)],
]
const FLAT := Vector2(0.0, 4.0)
const STEEP := Vector2(15.0, 25.0)
## Pour courir autour : la hêtraie n'a pas cinq mètres de plat, et la pente ne change rien ici, deux
## corps se touchent vus de dessus.
const GENTLE := Vector2(0.0, 12.0)
## Durée permise d'une chute (s), et celle où l'on cesse d'attendre.
const FALL := Vector2(0.8, 2.0)
const GIVEN := 4.0
## Ce qu'un os montré peut bouger une fois couché, ou d'un retour à l'autre (m).
const STIR := 0.001
## Du milieu du tronc couché à la place donnée : cinq centimètres (couché, un corps roule autour de
## son échine), ou cette part de sa longueur. L'écart avec le même corps couché là d'emblée, lui, se
## juge à `STIR`.
const OFF := 0.15
const ROLL := 0.05
## Ce qu'un os peut sauter à l'image du coup, en part de la hanche, en plus de sa course.
const LEAP := 0.08
const SEED := -5_123_456_789
## Rang, dans la même faune, de la bête vivante lancée sur la morte de ce rang de `BEASTS` : la plus
## lourde sur la plus légère, et l'inverse.
const AGAINST := [LARGEST, MIDDLING, SMALLEST]
## Élan pris (m), durée où l'on pousse droit dessus, temps pour en faire le tour (s).
const RUN_UP := 3.0
## Pendant la chute, la course est courte : la plus petite est au sol en une seconde.
const NEAR_UP := 1.0
const PRESS := 4.0
const ROUND := 20.0
## Recouvrement que la règle laisse (`bodies.rs`, `SLACK`), ce qu'une image peut y ajouter, et le
## vide sous lequel deux corps se touchent (m).
const SLACK := Vector2(0.1, 0.05)
const THROUGH := 0.06
const TOUCH := 0.02
## De son museau au bord de la morte, pour qu'une mangeuse puisse prendre (m).
const MOUTHFUL := 0.15
## Côté d'un carré de semis (m) : une bête par numéro et par carré.
const SQUARE := 128.0
## Un tour du monde d'ouest en est (`planet::WIDTH_MM`).
const WORLD_ROUND := 64_512_000
## Graines dont on compte les corps refusés.
const SEEDS := 4
## Temps laissé à une bête pour prendre sa pointe (s), et part de la pointe qui suffit.
const RUSH := 8.0
const SPRINT := 0.9
## La forme solide suit le corps montré à cette part de sa longueur près, `MOUTHFUL` au plus, et ce
## qu'il avance en une image ; de combien elle finit dans le joueur debout (m) ; et sa poussée au
## plus (`bodies.rs`, `GLIDE`, et l'arrondi), en m/s.
const SHARE := 0.1
const REACHES := 0.25
const GLIDE := 1.6
## De l'œil du joueur à la carcasse qu'il regarde (m), ce qu'un corps prêt peut encore attendre (s),
## et quand on cesse d'attendre (ms).
const FACING := 5.0
const SOON := 1.0
const PATIENT := 5000


class Tracks:
	extends Traces
	var left: Array[Node3D] = []

	func remove_body(body: Node3D) -> void:
		left.append(body)


## Un pont qui sait mordre.
class Mouth:
	extends RefCounted
	var ready := true
	var opened := 0
	var told: Array[Dictionary] = []

	func can_bite() -> bool:
		return ready

	func bite() -> bool:
		opened += 1
		return ready

	func bites() -> Array[Dictionary]:
		var out := told.duplicate()
		told.clear()
		return out


## Les bruits de chute demandés.
class Thuds:
	extends Node
	var falls: Array[Dictionary] = []

	func fall(id: int, kg: float, ground: String, glide: float, at: Vector3, after: float) -> void:
		falls.append(
			{"id": id, "kg": kg, "ground": ground, "glide": glide, "at": at, "after": after}
		)


## Le vrai pont, et ce qu'il rendra des carcasses quand il le saura.
class Relay:
	extends RefCounted
	var real: RefCounted
	var held: Array[Dictionary] = []
	var count := 1
	## Lectures de la liste.
	var reads := 0

	func _init(sim: RefCounted) -> void:
		real = sim

	func carcasses() -> Array[Dictionary]:
		reads += 1
		return held.duplicate(true)

	func flesh_count() -> int:
		return count

	func species_count() -> int:
		return real.call("species_count")

	func body(species: int) -> Dictionary:
		return real.call("body", species)

	func adopt(species: int) -> Dictionary:
		return real.call("adopt", species)

	func origin(species: int) -> int:
		return real.call("origin", species)

	func embody(species: int) -> void:
		real.call("embody", species)

	func disembody(species: int) -> void:
		real.call("disembody", species)

	func in_reach(at: Vector2i) -> PackedInt32Array:
		return real.call("in_reach", at)

	func wanted(at: Vector2i) -> PackedInt32Array:
		return real.call("wanted", at)

	func summon(species: int, at: Vector2i, many: int) -> bool:
		return real.call("summon", species, at, many)

	func arrive() -> void:
		real.call("arrive")

	func moved(id: int, at: Vector2i, heading: float, speed: float) -> void:
		real.call("moved", id, at, heading, speed)

	func part(
		delta: float, places: PackedInt32Array, shapes: PackedFloat32Array
	) -> PackedFloat32Array:
		return real.call("part", delta, places, shapes)

	func step(delta: float, at: Vector2i, speed: float, crouching: bool) -> Array[Dictionary]:
		return real.call("step", delta, at, speed, crouching)


## Une morte, telle que la règle vient de la recevoir.
class Told:
	var at := Vector2.INF
	var way := Vector2.DOWN
	var front := 0.0
	var back := 0.0
	var girth := 0.0

	## Les deux bouts de l'axe de sa capsule.
	func axis() -> PackedVector2Array:
		return PackedVector2Array(
			[at + way * maxf(front - girth, 0.0), at - way * maxf(back - girth, 0.0)]
		)


## Fiches des mortes, par numéro ; et plus aucune fiche, le temps d'un éloignement.
var _corpses := {}
## Leurs carcasses, telles que le pont les rendra.
var _carcasses := {}
var _away := false
var _only := PackedStringArray()
var _struck := 0
## Bêtes gardées quels que soient leur espèce et leur lieu.
var _kept: Array[int] = []
var _relay: Relay
var _thuds: Thuds


func _populate(size: int) -> void:
	super(size)
	_relay = Relay.new(_herds._sim)
	_herds._sim = _relay
	_corpses.clear()
	_thuds = Thuds.new()
	_herds.add_child(_thuds)
	_herds.bites = _thuds
	_herds.steps._surface = func(_at: Vector3) -> String: return "sable"
	_herds.struck.connect(func(_species: int, _id: int) -> void: _struck += 1)


func _command(orders: Array[Dictionary]) -> void:
	var kept := orders.filter(func(one: Dictionary) -> bool: return one["id"] in _kept)
	super(orders)
	for order: Dictionary in kept:
		if order not in orders:
			order.merge(_orders.get(order["id"], {}), true)
			orders.append(order)
	for k in range(orders.size() - 1, -1, -1):
		if _away or _corpses.has(orders[k]["id"]):
			orders.remove_at(k)
	if not _away:
		_relay.held.clear()
		for id: int in _corpses:
			orders.append(_corpses[id].duplicate())
			_relay.held.append(_carcasses[id].duplicate())
			for key: String in ["side", "day", "seed"]:
				orders[-1].erase(key)
			orders[-1]["seed"] = 1


# --- Outils ---


## Une bête de cette espèce, qui marche sur un sol de cette pente, dans l'image. Nul : aucune.
## `room` : le sol garde cette pente au moins à tant de mètres.
func _bring_one(species: int, slopes: Vector2, room := 0.0) -> OpenHerds.Beast:
	_corpses.clear()
	_struck = 0
	var recipe: PackedByteArray = _herds._sim.call("body", species)["recipe"]
	var drawn: Dictionary = ClassDB.class_call_static("FaunaSim", "outline", recipe, false)
	var long: float = maxf(drawn["length"], room)
	var at := _place_of(slopes, long)
	var beside := _place_near(at, long)
	if not at.is_finite() or not beside.is_finite():
		_check("ground of %.0f to %.0f deg for %.1f m" % [slopes.x, slopes.y, long], false)
		return null
	var found: Array = await _call_up(species, at, 1, beside)
	if found.is_empty():
		_check("a beast to kill: %s" % _absent, false)
		return null
	var beast: OpenHerds.Beast = found[0]
	var body := beast.body
	# De niveau : elle marche à flanc, et meurt là où la pente est celle qu'on veut.
	var fall := _fall_line(at, long * 0.5)
	var way := fall.orthogonal().normalized() if fall.length() > 0.01 else Vector2.RIGHT
	var heading := atan2(way.x, way.y)
	body.move_to(at - way * body.motor.walk_speed, heading)
	beast.stance.fit(body)
	_orders[beast.told["id"]] = {
		"posture": WALK, "pace": body.motor.walk_speed / body.motor.top_speed, "heading": heading
	}
	for i in 90:
		_turn()
		if (body.motor.position - at).dot(way) > -0.35 * body.motor.speed:
			break
		if i % 10 == 0:
			await process_frame
	return beast


## La règle la tue : sa carcasse est un peu plus loin sur sa course (spec 026, règle 27).
func _kill(beast: OpenHerds.Beast, side: int, day: int) -> Vector2:
	_thuds.falls.clear()
	var motor := beast.body.motor
	var id: int = beast.told["id"]
	_corpses[id] = {
		"id": id,
		"group": beast.told["group"],
		"species": beast.told["species"],
		"seed": beast.told["seed"],
		"pace": 0.0,
		"posture": DOWN,
		"strikes": false,
		"wary": false,
		"side": side,
		"day": day,
		"heading": motor.heading,
	}
	var slid := minf(0.35 * motor.speed, beast.body._length())
	return _tell_dead(id, motor.position + motor.forward() * slid)


## La fiche d'une morte, telle que la règle la donne ; le côté et la graine viennent de la carcasse.
func _tell_dead(id: int, at: Vector2) -> Vector2:
	var order: Dictionary = _corpses[id]
	order["at"] = _herds._to_world(at)
	_carcasses[id] = {
		"id": id,
		"species": order["species"],
		"day": order["day"],
		"at": order["at"],
		"heading": order["heading"],
		"side": order["side"],
		"seed": SEED,
		"left_pm": 1000,
	}
	_relay.count += 1
	return _herds._to_local(order["at"])


## Une morsure du joueur, de cette issue : vrai si le corps mordu tressaille.
func _winces(beast: OpenHerds.Beast, outcome: int) -> bool:
	var body := beast.body
	var real := _herds._sim
	var mouth := Mouth.new()
	mouth.told.append({"by": 0xFFFFFFFF, "on": beast.told["id"], "outcome": outcome, "species": 5})
	_herds._sim = mouth
	body._jolt_force = 0.0
	_herds.call("_tell_bites")
	_herds._sim = real
	var winced := body._jolt_force > 0.0
	body._jolt_force = 0.0
	body._jolt_pace = 0.0
	return winced


func _lying(id: int) -> Creature:
	return _herds.call("lying_body", id) if _herds.has_method("lying_body") else null


func _told_of(body: Creature) -> Told:
	var out := Told.new()
	var bodies := _herds._bodies
	for k in bodies._places.size() / 4:
		var beast: OpenHerds.Beast = _herds._beasts.get(bodies._places[4 * k])
		if beast == null or beast.body != body:
			continue
		out.at = _herds._to_local(Vector2i(bodies._places[4 * k + 1], bodies._places[4 * k + 2]))
		out.way = Vector2.DOWN.rotated(-bodies._shapes[16 * k])
		out.front = bodies._shapes[16 * k + 4]
		out.back = bodies._shapes[16 * k + 5]
		out.girth = bodies._shapes[16 * k + 6]
	return out


func _until_settled(body: Creature) -> float:
	# La première image de la chute est déjà passée.
	var took := FRAME
	while took < GIVEN and not body.is_settled():
		_turn()
		took += FRAME
		await process_frame
	return took


## Attend que l'image pose ce corps ; rend la bête à l'image même où il est posé.
func _await_body(species: int, id: int) -> OpenHerds.Beast:
	var since := Time.get_ticks_msec()
	_away = true
	while Time.get_ticks_msec() - since < 60000:
		# La règle n'éveille que des espèces qui ont leur peau.
		var kind: OpenHerds.Kind = _herds._kinds.get(species)
		if kind != null and kind.ready:
			_away = false
		_herds.at_once = 60.0
		_turn()
		var beast: OpenHerds.Beast = _herds._beasts.get(id)
		if beast != null and beast.placed and not beast.unseen and not beast.downy:
			return beast
		await process_frame
	_away = false
	return null


## La même attente sans l'aide d'`at_once`, l'œil du joueur posé par l'appelant : combien de
## secondes le corps, une fois prêt, attend encore ; `INF` : il ne se montre pas.
func _await_watched(species: int, id: int) -> float:
	var since := Time.get_ticks_msec()
	var grown := -1
	_away = true
	while Time.get_ticks_msec() - since < 60000:
		var kind: OpenHerds.Kind = _herds._kinds.get(species)
		if kind != null and kind.ready:
			_away = false
		_herds.at_once = 0.0
		_turn()
		var now := Time.get_ticks_msec()
		var beast: OpenHerds.Beast = _herds._beasts.get(id)
		if beast != null and beast.placed:
			return 0.0 if grown < 0 else (now - grown) / 1000.0
		if grown < 0 and beast != null and beast.body.is_grown():
			grown = now
		if grown >= 0 and now - grown > PATIENT:
			break
		await process_frame
	_away = false
	return INF


## Où sont les os que l'image montre.
func _bones(body: Creature) -> PackedVector3Array:
	var out := PackedVector3Array()
	var skeleton := body._skeleton
	var from := body.global_transform * skeleton.transform
	for i in body.plan.bones.size():
		out.append(from * skeleton.get_bone_global_pose(i).origin)
	return out


func _apart(one: PackedVector3Array, two: PackedVector3Array) -> float:
	if one.size() != two.size():
		return INF
	var worst := 0.0
	for i in one.size():
		worst = maxf(worst, one[i].distance_to(two[i]))
	return worst


## Le milieu du tronc montré, vu de dessus.
func _trunk_middle(body: Creature) -> Vector2:
	var bones := _bones(body)
	var middle := Vector2.ZERO
	for i: int in body.plan.trunk:
		middle += Vector2(bones[i].x, bones[i].z) / body.plan.trunk.size()
	return middle


## Du milieu du tronc montré à celui d'un corps qui serait debout en `rest` (m, à plat).
func _gap(body: Creature, rest: Vector2) -> float:
	var plan := body.plan
	var middle := _trunk_middle(body)
	var along := 0.0
	for i: int in plan.trunk:
		along += (plan.bones[i].head.z - plan.center.z) / plan.trunk.size()
	return middle.distance_to(rest + body.motor.forward() * along)


func _is_in(value: float, span: Vector2) -> bool:
	return value >= span.x and value <= span.y


## Ce que le sol monte par mètre, vers où il monte.
func _fall_line(at: Vector2, half: float) -> Vector2:
	var ground := _land.ground
	return (
		Vector2(
			ground.height(at.x + half, at.y) - ground.height(at.x - half, at.y),
			ground.height(at.x, at.y + half) - ground.height(at.x, at.y - half)
		)
		/ (2.0 * half)
	)


func _slope(at: Vector2, half: float) -> float:
	return rad_to_deg(atan(_fall_line(at, half).length()))


## La place sèche la plus proche de la naissance dont le sol a cette pente, d'un bout à l'autre du
## corps et un peu autour.
func _place_of(slopes: Vector2, long: float) -> Vector2:
	var best := Vector2.INF
	var low := slopes.x + 1.0 if slopes.x > 0.0 else 0.0
	for k in 3721:
		var at := _home + Vector2(k % 61 - 30, k / 61 - 30) * 3.0
		if at.distance_to(_home) >= best.distance_to(_home) or _land.depth_at(at) > 0.0:
			continue
		var good := true
		for side: Vector2 in [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var slope := _slope(at + side * maxf(long, 1.5), maxf(long * 0.5, 1.0))
			good = good and slope >= low and slope <= slopes.y - 1.0
		if good:
			best = at
	return best


## Où le joueur se tient sans glisser, à quelques mètres d'elle.
func _place_near(at: Vector2, long: float) -> Vector2:
	for ring in range(8, 40, 2):
		for k in 16:
			var spot := at + Vector2.from_angle(TAU * k / 16.0) * (ring + long)
			if _land.depth_at(spot) <= 0.0 and _slope(spot, 1.0) < 12.0:
				return spot
	return Vector2.INF


# --- Mesurer un corps qui arrête les autres ---


## De combien la forme solide dépasse le corps montré, devant, derrière et de côté (m).
func _off_shown(body: Creature) -> Vector3:
	var solid := _told_of(body)
	return Vector3(
		solid.front - _shown_end(body, solid.at, solid.way),
		solid.back - _shown_end(body, solid.at, -solid.way),
		(_trunk_middle(body) - solid.at).dot(solid.way.orthogonal())
	)


func _most(off: Vector3) -> float:
	return maxf(absf(off.x), maxf(absf(off.y), absf(off.z)))


## Jusqu'où vont le tronc et la tête montrés, de `from` vers `way` (m, vu de dessus), mesurés comme
## `Carcass::frame`.
func _shown_end(body: Creature, from: Vector2, way: Vector2) -> float:
	var far := -INF
	var skeleton := body._skeleton
	var whole := body.global_transform * skeleton.transform
	var ends := Array(body.plan.trunk) + [body.plan.head]
	for i: int in ends:
		var bone := body.plan.bones[i]
		var pose := whole * skeleton.get_bone_global_pose(i)
		var tip: Vector3 = body.plan.muzzle if i == body.plan.head else bone.tail
		var head: Vector3 = pose.origin
		var tail: Vector3 = pose * (bone.rest.basis.inverse() * (tip - bone.head))
		far = maxf(far, (Vector2(head.x, head.z) - from).dot(way) + bone.radius_head)
		far = maxf(far, (Vector2(tail.x, tail.z) - from).dot(way) + bone.radius_tail)
	return far


## De combien ce corps, tel que la règle le voit debout, entre dans la morte telle que la règle l'a
## reçue (m, vu de dessus ; négatif : le vide).
func _overlap(walker: Creature, frame: RefCounted, dead: Creature) -> float:
	var laid := _told_of(dead)
	var one := _axis(walker, frame.front, frame.back, frame.girth)
	var two := laid.axis()
	var gap := 0.0
	if Geometry2D.segment_intersects_segment(one[0], one[1], two[0], two[1]) == null:
		var near := Geometry2D.get_closest_points_between_segments(one[0], one[1], two[0], two[1])
		gap = near[0].distance_to(near[1])
	return frame.girth + laid.girth - gap


## La même, dans le tronc que l'image montre.
func _into_trunk(walker: Creature, frame: RefCounted, dead: Creature) -> float:
	var axis := _axis(walker, frame.front, frame.back, frame.girth)
	var deep := -INF
	for ball in _trunk_of(dead):
		var at := Vector2(ball.x, ball.y)
		var near := Geometry2D.get_closest_point_to_segment(at, axis[0], axis[1])
		deep = maxf(deep, frame.girth + ball.z - near.distance_to(at))
	return deep


## Du point au bord de la morte, telle que la règle l'a reçue (m ; négatif : dedans).
func _from_edge(at: Vector2, dead: Creature) -> float:
	var laid := _told_of(dead)
	var axis := laid.axis()
	return (
		Geometry2D.get_closest_point_to_segment(at, axis[0], axis[1]).distance_to(at) - laid.girth
	)


func _from_trunk(at: Vector2, dead: Creature) -> float:
	var least := INF
	for ball in _trunk_of(dead):
		least = minf(least, Vector2(ball.x, ball.y).distance_to(at) - ball.z)
	return least


## Les deux bouts de l'axe d'une capsule.
func _axis(body: Creature, front: float, back: float, girth: float) -> PackedVector2Array:
	var way := body.motor.forward()
	var at := body.motor.position
	return PackedVector2Array(
		[at + way * maxf(front - girth, 0.0), at - way * maxf(back - girth, 0.0)]
	)


## Le tronc montré, vu de dessus : des boules le long de ses os (x, z, rayon).
func _trunk_of(body: Creature) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var skeleton := body._skeleton
	var from := body.global_transform * skeleton.transform
	for i: int in body.plan.trunk:
		var bone := body.plan.bones[i]
		var pose := from * skeleton.get_bone_global_pose(i)
		# Une pose porte l'orientation de repos de l'os : sans l'ôter, il pointe ailleurs.
		var along: Vector3 = bone.rest.basis.inverse() * (bone.tail - bone.head)
		for k in 9:
			var t := k / 8.0
			var at: Vector3 = pose * (along * t)
			out.append(Vector3(at.x, at.z, lerpf(bone.radius_head, bone.radius_tail, t)))
	return out


## Une bête vivante de plus, appelée du carré d'à côté : dans celui de la morte, elle prendrait son
## numéro. Nul : aucune.
func _join(species: int, near: Vector2) -> OpenHerds.Beast:
	_absent = "no dry place next door"
	var at := _next_door(near)
	if species < 0 or not at.is_finite():
		return null
	_species = species
	_spot = at
	_herds._sim.call("summon", species, _herds._to_world(at), 1)
	var since := Time.get_ticks_msec()
	while Time.get_ticks_msec() - since < 60000:
		_herds.at_once = 60.0
		_turn()
		await process_frame
		for beast: OpenHerds.Beast in _herds._beasts.values():
			var shown := beast.placed and not beast.unseen and not beast.downy
			var new: bool = not beast.dead and beast.told["id"] not in _kept
			if shown and new and beast.told["species"] == species:
				return beast
	_absent = "none came, %d beasts" % _herds._beasts.size()
	return null


## La place sèche et presque plate la plus proche, dans un autre carré de semis.
func _next_door(near: Vector2) -> Vector2:
	var mm := _herds._to_world(near)
	var into := Vector2(posmod(mm.x, 128000), posmod(mm.y, 128000)) / 1000.0
	var best := Vector2.INF
	for side: Vector2 in [
		Vector2(-into.x - 4.0, 0.0),
		Vector2(SQUARE - into.x + 4.0, 0.0),
		Vector2(0.0, -into.y - 4.0),
		Vector2(0.0, SQUARE - into.y + 4.0)
	]:
		for k in range(-10, 11):
			var at := near + side + side.normalized().orthogonal() * k * 3.0
			var nearer := at.distance_to(near) < best.distance_to(near)
			if nearer and _land.depth_at(at) <= 0.0 and _slope(at, 1.0) < 15.0:
				best = at
	return best


## L'œil du joueur, à hauteur d'homme au-dessus de `from`, tourné vers cette place.
func _look_at(at: Vector2, from: Vector2) -> void:
	var eye := root.get_camera_3d()
	eye.global_position = Vector3(from.x, _land.ground.height(from.x, from.y) + 1.5, from.y)
	eye.look_at(Vector3(at.x, _land.ground.height(at.x, at.y) + 0.3, at.y))


## Ce que `BodyCarcass` refuse parmi tous les corps que le jeu peut tuer.
func _count_refused() -> void:
	var space := root.get_world_3d().direct_space_state
	var bare: Array[float] = []
	for seed_of in range(1, SEEDS + 1):
		var country: RefCounted = ClassDB.instantiate("CountrySim")
		country.call("open", seed_of, PackedByteArray(), 1, false)
		var sim: RefCounted = ClassDB.instantiate("HerdSim")
		var recipe := CreatureBody.resized(CreatureBody.sample(HERO), 1000)
		var known := PackedByteArray()
		if not sim.call("open", _land.ground.source, country, SITE, recipe, false, known):
			_check("refused: seed %d opens" % seed_of, false)
			continue
		var tried := 0
		var without := 0
		var refused := PackedStringArray()
		for k: int in sim.call("species_count"):
			var entry: Dictionary = sim.call("body", k)
			if entry.is_empty():
				without += 1
				continue
			tried += 1
			var body: Variant = CreatureBody.new()
			var laid := {}
			if body.call("load", entry["recipe"]):
				var made: RefCounted = ClassDB.instantiate("BodyCarcass")
				var points := PackedVector3Array()
				var held := PackedInt32Array()
				if made.call("setup", body, bare, bare, points, held, PackedFloat32Array()):
					made.call("lie_dead", Vector3.ZERO, 0.0, 1, SEED, space)
					laid = made.call("lying_frame")
			if laid.is_empty() or not is_finite(laid["front"] + laid["back"] + laid["girth"]):
				refused.append("%d" % k)
		_check(
			(
				"refused: seed %d, %d of %d bodies (%s), %d species without one"
				% [seed_of, refused.size(), tried, ", ".join(refused), without]
			),
			tried > 0 and refused.is_empty()
		)
