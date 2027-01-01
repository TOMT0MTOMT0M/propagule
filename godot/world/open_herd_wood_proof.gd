extends "res://world/open_herd_wood_hidden.gd"
## Preuve que les bêtes des troupeaux ne traversent ni tronc couché, ni souche, ni arbre
## (`docs/specs/048-les-troupeaux-et-les-bois-couches.md`), sans affichage.
##
##   godot --headless --path godot --script res://world/open_herd_wood_proof.gd -- --unseen=all
##     (`--cut=beasts` : les bêtes ne reçoivent pas les bois, comme avant ; la preuve doit alors
##     échouer ; `--cut=return` : la bête séparée des siennes reste où elle est, `apart` doit
##     échouer ; `--time` : ce que coûtent 24 bêtes en bois serré, et rien d'autre)
##
## Vrais : le relief, le sous-bois, les troncs, `open_herds.gd`, la règle des troupeaux et les corps
## de la faune de ce monde. D'essai : une hêtraie serrée, et le joueur, que la preuve pose et mène.
## Rend `HERD WOOD: PASS` ou `HERD WOOD: FAIL …`. `--part=` : `line` (quatre bêtes menées droit sur
## un tronc, une souche, un arbre, au pas et en fuite), `long` (un long tronc entre une bête et son
## but, puis une proie qui n'est pas derrière lui), `apart` (une bête séparée des siennes par ce
## tronc), `charge` (de vraies charges, un bois mis en travers), `shut` (de vraies fuites vers un
## long tronc dont un bout est bouché), `down` (un bois bas pris en descente), `wake` (cent réveils
## en forêt), `herd` (un groupe entier qui fuit puis charge ; avec `--cut=fresh`, dans la faune que
## les parties d'avant ont laissée), `same` (ce que la règle saute n'aurait rien fait), `hidden`
## (une bête cachée ne frappe pas et n'approche pas, huit ne cherchent pas leur place à la même
## image), `face` (arrêtée contre un bois, elle regarde le joueur). Les trois premières posent un
## tronc d'essai quand le sous-bois n'en a aucun à la taille de la bête.


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	await _build()
	await _open()
	var asked := OS.get_cmdline_user_args()
	if "--time" in asked:
		await _cost()
		quit()
		return
	var parts := PackedStringArray(
		[
			"line",
			"long",
			"apart",
			"charge",
			"shut",
			"down",
			"wake",
			"herd",
			"same",
			"hidden",
			"face"
		]
	)
	for argument in asked:
		if argument.begins_with("--part="):
			parts = argument.trim_prefix("--part=").split(",")
	for part in parts:
		match part:
			"line":
				await _lines()
			"long":
				_sweep()
				await _longs()
				_unsweep()
			"apart":
				_sweep()
				await _aparts()
				_unsweep()
			"charge":
				_sweep()
				await _charges()
				_unsweep()
			"shut":
				_sweep()
				await _shuts()
				_unsweep()
			"down":
				_sweep()
				await _downs()
				_unsweep()
			"same":
				await _sames()
			"hidden":
				_sweep()
				await _hiddens()
				_unsweep()
			"face":
				_sweep()
				await _faces()
				_unsweep()
			"wake":
				await _wakes()
			"herd":
				await _herd()
			_:
				_bad.append("no part is named " + part)
	var told := "PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)
	print("HERD WOOD: %s %s" % [" ".join(parts), told])
	quit()


# --- Droit dessus ---


func _lines() -> void:
	for fauna: Array in FAUNAS:
		_populate(fauna[0])
		var species := _pick(fauna[1])
		var found: Array = []
		if species >= 0:
			found = await _call_up(species, _home, 1, _home + Vector2(6.0, 0.0))
		if found.is_empty():
			_check("a beast of rank %.1f for a player of %d" % [fauna[1], fauna[0]], false)
			continue
		var beast: OpenHerds.Beast = found[0]
		var mass: float = beast.body.motor.mass
		var walk := _trunks.walk_of(beast.body)
		printerr(
			(
				"  beast: species %d, %.1f kg, hip %.2f m, %.2f m long, %.2f m to each side"
				% [species, mass, walk.hip, walk.length, walk.girth]
			)
		)
		# Le bois seul : rien d'autre ne doit l'arrêter.
		_clear_trees()
		_trunks._seen_at = Vector2.INF
		var lines := {}
		for kind: String in ["trunk", "stump", "low trunk"]:
			lines[kind] = _wood_line(beast.body, kind)
		lines["tree"] = _tree_line(beast.body)
		_trunks.forget(beast.body)
		for kind: String in lines:
			if lines[kind] == null:
				_check("%s in the way of %.0f kg" % [kind, mass], false)
				continue
			_woods.pool.buckets = {}
			if kind == "tree":
				_stem(lines[kind].at, 0.3)
			for posture: int in [WALK, FLEE]:
				await _send(species, lines[kind], kind, posture)
			_take_up()
		if lines["tree"] != null:
			await _squeeze(species, lines["tree"])
		_woods.pool.buckets = _trees


## Un bois du sous-bois qui arrête cette bête (`low trunk` : qu'elle enjambe), le plus haut. Aucun à
## sa taille : on en pose un. Un bois qui ne dirait rien de la règle ne passe jamais pour un succès.
func _wood_line(body: Creature, kind: String) -> Line:
	var low := kind == "low trunk"
	var wanted := Rule.Case.STEPPED if low else Rule.Case.STOPPED
	var line := _line(body, kind.trim_prefix("low "), PI * 0.5, wanted)
	if line != null:
		return line
	var walk := _trunks.walk_of(body)
	line = _open_line(body, 0.9, 2.5)
	if line != null:
		var long := Understory.PART if kind == "stump" else 4.0
		# Sous une toute petite patte, deux centimètres de sol changent la réponse : plus bas encore.
		for share: float in [0.4, 0.3, 0.2] if low else [0.9]:
			line.timber = _lay_log(line.at, PI * 0.5, long, walk.hip * share)
			# Posé ici pour être pesé ; `_send` le repose.
			_take_up()
			if _weigh(line, walk) and line.case == wanted:
				printerr("  a %s is laid: none of the wood's fits this beast" % kind)
				return line
	return null


## La règle des bêtes, sur tous les morceaux du bois que la traversée touche : un seul plus haut que
## `STRIDE` de la hanche l'arrête. Faux près de cette limite, où la pente déciderait.
func _weigh(line: Line, walk: RefCounted) -> bool:
	var girth: float = walk.girth
	var limit: float = walk.hip * Rule.STRIDE
	var snout: float = walk.snout
	# Le plus haut des morceaux, au moins haut de ses deux contacts, puis au plus haut.
	var sure := 0.0
	var most := 0.0
	line.solid = null
	for solid in line.timber.solids:
		var off := solid.at - line.begin
		var room := solid.reach + girth
		if absf(off.dot(line.way.orthogonal())) > room:
			continue
		for k in 61:
			var p := line.begin + line.way * (off.dot(line.way) + room * (k / 30.0 - 1.0))
			if Rule.edge(solid, p).z > girth:
				continue
			# Son museau touche quand elle est encore plus loin, sur un autre sol.
			var here := _rise(solid, p)
			var early := _rise(solid, p - line.way * snout)
			most = maxf(most, maxf(here, early))
			if line.solid == null or minf(here, early) > sure:
				sure = minf(here, early)
				line.solid = solid
				line.high = here
			break
	var stops := sure > limit * 1.15
	line.case = Rule.Case.STOPPED if stops else Rule.Case.STEPPED
	return line.solid != null and (stops or most < limit * 0.85)


## Le dessus d'un bois, vu du sol d'un corps qui est là (m).
func _rise(solid: WoodSolid, at: Vector2) -> float:
	return solid.top_at(at) - _land.ground.height(at.x, at.y)


## Un arbre seul, sur une place dégagée : un faux bois d'un seul solide.
func _tree_line(body: Creature) -> Line:
	var line := _open_line(body, 0.9, _trunks.walk_of(body).girth + 0.6)
	if line == null:
		return null
	line.solid = _post(line.at, 0.3, 15.0)
	line.case = Rule.Case.STOPPED
	line.high = 15.0
	line.timber.at = line.at
	line.timber.solids.append(line.solid)
	return line


## Mise entre deux fûts plus serrés qu'elle, au repos puis au pas : elle doit en sortir, et rester
## dehors. Vu en fuite, une fois sur cinq : chaque fût la repoussait dans l'autre, des secondes.
func _squeeze(species: int, line: Line) -> void:
	_woods.pool.buckets = {}
	var found := await _call_up(species, line.at, 1, line.at - line.way * 6.0)
	if found.is_empty():
		_check("squeezed: " + _absent, false)
		return
	var beast: OpenHerds.Beast = found[0]
	var body := beast.body
	var walk := _trunks.walk_of(body)
	var solids: Array[Obstacles.Solid] = []
	for hand: float in [1.0, -1.0]:
		var thin := 0.15
		var wide := thin * OpenTrunks.FLARE + walk.girth - SQUEEZE
		var at := line.at + (line.way.orthogonal() * wide + line.way * 0.05) * hand
		_stem(at, thin)
		solids.append(_post(at, thin, 7.0))
	_trunks._seen_at = Vector2.INF
	for pace: float in [0.0, body.motor.walk_speed / body.motor.top_speed]:
		var heading := atan2(line.way.x, line.way.y)
		_orders[_herds._beasts.find_key(beast)] = {
			"heading": heading, "pace": pace, "posture": WALK, "strikes": false
		}
		body.move_to(line.at, heading)
		body.body.walk_on(_land.ground.source, _land.ground.anchor)
		beast.stance.fit(body)
		var free := INF
		for i in int(6.0 / FRAME):
			_turn()
			if _into(body, solids, false) > INTO:
				free = INF
			elif free == INF:
				free = i * FRAME
			if i % 6 == 0:
				await process_frame
		_check(
			(
				"squeezed between two trees, %.0f kg, %s: %s"
				% [
					body.motor.mass,
					"at rest" if pace == 0.0 else "walking",
					"free for good after %.1f s" % free if free < INF else "still in one after 6 s"
				]
			),
			free < 1.5
		)


func _send(species: int, line: Line, kind: String, posture: int) -> void:
	if line.timber.title == &"trunk_laid" and _laid.is_empty():
		var high := line.timber.solids[0].top - line.timber.solids[0].base
		line.timber = _lay_log(line.at, PI * 0.5, line.timber.half * 2.0, high)
	# Derrière elle, et de côté : il ne la gêne pas, et les bois autour de lui sont rangés.
	var hero := line.begin - line.way * 5.0 + line.way.orthogonal() * 3.0
	var found := await _call_up(species, line.begin, 1, hero)
	var title := "%s, %s" % [kind, {WALK: "walk", FLEE: "flight"}[posture]]
	if found.is_empty():
		_check(title + ": " + _absent, false)
		return
	var beast: OpenHerds.Beast = found[0]
	var body := beast.body
	var heading := atan2(line.way.x, line.way.y)
	var pace := 1.0
	if posture == WALK:
		pace = body.motor.walk_speed / body.motor.top_speed
	_orders[_herds._beasts.find_key(beast)] = {
		"heading": heading, "pace": pace, "posture": posture, "strikes": false
	}
	body.move_to(line.begin, heading)
	body.body.walk_on(_land.ground.source, _land.ground.anchor)
	beast.stance.fit(body)
	var deepest := -INF
	var head := -INF
	var under := 0.0
	var where := ""
	var touched := false
	var rounds := false
	var took := INF
	var still := Still.new(body)
	for i in int(PATIENCE / FRAME):
		_turn()
		var deep := _into(body, line.timber.solids, false)
		if deep > maxf(deepest, 0.02):
			where = _say_where(body, line)
		deepest = maxf(deepest, deep)
		head = maxf(head, _into(body, line.timber.solids, true))
		under = maxf(under, _under(body, line.timber.solids))
		var walk := _trunks.walk_of(body)
		touched = touched or walk.by != null
		rounds = rounds or _goes_round(body, line.timber)
		still.follow(FRAME)
		if (body.motor.position - line.at).dot(line.way) > line.wide:
			took = i * FRAME
			break
		if i % 6 == 0:
			await process_frame
	var past := (body.motor.position - line.at).dot(line.way)
	var told := (
		"%s, %.0f kg, %.1f m/s: %.2f m high, %s; %s, %.2f m past it"
		% [
			title,
			body.motor.mass,
			pace * body.motor.top_speed,
			line.high,
			CASES[line.case],
			"%.1f s" % took if is_finite(took) else "never",
			past
		]
	)
	told += (
		", trunk %.3f m in (head %.3f), belly %.3f m under its top, still %.1f s%s"
		% [
			maxf(deepest, 0.0),
			maxf(head, 0.0),
			under,
			still.longest,
			", touched" if touched else (", seen ahead and gone round" if rounds else "")
		]
	)
	told += where
	# Un bois qui doit arrêter et que le corps n'a ni touché ni contourné d'avance ne prouve rien.
	var met := (touched or rounds) == (line.case == Rule.Case.STOPPED)
	_check(told, is_finite(took) and deepest < INTO and still.longest <= STUCK and met)


# --- Séparée des siennes ---


## Il n'y a pas de petits dans les troupeaux : un groupe est d'une seule espèce, à un seul gabarit.
## À défaut, une bête d'un groupe de sociables, mise derrière un long tronc qui l'arrête : la règle
## des troupeaux, seule, doit la ramener aux siennes. D'abord sans le tronc, pour comparer.
func _aparts() -> void:
	_populate(1000)
	var scenes := [
		[SMALLEST, FEARFUL], [LARGEST, FEARFUL], [SMALLEST, SOCIABLE], [LARGEST, SOCIABLE]
	]
	for scene: Array in scenes:
		var judged: bool = scene[1] == FEARFUL
		# Une règle coupée ne se juge que sur celles qui ont un verdict.
		if not judged and _is_cut():
			continue
		var species := _pick(scene[0], scene[1])
		var found: Array = []
		if species >= 0:
			found = await _call_up(species, _home, 1, _home + Vector2(6.0, 0.0))
		if found.is_empty():
			_check("a beast to part from hers, rank %.1f: %s" % [scene[0], _absent], false)
			continue
		var recall := _recall(species)
		# Du tronc à elle, pour qu'elle parte d'`AWAY` fois le rappel ; sa place est `NEST` derrière.
		var back := maxf(6.0, AWAY * recall + 0.5 - NEST)
		var line := _open_line(found[0].body, back, LONG * 0.5 + 1.0)
		if line == null:
			_check("an open place for a herd", false)
			continue
		var bare := await _come_back(species, line, back, recall, false, judged)
		var laid := await _come_back(species, line, back, recall, true, judged)
		if judged:
			printerr(
				"  species %d: the trunk costs her %.1f s on the way back" % [species, laid - bare]
			)


## Le temps du retour (s), `INF` sans retour. Elle est rentrée quand la règle la dit chez elle : à
## moins de `recall` de sa place, et du même côté du tronc que les siennes. Sans `judged`, on écrit
## où elle finit, sans verdict : une sociable va voir le joueur, et la règle des troupeaux refait le
## groupe là, parfois de l'autre côté du tronc.
func _come_back(
	species: int, line: Line, away: float, recall: float, laid: bool, judged: bool
) -> float:
	var side := line.way.orthogonal()
	var title := "a long trunk between" if laid else "nothing between"
	# Le groupe se pose autour de ce point, la première 2,5 m plus près du tronc (`summon`).
	var middle := line.at + line.way * (NEST + 2.5)
	# Le joueur immobile à plus de 14 m : aucune craintive ne le remarque. À moins de 20 m, la règle
	# des bois joue.
	var found := await _call_up(species, middle, 5, line.at + side * 18.0)
	if found.size() < 5:
		_check("species %d, %s: no group of five, %s" % [species, title, _absent], false)
		return INF
	# La première du groupe : sa place est le coin même où il broute, sans décalage de rang.
	var ids: Array = _herds._beasts.keys().filter(func(id: int) -> bool: return id % 8 == 0)
	var lone: OpenHerds.Beast = _herds._beasts[ids[0]]
	var body := lone.body
	var others := found.filter(func(beast: OpenHerds.Beast) -> bool: return beast != lone)
	var solids: Array = []
	if laid:
		solids = _lay_log(line.at, side.angle(), LONG, _trunks.walk_of(body).hip * 0.9).solids
	var place := line.at + line.way * NEST
	body.move_to(line.at - line.way * away, atan2(line.way.x, line.way.y))
	body.body.walk_on(_land.ground.source, _land.ground.anchor)
	lone.stance.fit(body)
	if "--cut=return" in OS.get_cmdline_user_args():
		_orders[ids[0]] = {"pace": 0.0}
	var deepest := 0.0
	var back := INF
	var still := Still.new(body)
	var start := minf(body.motor.position.distance_to(place), _gap_home(body, others))
	var end := start
	for i in int((ALONE if judged else WATCHED) / FRAME):
		_turn()
		if not is_instance_valid(body):
			break
		deepest = maxf(deepest, _into(body, solids, false))
		still.follow(FRAME)
		end = _gap_home(body, others)
		_trace(i, 180, body, line.at, lone.told)
		if is_inf(back) and end < recall and _is_beside(body, others, line):
			back = i * FRAME
			if judged:
				break
		if i % 6 == 0:
			await process_frame
	if not judged:
		printerr(
			(
				"  told  species %d, %s: ends %.1f m from her place, called back beyond %.1f m, %s; %.3f m in"
				% [
					species,
					title,
					end,
					recall,
					"on her side" if _is_beside(body, others, line) else "on the other side",
					deepest
				]
			)
		)
		_take_up()
		return back
	_check(
		(
			(
				"species %d, apart from hers, %s: %.1f m away, called back beyond %.1f m, %s, "
				% [
					species,
					title,
					start,
					recall,
					(
						"back after %.1f s" % back
						if is_finite(back)
						else "never back, %.1f m away" % end
					)
				]
			)
			+ "%.3f m in, still %.1f s" % [deepest, still.longest]
		),
		start >= AWAY * recall and is_finite(back) and deepest < 0.0005 and still.longest <= STUCK
	)
	_take_up()
	return back


# --- Cent réveils ---


## Des groupes s'éveillent partout dans la hêtraie, un sur trois droit sur un tronc couché ; puis
## chaque bête se cache, et se remontre dans un arbre.
func _wakes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var seen := 0
	var inside := 0
	var worst := 0.0
	var again := 0
	var still_in := 0
	var skipped := {}
	var absent := 0
	var moved := 0.0
	var kinds: Array[int] = [_pick(SMALLEST), _pick(LARGEST)]
	var turn := 0
	while seen < WAKES and turn < 40:
		turn += 1
		var at := _home + Vector2(rng.randf_range(-80, 80), rng.randf_range(-80, 80))
		if turn % 3 == 0:
			at = _timbers[rng.randi() % _timbers.size()].at
		if _land.ground.height(at.x, at.y) < 0.5 or at.distance_to(_home) > 110.0:
			continue
		_orders.clear()
		_herds.clear()
		await _put(_hero, at + Vector2(12.0, 0.0), Vector2.RIGHT)
		_species = kinds[turn % 2]
		_spot = at
		_turn()
		_herds._sim.call("summon", _species, _herds._to_world(at), 8)
		_herds.at_once = 60.0
		var known := {}
		var since := Time.get_ticks_msec()
		while known.size() < 8 and Time.get_ticks_msec() - since < (30000 if turn < 3 else 8000):
			_turn()
			for id: int in _herds._beasts:
				var beast: OpenHerds.Beast = _herds._beasts[id]
				if not beast.placed or known.has(id):
					continue
				var motor := beast.body.motor
				var deep := _stands_in(beast.body, motor.position, motor.heading)
				known[id] = motor.position
				seen += 1
				inside += int(deep > 0.02)
				worst = maxf(worst, deep)
				moved = maxf(moved, motor.position.distance_to(_herds._to_local(beast.told["at"])))
			await process_frame
		absent += 8 - known.size()
		# Hors de vue, elle a marché dans un arbre ; elle ne se remontre pas dedans.
		for id: int in known:
			var beast: OpenHerds.Beast = _herds._beasts.get(id)
			if beast == null:
				skipped["asleep since"] = skipped.get("asleep since", 0) + 1
				continue
			var trees: PackedVector3Array = _woods.obstacles(beast.body.motor.position, 8.0)
			if trees.is_empty():
				skipped["no tree by her"] = skipped.get("no tree by her", 0) + 1
				continue
			beast.unseen = true
			beast.body.visible = false
			beast.body.move_to(Vector2(trees[0].x, trees[0].y), beast.body.motor.heading)
			beast.stance.fit(beast.body)
			# À l'horloge, comme la recherche d'une place (`CROWDED`).
			var hidden := Time.get_ticks_msec()
			while beast.unseen and Time.get_ticks_msec() - hidden < 1500:
				_turn()
				await process_frame
				if not is_instance_valid(beast.body):
					break
			if not is_instance_valid(beast.body):
				skipped["asleep since"] = skipped.get("asleep since", 0) + 1
				continue
			if beast.unseen:
				var why := _why_hidden(beast)
				skipped[why] = skipped.get(why, 0) + 1
				continue
			again += 1
			var motor := beast.body.motor
			still_in += int(_stands_in(beast.body, motor.position, motor.heading) > 0.05)
	_check(
		(
			"%d beasts wake in the wood, %d in a solid (%.2f m at worst), moved %.1f m, %d never came"
			% [seen, inside, maxf(worst, 0.0), moved, absent]
		),
		seen >= WAKES and inside == 0
	)
	var left := 0
	for why: String in skipped:
		left += skipped[why]
	_check(
		(
			"%d of %d show again after a walk unseen, %d in a solid; the others: %s"
			% [again, seen, still_in, skipped]
		),
		again >= seen * 0.9 and still_in == 0 and again + left == seen
	)


# --- Un groupe entier ---


## Huit bêtes menées par la règle seule : le joueur leur court dessus à travers le bois, deux fois ;
## puis des bêtes qui attaquent, dont il s'éloigne.
func _herd() -> void:
	# Les groupes appelés par les parties d'avant restent dans la règle, sans corps : ceux qui
	# pressent le joueur prendraient les deux places de la règle 25.
	if "--cut=fresh" not in OS.get_cmdline_user_args():
		_populate(1000)
	var fleeing := _pick(MIDDLING)
	var fierce := _pick(LARGEST, FIERCE, true)
	for scene: Array in [["flight", fleeing], ["charge", fierce]]:
		var title: String = scene[0]
		var at := _densest()
		var found: Array = []
		if scene[1] >= 0:
			found = await _call_up(scene[1], at, 8, at + Vector2(16.0, 0.0))
		if found.is_empty():
			_check("a group for a %s" % title, false)
			continue
		var mass: float = found[0].body.motor.mass
		var stills: Array[Still] = []
		for beast: OpenHerds.Beast in found:
			stills.append(Still.new(beast.body))
		var deepest := -INF
		var frames := 0
		var inside := 0
		var near := 0
		# Depuis combien d'images la règle tient chaque bête sans interruption.
		var held: Array[int] = []
		held.resize(found.size())
		var postures := {}
		var path := 0.0
		_elsewhere = 0
		for i in int(30.0 / FRAME):
			var middle := Vector2.ZERO
			for beast: OpenHerds.Beast in found:
				if is_instance_valid(beast.body):
					middle += beast.body.motor.position / found.size()
			var to := middle - _hero.motor.position
			_hero.wish = to.normalized()
			_hero.wish_speed = _hero.motor.cruise_speed
			_turn()
			path += _hero.motor.speed * FRAME
			for k in found.size():
				var beast: OpenHerds.Beast = found[k]
				if not is_instance_valid(beast.body) or not beast.placed or beast.unseen:
					continue
				var posture: int = beast.told["posture"]
				postures[posture] = postures.get(posture, 0) + 1
				var place: Vector2 = beast.body.motor.position
				var far: float = place.distance_to(_trunks._seen_at)
				held[k] = held[k] + 1 if far < OpenTrunks.AROUND else 0
				if place.distance_to(_hero.motor.position) > OpenTrunks.AROUND - 4.0:
					continue
				near += 1
				stills[k].follow(FRAME)
				if i % 3 == 0:
					var deep := _into(beast.body, _wood_by(place, 5.0), false)
					frames += 1
					inside += int(deep > INTO)
					deepest = maxf(deepest, deep)
					if deep > INTO:
						_say_inside(beast.body, deep, i, held[k], far)
			if i % 6 == 0:
				await process_frame
		var longest := 0.0
		for still in stills:
			longest = maxf(longest, still.longest)
		var wanted := FLEE if title == "flight" else CHARGE
		var ran: int = postures.get(wanted, 0) + (0 if title == "flight" else postures.get(6, 0))
		var told := (
			"%s: %d beasts of %.0f kg, %d frames near the player (%d running), %d of %d in a solid"
			% [title, found.size(), mass, near, ran, inside, frames]
		)
		told += (
			", %.3f m at worst, still %.1f s, postures %s, player ran %.0f m, %d sheets of others press"
			% [maxf(deepest, 0.0), longest, postures, path, _elsewhere]
		)
		_check(told, ran > 60 and near > 600 and inside == 0 and longest <= STUCK + 1.0)


# --- Le coût ---


## Vingt-quatre bêtes posées dans le bois serré, autour du joueur.
func _gather() -> void:
	var species := _pick(MIDDLING)
	var middle := _densest()
	# Une vraie, d'abord : elle fait pousser la peau de l'espèce.
	await _call_up(species, middle, 1, middle + Vector2(6.0, 0.0))
	_crowd = CROWD
	_herds.at_once = 1.0e9
	var placed := 0
	while placed < CROWD:
		_turn()
		await process_frame
		placed = 0
		for beast: OpenHerds.Beast in _herds._beasts.values():
			placed += int(beast.placed and not beast.unseen)


## Elles courent en tous sens, le joueur aussi, si bien que la table change sous elles. D'une prise
## à l'autre, la même image varie autant que la règle ne coûte : d'où des groupes sans, avec, avec,
## sans. L'écart entre les deux prises « sans » d'un groupe est le bruit, sous lequel rien ne
## compte.
func _cost() -> void:
	await _gather()
	var rules := PackedInt32Array()
	var fresh := PackedInt32Array()
	var extras := PackedInt32Array()
	var noises := PackedInt32Array()
	var worst: Array = []
	for block in BLOCKS:
		var middles := PackedInt32Array()
		for with_rule: bool in [false, true, true, false]:
			middles.append(await _lap(with_rule, rules, fresh, worst))
		var extra := (middles[1] + middles[2] - middles[0] - middles[3]) / 2
		extras.append(extra)
		noises.append(absi(middles[3] - middles[0]))
		print(
			(
				"TIME: block %d, without %d, with %d, with %d, without %d us: %+d us"
				% [block, middles[0], middles[1], middles[2], middles[3], extra]
			)
		)
	_tell("the rule alone", rules)
	if not fresh.is_empty():
		_tell("the rule alone, table just changed", fresh)
	extras.sort()
	noises.sort()
	print(
		(
			"TIME: whole frame, from %+d to %+d us; two laps without differ by %d to %d us"
			% [extras[0], extras[-1], noises[0], noises[-1]]
		)
	)
	for entry: Array in worst:
		print("TIME: among the worst: " + entry[1])


## Une prise ; rend le milieu de l'image entière des bêtes (µs).
func _lap(with_rule: bool, rules: PackedInt32Array, fresh: PackedInt32Array, worst: Array) -> int:
	_herds.trunks = _trunks if with_rule else null
	var whole := PackedInt32Array()
	for i in LAP:
		_hero.wish = Vector2.from_angle(_turns * 0.02)
		_hero.wish_speed = _hero.motor.cruise_speed
		_herds.part(FRAME, {}, _trunks)
		var table: int = _trunks._solids.revision
		_trunks.follow(_hero, FRAME)
		var changed := table != _trunks._solids.revision
		_herds.step_aside(FRAME)
		_hero.advance(FRAME)
		_trunks.rest()
		var looked := _looked()
		var rule := _trunks.spent
		var plans := _trunks.planned
		var from := Time.get_ticks_usec()
		_herds.follow(FRAME)
		var took := Time.get_ticks_usec() - from
		rule = _trunks.spent - rule
		_land.ground.follow(_hero.motor.position, Vector2.DOWN, 0.0)
		_turns += 1
		if i >= WARM:
			whole.append(took)
			if with_rule:
				rules.append(rule)
				if changed:
					fresh.append(rule)
				_keep_worst(worst, rule, took, changed, looked, _trunks.planned - plans)
		if i % 4 == 0:
			await process_frame
	whole.sort()
	return whole[whole.size() / 2]


## Où chaque bête a lu ses solides pour la dernière fois.
func _looked() -> Dictionary:
	var out := {}
	for beast: OpenHerds.Beast in _herds._beasts.values():
		out[beast] = _trunks.walk_of(beast.body).looked
	return out


## Ce que faisait la règle dans ses images les plus chères : si rien ne les distingue des autres, le
## temps est pris par un autre programme.
func _keep_worst(
	worst: Array, rule: int, took: int, changed: bool, looked: Dictionary, plans: int
) -> void:
	if worst.size() >= WORST and rule <= worst[-1][0]:
		return
	var again := 0
	var against := 0
	var squeezed := 0
	for beast: OpenHerds.Beast in looked:
		if not is_instance_valid(beast.body):
			continue
		var walk := _trunks.walk_of(beast.body)
		var seen: Array = _would_meet(walk, beast.body, walk.held, 0.0)
		again += int(walk.looked != looked[beast])
		against += int(walk.by != null)
		squeezed += int(seen[0] > OpenTrunks.WEDGED)
	var told := (
		"%d us of %d, turn %d: %d read again, %d looked ahead, %d against a wood, %d squeezed, table %s"
		% [rule, took, _turns, again, plans, against, squeezed, "changed" if changed else "still"]
	)
	worst.append([rule, told])
	worst.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	if worst.size() > WORST:
		worst.pop_back()


# --- Rien de changé ---


## Ce que la règle saute (`_is_free`, les relectures) n'aurait rien fait : mêmes bêtes, mêmes
## images, contre la règle entière sur des solides relus sur-le-champ.
func _sames() -> void:
	_populate(1000)
	await _gather()
	_comparing = true
	for i in LAP * 6:
		_hero.wish = Vector2.from_angle(_turns * 0.02)
		_hero.wish_speed = _hero.motor.cruise_speed
		_turn()
		if i % 4 == 0:
			await process_frame
	_comparing = false
	_crowd = 0
	_same_lists()
	_check(
		"%d steps skipped, %d near a wood, %d told apart" % _seen_same.values(),
		_seen_same["free"] > 1000 and _seen_same["met"] > 1000 and _seen_same["wrong"] == 0
	)


## `near` rend les mêmes solides, dans le même ordre, que la recherche linéaire des doublons qu'elle
## remplace : le joueur et la caméra lisent la même table.
func _same_lists() -> void:
	var table := _trunks._solids
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var wrong := 0
	var total := 0
	for k in 600:
		var at := _trunks._seen_at + Vector2(rng.randf_range(-20, 20), rng.randf_range(-20, 20))
		var reach := rng.randf_range(0.05, 16.0)
		var before: Array[Obstacles.Solid] = []
		var low := ((at - Vector2(reach, reach)) / Obstacles.CASE).floor()
		var high := ((at + Vector2(reach, reach)) / Obstacles.CASE).floor()
		for x in range(int(low.x), int(high.x) + 1):
			for y in range(int(low.y), int(high.y) + 1):
				for solid: Obstacles.Solid in table._cases.get(Vector2i(x, y), []):
					var room: float = solid.reach + reach
					if at.distance_squared_to(solid.at) > room * room:
						continue
					if table._touches(solid, at, reach) and not before.has(solid):
						before.append(solid)
		total += before.size()
		wrong += int(table.near(at, reach) != before)
	_check(
		"600 lists of solids, %d in all, %d changed" % [total, wrong], total > 600 and wrong == 0
	)
