extends "res://world/open_herd_wood_rushes.gd"
## Les bêtes que le joueur ne voit pas encore, et celles qui s'arrêtent contre un bois : parties
## `hidden` et `face` de `open_herd_wood_proof.gd`.

const LivingSkin := preload("res://creature/scripts/living_skin.gd")
## De quoi voir venir une bête cachée, puis la voir paraître (s).
const LURK := 3.0
const SHOWN := 3.0
## Ce qu'une bête arrêtée peut encore glisser, son élan compris (m).
const HELD := 0.3
## De combien elle peut ne pas faire face au joueur (rad).
const ASKEW := deg_to_rad(10.0)
const PACK := 8

var _blows := 0


func _hiddens() -> void:
	_populate(1000)
	_herds.struck.connect(func(_species: int, _id: int) -> void: _blows += 1)
	var species := _pick(LARGEST, FIERCE)
	var found: Array = []
	if species >= 0:
		found = await _call_up(species, _home, 1, _home + Vector2(20.0, 0.0))
	var line: Line = null
	if not found.is_empty():
		line = _open_line(found[0].body, 8.0, 6.0)
	if line == null:
		_check("an open place for a hidden beast: %s" % _absent, false)
		return
	_woods.pool.buckets = {}
	await _lurk(species, line, "in the player's sight", CHARGE)
	await _lurk(species, line, "against the player", CHARGE)
	await _lurk(species, line, "her down still growing", CHARGE)
	await _lurk(species, line, "no place in the wood", CHARGE)
	await _lurk(species, line, "no place in the wood", WALK)
	await _pack(species, line)
	_look_from(Vector3(0.0, 500.0, 0.0), Vector3(0.0, 500.0, -1.0))


## Une bête cachée à qui la règle dit de courir au joueur, et de frapper à chaque pas. `why` : ce
## qui l'empêche de se montrer. Le temps d'être vue n'est pas suspendu (`at_once`).
func _lurk(species: int, line: Line, why: String, posture: int) -> void:
	var title := "%s, %s" % [why, "walk" if posture == WALK else "charge"]
	var found := await _call_up(species, line.at, 1, line.at + line.way * 14.0)
	if found.is_empty():
		_check("%s: %s" % [title, _absent], false)
		return
	var beast: OpenHerds.Beast = found[0]
	var body := beast.body
	var heading := atan2(line.way.x, line.way.y)
	_target = _hero.motor.position
	_orders[_herds._beasts.find_key(beast)] = {
		"heading": heading, "pace": 1.0, "posture": posture, "strikes": true
	}
	body.move_to(line.at, heading)
	beast.stance.fit(body)
	beast.unseen = true
	body.visible = false
	_herds.at_once = 0.0
	var eye := _eye_over(line.at + line.way.orthogonal() * 9.0)
	var her := _eye_over(line.at)
	_look_from(eye, her if "sight" in why else eye * 2.0 - her)
	if "against" in why:
		_hero.move_to(line.at + line.way * 0.2, heading)
	elif "wood" in why:
		_grove(line.at, 9.0, _trunks.walk_of(body).girth)
	elif "down" in why:
		beast.downy = true
		LivingSkin._sowing["proof"] = null
	var blows := 0
	var went := 0.0
	var hid := true
	for i in int(LURK / FRAME):
		blows += _hidden_blows(beast)
		hid = hid and beast.unseen
		went = maxf(went, body.motor.position.distance_to(line.at))
		if i % 2 == 0:
			await process_frame
	# Plus rien ne la retient : elle se montre, sans frapper à cette image-là.
	LivingSkin._sowing.erase("proof")
	_woods.pool.buckets = {}
	_look_from(eye, eye * 2.0 - her)
	_hero.move_to(line.at + line.way * 14.0, heading)
	var since := Time.get_ticks_msec()
	while beast.unseen and Time.get_ticks_msec() - since < SHOWN * 1000.0:
		blows += _hidden_blows(beast)
		await process_frame
	var free := "wood" in why and posture == WALK
	_check(
		(
			"hidden, %s: hidden all along %s, %d blows, %.2f m away, then shows %s"
			% [title, hid, blows, went, not beast.unseen]
		),
		blows == 0 and not beast.unseen and (went > 1.0 if free else hid and went < HELD)
	)
	_target = Vector2.INF


## Un tour ; les coups partis si elle était cachée quand il a commencé.
func _hidden_blows(beast: OpenHerds.Beast) -> int:
	var hidden := beast.unseen
	_blows = 0
	_turn()
	return _blows if hidden else 0


## Huit bêtes sans place libre : d'abord à naître, puis cachées toutes à la même image. Chaque
## recherche essaie des centaines de places : une par image, et chacune a son tour.
func _pack(species: int, line: Line) -> void:
	_orders.clear()
	_herds.clear()
	await _put(_hero, line.at + line.way * 25.0, line.way)
	_grove(line.at, 20.0, 0.3)
	_species = species
	_spot = line.at
	_turn()
	_herds._sim.call("summon", species, _herds._to_world(line.at), PACK)
	_herds.at_once = 1.0e9
	var most := 0
	var tried := {}
	var since := Time.get_ticks_msec()
	while tried.size() < PACK and Time.get_ticks_msec() - since < 40000:
		most = maxi(most, _searches(tried))
		await process_frame
	for i in 90:
		most = maxi(most, _searches(tried))
		await process_frame
	_check(
		(
			"%d of %d unborn without a place: %d searches at most in a turn"
			% [tried.size(), PACK, most]
		),
		tried.size() == PACK and most == 1
	)
	_woods.pool.buckets = {}
	since = Time.get_ticks_msec()
	var here: Array = []
	while here.size() < PACK and Time.get_ticks_msec() - since < 20000:
		_turn()
		await process_frame
		here = _herds._beasts.values().filter(
			func(beast: OpenHerds.Beast) -> bool: return beast.placed and not beast.unseen
		)
	_grove(line.at, 20.0, 0.3)
	for beast: OpenHerds.Beast in here:
		beast.unseen = true
		beast.body.visible = false
		beast.barred = 0
	most = 0
	tried = {}
	for i in 90:
		most = maxi(most, _searches(tried))
		await process_frame
	_check(
		(
			"%d of %d hidden without a place: %d searches at most in a turn"
			% [tried.size(), PACK, most]
		),
		here.size() == PACK and tried.size() == PACK and most == 1
	)
	_herds.at_once = 0.0


## Un tour ; combien de places y ont été cherchées, et `tried` retient pour qui.
func _searches(tried: Dictionary) -> int:
	var before := _trunks.sought
	_turn()
	for id: int in _herds._beasts:
		if _herds._beasts[id].barred > 0:
			tried[id] = true
	return _trunks.sought - before


## Des arbres si serrés sur `wide` mètres qu'un corps large de deux fois `girth` n'y tient pas.
func _grove(at: Vector2, wide: float, girth: float) -> void:
	_woods.pool.buckets = {}
	var gap := maxf(girth, 0.3) * 1.2
	var count := ceili(wide / gap)
	for x in range(-count, count + 1):
		for y in range(-count, count + 1):
			if Vector2(x, y).length() <= count:
				_stem(at + Vector2(x, y) * gap, 0.1)
	_trunks._seen_at = Vector2.INF


func _eye_over(at: Vector2) -> Vector3:
	return Vector3(at.x, _land.ground.height(at.x, at.y) + 1.5, at.y)


func _look_from(eye: Vector3, to: Vector3) -> void:
	root.get_viewport().get_camera_3d().look_at_from_position(eye, to)


# --- Face au joueur ---


## Une bête va jusqu'au bois, s'y arrête et annonce sa charge : le joueur est de l'autre côté, droit
## devant elle ou de biais. Elle le regarde, sans prendre le fil du bois ni trembler.
func _faces() -> void:
	_populate(1000)
	for rank: float in [SMALLEST, LARGEST]:
		var species := _pick(rank, FIERCE)
		var found: Array = []
		if species >= 0:
			found = await _call_up(species, _home, 1, _home + Vector2(20.0, 0.0))
		var line: Line = null
		if not found.is_empty():
			line = _open_line(found[0].body, 8.0, 6.0)
		if line == null:
			_check("a beast that threatens, rank %.1f: %s" % [rank, _absent], false)
			continue
		_woods.pool.buckets = {}
		for as_tree: bool in [false, true]:
			for off: float in [0.0, 4.0]:
				await _one_face(species, line, as_tree, off)
				_take_up()
				_woods.pool.buckets = {}


func _one_face(species: int, line: Line, as_tree: bool, off: float) -> void:
	var title := "species %d against a %s" % [species, "tree" if as_tree else "trunk"]
	var hero := line.at + line.way * 7.0 + line.way.orthogonal() * off
	var found := await _call_up(species, line.begin, 1, hero)
	if found.is_empty():
		_check("%s: %s" % [title, _absent], false)
		return
	var beast: OpenHerds.Beast = found[0]
	var body := beast.body
	var walk := _trunks.walk_of(body)
	if as_tree:
		_stem(line.at, 0.3)
		_trunks._seen_at = Vector2.INF
	else:
		_lay_log(line.at, line.way.orthogonal().angle(), 4.0, walk.hip * 0.9)
	var id: int = _herds._beasts.find_key(beast)
	_orders[id] = {"pace": body.motor.walk_speed / body.motor.top_speed, "posture": WALK}
	_orders[id].merge({"heading": atan2(line.way.x, line.way.y), "strikes": false})
	await _set_off(beast, line.at - line.way * (walk.snout + walk.girth + 2.0), line.way)
	walk = _trunks.walk_of(body)
	var met := false
	for i in int(PATIENCE / FRAME):
		_turn()
		met = walk.by != null
		if met:
			break
	_orders[id] = {"pace": 0.0, "posture": THREATEN, "strikes": false, "heading": 0.0}
	_target = _hero.motor.position
	var worst := 0.0
	var least := INF
	var most := -INF
	for i in int(4.0 / FRAME):
		_turn()
		if i % 6 == 0:
			await process_frame
		if i * FRAME < 2.5:
			continue
		var to := _target - body.motor.position
		var askew := angle_difference(atan2(to.x, to.y), body.motor.heading)
		worst = maxf(worst, absf(askew))
		least = minf(least, askew)
		most = maxf(most, askew)
	_target = Vector2.INF
	_check(
		(
			"%s, player %.0f m aside: met %s, faces him to %.0f degrees, shakes %.1f, against it %s"
			% [title, off, met, rad_to_deg(worst), rad_to_deg(most - least), walk.by != null]
		),
		met and worst < ASKEW
	)
