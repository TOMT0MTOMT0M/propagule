extends "res://world/open_herd_wood_stage.gd"
## Les bêtes lancées de la preuve 048 (`open_herd_wood_proof.gd`) : un long tronc en travers, une
## proie devant lui, de vraies charges, une vraie fuite vers un bout bouché.

## Un bois pris en descente : son dessus au contact, en hanches au-dessus des pieds, et la pente.
const LOW_SHARE := 0.5
const STEEPEST := 0.6
## Pris de biais, son flanc touche les morceaux du tronc l'un après l'autre.
const ASLANT := deg_to_rad(40.0)

# --- Un long tronc en travers ---


## Une bête lancée, un long tronc plus haut qu'elle n'enjambe entre elle et son but. Le même trajet
## sans tronc donne le temps nu ; le plus court chemin autour d'un bout, le détour. Le reste est
## perdu : arrêt contre le bois, hésitation, mauvais bout. Le cap est celui du pilote, pas celui de
## la règle des troupeaux, qui ne change le sien qu'après 1,5 s sans avancer.
func _longs() -> void:
	_populate(1000)
	for rank: float in [SMALLEST, LARGEST]:
		var species := _pick(rank)
		var found: Array = []
		if species >= 0:
			found = await _call_up(species, _home, 1, _home + Vector2(6.0, 0.0))
		if found.is_empty():
			_check("a beast of rank %.1f: %s" % [rank, _absent], false)
			continue
		var body: Creature = found[0].body
		_room = _room_for(body)
		var line := _open_line(body, 6.0, LONG * 0.5 + 1.0)
		if line == null:
			_check("an open place for a long trunk", false)
		else:
			for posture: int in [FLEE, HUNT]:
				await _around(species, line, posture, "head on, near the middle", 0.0, 0.3)
				await _around(species, line, posture, "head on, near an end", 0.0, LONG * 0.3)
				await _around(species, line, posture, "at 40 degrees", deg_to_rad(40.0), 0.0)
			await _reach(species, line, "prey 3 m before the trunk", 3.0)
			await _reach(species, line, "prey backed against it", 0.7)
			await _reach(species, line, "prey standing on it", 0.0)
			await _reach(species, line, "prey come back before it", 3.0, true)


## La proie est de ce côté-ci du tronc, ou dessus : il ne les sépare pas, la bête vient droit sur
## elle. `before` : de la proie au milieu du tronc (m). `comes` : elle est d'abord derrière, puis
## passe devant dès que la bête a choisi un bout.
func _reach(species: int, line: Line, title: String, before: float, comes := false) -> void:
	var side := line.way.orthogonal()
	var prey := line.at + side * 0.3 - line.way * before
	var begin := prey - line.way * 7.0
	var found := await _call_up(species, begin, 1, line.at + line.way * 9.0)
	if found.is_empty():
		_check("%s: %s" % [title, _absent], false)
		return
	var beast: OpenHerds.Beast = found[0]
	var body := beast.body
	var walk := _trunks.walk_of(body)
	var timber := _lay_log(line.at, side.angle(), LONG, walk.hip * 0.9)
	_orders[_herds._beasts.find_key(beast)] = {
		"heading": atan2(line.way.x, line.way.y), "pace": 1.0, "posture": HUNT, "strikes": false
	}
	_target = line.at + side * 0.3 + line.way * 3.0 if comes else prey
	await _set_off(beast, begin, line.way)
	# Contre le tronc, son milieu s'arrête là.
	var near: float = walk.snout + walk.girth + timber.solids[0].half.y + 0.5
	var took := INF
	var aside := 0.0
	var rounds := 0
	var deepest := 0.0
	var came := not comes
	for i in int(PATIENCE / FRAME):
		_turn()
		var at := body.motor.position
		_trace(i, 12, body, prey)
		deepest = maxf(deepest, _into(body, timber.solids, false))
		if not came:
			if _goes_round(body, timber):
				came = true
				_target = prey
				begin = at
		else:
			rounds += int(_goes_round(body, timber))
			var straight := Geometry2D.get_closest_point_to_segment(at, begin, prey)
			aside = maxf(aside, at.distance_to(straight))
			if at.distance_to(prey) < near:
				took = i * FRAME
				break
		if i % 6 == 0:
			await process_frame
	_target = Vector2.INF
	_take_up()
	var told := (
		"species %d, hunt, %s: %s, %.2f m aside, a way round for %d turns, %.3f m in"
		% [
			species,
			title,
			"reached after %.1f s" % took if is_finite(took) else "never reached",
			aside,
			rounds,
			deepest
		]
	)
	# Lancée de biais quand la proie revient, elle tourne large : seul le détour compte alors.
	var right := comes or aside < TURNED
	_check(told, came and is_finite(took) and rounds == 0 and right and deepest < INTO)


## `aslant` : l'angle du cap avec la traversée ; `off` : où il croise le tronc, depuis son milieu
## (m).
func _around(
	species: int, line: Line, posture: int, title: String, aslant: float, off: float
) -> void:
	var side := line.way.orthogonal()
	var way := line.way.rotated(aslant)
	var begin := line.at + side * off - way * 6.0
	# La proie est juste derrière le tronc ; une fuite, elle, continue droit devant. Le joueur se
	# tient plus loin : son corps ne doit pas barrer le but.
	var goal := line.at + side * off + way * (3.0 if posture == HUNT else 7.0)
	var times := PackedFloat32Array()
	var turns := 0
	var deepest := -INF
	var span := 0.0
	var speed := 1.0
	var run := ""
	for laid: bool in [false, true]:
		# Derrière elle, à plus que leurs deux corps : rien n'apparaît contre lui (`_may_appear`), et
		# `summon` pose la première 2,5 m à l'ouest de la place demandée.
		var behind := maxf(4.0, _room + 2.5 + 1.0)
		var hero := goal + way * 6.0 if posture == HUNT else begin - way * behind
		var found := await _call_up(species, begin, 1, hero)
		if found.is_empty():
			_check("%s: %s" % [title, _absent], false)
			return
		var beast: OpenHerds.Beast = found[0]
		var body := beast.body
		var walk := _trunks.walk_of(body)
		var timber: Timber = null
		if laid:
			timber = _lay_log(line.at, side.angle(), LONG, walk.hip * 0.9)
			var reach := walk.girth + timber.solids[0].half.y
			span = _detour(line.at, side, LONG * 0.5 + 0.35 + walk.girth, reach, begin, goal)
		_orders[_herds._beasts.find_key(beast)] = {
			"heading": atan2(way.x, way.y), "pace": 1.0, "posture": posture, "strikes": false
		}
		_target = goal if posture == HUNT else Vector2.INF
		var got := await _race(beast, begin, way, goal, posture, side, timber)
		_target = Vector2.INF
		times.append(got[0])
		speed = maxf(speed, got[3])
		if laid:
			turns = got[1]
			deepest = got[2]
			run = "; ran %.1f m, %.1f s against it, %.1f m/s at most" % [got[4], got[5], got[3]]
			_take_up()
	var lost := times[1] - times[0] - span / speed
	_check(
		(
			(
				"species %d, %s, %s: %.1f s bare, %.1f with the trunk, %.1f m of detour, "
				% [
					species,
					"hunt" if posture == HUNT else "flight",
					title,
					times[0],
					times[1],
					span
				]
			)
			+ "%.2f s lost, %d changes of side, %.3f m in" % [lost, turns, maxf(deepest, 0.0)]
			+ run
		),
		is_finite(times[1]) and lost <= LOST and turns == 0 and deepest < INTO
	)


## Une course : le temps mis, les changements de côté le long de `side`, l'enfoncement, la pointe.
func _race(
	beast: OpenHerds.Beast,
	begin: Vector2,
	way: Vector2,
	goal: Vector2,
	posture: int,
	side: Vector2,
	timber: Timber
) -> Array:
	var body := beast.body
	await _set_off(beast, begin, way)
	var took := INF
	var turns := 0
	var deepest := -INF
	var fastest := 0.0
	var ran := 0.0
	var against := 0.0
	# Le côté pris, et le point le plus loin atteint de ce côté.
	var hand := 0.0
	var mark := begin.dot(side)
	for i in int(PATIENCE / FRAME):
		_turn()
		var at := body.motor.position
		fastest = maxf(fastest, body.motor.speed)
		ran += body.motor.speed * FRAME
		_trace(i, 12, body, goal)
		against += FRAME * int(_trunks.walk_of(body).by != null)
		if timber != null:
			deepest = maxf(deepest, _into(body, timber.solids, false))
			var gone := at.dot(side) - mark
			var ahead := side.orthogonal() * signf(side.orthogonal().dot(way))
			# Passé le tronc, revenir vers son but n'est pas changer d'avis.
			if (at - timber.at).dot(ahead) < 0.3:
				if hand == 0.0 and absf(gone) > TURNED:
					hand = signf(gone)
				if hand != 0.0 and gone * hand > 0.0:
					mark = at.dot(side)
				elif hand != 0.0 and absf(gone) > TURNED:
					turns += 1
					hand = -hand
					mark = at.dot(side)
		var there := at.distance_to(goal) < 1.5 + body.motor.speed * 0.1
		if posture != HUNT:
			there = (at - goal).dot(way) > 0.0
		if there:
			took = i * FRAME
			break
		if i % 6 == 0:
			await process_frame
	return [took, turns, deepest, fastest, ran, against]


## À l'arrêt en `begin`, tournée vers `way`, et visible : sur un sol qui ne porte pas encore, le jeu
## la mène sans règle ni image, puis la repose à l'arrêt (`OpenHerds._drive`).
func _set_off(beast: OpenHerds.Beast, begin: Vector2, way: Vector2) -> void:
	var body := beast.body
	body.move_to(begin, atan2(way.x, way.y))
	body.body.walk_on(_land.ground.source, _land.ground.anchor)
	beast.stance.fit(body)
	for i in 300:
		_turn()
		if not beast.unseen:
			break
		await process_frame
	body.move_to(begin, atan2(way.x, way.y))
	beast.stance.fit(body)
	_trunks.forget(body)


# --- De vraies charges ---


## La règle des troupeaux décide de charger ; à cet instant, un arbre puis un tronc couché se
## mettent entre la bête et le joueur. Rien n'est piloté que le joueur, qui vient vers elles puis
## s'arrête.
func _charges() -> void:
	_populate(1000)
	# Six charges de la plus lourde qui nous attaque, quatre de la plus légère.
	var many := {LARGEST: CHARGES, SMALLEST: CHARGES - 2}
	for rank: float in many:
		var species := _pick(rank, FIERCE, true)
		var found: Array = []
		if species >= 0:
			found = await _call_up(species, _home, 1, _home + Vector2(20.0, 0.0))
		if found.is_empty():
			_check("a beast that charges, rank %.1f: %s" % [rank, _absent], false)
			continue
		var line := _open_line(found[0].body, 8.0, 6.0)
		if line == null:
			_check("an open place for a charge", false)
			continue
		var met := 0
		for k: int in many[rank]:
			_woods.pool.buckets = {}
			found = await _call_up(species, line.at, 3, line.at + line.way * 22.0)
			met += int(await _one_charge(species, found, k % 2 == 0))
			_take_up()
		_check(
			"species %d: %d charges of %d met a wood" % [species, met, many[rank]],
			met * 2 >= many[rank]
		)


## Une charge ; vrai si la bête a touché le bois mis devant elle, ou l'a contourné d'avance.
func _one_charge(species: int, found: Array, as_tree: bool) -> bool:
	var beast: OpenHerds.Beast = null
	var solids: Array = []
	var timber: Timber = null
	var rounds := false
	var deepest := -INF
	var touched := false
	var still: Still = null
	var since := 0.0
	for i in int(CHARGE_TIME / FRAME):
		var hero := _hero.motor.position
		_hero.wish_speed = 0.0
		if beast == null and not found.is_empty() and is_instance_valid(found[0].body):
			# Une territoriale charge à moins de 6 m : il s'arrête là, pour qu'un bois tienne encore
			# entre eux quand elle part.
			_hero.wish = hero.direction_to(found[0].body.motor.position)
			if _gap_between(found, hero) > NEARBY:
				_hero.wish_speed = _hero.motor.walk_speed
		_turn()
		if beast == null:
			beast = _charging(found)
			if beast != null:
				var at := beast.body.motor.position
				var spot := at.lerp(_hero.motor.position, 0.5)
				if as_tree:
					_stem(spot, 0.3)
					_trunks._seen_at = Vector2.INF
					solids = [_post(spot, 0.3, 15.0)]
				else:
					var turn := at.direction_to(_hero.motor.position).orthogonal().angle()
					var high := _trunks.walk_of(beast.body).hip * 0.9
					timber = _lay_log(spot, turn, 3.0, high)
					solids = timber.solids
				still = Still.new(beast.body)
		elif not is_instance_valid(beast.body) or since > 6.0:
			break
		elif beast.body.motor.position.distance_to(hero) < _trunks.walk_of(beast.body).length + 1.0:
			# Arrivée au joueur, c'est lui qui l'arrête.
			break
		else:
			since += FRAME
			deepest = maxf(deepest, _into(beast.body, solids, false))
			touched = touched or _trunks.walk_of(beast.body).by != null
			rounds = rounds or (timber != null and _goes_round(beast.body, timber))
			still.follow(FRAME)
		if i % 6 == 0:
			await process_frame
	var kind := "tree" if as_tree else "trunk"
	if beast == null:
		_check("species %d, a charge on a %s: none in %.0f s" % [species, kind, CHARGE_TIME], false)
		return false
	var how := "touched" if touched else ("gone round" if rounds else "not met")
	_check(
		(
			"species %d, a charge on a %s: %s, %.3f m in, still %.1f s"
			% [species, kind, how, maxf(deepest, 0.0), still.longest]
		),
		deepest < INTO and still.longest <= STUCK
	)
	return touched or rounds


# --- Un bout bouché ---


## Une craintive fuit le joueur, qui la suit ; un long tronc se couche devant elle, et un arbre, ou
## un second tronc en L, ferme le bout le plus proche. Ses ordres sont ceux de la règle des
## troupeaux, qui l'écarte quand elle n'avance plus. D'abord sans prévoir le tronc, sans verdict :
## ce que le détour d'avance ne doit pas empirer.
func _shuts() -> void:
	_populate(1000)
	for rank: float in [SMALLEST, LARGEST]:
		var species := _pick(rank, FEARFUL)
		var found: Array = []
		if species >= 0:
			found = await _call_up(species, _home, 1, _home + Vector2(6.0, 0.0))
		if found.is_empty():
			_check("a beast that flees, rank %.1f: %s" % [rank, _absent], false)
			continue
		var line := _open_line(found[0].body, 8.0, LONG * 0.5 + 1.0)
		if line == null:
			_check("an open place for a flight", false)
			continue
		for elbow: bool in [false, true]:
			for foresees: bool in [false, true]:
				_woods.pool.buckets = {}
				found = await _call_up(species, line.at, 1, line.at + line.way * 16.0)
				await _one_flight(species, found, elbow, foresees)
				_take_up()


## De combien le sol d'où l'on vient, à `back` mètres au plus, domine celui de cette place (m). D'un
## sol plus haut, un tronc de 0,9 hanche s'enjambe : l'essai ne dirait rien d'un bout bouché.
func _drop_to(at: Vector2, way: Vector2, back: float) -> float:
	var foot: float = _land.ground.height(at.x, at.y)
	var out := 0.0
	for k in 11:
		var p := at - way * back * k / 10.0
		out = maxf(out, _land.ground.height(p.x, p.y) - foot)
	return out


func _one_flight(species: int, found: Array, elbow: bool, foresees: bool) -> void:
	var title := (
		"species %d, flight, %s" % [species, "two trunks in an L" if elbow else "a tree at the end"]
	)
	if found.is_empty():
		_check("%s: %s" % [title, _absent], false)
		return
	var beast: OpenHerds.Beast = found[0]
	var body := beast.body
	var walk := _trunks.walk_of(body)
	var solids: Array = []
	var middle := Vector2.ZERO
	var way := Vector2.ZERO
	var still: Still = null
	var took := 0.0
	var against := 0.0
	var farthest := 0.0
	var under := 0.0
	var high: float = walk.hip * 0.9
	var deepest := 0.0
	var end := ""
	for i in int(FLIGHT / FRAME):
		_hero.wish = _hero.motor.position.direction_to(body.motor.position)
		_hero.wish_speed = _hero.motor.cruise_speed
		if not foresees and _trunks._rounds.has(body):
			_trunks._rounds[body].wait = INF
		_turn()
		if i % 6 == 0:
			await process_frame
		if not is_instance_valid(body):
			end = "gone"
			break
		var at := body.motor.position
		var flees: bool = beast.told.get("posture", 0) == FLEE
		if solids.is_empty():
			if not flees or body.motor.speed < body.motor.top_speed * 0.6:
				continue
			way = body.wish.normalized()
			var side := way.orthogonal()
			middle = at + way * (walk.snout + walk.girth + 5.0) - side * LONG * 0.3
			var tip := middle + side * LONG * 0.5
			var bend := tip - way * 2.4
			if _block_at(middle) == null or _block_at(bend) == null:
				continue
			high += _drop_to(middle + side * LONG * 0.3, way, walk.snout + walk.girth + 1.0)
			solids = _lay_log(middle, side.angle(), LONG, high).solids
			if elbow:
				solids.append_array(_lay_log(bend, way.angle(), 4.0, high).solids)
			else:
				_stem(tip + side * 0.5, 0.3)
				_trunks._seen_at = Vector2.INF
				solids.append(_post(tip + side * 0.5, 0.3, 15.0))
			still = Still.new(body, PACING)
			continue
		took += FRAME
		# Hors de la table du joueur, aucune règle ne la tient : l'essai ne dirait rien.
		farthest = maxf(farthest, at.distance_to(_trunks._seen_at))
		against += FRAME * int(walk.by != null)
		deepest = maxf(deepest, _into(body, solids, false))
		under = maxf(under, _under(body, solids))
		still.follow(FRAME)
		_trace(i, 12, body, middle, beast.told)
		if (at - middle).dot(way) > walk.girth + 1.0:
			end = "past it"
		elif at.distance_to(middle) > LONG + walk.length:
			end = "away from it"
		elif not flees:
			end = "calm again"
		if end != "":
			break
	if solids.is_empty():
		_check(title + ": she never fled", false)
		return
	var told := (
		"%s, %.2f m high: %s after %.1f s, %.1f s against a wood, %.1f s within %.1f m at most"
		% [title, high, end if end != "" else "still there", took, against, still.longest, PACING]
	)
	told += (
		", %.3f m in, belly %.3f m under its top, %.1f m from the table"
		% [deepest, under, farthest]
	)
	if foresees:
		_check(told, end != "" and still.longest <= STUCK and deepest < INTO)
	else:
		printerr("  told  without foreseeing, " + told)


# --- Un bois bas pris en descente ---


## Du sol où elle le touche, un bois est assez bas pour être enjambé ; au milieu du passage, le sol
## est descendu et il dépasse de loin la limite. Arrêtée là, elle serait repoussée en arrière,
## reviendrait, et ainsi de suite.
func _downs() -> void:
	_populate(1000)
	for rank: float in [SMALLEST, MIDDLING, LARGEST]:
		var species := _pick(rank)
		var found: Array = []
		if species >= 0:
			found = await _call_up(species, _home, 1, _home + Vector2(6.0, 0.0))
		if found.is_empty():
			_check("a beast of rank %.1f: %s" % [rank, _absent], false)
			continue
		var line := _slope_line(found[0].body)
		if line == null:
			_check("species %d: a slope steep enough for a low trunk" % species, false)
			continue
		for aslant: float in [0.0, ASLANT]:
			for posture: int in [WALK, FLEE]:
				if not await _step_down(species, line, posture, aslant, true):
					_take_up()
					await _step_down(species, line, posture, aslant, false)
				_take_up()


## Ce que le sol perd entre le contact et la fin du passage est le plus grand, à moins de 60 m, sur
## une pente de moins de `STEEPEST`.
func _slope_line(body: Creature) -> Line:
	var walk := _trunks.walk_of(body)
	var thick := _thick_of(walk)
	var touch: float = walk.snout + walk.girth + thick
	var leave: float = -walk.rump + walk.girth + thick
	var best: Line = null
	# Assez pour que le bois dépasse nettement ce que `HOLD` laissait passer.
	var most: float = walk.hip * (Rule.STRIDE * OpenTrunks.HOLD * 1.15 - LOW_SHARE)
	for k in 1681:
		var at := _home + Vector2(k % 41 - 20, k / 41 - 20) * 3.0
		if _block_at(at) == null:
			continue
		for turn in 8:
			var way := Vector2.from_angle(TAU * turn / 8.0)
			var before := at - way * touch
			var after := at + way * leave
			var level: float = _land.ground.height(before.x, before.y)
			var drop: float = level - _land.ground.height(after.x, after.y)
			if drop <= most:
				continue
			var line := Line.new()
			line.at = at
			line.way = way
			# De biais, il y a plus de bois à passer.
			line.wide = -walk.rump + (walk.girth + thick) / cos(ASLANT) + 0.3
			line.run = maxf(line.wide, walk.snout + (walk.girth + thick) / cos(ASLANT)) + 1.5
			line.begin = at - way * line.run
			if _is_open(line, walk.girth + 0.25, STEEPEST):
				most = drop
				best = line
	return best


func _thick_of(walk: OpenTrunks.Walk) -> float:
	return walk.hip * 0.4


## Le tronc en travers, à `aslant` près, haut comme il faut pour que son dessus soit, là où elle le
## touche d'abord, à `LOW_SHARE` hanche de ses pieds.
func _lay_low(line: Line, walk: OpenTrunks.Walk, aslant: float) -> Timber:
	var turn := line.way.orthogonal().rotated(aslant).angle()
	line.high = walk.hip
	var timber := _lay_log(line.at, turn, 5.0, line.high, _thick_of(walk))
	for k in int(line.run * 2.0 / 0.02):
		var at := line.begin + line.way * k * 0.02
		var rise := -INF
		for solid: WoodSolid in timber.solids:
			var deep := OpenTrunks._deepest(walk, solid, at, line.way, walk.snout, walk.rump).z
			if deep > 0.0:
				rise = maxf(rise, solid.top_at(at) - _land.ground.height(at.x, at.y))
		if is_finite(rise):
			line.high += LOW_SHARE * walk.hip - rise
			break
	_take_up()
	return _lay_log(line.at, turn, 5.0, line.high, _thick_of(walk))


## Faux si elle a pris d'avance un bout du tronc, sans le passer : rien n'est alors éprouvé, et la
## même course est à refaire sans ce détour (`foresees`).
func _step_down(species: int, line: Line, posture: int, aslant: float, foresees: bool) -> bool:
	var title := (
		"species %d, %s, down a slope%s"
		% [
			species,
			"walk" if posture == WALK else "flight",
			" at 40 degrees" if aslant > 0.0 else ""
		]
	)
	var hero := line.begin - line.way * 5.0 + line.way.orthogonal() * 3.0
	var found := await _call_up(species, line.begin, 1, hero)
	if found.is_empty():
		_check("%s: %s" % [title, _absent], false)
		return true
	var beast: OpenHerds.Beast = found[0]
	var body := beast.body
	var walk := _trunks.walk_of(body)
	var rounds := false
	var timber := _lay_low(line, walk, aslant)
	_orders[_herds._beasts.find_key(beast)] = {
		"heading": atan2(line.way.x, line.way.y),
		"pace": 1.0 if posture == FLEE else body.motor.walk_speed / body.motor.top_speed,
		"posture": posture,
		"strikes": false
	}
	await _set_off(beast, line.begin, line.way)
	var still := Still.new(body)
	var took := INF
	var farthest := -INF
	var back := 0.0
	var most := 0.0
	var deepest := 0.0
	var under := 0.0
	var against := 0.0
	for i in int(PATIENCE / FRAME):
		if not foresees:
			# Posé dès la première image, il ne cherche jamais de bout.
			var none := OpenTrunks.Round.new()
			none.wait = INF
			_trunks._rounds[body] = none
		_turn()
		rounds = rounds or _trunks._rounds.has(body) and _trunks._rounds[body].under_way
		var at := body.motor.position
		var gone := (at - line.at).dot(line.way)
		farthest = maxf(farthest, gone)
		back = maxf(back, farthest - gone)
		for solid: WoodSolid in timber.solids:
			if (
				OpenTrunks._deepest(walk, solid, at, body.motor.forward(), walk.snout, walk.rump).z
				> 0.0
			):
				most = maxf(most, solid.top_at(at) - body.motor.height)
		deepest = maxf(deepest, _into(body, timber.solids, false, true))
		under = maxf(under, _under(body, timber.solids))
		against += FRAME * int(walk.by != null)
		still.follow(FRAME)
		_trace(i, 12, body, line.at)
		if gone > line.wide:
			took = i * FRAME
			break
		if i % 6 == 0:
			await process_frame
	var told := (
		"%s: a trunk %.2f m high, %.2f m over her feet at most for a limit of %.2f, %.2f m thick; "
		% [title, line.high, most, Rule.STRIDE * walk.hip, _thick_of(walk) * 2.0]
	)
	told += (
		"%s, %.2f m back, %.1f s against it, still %.1f s, %.3f m in, belly %.3f m under its top"
		% [
			"%.1f s" % took if is_finite(took) else "never past it",
			back,
			against,
			still.longest,
			deepest,
			under
		]
	)
	if foresees and rounds and most == 0.0 and is_finite(took):
		printerr("  told  she goes round it, run again without foreseeing: " + told)
		return false
	# Un bois qui ne dépasse pas ce que `HOLD` laissait passer ne dirait rien. De biais, le tronc
	# descend avec elle : il suffit qu'il dépasse la limite, c'est un morceau voisin qui l'arrêterait.
	var enough: float = Rule.STRIDE * walk.hip * (1.0 if aslant > 0.0 else OpenTrunks.HOLD)
	var passes := is_finite(took) and against == 0.0 and back < 0.1 and still.longest <= STUCK
	_check(told, passes and deepest < INTO and most > enough)
	return true
