extends SceneTree
## Le faux paysage de `open_fallen_wood_proof.gd`, sans affichage : un vrai relief, un vrai
## sous-bois, de vrais corps, et des chemins contre ses bois.

const Creature := preload("res://locomotion/creature.gd")
const Den := preload("res://shore/den.gd")
const Looks := preload("res://creature/scripts/skin_presets.gd")
const Obstacles := preload("res://landscape/obstacles.gd")
const OpenLand := preload("res://world/open_land.gd")
const OpenLife := preload("res://world/open_life.gd")
const OpenTrunks := preload("res://world/open_trunks.gd")
const Rebase := preload("res://world/rebase.gd")
const Rule := preload("res://shore/obstacle_rule.gd")
const SoilMaps := preload("res://world/soil_maps.gd")
const Soil := preload("res://world/soil.gd")
const WoodSolid := preload("res://world/wood_solid.gd")
const Understory := preload("res://landscape/trees/open_understory.gd")
const Sower := preload("res://landscape/trees/understory_sow.gd")

const SITE := "two_water_lake"
const FRAME := 1.0 / 60.0
const STEP := 1536.0
## Le corps du joueur d'essai (`open_world.gd`), petit, moyen et grand (pour mille).
const HERO := 4
## Le corps d'exemple qui vole.
const FLIER := 3
const SIZES := [300, 800, 3000]
## Hêtres plantés par carré de 32 m : 500 à l'hectare.
const TREES := 51
## Enfoncement toléré dans ce qui arrête (m).
const DEEP := 0.03
## Ce que le ventre peut entrer dans le bois, en hanches ; ce que le bassin peut monter ou
## descendre d'une image à l'autre (m).
const SUNK := 0.1
const JOLT := 0.05
## Écart admis loin d'un bois, avec et sans le lot (m).
const SAME := 0.01
const PACES := ["walk", "cruise", "sprint"]
const CASES := ["ignored", "stepped over", "climbed", "stopped"]
## Ce que penchent les troncs couchés, par classes (m par mètre).
const TILTS := [Vector2(0.0, 0.25), Vector2(0.25, 0.4), Vector2(0.4, 1.0)]


## Les cartes du sol se cuisent sur la carte graphique.
class NoMaps:
	extends SoilMaps

	func open(_world_seed: int) -> void:
		pass

	func is_waiting() -> bool:
		return false


## De la litière partout.
class Litter:
	extends Soil

	func weights_at(_at: Vector2) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		out.resize(COUNT)
		out[LITTER] = 1.0
		return out


## Le vrai sous-bois, sans ses matières.
class Low:
	extends Understory

	func _dress() -> void:
		pass


## Le vrai, dont on peut couper une part.
class Trunks:
	extends OpenTrunks
	var wood := true
	var carries := true

	func look(at: Vector2) -> void:
		var low: Node = land.woods.understory
		if not wood:
			land.woods.understory = null
		super(at)
		land.woods.understory = low

	func _bear(body: Creature, delta: float) -> void:
		if carries:
			super(body, delta)


class Woods:
	extends "res://landscape/trees/open_woods.gd"

	func _exit_tree() -> void:
		pass


## Un bois semé : sa forme, sa pose, et ce qu'un corps en rencontre.
class Timber:
	var title := &""
	var block := Vector2i.ZERO
	var pose := Transform3D.IDENTITY
	var at := Vector2.ZERO
	var way := Vector2.RIGHT
	var half := 0.0
	## Ce que son axe monte par mètre.
	var rise := 0.0
	var solids: Array[WoodSolid] = []

	## Le point de son axe le plus proche.
	func by(spot: Vector2) -> Vector2:
		return at + way * clampf((spot - at).dot(way), -half, half)


## Une course contre un bois.
class Line:
	var timber: Timber
	var begin := Vector2.ZERO
	var at := Vector2.ZERO
	var way := Vector2.RIGHT
	## Du milieu du bois au début de sa traversée, et du départ au milieu (m).
	var wide := 0.0
	var run := 0.0
	## Le premier solide rencontré, sa hauteur vue du départ, et ce que la règle en dit.
	var solid: WoodSolid
	var high := 0.0
	var case := Rule.Case.IGNORED


var _bad: Array[String] = []
var _timbers: Array[Timber] = []
var _trees := {}
var _land: OpenLand
var _woods: Woods
var _low: Low
var _trunks: Trunks
var _bodies: Array[Creature] = []
## Forme -> son gros bois, sans les moignons ni les champignons, pour y lancer des rayons.
var _meshes := {}
## La naissance, dans le repère de Godot.
var _home := Vector2.ZERO


func _check(what: String, good: bool) -> void:
	print("  %s  %s" % ["ok  " if good else "FAIL", what])
	if not good:
		_bad.append(what)


# --- Le faux paysage ---


func _build() -> void:
	_land = OpenLand.new()
	var ground := OpenLand.OpenGround.new()
	ground.soil_maps = NoMaps.new()
	_land.ground = ground
	_land._remains = _land._nothing
	root.add_child(ground)
	ground.build(1, Texture2DArray.new(), Texture2DArray.new())
	ground.soil = Litter.new(ground)
	while not ground.source.call("is_ready"):
		await process_frame
	var at := Vector2(ground.source.call("home_mm", SITE) as Vector2i) / 1000.0
	ground.anchor = Vector2i((at / STEP).round())
	_home = at - Vector2(ground.anchor) * STEP
	ground.budget = 40000
	while not ground.is_whole() or ground.slabs_ready(_home) < 9:
		ground.follow(_home, Vector2.DOWN, 0.0)
		await process_frame
	print("  ground ready %d ms" % Time.get_ticks_msec())
	_plant(at)
	_land.woods = _woods
	await _woods.understory.grow()
	_settle_wood()
	_trunks = Trunks.new(_land)
	root.add_child(_trunks)


func _plant(at: Vector2) -> void:
	_woods = Woods.new()
	_woods._ground = _land.ground
	# Ce que le semis lit des essences.
	_woods.stock.species.assign([{"id": "beech", "shrub": false}])
	_woods.stock.rows.assign([{"species": 0, "wide": 9.0, "foot": 0.3}])
	_woods._shrub = PackedByteArray([0])
	_woods.pool.from_corner = true
	_woods.add_child(_woods.pool)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var middle := Vector2i((at / 32.0).floor())
	for z in range(-8, 9):
		for x in range(-8, 9):
			var data := PackedFloat32Array()
			for k in TREES:
				var size := rng.randf_range(0.7, 1.2)
				data.append_array(
					[rng.randf() * 32.0, 0.0, rng.randf() * 32.0, 0.0, size, 0.0, 0.0, 0.2 * size]
				)
			_woods.pool.buckets[middle + Vector2i(x, z)] = data
	var plot := Woods.Plot.new()
	plot.laid = true
	for z in range(-1, 2):
		for x in range(-1, 2):
			_woods._plots[Vector2i((at / 768.0).floor()) + Vector2i(x, z)] = plot
	_low = Low.new()
	_woods.understory = _low
	_low.setup(_woods, _land.ground, 1)
	root.add_child(_woods)
	_woods.add_child(_low)
	_woods.recentre(_land.ground.anchor)


## Sème tout ce qui est à portée de la naissance.
func _settle_wood() -> void:
	_low.follow(_home, true)
	while not _low.is_settled():
		OS.delay_msec(5)
		_low.follow(_home, true)


func _print_blocks() -> void:
	var list := _low.prints.keys()
	list.sort()
	for index: Vector2i in list:
		var block: Sower.Block = _low._blocks[index]
		print("PRINT %s all %d drawn %d" % [index, _low.prints[index], hash(block.buffers)])


## Une relecture tous les 4 m, comme derrière un corps qui court en lacets dans le bois serré ; puis
## tout relire d'un coup, comme à la naissance ou après un recentrage ; puis ce que coûte une image.
## Cinq passages, le plus court de chaque place : le reste est la machine qui fait autre chose.
func _time() -> void:
	for whole: bool in [false, true]:
		var spent := PackedInt32Array()
		spent.resize(600)
		spent.fill(1 << 30)
		for i in 3000:
			var row := i % 600 / 20
			var k := i % 20 if row % 2 == 0 else 19 - i % 20
			if whole:
				_trunks.recentre()
			var from := Time.get_ticks_usec()
			_trunks.look(_home + Vector2(k * 4.0 - 38.0, row * 4.0 - 58.0))
			spent[i % 600] = mini(spent[i % 600], Time.get_ticks_usec() - from)
		_tell("whole" if whole else "running", spent)
	var body := await _body(1000)
	for turn in 3:
		var spent := PackedInt32Array()
		var tale: Array[Array] = []
		for row in 6:
			await _put(body, _home + Vector2(-38.0, row * 16.0 - 40.0), Vector2.RIGHT)
			for i in 600:
				body.wish = Vector2.RIGHT
				body.wish_speed = body.motor.cruise_speed
				var looked: Vector2 = _trunks._seen_at
				var laid: int = _trunks._treads.size()
				var table: int = _trunks._solids.revision
				var from := Time.get_ticks_usec()
				_trunks.follow(body, FRAME)
				var took := Time.get_ticks_usec() - from
				spent.append(took)
				tale.append(
					[
						took,
						"looked" if looked != _trunks._seen_at else "-",
						"%+d treads" % (_trunks._treads.size() - laid),
						"%d changes" % (_trunks._solids.revision - table)
					]
				)
				body.advance(FRAME)
				if i % 4 == 0:
					await process_frame
		_tell("a frame of a body that runs", spent)
		tale.sort()
		tale.reverse()
		print("TIME:   worst ", tale.slice(0, 6))


func _tell(what: String, spent: PackedInt32Array) -> void:
	spent.sort()
	var count := spent.size()
	print(
		(
			"TIME: %s, %d times, median %d us, 95%% %d us, worst %d us, %d solids known"
			% [
				what,
				count,
				spent[count / 2],
				spent[count * 95 / 100],
				spent[-1],
				_trunks._known.size()
			]
		)
	)


func _body(size: int, sample := HERO) -> Creature:
	var body := Creature.new()
	body.grow(CreatureBody.resized(CreatureBody.sample(sample), size), Looks.walker(sample))
	while not body.is_grown():
		await process_frame
	root.add_child(body)
	body.setup(_home, 0.0)
	_bodies.append(body)
	return body


func _clear_trees() -> void:
	_trees = _woods.pool.buckets
	_woods.pool.buckets = {}


## Les bois semés, un par un, dans le repère de Godot : forme, pose, et ce qu'un corps en rencontre.
func _read_timbers() -> void:
	for index: Vector2i in _low._blocks:
		var block: Sower.Block = _low._blocks[index]
		var corner := _low._corner(index)
		for title: StringName in Understory.ROOM:
			var rows: PackedFloat32Array = block.buffers.get(title, PackedFloat32Array())
			for i in range(0, rows.size(), Understory.ROW):
				var r := rows.slice(i, i + Understory.ROW)
				var timber := Timber.new()
				timber.title = title
				timber.block = index
				timber.pose = Transform3D(
					Vector3(r[0], r[4], r[8]),
					Vector3(r[1], r[5], r[9]),
					Vector3(r[2], r[6], r[10]),
					Vector3(r[3] + corner.x, r[7], r[11] + corner.y)
				)
				timber.at = Vector2(timber.pose.origin.x, timber.pose.origin.z)
				timber.way = Vector2(timber.pose.basis.x.x, timber.pose.basis.x.z).normalized()
				var along := timber.pose.basis.x
				var level := Vector2(along.x, along.z).length()
				timber.half = Understory.ROOM[title].x * level
				timber.rise = along.y / level
				for lump: Sower.Lump in block.lumps:
					if (corner + lump.at).distance_to(timber.by(corner + lump.at)) < 0.35:
						timber.solids.append(_solid_of(lump, corner))
				_timbers.append(timber)
	print("  %d timbers around, %s sown" % [_timbers.size(), _low.counted])


func _solid_of(lump: Sower.Lump, corner: Vector2) -> WoodSolid:
	return OpenTrunks.solid_of(corner + lump.at, lump)


## Le dessus d'un bois au-dessus de `at`.
func _over(solid: WoodSolid, at: Vector2) -> float:
	return solid.over(at, _table())


func _table() -> Obstacles:
	return _land._remains.obstacles


## Le plus haut du bois en travers de son axe, à cette place de l'axe : tel que le jeu le lit (x),
## et tel qu'il est dessiné (y). -INF : pas de bois là.
func _crest(timber: Timber, at: Vector2) -> Vector2:
	var out := Vector2(-INF, -INF)
	for k in range(-6, 7):
		var spot := at + timber.way.orthogonal() * k * 0.04
		for solid in timber.solids:
			if Rule.edge(solid, spot).z < 0.0:
				out.x = maxf(out.x, _over(solid, spot))
		out.y = maxf(out.y, _drawn(timber, spot))
	return out


## Le dessus du maillage posé, moignons et champignons à part.
func _drawn(timber: Timber, at: Vector2) -> float:
	if not _meshes.has(timber.title):
		_meshes[timber.title] = _solid_mesh(_low.forms[timber.title].meshes[0])
	var back := timber.pose.affine_inverse()
	var from := back * Vector3(at.x, timber.pose.origin.y + 20.0, at.y)
	var way := (back.basis * Vector3.DOWN).normalized()
	var hit: Dictionary = _meshes[timber.title].intersect_ray(from, way)
	return -INF if hit.is_empty() else (timber.pose * (hit["position"] as Vector3)).y


func _solid_mesh(mesh: Mesh) -> TriangleMesh:
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var matters: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var faces := PackedVector3Array()
	for i in range(0, order.size(), 3):
		var fine := false
		for k in order.slice(i, i + 3):
			fine = fine or colors[k].b > 0.1 or matters[k].x > 1.5
		if not fine:
			for k in order.slice(i, i + 3):
				faces.append(points[k])
	var out := TriangleMesh.new()
	out.create_from_faces(faces)
	return out


# --- Un corps en chemin ---


## Le bois le plus haut dont l'approche est libre, et ce que la règle en dit pour ce corps. `tilt` :
## entre quoi et quoi il penche (m par mètre) ; sans rien dire, sur un sol presque plat.
func _line(
	body: Creature, kind: String, angle: float, wanted := -1, tilt := Vector2(0.0, 0.25)
) -> Line:
	var walk := _trunks.walk_of(body)
	var best: Line = null
	for timber in _timbers:
		if not String(timber.title).begins_with(kind) or timber.solids.is_empty():
			continue
		if kind == "trunk" and (absf(timber.rise) < tilt.x or absf(timber.rise) >= tilt.y):
			continue
		for turn: float in [angle, angle + PI]:
			var line := Line.new()
			line.timber = timber
			line.way = timber.way.rotated(turn)
			line.at = timber.at
			line.wide = timber.half * absf(cos(turn)) + 0.6
			if kind == "plate":
				# Face à la terre, là où le tronc ne dépasse pas.
				if turn > angle:
					continue
				line.at = timber.solids[-1].at
				line.wide = 0.8
			line.run = line.wide + walk.length + 1.5
			line.begin = line.at - line.way * line.run
			var steep := 0.2 if kind == "plate" else (0.16 if tilt.x <= 0.0 else 1.2)
			if not _is_open(line, walk.girth + 0.25, steep):
				continue
			if not _weigh(line, walk):
				continue
			if wanted >= 0 and line.case != wanted:
				continue
			if best == null or line.high > best.high:
				best = line
	return best


## Rien d'autre en chemin, et un sol pas plus raide que `steep`.
func _is_open(line: Line, room: float, steep: float) -> bool:
	var to: Vector2 = line.begin + line.way * line.run * 2.0
	var last := NAN
	for k in 9:
		var p := line.begin.lerp(to, k / 8.0)
		var level: float = _land.ground.height(p.x, p.y)
		if absf(level - last) > line.run / 4.0 * steep or level < 0.5:
			return false
		last = level
	for timber in _timbers:
		if timber == line.timber or timber.at.distance_to(line.at) > 25.0:
			continue
		for solid in timber.solids:
			var near := Geometry2D.get_closest_point_to_segment(solid.at, line.begin, to)
			if near.distance_to(solid.at) < solid.reach + room:
				return false
	return true


## Le pire cas de la table sur la ligne, chaque hauteur prise du sol où le corps touche ; faux quand
## il tient au bord d'un seuil, où la pente déciderait.
func _weigh(line: Line, walk: RefCounted) -> bool:
	if String(line.timber.title).begins_with("trunk"):
		return _weigh_trunk(line, walk)
	var clear := true
	for solid in line.timber.solids:
		if line.timber.title == &"plate" and solid != line.timber.solids[-1]:
			continue
		for k in 200:
			var p := line.begin + line.way * line.run * k / 100.0
			if Rule.edge(solid, p).z > walk.girth:
				continue
			var high: float = solid.top_at(p) - _land.ground.height(p.x, p.y)
			var across := Rule.across(solid, line.way)
			var case := Rule.case_of(
				high, across, solid.flat, walk.hip, walk.length, 0.0, walk.reach
			)
			var sure := true
			for limit: float in [Rule.UNDERFOOT, Rule.STRIDE, walk.reach]:
				sure = sure and absf(high / walk.hip / limit - 1.0) > 0.15
			# Un cas acquis tient jusqu'à 1,25 fois sa limite (`_hold`).
			if case == Rule.Case.STOPPED and solid.flat > 0.0:
				sure = high > walk.reach * walk.hip * 1.35
			clear = clear and sure
			if case > line.case or line.solid == null:
				line.case = case
				line.solid = solid
				line.high = high
			if sure and case == Rule.Case.STOPPED:
				return true
			break
	return clear and line.solid != null


## Un tronc couché, sur son maillage et non sur ce que le jeu en lit : la règle dit la même chose du
## premier contact au milieu.
func _weigh_trunk(line: Line, walk: RefCounted) -> bool:
	for k in 101:
		var p := line.begin + line.way * line.run * k / 100.0
		var on := line.timber.by(p)
		var first: WoodSolid
		for solid in line.timber.solids:
			if Rule.edge(solid, p).z < walk.girth:
				if first == null or solid.at.distance_to(on) < first.at.distance_to(on):
					first = solid
		if first == null:
			continue
		var inside := line.timber.at + (on - line.timber.at).limit_length(line.timber.half - 0.4)
		var high: float = _crest(line.timber, inside).y - _land.ground.height(p.x, p.y)
		var across := Rule.across(first, line.way)
		var case := Rule.case_of(high, across, first.flat, walk.hip, walk.length, 0.0, walk.reach)
		for limit: float in [Rule.UNDERFOOT, Rule.STRIDE, walk.reach]:
			if absf(high / walk.hip / limit - 1.0) < 0.15:
				return false
		if line.solid != null and case != line.case:
			return false
		line.case = case
		line.solid = first
		line.high = maxf(line.high, high)
		if case == Rule.Case.STOPPED:
			# Un cas acquis tient jusqu'à 1,25 fois sa limite (`_hold`).
			return high > walk.reach * walk.hip * 1.35
	return line.solid != null


## Une image du monde ouvert, dans son ordre (`open_world.gd`, `_process`).
func _step(body: Creature) -> void:
	_trunks.follow(body, FRAME)
	body.advance(FRAME)
	_trunks.rest()


func _put(body: Creature, at: Vector2, way: Vector2) -> void:
	# Le sol qui porte ne va qu'à deux dalles du corps : il le suit, comme en jeu.
	while _land.ground.slabs_ready(at) < 9:
		_land.ground.follow(at, way, 0.0)
		await process_frame
	body.move_to(at, atan2(way.x, way.y))
	body.body.walk_on(_land.ground.source, _land.ground.anchor)
	body.wish = Vector2.ZERO
	body.wish_speed = 0.0
	# On attend que son bassin ne bouge plus.
	var last := INF
	var still := 0
	for i in 600:
		_step(body)
		var now := _lift(body)
		still = still + 1 if absf(now - last) < 0.0005 else 0
		last = now
		if still >= 20:
			break
	if still < 20 or last > body.plan.hip_height * 2.0:
		_check("a body put down stands, %.2f m over the ground" % last, false)


## Hauteur du bassin au-dessus du relief.
func _lift(body: Creature) -> float:
	var root_at: Vector3 = body.rig.root_at()
	return root_at.y - _land.ground.height(root_at.x, root_at.z)


func _wait(body: Creature, seconds: float) -> void:
	for i in int(seconds / FRAME):
		_step(body)
		if i % 4 == 0:
			await process_frame
