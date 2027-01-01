extends RefCounted
## Les solides du décor, tels qu'un corps les rencontre : un ovale au sol et des hauteurs
## (`docs/systemes/collisions-du-decor.md`). Données seulement : ce qu'un solide fait à une créature
## se décide ailleurs, d'après sa taille.
##
## L'emprise est celle du pied, mesurée sur le maillage posé : jamais plus large que ce qu'on voit.

## Côté d'une case de rangement (m).
const CASE := 4.0
## En dessous, le pied se pose dessus : rien à signaler.
const LOW := 0.03
## Un dessous plus haut que cela au-dessus du sol laisse passer.
const PASSAGE := 0.5
## Pièces de béton : pas d'échantillonnage du maillage, côté d'une colonne, côté d'un morceau.
const GRAIN := 0.24
const COLUMN := 0.36
const PART := 1.1
## Hauteur à partir de laquelle une pierre se mesure sur ses vrais points.
const BIG := 0.35
## Pente au-delà de laquelle on ne tient pas sur une pierre.
const STAND := 0.75
## Allongement à partir duquel un cercle ne suffit plus.
const ROUND := 1.35
## Mesures confiées d'un coup à un cœur.
const BATCH := 8


class Solid:
	var id := 0
	## Centre au sol (x, z).
	var at := Vector2.ZERO
	## Demi-axes ; `half.x` suit `axis`.
	var half := Vector2.ONE
	## Cap de `half.x` dans le plan (x, z) : `Vector2.from_angle(turn)`.
	var turn := 0.0
	var axis := Vector2.RIGHT
	var base := 0.0
	var top := 0.0
	## Part du dessus où l'on tient debout.
	var flat := 0.0
	var kind := &"pierre"
	## Gîte : part vide au milieu (0 : plein), cap et demi-largeur de l'entrée vus du centre.
	var hollow := 0.0
	var open_at := 0.0
	var open_half := 0.0
	## Plus grand demi-axe.
	var reach := 1.0
	## La première des cases où il est rangé, qui forment un rectangle.
	var first := Vector2i.ZERO
	## Objet du décor dont il vient (0 : aucun).
	var source := 0
	var circles := PackedVector3Array()


## Une mesure demandée.
class Job:
	var how: Callable
	var mesh: Mesh
	var frame: Transform3D
	var source := 0
	var kind := &""
	var stops := false
	var part := 1.0


## Monte à chaque ajout et à chaque retrait.
var revision := 0
## Les mêmes solides en cercles (x, z, rayon), pour qui ne lit pas encore les ovales. Seulement ceux
## ajoutés avec `stops`.
var circles: Array[Vector3] = []

var _solids := {}
var _cases := {}
var _sources := {}
var _next := 1
var _ground: Node3D
var _jobs: Array[Job] = []
## Par maillage : sommets déjà lus, puis ce qu'on en garde (`_shape`).
var _points := {}
var _shapes := {}


## `node` : l'objet du décor ; quand il s'en va, `drop(node)` retire ses solides. `stops` : ajoute
## aussi les cercles.
func add(
	at: Vector2,
	half: Vector2,
	turn: float,
	base: float,
	top: float,
	flat: float,
	kind: StringName,
	node: Node = null,
	stops := false
) -> int:
	return _file(
		_make(at, half, turn, base, top, flat, kind),
		node.get_instance_id() if node != null else 0,
		stops
	)


static func _make(
	at: Vector2, half: Vector2, turn: float, base: float, top: float, flat: float, kind: StringName
) -> Solid:
	var solid := Solid.new()
	solid.at = at
	solid.half = half
	solid.turn = turn
	solid.axis = Vector2.from_angle(turn)
	solid.base = base
	solid.top = top
	solid.flat = flat
	solid.kind = kind
	solid.reach = maxf(half.x, half.y)
	return solid


func _file(solid: Solid, source: int, stops: bool) -> int:
	solid.id = _next
	_next += 1
	_solids[solid.id] = solid
	var under := _cases_under(solid)
	solid.first = under[0]
	for case in under:
		if _cases.has(case):
			_cases[case].append(solid)
		else:
			_cases[case] = [solid]
	if source != 0:
		solid.source = source
		if _sources.has(source):
			_sources[source].append(solid)
		else:
			_sources[source] = [solid]
	if stops:
		solid.circles = _rounds(solid)
		circles.append_array(Array(solid.circles))
	revision += 1
	return solid.id


## Le sol sur lequel les objets se mesurent ; inutile à qui n'appelle que `add`.
func setup(ground: Node3D) -> void:
	_ground = ground


## Creuse un solide et l'ouvre au cap `open_at`, sur `open_half` radians de part et d'autre.
func hollow_out(id: int, hollow: float, open_at: float, open_half: float) -> void:
	var solid: Solid = _solids[id]
	solid.hollow = hollow
	solid.open_at = open_at
	solid.open_half = open_half
	revision += 1


func find(id: int) -> Solid:
	return _solids.get(id)


func all() -> Array:
	flush()
	return _solids.values()


func remove(id: int) -> void:
	var solid: Solid = _solids.get(id)
	if solid == null:
		return
	_solids.erase(id)
	for case in _cases_under(solid):
		(_cases[case] as Array).erase(solid)
	if _sources.has(solid.source):
		(_sources[solid.source] as Array).erase(solid)
	for circle in solid.circles:
		circles.erase(circle)
	revision += 1


## Retire les solides d'un objet qui quitte le décor.
func drop(node: Node) -> void:
	var key := node.get_instance_id()
	_jobs = _jobs.filter(func(job: Job) -> bool: return job.source != key)
	for solid: Solid in (_sources.get(key, []) as Array).duplicate():
		remove(solid.id)
	_sources.erase(key)


## Retire tout ce qui touche le disque. Le décor, lui, passe par `drop` : un solide ne part qu'avec
## son objet.
func clear(at: Vector2, reach: float) -> void:
	for solid: Solid in near(at, reach):
		remove(solid.id)


## Les solides qui touchent le disque.
func near(at: Vector2, reach: float) -> Array[Solid]:
	if not _jobs.is_empty():
		flush()
	var out: Array[Solid] = []
	var low := Vector2i(((at - Vector2(reach, reach)) / CASE).floor())
	var high := Vector2i(((at + Vector2(reach, reach)) / CASE).floor())
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			var list: Variant = _cases.get(Vector2i(x, y))
			if list == null:
				continue
			for solid: Solid in list:
				# Rangé dans plusieurs cases, il est rendu par la première que l'on lit.
				if x != maxi(low.x, solid.first.x) or y != maxi(low.y, solid.first.y):
					continue
				var room: float = solid.reach + reach
				if at.distance_squared_to(solid.at) > room * room:
					continue
				if _touches(solid, at, reach):
					out.append(solid)
	return out


## Point du solide le plus proche de `at` ; `at` lui-même s'il est dedans.
func closest(solid: Solid, at: Vector2) -> Vector2:
	if solid.hollow > 0.0:
		return _closest_wall(solid, at)
	var away := at - solid.at
	var side := Vector2(-solid.axis.y, solid.axis.x)
	var here := Vector2(away.dot(solid.axis), away.dot(side))
	if (here / solid.half).length_squared() <= 1.0:
		return at
	var rim := _rim(solid.half, here)
	return solid.at + solid.axis * rim.x + side * rim.y


## Hauteur du dessus au-dessus de `at` : pleine sur la part plate, puis elle tombe en dôme vers le
## bord. Hors de l'emprise : le pied.
func height_over(solid: Solid, at: Vector2) -> float:
	var away := at - solid.at
	var far := (
		(Vector2(away.dot(solid.axis), away.dot(solid.axis.orthogonal())) / solid.half).length()
	)
	if far >= 1.0:
		return solid.base
	var edge := sqrt(clampf(solid.flat, 0.0, 0.98))
	var fall := maxf(far - edge, 0.0) / (1.0 - edge)
	return lerpf(solid.base, solid.top, sqrt(1.0 - fall * fall))


func _cases_under(solid: Solid) -> Array[Vector2i]:
	var all_round := Vector2(solid.reach, solid.reach)
	var first := Vector2i(((solid.at - all_round) / CASE).floor())
	if first == Vector2i(((solid.at + all_round) / CASE).floor()):
		return [first]
	# Boîte droite de l'ovale tourné.
	var c := absf(solid.axis.x)
	var s := absf(solid.axis.y)
	var box := Vector2(
		Vector2(solid.half.x * c, solid.half.y * s).length(),
		Vector2(solid.half.x * s, solid.half.y * c).length()
	)
	var low := Vector2i(((solid.at - box) / CASE).floor())
	var high := Vector2i(((solid.at + box) / CASE).floor())
	var out: Array[Vector2i] = []
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			out.append(Vector2i(x, y))
	return out


func _touches(solid: Solid, at: Vector2, reach: float) -> bool:
	if solid.hollow > 0.0:
		return _closest_wall(solid, at).distance_to(at) <= reach
	var away := at - solid.at
	var half := solid.half
	var inner := minf(half.x, half.y) + reach
	if away.length_squared() <= inner * inner:
		return true
	var along := absf(away.dot(solid.axis))
	var across := absf(away.dot(solid.axis.orthogonal()))
	if along > half.x + reach or across > half.y + reach:
		return false
	var here := Vector2(along, across)
	if (here / half).length_squared() <= 1.0:
		return true
	return _rim(half, here).distance_squared_to(here) <= reach * reach


## Point du bord d'un ovale droit le plus proche de `here` (centre à l'origine). On suit le cercle
## qui épouse le bord : cinq pas suffisent au millimètre près.
static func _rim(half: Vector2, here: Vector2) -> Vector2:
	var p := here.abs()
	var t := Vector2(0.7071, 0.7071)
	var a := half.x
	var b := half.y
	for step in 5:
		var on := Vector2(a * t.x, b * t.y)
		var bend := Vector2(
			(a * a - b * b) * t.x * t.x * t.x / a, (b * b - a * a) * t.y * t.y * t.y / b
		)
		var r := on.distance_to(bend)
		var q := p - bend
		var far := q.length()
		if far < 1e-9:
			break
		t = Vector2(
			clampf((q.x * r / far + bend.x) / a, 0.0, 1.0),
			clampf((q.y * r / far + bend.y) / b, 0.0, 1.0)
		)
		t = t.normalized()
	return Vector2(a * t.x * signf(here.x + 1e-12), b * t.y * signf(here.y + 1e-12))


## Paroi creuse : bord extérieur, bord intérieur, montants de l'entrée.
func _closest_wall(solid: Solid, at: Vector2) -> Vector2:
	var away := at - solid.at
	var side := Vector2(-solid.axis.y, solid.axis.x)
	var here := Vector2(away.dot(solid.axis), away.dot(side))
	var level := (here / solid.half).length()
	var facing := absf(angle_difference(away.angle(), solid.open_at)) < solid.open_half
	if not facing and level <= 1.0 and level >= solid.hollow:
		return at
	var best := Vector2.INF
	var gap := INF
	# Les montants : du bord intérieur au bord extérieur, de chaque côté de l'entrée.
	for hand: float in [-1.0, 1.0] if solid.open_half > 0.0 else []:
		var way := Vector2.from_angle(solid.open_at + hand * solid.open_half - solid.turn)
		var end := way / (way / solid.half).length()
		var spot := Geometry2D.get_closest_point_to_segment(here, end * solid.hollow, end)
		if spot.distance_to(here) < gap:
			gap = spot.distance_to(here)
			best = spot
	# Les deux bords, par petits arcs : l'entrée en retire une part, le plus proche se cherche.
	var rim := solid.half * (1.0 if level > 1.0 else solid.hollow)
	var full := TAU - 2.0 * solid.open_half
	var from := solid.open_at + solid.open_half - solid.turn
	var last := Vector2.INF
	for k in 49:
		var way := Vector2.from_angle(from + full * k / 48.0)
		var spot := way / (way / rim).length()
		if k > 0:
			var facet := Geometry2D.get_closest_point_to_segment(here, last, spot)
			if facet.distance_to(here) < gap:
				gap = facet.distance_to(here)
				best = facet
		last = spot
	return solid.at + solid.axis * best.x + side * best.y


## Cercles qui couvrent l'ovale sans en sortir : un seul s'il est presque rond, sinon une file.
static func _rounds(solid: Solid) -> PackedVector3Array:
	var long := solid.reach
	var short := minf(solid.half.x, solid.half.y)
	if long <= short * ROUND:
		return PackedVector3Array([Vector3(solid.at.x, solid.at.y, sqrt(long * short))])
	var way := solid.axis if solid.half.x >= solid.half.y else solid.axis.orthogonal()
	var count := clampi(ceili(long / short), 2, 6)
	var out := PackedVector3Array()
	for k in count:
		var off := lerpf(-1.0, 1.0, float(k) / (count - 1)) * (long - short)
		var spot := solid.at + way * off
		out.append(Vector3(spot.x, spot.y, short * sqrt(1.0 - 0.6 * pow(off / long, 2.0))))
	return out


# --- Mesure des objets posés. `frame` : repère du monde. Les demandes s'empilent ; `flush` les
# mesure ensemble, sur tous les cœurs, et range les solides dans l'ordre des demandes. ---


## Une pierre : la boule aplatie qui épouse son maillage, coupée par le sol ; ses vrais points dès
## qu'elle est grosse, ou hérissée (`rough` sous 1, qui réduit aussi la part plate).
func stone(mesh: Mesh, frame: Transform3D, node: Node, stops := false, rough := 1.0) -> void:
	_ask(_stone, mesh, frame, node, &"pierre", stops, rough)


## Une pièce longue ou plate (dalle, pan de mur, socle) : colonnes verticales sur son emprise. Celles
## dont le dessous touche terre comptent, regroupées en morceaux ; ailleurs on passe dessous.
func piece(mesh: Mesh, frame: Transform3D, node: Node, stops := false) -> void:
	_ask(_piece, mesh, frame, node, &"ruine", stops, 1.0)


## Une colonne d'aplomb, seulement tournée et agrandie.
func shaft(mesh: Mesh, frame: Transform3D, node: Node, stops := false) -> void:
	_ask(_upright, mesh, frame, node, &"relief", stops, 1.0)


## Un arbre debout (`Shapes.tree`, de rayon `trunk` et de hauteur `tall` avant agrandissement) : son
## fût à hauteur de cheville, racines naissantes comprises, jamais son houppier.
func tree(frame: Transform3D, trunk: float, tall: float, node: Node, stops := false) -> void:
	var size := frame.basis.x.length()
	var at := _flat(frame.origin)
	# Le fût s'évase vers le pied : 1,9 fois son rayon à 0,3 m sous terre, 1,08 à l'anneau suivant.
	var girth := trunk * size * lerpf(1.9, 1.08, minf(0.45 / (0.097 * (tall + 0.3)), 1.0))
	add(
		at,
		Vector2(girth, girth),
		0.0,
		_ground.height(at.x, at.y),
		frame.origin.y + tall * size,
		0.0,
		&"bois",
		node,
		stops
	)


## Sommets d'un maillage que son auteur a encore sous la main : les relire dans le moteur coûte des
## millisecondes.
func learn(mesh: Mesh, points: PackedVector3Array) -> void:
	if not _shapes.has(mesh):
		_points[mesh] = points


## Sinon, une esquisse d'après la boîte du maillage : un corps à peu près rond dont la largeur vaut
## `share` de la boîte.
func sketch(mesh: Mesh, share: float) -> void:
	var box := mesh.get_aabb()
	var half := box.size * 0.5 * Vector3(share, 1.0, share)
	var points := PackedVector3Array()
	for k in 160:
		var up := 1.0 - (k + 0.5) / 80.0
		var turn := k * 2.399963
		var wide := sqrt(1.0 - up * up)
		points.append(box.get_center() + Vector3(cos(turn) * wide, up, sin(turn) * wide) * half)
	learn(mesh, points)


func _ask(
	how: Callable,
	mesh: Mesh,
	frame: Transform3D,
	node: Node,
	kind: StringName,
	stops: bool,
	part: float
) -> void:
	var job := Job.new()
	job.how = how
	job.mesh = mesh
	job.frame = frame
	job.source = node.get_instance_id()
	job.kind = kind
	job.stops = stops
	job.part = part
	_jobs.append(job)


## Mesure et range ce qui attend. Chaque chantier du décor l'appelle en finissant ; une lecture le
## fait au besoin, `circles` non.
func flush() -> void:
	if _jobs.is_empty():
		return
	var jobs := _jobs
	_jobs = []
	var fresh: Array[Job] = []
	for job in jobs:
		if not _shapes.has(job.mesh):
			_shapes[job.mesh] = null
			if not _points.has(job.mesh):
				_points[job.mesh] = job.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			fresh.append(job)
	var shapes := []
	shapes.resize(fresh.size())
	_share_out(
		func(i: int) -> void: shapes[i] = _shape(fresh[i], _points[fresh[i].mesh]), fresh.size()
	)
	for i in fresh.size():
		_shapes[fresh[i].mesh] = shapes[i]
		_points.erase(fresh[i].mesh)
	var found := []
	found.resize(jobs.size())
	var batches := ceili(jobs.size() / float(BATCH))
	_share_out(
		func(batch: int) -> void:
			for i in range(batch * BATCH, mini((batch + 1) * BATCH, jobs.size())):
				found[i] = jobs[i].how.call(jobs[i], _shapes[jobs[i].mesh]),
		batches
	)
	for i in jobs.size():
		for solid: Solid in found[i]:
			_file(solid, jobs[i].source, jobs[i].stops)


static func _share_out(work: Callable, count: int) -> void:
	if count == 0:
		return
	WorkerThreadPool.wait_for_group_task_completion(
		WorkerThreadPool.add_group_task(work, count, -1, true)
	)


## Ce qu'on garde d'un maillage : [boule, points clairsemés, ovale du pied, hauteur], selon l'usage.
static func _shape(job: Job, points: PackedVector3Array) -> Array:
	if job.how.get_method() != &"_upright":
		return [_ball(points), _sample(points)]
	var outline := PackedVector2Array()
	var high := 0.0
	for p in points:
		high = maxf(high, p.y)
		outline.append(_flat(p))
	return [null, null, oval_around(outline), high]


func _stone(job: Job, shape: Array) -> Array:
	var ball: Transform3D = shape[0]
	var centre := job.frame * ball.origin
	var axes := job.frame.basis * ball.basis
	var level: float = _ground.height(centre.x, centre.z)
	var x := Vector3(axes.x.x, axes.y.x, axes.z.x)
	var y := Vector3(axes.x.y, axes.y.y, axes.z.y)
	var z := Vector3(axes.x.z, axes.y.z, axes.z.z)
	var top := centre.y + y.length()
	if top - level < LOW:
		return []
	if top - level > BIG or job.part < 1.0:
		return _boulder(job, shape[1], level)
	# Le sol penche : on redresse la boule avec lui, la coupe devient horizontale.
	if top - level > 0.15:
		var up: Vector3 = _ground.normal(centre.x, centre.z)
		y += x * (up.x / up.y) + z * (up.z / up.y)
	var tall := y.length_squared()
	var cut := level - centre.y
	var lean := Vector2(x.dot(y), z.dot(y))
	var part := 1.0
	var at := Vector2(centre.x, centre.z)
	if cut > 0.0:
		part = 1.0 - cut * cut / tall
		if part <= 0.0:
			return []
		at += lean * (cut / tall)
	# Dessous dégagé : l'ombre portée entière ; coupée à mi-hauteur : la section.
	var hold := 1.0 - clampf(-cut / sqrt(tall), 0.0, 1.0)
	var xx := (x.length_squared() - lean.x * lean.x / tall * hold) * part
	var zz := (z.length_squared() - lean.y * lean.y / tall * hold) * part
	var xz := (x.dot(z) - lean.x * lean.y / tall * hold) * part
	var mean := (xx + zz) * 0.5
	var spread := Vector2((xx - zz) * 0.5, xz)
	var half := Vector2(sqrt(mean + spread.length()), sqrt(maxf(mean - spread.length(), 1e-6)))
	# Part où la pente du dôme reste sous `STAND`.
	var ease := STAND * STAND * half.x * half.y / part / tall
	return [
		_make(
			at,
			half,
			spread.angle() * 0.5,
			level,
			top,
			minf(ease / (1.0 + ease) / part, 1.0),
			job.kind
		)
	]


func _boulder(job: Job, sample: PackedVector3Array, level: float) -> Array:
	var points: PackedVector3Array = job.frame * sample
	var middle := _flat(job.frame.origin)
	var up: Vector3 = _ground.normal(middle.x, middle.y)
	var slope := Vector2(up.x, up.z) / -up.y
	var soil: float = _ground.height(middle.x, middle.y)
	var out := PackedVector2Array()
	var top := -INF
	for p in points:
		var flat := Vector2(p.x, p.z)
		var over := p.y - soil - slope.dot(flat - middle)
		if over > 0.0:
			top = maxf(top, p.y)
			if over < PASSAGE * 2.0:
				out.append(flat)
	var oval := oval_around(out)
	if oval.is_empty() or top - level < LOW:
		return []
	# Part du dessus à moins d'un cinquième du sommet.
	var high := PackedVector2Array()
	for p in points:
		if p.y > top - (top - level) * 0.2:
			high.append(Vector2(p.x, p.z))
	var half: Vector2 = oval[1]
	var plate := oval_around(high)
	var flat_part := 0.0
	if not plate.is_empty():
		var wide: Vector2 = plate[1]
		flat_part = minf(wide.x * wide.y / (half.x * half.y), 1.0) * job.part
	return [_make(oval[0], half, oval[2], level, top, flat_part, job.kind)]


## Boule aplatie équivalente à un maillage : centre et axes, dans son repère.
static func _ball(points: PackedVector3Array) -> Transform3D:
	var stride := maxi(points.size() / 600, 1)
	var mean := Vector3.ZERO
	var count := 0
	for i in range(0, points.size(), stride):
		mean += points[i]
		count += 1
	mean /= count
	var a := Vector3.ZERO
	var b := Vector3.ZERO
	for i in range(0, points.size(), stride):
		var p := points[i] - mean
		a += p * p
		b += Vector3(p.x * p.y, p.y * p.z, p.z * p.x)
	a *= 3.0 / count
	b *= 3.0 / count
	# Racine triangulaire de la matrice : assez pour des longueurs et des coupes.
	var xx := sqrt(a.x)
	var yx := b.x / xx
	var zx := b.z / xx
	var yy := sqrt(maxf(a.y - yx * yx, 1e-8))
	var zy := (b.y - zx * yx) / yy
	var zz := sqrt(maxf(a.z - zx * zx - zy * zy, 1e-8))
	return Transform3D(
		Basis(Vector3(xx, yx, zx), Vector3(0.0, yy, zy), Vector3(0.0, 0.0, zz)), mean
	)


func _piece(job: Job, shape: Array) -> Array:
	var ground := _ground
	var frame := job.frame
	var points: PackedVector3Array = frame * (shape[1] as PackedVector3Array)
	var along := Vector2(frame.basis.x.x, frame.basis.x.z).normalized()
	var across := along.orthogonal()
	var columns := {}
	for p in points:
		var flat := Vector2(p.x, p.z)
		var key := Vector2i(floori(flat.dot(along) / COLUMN), floori(flat.dot(across) / COLUMN))
		var held: Variant = columns.get(key)
		if held is Array:
			var list: Array = held
			var lowest: Vector3 = list[0]
			var highest: Vector3 = list[1]
			if p.y < lowest.y:
				list[0] = p
			elif p.y > highest.y:
				list[1] = p
			list.append(p)
		else:
			columns[key] = [p, p, p]
	var solid := []
	var low := Vector2.INF
	var high := -Vector2.INF
	for key: Vector2i in columns:
		var list: Array = columns[key]
		var high_point: Vector3 = list[1]
		var level: float = ground.height(high_point.x, high_point.z)
		if (list[0] as Vector3).y - level > PASSAGE or high_point.y - level < LOW:
			continue
		solid.append([key, level, list])
		low = low.min(Vector2(key))
		high = high.max(Vector2(key) + Vector2.ONE)
	var out := []
	if solid.is_empty():
		return out
	var parts := ((high - low) * COLUMN / PART).round().max(Vector2.ONE)
	var pitch := (high - low) / parts
	var groups := {}
	for column: Array in solid:
		# Les morceaux se recouvrent d'une colonne : pas d'encoche entre deux ovales.
		var spot := Vector2(column[0] as Vector2i) - low + Vector2.ONE * 0.5
		var first := ((spot - Vector2.ONE * 0.6) / pitch).floor().max(Vector2.ZERO)
		var last := ((spot + Vector2.ONE * 0.6) / pitch).floor().min(parts - Vector2.ONE)
		for i in range(int(first.x), int(last.x) + 1):
			for j in range(int(first.y), int(last.y) + 1):
				groups.get_or_add(Vector2i(i, j), []).append(column)
	for group: Array in groups.values():
		var foot := PackedVector2Array()
		var base := INF
		var top := -INF
		for column: Array in group:
			base = minf(base, column[1])
			top = maxf(top, (column[2][1] as Vector3).y)
			var under: float = column[1]
			var soil := under - 0.02
			for p: Vector3 in column[2]:
				if p.y > soil:
					foot.append(Vector2(p.x, p.z))
		var oval := oval_around(foot)
		if oval.is_empty():
			continue
		var level_top := 0
		for column: Array in group:
			if (column[2][1] as Vector3).y > top - 0.2:
				level_top += 1
		var half: Vector2 = oval[1]
		var flat := float(level_top) / group.size() * smoothstep(0.05, 0.25, minf(half.x, half.y))
		out.append(_make(oval[0], half, oval[2], base, top, flat, job.kind))
	return out


func _upright(job: Job, shape: Array) -> Array:
	var foot: Array = shape[2]
	if foot.is_empty():
		return []
	var frame := job.frame
	var middle: Vector2 = foot[0]
	var way := Vector2.from_angle(foot[2])
	var turn := _flat(frame.basis * Vector3(way.x, 0.0, way.y)).angle()
	var at := _flat(frame * Vector3(middle.x, 0.0, middle.y))
	var level: float = _ground.height(at.x, at.y)
	var top: float = frame.origin.y + float(shape[3]) * frame.basis.y.length()
	if top - level < LOW:
		return []
	return [
		_make(
			at, (foot[1] as Vector2) * frame.basis.x.length(), turn, level, top, job.part, job.kind
		)
	]


## Points d'un maillage, un par petite boîte, le plus loin du centre.
static func _sample(points: PackedVector3Array) -> PackedVector3Array:
	var middle := Vector3.ZERO
	for i in 64:
		middle += points[points.size() * i / 64] / 64.0
	var kept := {}
	for i in range(0, points.size(), maxi(points.size() / 5000, 1)):
		var p := points[i]
		var key := Vector3i((p / GRAIN).floor())
		if (
			not kept.has(key)
			or p.distance_squared_to(middle) > (kept[key] as Vector3).distance_squared_to(middle)
		):
			kept[key] = p
	return PackedVector3Array(kept.values())


## Ovale de même aire et de mêmes moments que le contour des points : [centre, demi-axes, cap].
static func oval_around(points: PackedVector2Array) -> Array:
	var hull := Geometry2D.convex_hull(points)
	if hull.size() < 4:
		return []
	var origin := hull[0]
	var area := 0.0
	var first := Vector2.ZERO
	var xx := 0.0
	var yy := 0.0
	var xy := 0.0
	for i in hull.size() - 1:
		var p := hull[i] - origin
		var q := hull[i + 1] - origin
		var cross := p.cross(q)
		area += cross
		first += (p + q) * cross
		xx += (p.x * p.x + p.x * q.x + q.x * q.x) * cross
		yy += (p.y * p.y + p.y * q.y + q.y * q.y) * cross
		xy += (2.0 * p.x * p.y + p.x * q.y + q.x * p.y + 2.0 * q.x * q.y) * cross
	if absf(area) < 1e-5:
		return []
	var centre := first / (3.0 * area)
	xx = xx / (6.0 * area) - centre.x * centre.x
	yy = yy / (6.0 * area) - centre.y * centre.y
	xy = xy / (12.0 * area) - centre.x * centre.y
	var spread := Vector2((xx - yy) * 0.5, xy)
	var mean := (xx + yy) * 0.5
	var half := Vector2(sqrt(mean + spread.length()), sqrt(maxf(mean - spread.length(), 1e-8)))
	half *= sqrt(absf(area) * 0.5 / (PI * half.x * half.y))
	return [origin + centre, half, spread.angle() * 0.5]


## Un poteau rond, du pied à la tête, penché ou non.
func post(
	from: Vector3, to: Vector3, radius: float, kind: StringName, node: Node, stops := false
) -> void:
	var level: float = _ground.height(from.x, from.z)
	var rise := to - from
	if to.y - level < LOW:
		return
	# Le poteau à hauteur de corps : du sol à `PASSAGE`.
	var a := from + rise * clampf((level - from.y) / rise.y, 0.0, 1.0)
	var b := from + rise * clampf((level + PASSAGE - from.y) / rise.y, 0.0, 1.0)
	var way := _flat(b - a)
	var turn := way.angle() if way.length() > 1e-4 else 0.0
	var at := _flat(a + b) * 0.5
	level = _ground.height(at.x, at.y)
	add(at, Vector2(radius + way.length() * 0.5, radius), turn, level, to.y, 0.0, kind, node, stops)


## Un long corps couché (tronc, tuyau) qui suit `path` : une file d'ovales d'un mètre environ.
func along(
	path: PackedVector3Array,
	radii: PackedFloat32Array,
	kind: StringName,
	node: Node,
	stops := false
) -> void:
	var from := 0
	while from < path.size() - 1:
		var to := from + 1
		var girth := maxf(radii[from], radii[to])
		var top := maxf(path[from].y + radii[from], path[to].y + radii[to])
		while to < path.size() - 1 and _flat(path[to + 1] - path[from]).length() <= PART * 1.2:
			to += 1
			girth = maxf(girth, radii[to])
			top = maxf(top, path[to].y + radii[to])
		var way := _flat(path[to] - path[from])
		var at := _flat(path[to] + path[from]) * 0.5
		var level: float = _ground.height(at.x, at.y)
		if top - level >= LOW and way.length() > 1e-4:
			var half := Vector2(maxf(way.length() * 0.6, girth), girth)
			add(at, half, way.angle(), level, top, 0.35, kind, node, stops)
		from = to


static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


## Le gîte : un seul ovale creux, ajusté sur la paroi à hauteur de corps, ouvert là où rien ne barre.
## `points` : repère du monde ; `mouth` : direction de l'entrée. Rend 0 si la paroi ne se lit pas.
func den(place: Vector2, mouth: Vector2, points: PackedVector3Array, node: Node) -> int:
	const SECTORS := 48
	var inner := PackedFloat32Array()
	inner.resize(SECTORS)
	inner.fill(INF)
	var outer := PackedFloat32Array()
	outer.resize(SECTORS)
	var walls: Array[Vector3] = []
	var side := Vector2(-mouth.y, mouth.x)
	var top := -INF
	for p in points:
		var off := Vector2(p.x, p.z) - place
		if off.length_squared() > 25.0:
			continue
		var level: float = _ground.height(p.x, p.z)
		top = maxf(top, p.y)
		if p.y < level + 0.05 or p.y > level + PASSAGE:
			continue
		var here := Vector2(off.dot(mouth), off.dot(side))
		var sector := posmod(roundi(here.angle() / TAU * SECTORS), SECTORS)
		walls.append(Vector3(here.x, here.y, sector))
		inner[sector] = minf(inner[sector], here.length())
	# Épaisseur : ce qui suit le bord intérieur sans trou, au plus 0,9 m (les racines s'en vont au loin).
	for wall in walls:
		var far := Vector2(wall.x, wall.y).length()
		if far < inner[int(wall.z)] + 0.9:
			outer[int(wall.z)] = maxf(outer[int(wall.z)], far)
	var rim := PackedVector2Array()
	for k in SECTORS:
		if outer[k] > 0.0:
			rim.append(Vector2.from_angle(TAU * k / SECTORS) * outer[k])
	if rim.size() < 12:
		return 0
	# Ovale droit dans le repère de l'entrée : A x² + B x + C y² = 1, au mieux.
	var m := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	var v := Vector3.ZERO
	for p in rim:
		var row := Vector3(p.x * p.x, p.x, p.y * p.y)
		m.x += row * row.x
		m.y += row * row.y
		m.z += row * row.z
		v += row
	if absf(m.determinant()) < 1e-9:
		return 0
	var fit := m.inverse() * v
	if fit.x <= 0.0 or fit.z <= 0.0:
		return 0
	var shift := -fit.y / (2.0 * fit.x)
	var size := 1.0 + fit.x * shift * shift
	var half := Vector2(sqrt(size / fit.x), sqrt(size / fit.z))
	# Vus du centre de l'ovale : bord intérieur, et arc libre autour de l'entrée. Quelques brins qui
	# pendent ne ferment rien : il faut la moitié de la matière du fond.
	var depths := PackedFloat32Array()
	var filled := PackedInt32Array()
	filled.resize(SECTORS / 2 + 1)
	var front := 0.0
	for wall in walls:
		var here := Vector2(wall.x - shift, wall.y)
		var level := (here / half).length()
		if level < 1.15 and level > 0.4:
			filled[roundi(absf(here.angle()) / TAU * SECTORS)] += 1
	var usual := filled.duplicate()
	usual.sort()
	var free := 0
	while free < SECTORS / 4 and filled[free] * 2 < usual[usual.size() / 2]:
		free += 1
	var open_half := (free - 0.5) / SECTORS * TAU
	var tips := PackedFloat32Array()
	for wall in walls:
		if absf(Vector2(wall.x - shift, wall.y).angle()) > open_half and wall.x > shift:
			tips.append(wall.x - shift)
	tips.sort()
	if not tips.is_empty():
		front = tips[int((tips.size() - 1) * 0.95)]
	# L'ovale ne dépasse pas le bout de la paroi : pas de mur devant le seuil.
	while open_half < PI * 0.6:
		var way := Vector2.from_angle(open_half)
		if way.x / (way / half).length() <= front + 0.05:
			break
		open_half += 0.02
	for k in SECTORS:
		if inner[k] < INF:
			var here := Vector2.from_angle(TAU * k / SECTORS) * inner[k] - Vector2(shift, 0.0)
			depths.append((here / half).length())
	depths.sort()
	var level_at: float = _ground.height(place.x, place.y)
	var id := add(place + mouth * shift, half, mouth.angle(), level_at, top, 0.0, &"gite", node)
	hollow_out(
		id, clampf(depths[depths.size() / 2], 0.3, 0.92), mouth.angle(), maxf(open_half, 0.0)
	)
	return id
