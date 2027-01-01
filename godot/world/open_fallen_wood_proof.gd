extends "res://world/open_fallen_wood_runs.gd"
## Preuve que les troncs couchés, les souches et les galettes arrêtent le corps selon sa taille
## (`docs/systemes/collisions-du-decor.md`), sans affichage.
##
##   godot --headless --path godot --script res://world/open_fallen_wood_proof.gd
##     (`--prints` : l'empreinte de chaque bloc semé, et rien d'autre ; `--time` : la durée d'une
##     relecture et d'une image, et rien d'autre ; `--cut=wood` retire le bois couché de la table,
##     `--cut=lift` la levée du corps : la preuve doit alors échouer)
##
## Vrais : le relief et ses dalles, le semis du sous-bois et ses formes, la table des solides, les
## corps et leur pas. D'essai : une hêtraie serrée plantée ici, et un sol qui porte partout ; les
## cartes des sols et les seize essences demandent une carte graphique. Le jeu ne sème plus de
## galette (`PER_HA`) : la preuve en couche une.
## Rend `FALLEN WOOD: PASS` ou `FALLEN WOOD: FAIL …`. Trop longue pour un passage : `--part=table`
## (les formes, l'abri, la naissance, le gîte), `cross` (les traversées sur sol plat), `slope` (dans
## la pente) ou `other` (l'arrêt, les atterrissages, les bêtes, loin d'un bois, l'origine) ; sans
## `--part`, tout ; plusieurs se séparent par une virgule.


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var began := Time.get_ticks_msec()
	await _build()
	print("FALLEN WOOD: land and wood in %d ms" % (Time.get_ticks_msec() - began))
	var asked := OS.get_cmdline_user_args()
	if "--prints" in asked:
		_print_blocks()
	elif "--time" in asked:
		await _time()
	else:
		_trunks.wood = "--cut=wood" not in asked
		_trunks.carries = "--cut=lift" not in asked
		var parts := PackedStringArray()
		for argument in asked:
			if argument.begins_with("--part="):
				parts = argument.trim_prefix("--part=").split(",")
		await _prove(parts)
		print(
			(
				"FALLEN WOOD: %s%s"
				% [
					" ".join(parts) + " " if not parts.is_empty() else "",
					"PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)
				]
			)
		)
	for body in _bodies:
		body.free()
	_trunks.free()
	_land.ground.free()
	_land.free()
	quit()


# --- La preuve ---


func _prove(parts: PackedStringArray) -> void:
	for part in parts:
		if part not in ["table", "cross", "slope", "other"]:
			_bad.append("no part is named " + part)
	# Sans caméra, une pose ne se calculerait pas : le bassin se mesure ici.
	Creature.skip_unseen = false
	for size: int in SIZES:
		await _body(size)
	for body in _bodies:
		var walk := _trunks.walk_of(body)
		print(
			(
				"  body: hip %.2f m, %.2f m long, %.2f m to each side"
				% [walk.hip, walk.length, walk.girth]
			)
		)
	_lay_plate()
	_lay_steep()
	_read_timbers()
	if parts.is_empty() or "table" in parts:
		_shapes()
		_along()
		_shelter()
		_camera()
		_birth()
	# Le bois seul devant les corps : les arbres, c'est `--ribbon=trunk` qui les prouve.
	_clear_trees()
	if parts.is_empty() or "cross" in parts:
		await _runs()
	if parts.is_empty() or "slope" in parts:
		await _slopes()
	if parts.is_empty() or "other" in parts:
		await _halts()
		await _landings()
		await _passer()
		await _nothing_else()
		await _comes_and_goes()
	if parts.is_empty() or "table" in parts:
		_dens()
	if parts.is_empty() or "other" in parts:
		# En dernier : plus rien n'est à sa place ensuite.
		await _origin()


## Une galette, sur la place la plus plate et loin des autres bois : le semis n'en couche plus.
func _lay_plate() -> void:
	var sower := _low._sower
	var best := 0.12
	var where: Sower.Block
	var spot := Vector2.ZERO
	for index: Vector2i in _low._blocks:
		var block: Sower.Block = _low._blocks[index]
		if block.lumps.is_empty():
			continue
		_low._gather(block)
		for k in 81:
			var middle := Vector2(k % 9, k / 9) * 4.0 + Vector2.ONE * 8.0
			var steep := 0.0
			for turn in 6:
				var p := middle + Vector2.from_angle(turn) * 6.0
				steep = maxf(steep, sower._slope(block, p.x, p.y).length())
			if (
				steep < best
				and block.lumps.all(
					func(lump: Sower.Lump) -> bool: return lump.at.distance_to(middle) > 8.0
				)
			):
				best = steep
				where = block
				spot = middle
	if where != null:
		sower._add_lying(
			where, Sower.Shelter.new(), &"plate", where.index, spot.x, spot.y, 1.0, Color.WHITE, 2
		)
	_check("a root plate is laid", where != null and where.counts[2] > 0)


## Des troncs de plus sur les places les plus raides d'ici, couchés par le semis lui-même : il en
## met jusqu'à 40 degrés, et le tirage n'en donne pas de si penchés autour de la naissance.
func _lay_steep() -> void:
	var sower := _low._sower
	var spots: Array[Array] = []
	for index: Vector2i in _low._blocks:
		var block: Sower.Block = _low._blocks[index]
		_low._gather(block)
		for k in 100:
			var spot := Vector2(k % 10, k / 10) * 4.0 + Vector2.ONE * 6.0
			var fall := sower._slope(block, spot.x, spot.y).length()
			if fall > 0.4 and fall < Sower.STEEP:
				spots.append([fall, block, spot])
	spots.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var laid := 0
	var steepest := 0.0
	for entry in spots:
		var block: Sower.Block = entry[1]
		var spot: Vector2 = entry[2]
		if (
			laid >= 15
			or block.lumps.any(
				func(lump: Sower.Lump) -> bool: return lump.at.distance_to(spot) < 12.0
			)
		):
			continue
		var title: StringName = [&"trunk_a", &"trunk_b", &"trunk_c"][laid % 3]
		var before: int = block.counts[0]
		sower._add_lying(
			block, Sower.Shelter.new(), title, block.index, spot.x, spot.y, 1.0, Color.WHITE, 0
		)
		if block.counts[0] > before:
			laid += 1
			steepest = maxf(steepest, entry[0])
	_check("%d trunks laid on slopes up to %.2f, of %d" % [laid, steepest, spots.size()], laid > 1)


## Les ovales sont là où le bois est dessiné, et aussi hauts : chaque forme, sommet par sommet.
func _shapes() -> void:
	for title: StringName in Understory.ROOM:
		var arrays: Array = _low.forms[title].meshes[0].surface_get_arrays(0)
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var matters: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		var out := PackedFloat32Array()
		# De combien le bois dépasse le dessus de son ovale, et l'inverse.
		var past := Vector2.ZERO
		var many := 0
		for timber in _timbers:
			if timber.title != title or many >= 4 or timber.solids.is_empty():
				continue
			many += 1
			var highest := {}
			var points: PackedVector3Array = (
				timber.pose * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			)
			for i in points.size():
				var flat := Vector2(points[i].x, points[i].z)
				var fine := colors[i].b > 0.1 or matters[i].x > 1.5
				if fine or points[i].y < _land.ground.height(flat.x, flat.y) + 0.05:
					continue
				var least := INF
				var top := -INF
				for solid in timber.solids:
					var gap := Rule.edge(solid, flat).z
					least = minf(least, gap)
					if gap < 0.0:
						var over := points[i].y - solid.top_at(flat)
						highest[solid] = maxf(highest.get(solid, -INF), over)
						top = maxf(top, solid.top_at(flat))
				out.append(maxf(least, 0.0))
				if least < 0.0:
					past.x = maxf(past.x, points[i].y - top)
			for solid: Obstacles.Solid in highest:
				past.y = maxf(past.y, -highest[solid])
		out.sort()
		if out.is_empty():
			_check("%s is sown" % title, false)
			continue
		var far := out[int(out.size() * 0.95)]
		var told := (
			"%s: %d posed, 95%% within %.2f m of an oval, wood %.2f m over its top, top %.2f m over it"
			% [title, many, far, past.x, past.y]
		)
		# Les longues échardes d'une souche dépassent son dessus.
		var stump := title.begins_with("stump")
		_check(told, far < 0.12 and past.y < 0.1 and past.x < (0.6 if stump else 0.15))


## Un tronc penché comme le semis peut le faire au plus, tenu en l'air : le relief d'ici n'est pas
## assez raide.
func _tilted(title: StringName, rise: float) -> Timber:
	var sower := _low._sower
	var block: Sower.Block
	for index: Vector2i in _low._blocks:
		if not _low._blocks[index].lumps.is_empty():
			block = _low._blocks[index]
			break
	_low._gather(block)
	var middle := Vector3(24.0, sower._height(block, 24.0, 24.0) + 12.0, 24.0)
	var way := Vector3(cos(0.7), rise, sin(0.7)).normalized()
	var side := way.cross(Vector3.UP).normalized()
	var place := Transform3D(Basis(way, side.cross(way), side), middle)
	var before := block.lumps.size()
	sower._file(block, title, place)
	var corner := _low._corner(block.index)
	var timber := Timber.new()
	timber.title = title
	timber.block = block.index
	timber.pose = place.translated(Vector3(corner.x, 0.0, corner.y))
	timber.at = corner + Vector2(24.0, 24.0)
	timber.way = Vector2(way.x, way.z).normalized()
	timber.half = Understory.ROOM[title].x * Vector2(way.x, way.z).length()
	timber.rise = rise
	for lump in block.lumps.slice(before):
		timber.solids.append(_solid_of(lump, corner))
	block.lumps.resize(before)
	return timber


## Le long d'un tronc couché, le dessus lu suit le dessus dessiné, si raide que soit la pente : tous
## les 0,35 m, sans les bouts, où l'ovale s'arrondit.
func _along() -> void:
	var steepest := 0.0
	var list := _timbers.duplicate()
	for title: StringName in [&"trunk_a", &"trunk_b", &"trunk_c"]:
		for rise: float in [0.6, Sower.STEEP]:
			list.append(_tilted(title, rise))
	for timber: Timber in list:
		if String(timber.title).begins_with("trunk") and not timber.solids.is_empty():
			steepest = maxf(steepest, absf(timber.rise))
	for tilt: Vector2 in TILTS:
		var many := 0
		var places := 0
		var over := 0.0
		var under := 0.0
		var apart := 0.0
		for timber: Timber in list:
			var rise := absf(timber.rise)
			if not String(timber.title).begins_with("trunk") or rise < tilt.x or rise >= tilt.y:
				continue
			if timber.solids.is_empty() or (many >= 12 and rise < steepest):
				continue
			many += 1
			var far := timber.half - 0.35
			while far > 0.35 - timber.half:
				var at := timber.at + timber.way * far
				far -= 0.35
				var crest := _crest(timber, at)
				if crest.y < _land.ground.height(at.x, at.y) + 0.05:
					continue
				places += 1
				over = maxf(over, crest.x - crest.y)
				under = maxf(under, crest.y - crest.x)
			for solid in timber.solids:
				# Les surfaces sous les pas sont celles que la règle lit.
				for p: Vector3 in _trunks._surface(solid):
					var flat := Vector2(p.x, p.z)
					var level := _over(solid, flat)
					# Le reste est son pied.
					if p.y - solid.rise * solid.along(flat) > solid.base:
						apart = maxf(apart, absf(p.y - level))
		_check(
			(
				"trunks that rise %.2f to %.2f: %d, %d places, read %.2f m too high, %.2f too low, treads %.2f"
				% [tilt.x, minf(tilt.y, maxf(steepest, tilt.x)), many, places, over, under, apart]
			),
			many > 0 and places > 10 and over < 0.12 and under < 0.12 and apart < 0.02
		)


## « Un arbre à moins de tant ? » : ce que disent les arbres seuls, debout.
func _shelter() -> void:
	var wrong := 0
	var under := 0
	var bare := 0
	for row in 12:
		for k in 200:
			var at := _home + Vector2(k * 0.3 - 30.0, row * 5.0 - 30.0)
			if at.distance_to(_trunks._seen_at) > OpenTrunks.EVERY:
				_trunks.look(at)
			var tree := false
			for trunk: Vector3 in _woods.obstacles(at, OpenLife.SHADE):
				tree = true
			under += int(tree)
			wrong += int(_trunks.shelters(at, OpenLife.SHADE) != tree)
			bare += int(not tree and not _land.is_free(at, OpenLife.SHADE))
	_check(
		(
			"shelter: %d wrong of 2400, %d under a tree, %d by fallen wood alone and still in the open"
			% [wrong, under, bare]
		),
		wrong == 0 and under > 100 and bare > 20
	)


## Ce que la caméra lit de la table ne change pas : un bois couché ne pousse pas l'œil.
func _camera() -> void:
	var places := PackedVector2Array()
	var high := 0.0
	for timber in _timbers:
		for solid in timber.solids:
			high = maxf(high, solid.top - solid.base)
			if solid.top - solid.base < OpenLand.POST:
				places.append(solid.at + Vector2(0.11, 0.07))
				places.append(solid.at + solid.axis.orthogonal() * (solid.half.y + 0.1))
	_land.sight_floor = -INF
	var seen: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]
	for turn in 2:
		_woods.understory = _low if turn == 0 else null
		for i in mini(places.size(), 600):
			if i % 2 == 0:
				_trunks.look(places[i])
			seen[turn].append(_land.clear_of(places[i], 0.3))
	_woods.understory = _low
	_check(
		"camera: %d places by wood under 2 m, same eye; tallest %.2f m" % [seen[0].size(), high],
		seen[0].size() > 200 and seen[0] == seen[1]
	)


## Posé dans un bois, chaque corps en sort ; ailleurs, il ne bouge pas.
func _birth() -> void:
	for body in _bodies:
		var walk := _trunks.walk_of(body)
		var room := walk.hip * OpenTrunks.ROOM
		var bad := 0
		var farthest := 0.0
		var count := 0
		for i in range(0, _timbers.size(), maxi(_timbers.size() / 30, 1)):
			if _timbers[i].solids.is_empty():
				continue
			var at: Vector2 = _timbers[i].solids[0].at
			var spot := _trunks.free_place(body, at)
			count += 1
			farthest = maxf(farthest, at.distance_to(spot))
			for timber in _timbers:
				if timber.at.distance_to(spot) > 15.0:
					continue
				for solid in timber.solids:
					if Rule.edge(solid, spot).z < room - 0.01:
						bad += 1
			bad += int(_trunks.free_place(body, spot) != spot)
		_check(
			(
				"birth, hip %.2f m: %d places in the wood, %d left in it, moved %.1f m at most"
				% [walk.hip, count, bad, farthest]
			),
			count > 15 and bad == 0
		)


# --- Loin d'un bois ---


## Avec et sans le lot, le même chemin : terrain nu, pente raide, saut, puis nage au-dessus d'un
## tronc et vol au-dessus des bois.
func _nothing_else() -> void:
	var body := _bodies[1]
	for steep: float in [0.0, 0.25, 0.6]:
		var begin := _bare_place(steep)
		if not begin.is_finite():
			_check("a bare slope of %.2f" % steep, false)
			continue
		var told := "bare ground, slope %.2f" % _fall(begin).length()
		await _twice(body, told, begin, _downhill(begin), false)
	var line := _line(body, "trunk", PI * 0.5, Rule.Case.CLIMBED)
	if line == null:
		_check("a trunk to swim over", false)
	else:
		await _twice(body, "a swim over a trunk", line.begin, line.way, true)
	var bird := await _bird()
	var way := _runway(bird)
	if way == null or bird.motor.flight == "None":
		_check("a body that flies, and a trunk to fly over", false)
	else:
		await _twice(bird, "a flight over the wood", way.begin, way.way, false)


func _twice(body: Creature, what: String, begin: Vector2, way: Vector2, wet: bool) -> void:
	var flies: bool = what.begins_with("a flight")
	var paths: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	var hips: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	var kept := [_trunks.wood, _trunks.carries]
	var least := INF
	var above := 0
	for turn in 2:
		if turn == 1:
			_trunks.wood = false
			_trunks.carries = false
		_trunks.recentre()
		await _put(body, begin, way)
		for i in 360:
			body.wish = way
			body.wish_speed = body.motor.top_speed if flies else body.motor.cruise_speed
			var at: Vector2 = body.motor.position
			if wet:
				body.bed_level = _land.ground.height(at.x, at.y)
				body.water_level = body.bed_level + 3.0
			if flies:
				if i == 60:
					body.jump()
				body.flap = i > 60
				body.climb = 1.0
			elif i == 200:
				body.jump()
			_step(body)
			at = body.motor.position
			paths[turn].append(Vector3(at.x, body.motor.height, at.y))
			hips[turn].append(body.rig.root_at())
			if i > 180:
				least = minf(least, body.motor.height - _land.ground.height(at.x, at.y))
			for timber in _timbers:
				if timber.at.distance_to(at) < 8.0:
					for solid in timber.solids:
						above += int(Rule.edge(solid, at).z < 0.0)
			if i % 8 == 0:
				await process_frame
		body.flap = false
		body.climb = 0.0
		body.water_level = -INF
		body.bed_level = -INF
	_trunks.wood = kept[0]
	_trunks.carries = kept[1]
	_trunks.recentre()
	var apart := 0.0
	for i in paths[0].size():
		apart = maxf(apart, paths[0][i].distance_to(paths[1][i]))
		apart = maxf(apart, hips[0][i].distance_to(hips[1][i]))
	var gone := paths[0][0].distance_to(paths[0][-1])
	_check(
		(
			"%s: %.4f m apart with and without the lot over %.1f m, %.1f m up, %d times over wood"
			% [what, apart, gone, least, above]
		),
		apart < SAME and gone > 1.0 and (not (wet or flies) or (least > 1.0 and above > 0))
	)


func _downhill(at: Vector2) -> Vector2:
	var fall := _fall(at)
	return -fall.normalized() if fall.length() > 0.01 else Vector2.RIGHT


func _fall(at: Vector2) -> Vector2:
	var ground := _land.ground
	return (
		Vector2(
			ground.height(at.x + 2.0, at.y) - ground.height(at.x - 2.0, at.y),
			ground.height(at.x, at.y + 2.0) - ground.height(at.x, at.y - 2.0)
		)
		/ 4.0
	)


## Un départ dont le chemin garde à peu près cette pente, à plus de 6 m de tout bois.
func _bare_place(steep: float) -> Vector2:
	var best := Vector2.INF
	var least := 0.12 + 0.2 * steep
	for k in 3600:
		var at := _home + Vector2(k % 60 - 30, k / 60 - 30) * 6.0
		if _land.ground.height(at.x, at.y) < 0.5:
			continue
		var off := maxf(
			absf(_fall(at).length() - steep),
			absf(_fall(at + _downhill(at) * 6.0).length() - steep) * 0.7
		)
		if off >= least:
			continue
		var clear := true
		for timber in _timbers:
			for solid in timber.solids:
				if (
					(
						Geometry2D
						. get_closest_point_to_segment(solid.at, at, at + _downhill(at) * 14.0)
						. distance_to(solid.at)
					)
					< solid.reach + 6.0
				):
					clear = false
					break
			if not clear:
				break
		if clear:
			best = at
			least = off
	return best


# --- Les bêtes ---


## Une petite bête traverse un tronc à côté du joueur, sans la règle, comme les troupeaux : elle y
## passe comme loin de lui, sans être reposée d'un coup sur le dessus.
func _passer() -> void:
	var player := _bodies[1]
	var beast := _bodies[0]
	var line := _line(player, "trunk", PI * 0.5, Rule.Case.CLIMBED)
	if line == null:
		_check("a trunk for the player and a beast", false)
		return
	var side := line.timber.way * (0.9 if line.timber.half > 1.4 else 0.6)
	var told: Array[String] = []
	var good := true
	for near: bool in [false, true]:
		_trunks.recentre()
		await _put(beast, line.at + side + line.way * 2.0, -line.way)
		_trunks.forget(beast)
		await _put(player, line.begin, line.way)
		var rig: RefCounted = beast.rig
		var rest := _lift(beast)
		var again := 0
		var most := 0.0
		for i in 360:
			player.wish = line.way
			var there := (player.motor.position - line.at).dot(line.way) > -0.6
			player.wish_speed = 0.0 if there or not near else player.motor.walk_speed
			_step(player)
			beast.wish = -line.way
			beast.wish_speed = beast.motor.walk_speed if i > 120 else 0.0
			beast.advance(FRAME)
			again += int(beast.rig != rig)
			rig = beast.rig
			most = maxf(most, _lift(beast) - rest)
			if i % 4 == 0:
				await process_frame
		var far := (line.at - beast.motor.position).dot(line.way)
		told.append(
			(
				"%s the player %d times put back, lifted %.2f m, ends %.2f m past it, %d treads"
				% ["by" if near else "far from", again, most, far, _trunks._treads.size()]
			)
		)
		good = good and again == 0 and most < 0.03 and far > 0.3
		good = good and (not near or not _trunks._treads.is_empty())
	_check("a beast through a trunk: " + "; ".join(told), good)


# --- Le gîte ---


## Des gîtes posés par la règle autour d'ici, et d'autres graines du semis : ni l'entrée ni le corps
## qui s'y relève ne rencontrent de bois couché. Dit aussi combien de fois cela arriverait sinon.
func _dens() -> void:
	var sim: RefCounted = ClassDB.instantiate("WildSim")
	var sites: Array[Dictionary] = []
	for z in range(-3, 4):
		for x in range(-3, 4):
			var near := _home + Vector2(x, z) * 32.0
			var from := Vector2i(((near + Vector2(_land.ground.anchor) * STEP) * 1000.0).round())
			var site: Dictionary = sim.call("den_site", _land.ground.source, from)
			var at := Vector2(site["at"] as Vector2i) / 1000.0 - Vector2(_land.ground.anchor) * STEP
			if _land.ground.height(at.x, at.y) > 0.5:
				sites.append({"place": at, "mouth": Vector2.from_angle(site["mouth"])})
	var den := Den.new()
	var count := 0
	# Par corps : entrée barrée, corps sorti ; sans rien faire, puis dans le jeu.
	var hits := {}
	for world_seed in range(1, 9):
		_low._sower.world_seed = world_seed
		for index: Vector2i in _low._blocks.keys():
			_low._free(index)
			_low._blocks.erase(index)
		_woods.pool.buckets = _trees
		_settle_wood()
		_clear_trees()
		for site in sites:
			count += 1
			for kept: bool in [false, true]:
				den.place = site["place"]
				den.mouth = site["mouth"]
				_trunks.den = den if kept else null
				_trunks.look(site["place"])
				for k in 2:
					var key := [k, kept]
					if not hits.has(key):
						hits[key] = Vector2i.ZERO
					var walk := _trunks.walk_of(_bodies[k])
					hits[key].x += int(_is_shut(site["place"], site["mouth"], walk))
					var spot := _trunks.free_place(_bodies[k], site["place"])
					hits[key].y += int(spot != site["place"])
	_trunks.den = null
	den.free()
	for k in 2:
		var bare: Vector2i = hits[[k, false]]
		var kept: Vector2i = hits[[k, true]]
		_check(
			(
				"hip %.2f m, %d dens in a dense wood: %d shut, %d wake outside; left alone %d and %d"
				% [_bodies[k].plan.hip_height, count, kept.x, kept.y, bare.x, bare.y]
			),
			count > 100 and kept == Vector2i.ZERO and bare != Vector2i.ZERO
		)


## Du dehors jusqu'au milieu du gîte, tout droit, un bois arrête ce corps.
func _is_shut(place: Vector2, mouth: Vector2, walk: RefCounted) -> bool:
	for k in 41:
		var p := place + mouth * k * 0.1
		for solid in _table().near(p, walk.girth):
			var high: float = (solid as WoodSolid).top_at(p) - _land.ground.height(p.x, p.y)
			var across := Rule.across(solid, -mouth)
			var case := Rule.case_of(
				high, across, solid.flat, walk.hip, walk.length, 0.0, walk.reach
			)
			if case == Rule.Case.STOPPED:
				return true
	return false


# --- Les morceaux et l'origine ---


## Le petit corps contre un tronc : son morceau s'en va, puis revient sous lui.
func _comes_and_goes() -> void:
	var body := _bodies[0]
	var line := _line(body, "trunk", PI * 0.5, Rule.Case.STOPPED)
	if line == null:
		_check("a trunk that stops the small body", false)
		return
	var index: Vector2i = line.timber.block
	await _put(body, line.begin, line.way)
	_low._free(index)
	_low._blocks.erase(index)
	await _wait(body, OpenTrunks.AGAIN + 0.1)
	await _put(body, line.at, line.way)
	await _wait(body, 0.5)
	var ghosts := 0
	for solid in line.timber.solids:
		ghosts += int(not _land.is_free(solid.at, 0.05))
	var still: float = body.motor.position.distance_to(line.at)
	_check(
		"a block that leaves: %d ghosts, body moved %.2f m" % [ghosts, still],
		ghosts == 0 and still < 0.05
	)
	_woods.pool.buckets = _trees
	_settle_wood()
	_clear_trees()
	await _wait(body, OpenTrunks.AGAIN + 0.1)
	var missing := 0
	for solid in line.timber.solids:
		missing += int(_land.is_free(solid.at, 0.05))
	await _wait(body, 2.0)
	var deep := _depth(body, line.timber)
	_check(
		"a block that comes under the body: %d missing, %.2f m in after 3 s" % [missing, deep],
		missing == 0 and deep < DEEP
	)
	# Pas de sous-bois du tout, puis il arrive.
	_woods.understory = null
	await _wait(body, OpenTrunks.AGAIN + 0.1)
	var none := _trunks._known.is_empty()
	_woods.understory = _low
	await _wait(body, OpenTrunks.AGAIN + 0.1)
	_check("no low storey, then one", none and not _trunks._known.is_empty())


## L'origine bouge d'un pas : les mêmes bois au même endroit du monde, rien à l'ancienne place, et
## un corps debout sur un tronc y reste.
func _origin() -> void:
	var body := _bodies[1]
	var line := _line(body, "trunk", PI * 0.5, Rule.Case.CLIMBED)
	if line == null:
		_check("a trunk the middle body climbs", false)
		return
	await _put(body, line.begin, line.way)
	var rest := _lift(body)
	# À petits pas, jusqu'à ce que ses pattes tiennent dessus à l'arrêt.
	for i in 200:
		body.wish = line.way
		body.wish_speed = body.motor.walk_speed * 0.3
		await _wait(body, 0.1)
		if _lift(body) - rest < line.high * 0.5:
			continue
		body.wish = Vector2.ZERO
		body.wish_speed = 0.0
		await _wait(body, 0.6)
		if _lift(body) - rest > line.high * 0.4:
			break
	var at: Vector2 = body.motor.position
	var up := _lift(body) - rest
	# Ses pattes se replacent encore : de combien il baisse de lui-même.
	var still := INF
	for i in 30:
		_step(body)
		still = minf(still, _lift(body) - rest)
		await process_frame
	at = body.motor.position
	var before := _places(at)
	var by := Vector2i(1, 0)
	var shift := Vector2(by) * STEP
	_land.ground.recentre(by)
	_woods.recentre(by)
	Rebase.carry(body, Vector3(shift.x, 0.0, shift.y))
	body.body.walk_on(_land.ground.source, _land.ground.anchor)
	_trunks.recentre()
	var least := INF
	for i in 30:
		_step(body)
		least = minf(least, _lift(body) - rest)
		if i == 0:
			var after := _places(at - shift)
			var same := before.size() == after.size()
			for k in before.size() if same else 0:
				same = (
					same and before[k].distance_to(after[k] + Vector3(shift.x, 0.0, shift.y)) < 0.01
				)
			var left: int = _land._remains.obstacles.near(at, 40.0).size()
			_check(
				"the origin moves: %d solids, same places, %d left behind" % [before.size(), left],
				same and not before.is_empty() and left == 0
			)
		await process_frame
	_check(
		(
			"on a trunk, lifted %.2f m, never under %.2f m, nor %.2f m once the origin has moved"
			% [up, still, least]
		),
		up > line.high * 0.4 and still > 0.0 and least > still - 0.03
	)


## Les solides autour d'un point, rangés : milieu et dessus.
func _places(at: Vector2) -> PackedVector3Array:
	var out: Array[Vector3] = []
	for solid: Obstacles.Solid in _land._remains.obstacles.near(at, 12.0):
		out.append(Vector3(solid.at.x, solid.top, solid.at.y))
	out.sort()
	return PackedVector3Array(out)
