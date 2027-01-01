extends Node3D
## Organes étranges posés sur un corps déjà habillé : crêtes, voile, barbillons, antennes,
## branchies, poche vocale, bulbes, yeux en plus, paupières. Tout se déduit de la peau (sommets et
## poids) : aucun corps n'est supposé. Purement visuel. Ici les outils ; ce que chaque corps porte
## est dans `organs_heritage.gd`.

const APPENDAGE := preload("res://creature/shaders/appendage.gdshader")
const SAC := preload("res://creature/shaders/sac.gdshader")
const STEPS := 7
const EYE := preload("res://creature/shaders/eye.gdshader")
const Tones := preload("res://creature/scripts/coat_tones.gd")
## Cases de la grille des sommets, en nombre sur la plus grande dimension du corps.
const GRID := 14.0
## Part d'une lueur qui reste en plein jour, quand elle n'est faite que pour l'ombre.
const DAY_GLOW := 0.08
## Ce qu'est un sommet d'appendice, dans CUSTOM0.w : 0, un ruban ; un tube ; une peau de crête.
const TUBE := 1.0
const WEB := 2.0
## Boîte de tri des pièces quand le corps n'a pas donné la sienne.
const ROOM := AABB(Vector3(-5, -3, -5), Vector3(10, 8, 10))
## Traîne la plus longue d'un appendice, en part de sa longueur souple.
const TRAIL := 0.75

var _points: PackedVector3Array
var _normals: PackedVector3Array
var _bones: PackedInt32Array
var _weights: PackedFloat32Array
var _skeleton: Skeleton3D
var _binds: Skin
var _random := RandomNumberGenerator.new()

## Mailles en cours de construction, par nom de matière.
var _mesh := {}
var _appendages: Array[ShaderMaterial] = []
var _sails: Array[ShaderMaterial] = []
## Crins : ils se couchent avec la vitesse.
var _manes: Array[ShaderMaterial] = []
var _sacs: Array[Dictionary] = []
## Pour une carcasse entamée : chaque maille de brins, et par suite de points [sommet de peau qui les porte, premier
## point] ; puis les pièces posées sur un os, et leur place au repos.
var _sown: Array[Array] = []
var _pinned: Array[Array] = []
var _eyes: Array[Dictionary] = []
## La peau du corps, dont le capuchon se ferme sur chaque œil, et ce qu'on lui en a dit.
var _hide: ShaderMaterial
var _lid_up := PackedVector4Array()
var _lid_out := PackedVector3Array()
## Visage du mât : l'os, sa taille, et les yeux de la recette à leur nouvelle place.
var _mast := -1
var _unit := 0.0
var _face_at := Vector3.ZERO
var _face_eyes: Array[Dictionary] = []
var _call := 0.0
## Lueurs propres aux poches et lampes, à pleine vigueur.
var _lights: Array[Array] = []
var _vigor := 1.0
## La nuit, de 0 à 1.
var _dark := 0.0
## Vrai : les lueurs des pièces suivantes ne se voient que dans l'ombre.
var _shade_only := false
## Les teintes de la robe (`coat_tones.gd`).
var _tones := {}
var _clock := 0.0
## Traîne des appendices : elle retarde, dépasse, revient.
var _trail := Vector3.ZERO
var _trail_pace := Vector3.ZERO
var _nape := Vector3.ZERO
## Sommets rangés par case (`sort_points`), partagés par les corps d'une même espèce : lus, jamais
## modifiés.
var _grid := {}
## Boîte où reste la peau dans toutes les poses, donnée par `living_skin.gd` avant les pièces.
var room := AABB()


## La robe du corps (`look["skin"]`) : à donner avant `setup`.
func wear(skin: Dictionary) -> void:
	_tones = Tones.of(skin)


## `grid` : `sort_points` des sommets de `data`.
func setup(
	data: Dictionary, grid: Dictionary, skeleton: Skeleton3D, binds: Skin, mast_face := true
) -> void:
	_points = data["vertices"]
	_normals = data["normals"]
	_bones = data["bones"]
	_weights = data["weights"]
	_skeleton = skeleton
	_binds = binds
	_random.seed = 29
	_grid = grid
	_mast = -1
	_face_eyes.clear()
	# Une espèce tirée garde ses yeux là où sa recette les met, sans visage ajouté.
	if mast_face:
		_plan_face(data)


## Comme `nearest`, parmi les seuls sommets que porte un des os `held` et à moins de `reach` : une
## pièce du flanc ne se plante pas dans le doigt d'aile qui le frôle. Rien de tel : le plus proche.
func nearest_on(at: Vector3, held: PackedInt32Array, reach: float) -> int:
	var low: PackedVector3Array = _grid["low"]
	var items: Array[PackedInt32Array] = _grid["items"]
	var side: Vector3 = Vector3.ONE * _grid["side"]
	var best := -1
	var away := reach * reach
	for c in low.size():
		if at.distance_squared_to(at.clamp(low[c], low[c] + side)) > away:
			continue
		for i in items[c]:
			var d := _points[i].distance_squared_to(at)
			if d < away and held.has(bone_of(i)):
				away = d
				best = i
	return best if best >= 0 else nearest(at)


## Le pied d'une pièce sous `guess` : `at`, le sommet qui la porte ; `place`, le point de la peau ;
## `normal`. La place glisse à plat autour du sommet : une rangée de pieds reste une ligne, elle ne
## saute pas d'un sommet à l'autre.
func settle(guess: Vector3, held: PackedInt32Array, reach: float) -> Dictionary:
	var i := nearest_on(guess, held, reach)
	var n := _normals[i]
	var slip := guess - _points[i]
	slip -= n * slip.dot(n)
	var most: float = float(_grid["side"]) * 0.12
	return {"at": i, "place": _points[i] + slip.limit_length(most), "normal": n}


## Point d'une chaîne d'os à `at` mètres de son début : `center`, `radius`, `ahead` (le sens de la
## chaîne) et `dorsal`, le côté du dos : au-dessus d'un tronc couché, derrière un cou dressé.
static func along_bones(plan: RefCounted, chain: PackedInt32Array, at: float) -> Dictionary:
	var left := maxf(at, 0.0)
	for k in chain.size():
		var bone: RefCounted = plan.bones[chain[k]]
		var length: float = bone.length()
		if left > length and k < chain.size() - 1:
			left -= length
			continue
		var t := clampf(left / maxf(length, 0.0001), 0.0, 1.0)
		var from: Vector3 = bone.head
		var to: Vector3 = bone.tail
		var ahead := (to - from).normalized()
		var dorsal := Vector3(0.0, ahead.z, -ahead.y)
		return {
			"center": from.lerp(to, t),
			"radius": lerpf(bone.radius_head, bone.radius_tail, t),
			"ahead": ahead,
			"dorsal": dorsal.normalized() if dorsal.length() > 0.01 else Vector3.UP
		}
	return {"center": Vector3.ZERO, "radius": 0.1, "ahead": Vector3.BACK, "dorsal": Vector3.UP}


static func chain_length(plan: RefCounted, chain: PackedInt32Array) -> float:
	var total := 0.0
	for i in chain:
		total += plan.bones[i].length()
	return total


## Range les sommets par case : `side`, le côté d'une case ; `low`, le coin bas de chaque case
## occupée ; `items`, ses sommets, du premier au dernier. Peut tourner dans un fil.
static func sort_points(points: PackedVector3Array) -> Dictionary:
	var low := PackedVector3Array()
	var items: Array[PackedInt32Array] = []
	if points.is_empty():
		return {"side": 1.0, "low": low, "items": items}
	var box := AABB(points[0], Vector3.ZERO)
	for p in points:
		box = box.expand(p)
	var side := maxf(box.get_longest_axis_size() / GRID, 0.001)
	var cells := {}
	for i in points.size():
		var key := Vector3i((points[i] / side).floor())
		if not cells.has(key):
			cells[key] = []
		cells[key].append(i)
	for key: Vector3i in cells:
		low.append(Vector3(key) * side)
		items.append(PackedInt32Array(cells[key]))
	return {"side": side, "low": low, "items": items}


## Sommet de peau le plus proche d'un point du repos ; à égalité, le premier.
func nearest(at: Vector3) -> int:
	return nearest_of(_grid, _points, at)


## Comme `nearest`, sans corps : `grid` vient de `sort_points(points)`.
static func nearest_of(grid: Dictionary, points: PackedVector3Array, at: Vector3) -> int:
	var low: PackedVector3Array = grid["low"]
	var items: Array[PackedInt32Array] = grid["items"]
	var far := PackedFloat32Array()
	far.resize(low.size())
	var closest := 0
	var side := Vector3.ONE * float(grid["side"])
	for c in low.size():
		far[c] = at.distance_squared_to(at.clamp(low[c], low[c] + side))
		if far[c] < far[closest]:
			closest = c
	var best := 0
	var away := INF
	# La case la plus proche d'abord : elle écarte presque toutes les autres.
	for k in low.size() + 1:
		var c := closest if k == 0 else k - 1
		if far[c] > away * 1.0001 + 1e-9:
			continue
		for i in items[c]:
			var d := points[i].distance_squared_to(at)
			if d < away or (d == away and i < best):
				away = d
				best = i
	return best


## Les sommets à moins de `reach` d'un point du repos, du premier au dernier.
static func within(
	grid: Dictionary, points: PackedVector3Array, at: Vector3, reach: float
) -> PackedInt32Array:
	var low: PackedVector3Array = grid["low"]
	var items: Array[PackedInt32Array] = grid["items"]
	var side := Vector3.ONE * float(grid["side"])
	var most := reach * reach
	var found := PackedInt32Array()
	for c in low.size():
		if at.distance_squared_to(at.clamp(low[c], low[c] + side)) > most * 1.0001 + 1e-9:
			continue
		for i in items[c]:
			if points[i].distance_squared_to(at) < most:
				found.append(i)
	found.sort()
	return found


## Ligne du dos : `count` sommets de `from` à `to` (cotes z), le plus haut de chaque tranche.
func ridge_line(from: float, to: float, count: int, width: float) -> PackedInt32Array:
	var best := PackedInt32Array()
	best.resize(count)
	best.fill(-1)
	var span := to - from
	for i in _points.size():
		var p := _points[i]
		if absf(p.x) > width:
			continue
		var k := int((p.z - from) / span * count)
		if k < 0 or k >= count:
			continue
		if best[k] < 0 or p.y > _points[best[k]].y:
			best[k] = i
	var line := PackedInt32Array()
	for i in best:
		if i >= 0:
			line.append(i)
	return line


func point(i: int) -> Vector3:
	return _points[i]


func normal(i: int) -> Vector3:
	return _normals[i]


## Une matière d'appendice : les brins qui la nomment partagent une maille.
func material(name: String, values: Dictionary, sail := false) -> void:
	var made := ShaderMaterial.new()
	made.shader = APPENDAGE
	for key: String in values:
		made.set_shader_parameter(key, values[key])
	_mesh[name] = {
		"material": made,
		"v": PackedVector3Array(),
		"n": PackedVector3Array(),
		"uv": PackedVector2Array(),
		"uv2": PackedVector2Array(),
		"t": PackedFloat32Array(),
		"c": PackedFloat32Array(),
		"b": PackedInt32Array(),
		"w": PackedFloat32Array(),
		"i": PackedInt32Array(),
		# Par suite de points portés par le même sommet : ce sommet, le premier point. Et la pousse d'une membrane.
		"at": PackedInt32Array(),
		# Plus grand écart d'un sommet à son ancrage, plus grande longueur souple (voir `finish`).
		"out": 0.0,
		"soft": 0.0
	}
	_appendages.append(made)
	if _shade_only and float(values.get("glow", 0.0)) > 0.0:
		_lights.append([made, float(values["glow"]), true])
	if sail:
		_sails.append(made)


## Un brin ou une feuille plantée au sommet `at`. `leaf` : élargie au milieu, sinon effilée.
func strand(
	name: String, at: int, way: Vector3, side: Vector3, length: float, width: float, leaf := false
) -> void:
	var m: Dictionary = _mesh[name]
	var first: int = m.v.size()
	var phase := _random.randf() * TAU
	way = way.normalized()
	side = (side - way * side.dot(way)).normalized()
	var root := _points[at] - _normals[at] * width * 0.3
	for k in STEPS + 1:
		var s := float(k) / STEPS
		var w := width * (sin(PI * clampf(s * 0.86 + 0.1, 0.0, 1.0)) if leaf else 1.0 - 0.8 * s)
		for side_index in 2:
			_vertex(
				m,
				at,
				root + side * w * (side_index - 0.5),
				way,
				Vector2(side_index, s),
				Vector2(length, phase)
			)
		if k < STEPS:
			var a := first + k * 2
			m.i.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])


## Un crin : ruban très fin, effilé jusqu'au rien, courbé par `bend` (en longueurs).
func bristle(
	name: String, at: int, way: Vector3, bend: Vector3, length: float, width: float
) -> void:
	var m: Dictionary = _mesh[name]
	var first: int = m.v.size()
	var phase := _random.randf() * TAU
	way = way.normalized()
	# Chaque ruban est tourné au hasard : la touffe a de l'épaisseur sous tous les angles.
	var side := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
	side = side.rotated(way, _random.randf() * PI)
	var root := _points[at] - _normals[at] * width
	# Trempés, les crins d'une même case de 7 cm se rejoignent en mèche (voir le shader).
	var clump := (root / 0.07).floor() * 0.07 + Vector3.ONE * 0.035 - root
	for k in STEPS + 1:
		var s := float(k) / STEPS
		var w := width * pow(1.0 - s * 0.96, 0.8)
		for e in 2:
			_vertex(
				m,
				at,
				root + side * w * (e - 0.5) + bend * length * s * s,
				way,
				Vector2(e, s),
				Vector2(length, phase),
				clump
			)
		if k < STEPS:
			var a := first + k * 2
			m.i.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])


## Tube fermé, rond sous tous les angles, le long de `path` (places au repos, pied enfoncé dans la
## peau). `seats` : le sommet qui porte chaque anneau, ou un seul pour tous ; `radii` et `soft` :
## rayon et souplesse de chaque anneau (0 au pied, 1 au bout). Le shader rend `way * length * soft`,
## retiré ici : deux tubes de mêmes `way`, `length` et `phase` bougent d'un seul tenant.
func tube(
	name: String,
	seats: PackedInt32Array,
	path: PackedVector3Array,
	radii: PackedFloat32Array,
	soft: PackedFloat32Array,
	way: Vector3,
	length: float,
	phase: float,
	sides := 6
) -> void:
	var m: Dictionary = _mesh[name]
	var first: int = m.v.size()
	var last := path.size() - 1
	var turn := Vector3.ZERO
	for k in last + 1:
		var ahead := (path[mini(k + 1, last)] - path[maxi(k - 1, 0)]).normalized()
		if k == 0:
			turn = ahead.cross(Vector3.UP if absf(ahead.y) < 0.9 else Vector3.RIGHT)
		# Porté d'un anneau au suivant : le tube ne se vrille pas.
		turn = (turn - ahead * turn.dot(ahead)).normalized()
		var other := ahead.cross(turn)
		var at := seats[mini(k, seats.size() - 1)]
		var center := path[k] - way * length * soft[k]
		for e in sides + 1:
			var angle := TAU * e / sides
			var out := turn * cos(angle) + other * sin(angle)
			_vertex(
				m,
				at,
				center + out * radii[k],
				way,
				Vector2(float(e) / sides, soft[k]),
				Vector2(length, phase),
				Vector3.ZERO,
				out,
				TUBE
			)
		if k == last:
			continue
		for e in sides:
			var a := first + k * (sides + 1) + e
			var b := a + sides + 1
			m.i.append_array([a, a + 1, b, a + 1, b + 1, b])


## Une vibrisse : tube fin, effilé jusqu'au rien, courbé par `bend` (en longueurs) et planté dans
## la peau.
func whisker(
	name: String, at: int, way: Vector3, bend: Vector3, length: float, width: float
) -> void:
	const RINGS := 12
	var phase := _random.randf() * TAU
	way = way.normalized()
	var root := _points[at] - _normals[at] * width
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var soft := PackedFloat32Array()
	for k in RINGS + 1:
		var s := float(k) / RINGS
		path.append(root + (way * s + bend * s * s) * length)
		# Un pied un peu renflé : le poil sort d'un follicule.
		radii.append(width * 0.5 * (1.0 - 0.9 * s + 0.9 * exp(-s * 26.0)))
		soft.append(s)
	tube(name, PackedInt32Array([at]), path, radii, soft, way, length, phase, 5)


## Un panache de branchie : une tige ronde et charnue, courbée par `bend` (en longueurs), et deux
## rangs de filaments fins qui en partent sur toute sa longueur. `seat` : `settle`.
func plume(
	stem: String,
	fringe: String,
	seat: Dictionary,
	way: Vector3,
	bend: Vector3,
	length: float,
	width: float,
	barbs: int
) -> void:
	const RINGS := 9
	var phase := _random.randf() * TAU
	way = way.normalized()
	var seats := PackedInt32Array([seat["at"]])
	var out: Vector3 = seat["normal"]
	var root: Vector3 = seat["place"] - out * width * 0.6
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var soft := PackedFloat32Array()
	for k in RINGS + 1:
		var s := float(k) / RINGS
		path.append(root + (way * s + bend * s * s) * length)
		radii.append(width * 0.5 * (0.2 + 0.8 * pow(1.0 - s, 0.8) + 0.8 * exp(-s * 12.0)))
		soft.append(s)
	tube(stem, seats, path, radii, soft, way, length, phase, 7)
	for k in barbs:
		for side: float in [-1.0, 1.0]:
			var s := lerpf(0.14, 0.97, (k + _random.randf() * 0.7) / barbs)
			var ahead := (way + bend * 2.0 * s).normalized()
			var rank := ahead.cross(out)
			# Une tige qui part droit de la peau : n'importe quel travers convient.
			rank = rank.normalized() if rank.length() > 0.05 else ahead.cross(Vector3.UP)
			var lean := ahead * 0.6 + rank * side * 0.9 + Vector3.DOWN * 0.35
			lean += Vector3(_random.randfn(), _random.randfn(), _random.randfn()) * 0.12
			var long := (
				length * 0.34 * sin(PI * lerpf(0.2, 0.88, s)) * _random.randf_range(0.75, 1.1)
			)
			var from := root + (way * s + bend * s * s) * length
			var ways := lean.normalized() * long
			var give := minf(long / length, 0.4) * 0.8
			tube(
				fringe,
				seats,
				PackedVector3Array(
					[from, from + ways * 0.5, from + ways + Vector3.DOWN * long * 0.14]
				),
				PackedFloat32Array([width * 0.075, width * 0.055, width * 0.015]),
				PackedFloat32Array([s, s + give * 0.45, s + give]),
				way,
				length,
				phase,
				3
			)


## Bourrelet de peau à demi enfoui, qui suit `guesses` le long du corps : la lèvre d'une fente.
## `lift` : ce qui en sort, en rayons.
func welt(
	name: String,
	guesses: PackedVector3Array,
	held: PackedInt32Array,
	reach: float,
	radius: float,
	lift: float
) -> void:
	var seats := PackedInt32Array()
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var soft := PackedFloat32Array()
	for k in guesses.size():
		var seat := settle(guesses[k], held, reach)
		var t := float(k) / maxi(guesses.size() - 1, 1)
		var r := radius * sqrt(sin(PI * lerpf(0.03, 0.97, t)))
		var place: Vector3 = seat["place"] + seat["normal"] * r * lift
		# Deux points au même endroit n'ont pas de sens entre eux.
		if not path.is_empty() and place.distance_to(path[-1]) < radius * 0.05:
			continue
		seats.append(seat["at"])
		path.append(place)
		radii.append(r)
		soft.append(0.0)
	if path.size() < 3:
		return
	var way := (path[-1] - path[0]).normalized()
	tube(name, seats, path, radii, soft, way, 0.0, 0.0, 6)


## Une crête : la peau du dos se soulève en deux joues qui se rejoignent, portées par des rayons
## ronds qui la dépassent. `line` : les pieds (`settle`), `cuts` par intervalle entre deux rayons ;
## `ways` : la pousse à chaque pied ; `heights` : la hauteur de chaque rayon, en mètres ; `thick` :
## demi-épaisseur au pied.
func crest(
	name: String,
	line: Array[Dictionary],
	ways: PackedVector3Array,
	heights: PackedFloat32Array,
	cuts: int,
	thick: float
) -> void:
	const ROWS := 6
	var m: Dictionary = _mesh[name]
	var tall := PackedFloat32Array()
	for k in line.size():
		var ray := mini(k / cuts, heights.size() - 1)
		var part := float(k % cuts) / cuts
		var next := heights[mini(ray + 1, heights.size() - 1)]
		# Entre deux rayons, le bord libre se creuse.
		tall.append(lerpf(heights[ray], next, part) * (1.0 - 0.24 * sin(PI * part)))
	for side: float in [-1.0, 1.0]:
		var first: int = m.v.size()
		var out := Vector3(side, 0.15, 0.0).normalized()
		for k in line.size():
			var root: Vector3 = line[k]["place"] - line[k]["normal"] * thick * 0.5
			for r in ROWS + 1:
				var s := float(r) / ROWS
				var half := thick * (0.06 + 0.94 * pow(1.0 - s, 2.6))
				_vertex(
					m,
					line[k]["at"],
					root + Vector3(side * half, 0.0, 0.0),
					ways[k],
					Vector2(float(k) / cuts, s),
					Vector2(tall[k], k * 0.4 / cuts),
					Vector3.ZERO,
					out,
					WEB
				)
			if k == line.size() - 1:
				continue
			for r in ROWS:
				var a := first + k * (ROWS + 1) + r
				var b := a + ROWS + 1
				m.i.append_array([a, a + 1, b, a + 1, b + 1, b])
	for ray in heights.size():
		var k := ray * cuts
		var high := heights[ray]
		if k >= line.size() or high < thick * 0.5:
			continue
		var root: Vector3 = line[k]["place"] - line[k]["normal"] * thick * 0.5
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		var soft := PackedFloat32Array()
		for s: float in [0.0, 0.2, 0.45, 0.7, 0.9, 1.08]:
			path.append(root + ways[k] * high * s)
			radii.append(thick * (0.05 + 0.33 * pow(1.0 - s / 1.08, 0.8)))
			soft.append(s)
		var seats := PackedInt32Array([line[k]["at"]])
		tube(name, seats, path, radii, soft, ways[k], high, ray * 0.4, 5)


## Membrane tendue d'un bout à l'autre d'une ligne de sommets ; `heights` en mètres.
func sail(name: String, line: PackedInt32Array, heights: PackedFloat32Array, way: Vector3) -> void:
	var m: Dictionary = _mesh[name]
	for k in line.size() - 1:
		var first: int = m.v.size()
		for r in STEPS + 1:
			var s := float(r) / STEPS
			for e in 2:
				var at := line[k + e]
				# Le bord libre se creuse entre deux rayons.
				_vertex(
					m,
					at,
					_points[at] - _normals[at] * 0.01,
					way.normalized(),
					Vector2(k + e, s),
					Vector2(heights[k + e], k * 0.4)
				)
			if r < STEPS:
				var a := first + r * 2
				m.i.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])


## `out` : la vraie normale de la peau de la pièce, pour un `TUBE` ou une `WEB` (NORMAL, elle, porte
## la pousse).
func _vertex(
	m: Dictionary,
	at: int,
	place: Vector3,
	way: Vector3,
	uv: Vector2,
	uv2: Vector2,
	clump := Vector3.ZERO,
	out := Vector3.ZERO,
	kind := 0.0
) -> void:
	if kind == 0.0:
		# Le shader ne la lit pas : un travers quelconque.
		out = way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
	# Le shader pousse de `way`, unitaire une fois rangée, sur `uv2.x` mètres au bout.
	var off := place - _points[at]
	var grown := off + way.normalized() * uv2.x * uv.y
	m.out = maxf(m.out, maxf(off.length(), grown.length()) + clump.length() * absf(uv.y))
	m.soft = maxf(m.soft, uv.y * uv.y * absf(uv2.x))
	m.t.append_array([out.x, out.y, out.z, 1.0])
	m.c.append_array([clump.x, clump.y, clump.z, kind])
	var runs: PackedInt32Array = m.at
	if runs.is_empty() or runs[runs.size() - 2] != at:
		runs.append(at)
		runs.append(m.v.size())
		m.at = runs
	m.v.append(place)
	m.n.append(way)
	m.uv.append(uv)
	m.uv2.append(uv2)
	m.b.append_array(_bones.slice(at * 4, at * 4 + 4))
	m.w.append_array(_weights.slice(at * 4, at * 4 + 4))


## Construit les mailles des brins ; à appeler une fois, après le dernier.
func finish() -> void:
	_light_up()
	for name: String in _mesh:
		var m: Dictionary = _mesh[name]
		if m.i.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = m.v
		arrays[Mesh.ARRAY_NORMAL] = m.n
		arrays[Mesh.ARRAY_TANGENT] = m.t
		arrays[Mesh.ARRAY_TEX_UV] = m.uv
		arrays[Mesh.ARRAY_TEX_UV2] = m.uv2
		arrays[Mesh.ARRAY_CUSTOM0] = m.c
		arrays[Mesh.ARRAY_BONES] = m.b
		arrays[Mesh.ARRAY_WEIGHTS] = m.w
		arrays[Mesh.ARRAY_INDEX] = m.i
		var mesh := ArrayMesh.new()
		var format := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = m.material
		node.custom_aabb = _around(m) if room.has_volume() else ROOM
		_skeleton.add_child(node)
		node.skin = _binds
		node.skeleton = node.get_path_to(_skeleton)
		m.at.append_array([-1, m.v.size()])
		_sown.append([mesh, m.at, {}, node])
	_mesh.clear()


## Retire ce dont la racine est dans une plaie (`wounds.gd`, spec 054, règle 21) : un brin se replie sur elle, une pièce
## posée se cache. Sans retour : un corps entamé ne ressert pas à une autre bête.
func prune(wounds: Node) -> void:
	for one: Array in _sown:
		var mesh: ArrayMesh = one[0]
		var runs: PackedInt32Array = one[1]
		var gone: Dictionary = one[2]
		var total: int = runs[runs.size() - 1]
		var format := mesh.surface_get_format(0) as int
		var stride := RenderingServer.mesh_surface_get_format_attribute_stride(format, total)
		var kind_at := RenderingServer.mesh_surface_get_format_offset(format, total, Mesh.ARRAY_CUSTOM0) + 12
		var cut := gone.size()
		for r in range(0, runs.size() - 2, 2):
			var at := runs[r]
			if gone.has(r) or wounds.depth_at(_points[at]) <= 0.0:
				continue
			gone[r] = true
			# Tous les points d'un brin au même endroit, et sans longueur : le shader n'a plus rien à pousser ni à pencher.
			var many := runs[r + 3] - runs[r + 1]
			var flat := PackedVector3Array()
			flat.resize(many)
			flat.fill(_points[at] - _normals[at] * 0.004)
			mesh.surface_update_vertex_region(0, runs[r + 1] * 12, flat.to_byte_array())
			var bare := PackedByteArray()
			bare.resize(many * stride)
			for k in many:
				bare.encode_float(k * stride + kind_at, WEB)
			mesh.surface_update_attribute_region(0, runs[r + 1] * stride, bare)
		if gone.size() > cut:
			# Le moteur ne refait la peau d'un corps que si ses os bougent ; une carcasse ne bouge plus.
			var node: MeshInstance3D = one[3]
			node.mesh = null
			node.mesh = mesh
	for one: Array in _pinned:
		var node: Node3D = one[0]
		if is_instance_valid(node) and wounds.depth_at(one[1]) > 0.0:
			node.visible = false


## La boîte de la maille `m` : celle de la peau, plus la pousse et ce que `appendage.gdshader` peut
## ajouter au plus : balancement, traîne et, vers le bas seulement, affaissement, couchée (`raise` à
## 0) et trempée.
func _around(m: Dictionary) -> AABB:
	var worn := {"sway": 0.10, "give": 1.0, "droop": 0.0}
	for key: String in worn:
		var value: Variant = (m.material as ShaderMaterial).get_shader_parameter(key)
		if value != null:
			worn[key] = absf(float(value))
	var trail: float = TRAIL * worn["give"]
	var side: float = m.out + m.soft * (worn["sway"] + trail)
	var up: float = m.out + m.soft * (worn["sway"] * 0.3 + trail)
	var fall: float = m.soft * (worn["droop"] + 0.35 + 0.30)
	return AABB(
		room.position - Vector3(side, up + fall, side),
		room.size + Vector3(side * 2.0, up * 2.0 + fall, side * 2.0)
	)


## Attache un nœud à un os, à une place donnée dans la pose de repos.
func pin(node: Node3D, bone: int, place: Transform3D) -> void:
	var holder := BoneAttachment3D.new()
	_skeleton.add_child(holder)
	holder.bone_name = _skeleton.get_bone_name(bone)
	if bone == _mast:
		place = _on_face(node, place)
	node.transform = _skeleton.get_bone_global_rest(bone).affine_inverse() * place
	holder.add_child(node)
	_pinned.append([node, place.origin])


## Des yeux tous réunis sur un os dressé qui n'est pas la tête : un mât. Il reçoit un visage, et
## ses trois yeux sont grandis et écartés pour se lire à distance.
func _plan_face(data: Dictionary) -> void:
	var eyes: Array = data.get("eyes", [])
	if eyes.is_empty():
		return
	var bone := int(eyes[0].get("bone", data["head"]))
	for eye_data: Dictionary in eyes:
		if int(eye_data.get("bone", data["head"])) != bone:
			return
	var rest := _skeleton.get_bone_global_rest(bone)
	var along := rest.basis.y.normalized()
	# Dressé : c'est un mât, même quand la recette le désigne comme tête (Coureuse).
	if along.y < 0.7:
		return
	var height := 0.0
	for eye_data: Dictionary in eyes:
		height += (eye_data["center"] as Vector3).y / eyes.size()
	_face_at = rest.origin + along * ((height - rest.origin.y) / along.y)
	var reach := 0.0
	for eye_data: Dictionary in eyes:
		reach = maxf(reach, (eye_data["center"] as Vector3).distance_to(_face_at))
	_mast = bone
	_unit = reach * 0.6
	# En avant du mât, pour que son bout ne coiffe pas le visage.
	_face_at += Vector3(0.0, 0.3, 1.5) * _unit
	for eye_data: Dictionary in eyes:
		var at: Vector3 = eye_data["center"]
		var side := 0.0 if absf(at.x) < float(eye_data["radius"]) * 0.5 else signf(at.x)
		var turn := side * 0.66
		var rise := 0.70 if side == 0.0 else -0.12
		var out := Vector3(sin(turn) * cos(rise), sin(rise), cos(turn) * cos(rise))
		var size := _unit * (1.2 if side == 0.0 else 1.6)
		var spot := _face_at + out / (out / _face_axes()).length() - out * size * 0.35
		_face_eyes.append(
			{"from": at, "near": float(eye_data["radius"]), "at": spot, "out": out, "size": size}
		)
	_build_face()


func _face_axes() -> Vector3:
	return Vector3(3.7, 3.2, 2.5) * _unit


## Le renflement qui porte les yeux : disque couleur du ventre devant, cerne sombre autour de
## chaque œil, cuir de la robe derrière.
func _build_face() -> void:
	const AROUND := 64
	const UPWARD := 48
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var axes := _face_axes()
	var ring := (_tones["dark"] as Color).darkened(0.7)
	for j in UPWARD + 1:
		var lat := PI * (float(j) / UPWARD - 0.5)
		for i in AROUND + 1:
			var lon := TAU * float(i) / AROUND
			var n := Vector3(sin(lon) * cos(lat), sin(lat), cos(lon) * cos(lat))
			var p := n * axes
			var grain := sin(n.x * 23.0 + n.y * 7.0) * sin(n.y * 19.0 - n.z * 11.0)
			var front := smoothstep(0.22, 0.5, n.z + grain * 0.05)
			var tone: Color = (_tones["base"] as Color).lerp(_tones["belly"], front)
			# Liseré brun autour du disque : le visage a un bord.
			var rim := 1.0 - smoothstep(0.03, 0.13, absf(n.z + grain * 0.05 - 0.24))
			tone = tone.lerp(_tones["dark"], rim)
			for eye_data: Dictionary in _face_eyes:
				var k: float = (_face_at + p).distance_to(eye_data["at"]) / float(eye_data["size"])
				tone = tone.lerp(ring, 1.0 - smoothstep(1.12, 1.42, k))
			tool.set_color(tone * (1.0 + grain * 0.12))
			tool.set_normal((n / axes).normalized())
			tool.add_vertex(p)
	for j in UPWARD:
		for i in AROUND:
			var a := j * (AROUND + 1) + i
			var b := a + AROUND + 1
			for index: int in [a, b, a + 1, a + 1, b, b + 1]:
				tool.add_index(index)
	var skin := StandardMaterial3D.new()
	skin.vertex_color_use_as_albedo = true
	skin.vertex_color_is_srgb = true
	skin.roughness = 0.72
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = skin
	var holder := BoneAttachment3D.new()
	_skeleton.add_child(holder)
	holder.bone_name = _skeleton.get_bone_name(_mast)
	var place := Transform3D(Basis.IDENTITY, _face_at)
	node.transform = _skeleton.get_bone_global_rest(_mast).affine_inverse() * place
	holder.add_child(node)


## Un globe ou sa paupière posé sur le mât : à sa place sur le visage. Les yeux en plus d'une
## robe, eux, disparaissent dans le renflement.
func _on_face(node: Node3D, place: Transform3D) -> Transform3D:
	var shown := node as MeshInstance3D
	if shown == null:
		return place
	var mat := shown.material_override as ShaderMaterial
	if mat == null or mat.shader != EYE:
		return place
	for eye_data: Dictionary in _face_eyes:
		if place.origin.distance_to(eye_data["from"]) > float(eye_data["near"]) * 1.2:
			continue
		var out: Vector3 = eye_data["out"]
		var side := Vector3.UP.cross(out).normalized()
		var turn := Basis(side, out.cross(side), out).scaled(Vector3.ONE * float(eye_data["size"]))
		var moved := Transform3D(turn, eye_data["at"])
		mat.set_shader_parameter("gape", 0.7)
		var shell: Variant = mat.get_shader_parameter("shell")
		if shell != null and float(shell) > 0.5:
			mat.set_shader_parameter("rest_place", moved)
		else:
			var shine: Variant = mat.get_shader_parameter("shine")
			var hunter := shine != null and float(shine) >= 0.5
			var iris := Color(1.0, 0.42, 0.05) if hunter else Color(1.0, 0.72, 0.10)
			mat.set_shader_parameter("iris_inner", iris)
			mat.set_shader_parameter("iris_outer", iris.darkened(0.3))
			mat.set_shader_parameter("iris_size", 0.9)
			mat.set_shader_parameter("glow", 0.35)
			if not hunter:
				mat.set_shader_parameter("pupil", Vector2(0.2, 0.32))
		return moved
	shown.visible = false
	return place


## L'os qui pèse le plus sur un sommet.
func bone_of(at: int) -> int:
	var best := at * 4
	for k in range(at * 4 + 1, at * 4 + 4):
		if _weights[k] > _weights[best]:
			best = k
	return _bones[best]


## Poche molle. `voice` : elle gonfle au cri ; `beat` : part qui suit le souffle. `lean` : couchée
## sur la peau, `radii` en travers, en épaisseur puis vers l'avant ; sinon dans les axes du corps.
func sac(
	at: int,
	radii: Vector3,
	sink: float,
	values: Dictionary,
	voice: float,
	beat: float,
	lean := false
) -> void:
	# Aucune poche sur le mât : elle couvrirait le visage.
	if bone_of(at) == _mast:
		return
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 24
	ball.rings = 14
	var skin := ShaderMaterial.new()
	skin.shader = SAC
	for key: String in values:
		skin.set_shader_parameter(key, values[key])
	skin.set_shader_parameter("phase", _random.randf() * 10.0)
	_lights.append([skin, float(values.get("glow", 0.0)), _shade_only])
	var node := MeshInstance3D.new()
	node.mesh = ball
	node.material_override = skin
	var place := _points[at] - _normals[at] * sink
	pin(node, bone_of(at), Transform3D(_lying(_normals[at]) if lean else Basis(), place))
	_sacs.append(
		{
			"node": node,
			"size": radii,
			"voice": voice,
			"beat": beat,
			"phase": _random.randf() * TAU,
			"rest": node.position,
			"was": Vector3.INF,
			"went": Vector3.ZERO,
			"off": Vector3.ZERO,
			"pace": Vector3.ZERO
		}
	)


## Repère posé sur la peau : Y le long de `up`, Z vers l'avant du corps.
static func _lying(up: Vector3) -> Basis:
	var fore := Vector3.BACK - up * up.z
	if fore.length() < 0.2:
		fore = Vector3.UP - up * up.y
	fore = fore.normalized()
	return Basis(up.cross(fore), up, fore)


## Un œil qui cligne : sa matière est à lui seul.
## `still` : un œil secondaire, qui ne cligne pas.
## `hood`, `bone` : le rang de son orbite et l'os qui le porte, si la peau du corps porte sa paupière (`hoods`) ; -1 sinon.
func eye(mat: ShaderMaterial, lids: ShaderMaterial, still := false, hood := -1, bone := -1) -> void:
	var wait := INF if still else _random.randf_range(1.0, 5.0)
	_eyes.append({"mats": [mat, lids], "wait": wait, "blink": 1.0, "lid": 0.0, "hood": hood, "bone": bone})


## Les paupières cuites dans la peau `hide` : `eyes` et leurs os, dans l'ordre des orbites du shader. Place,
## taille et sens viennent de la recette : une tête neuve n'a rien à régler ici.
func hoods(hide: ShaderMaterial, eyes: Array, most: int) -> void:
	_hide = hide
	_lid_up.resize(most)
	_lid_out.resize(most)
	for i in mini(eyes.size(), most):
		var up: Vector3 = eyes[i]["up"]
		_lid_up[i] = Vector4(up.x, up.y, up.z, 0.0)
		_lid_out[i] = eyes[i]["out"]
	_hide.set_shader_parameter("lid_up", _lid_up)
	_hide.set_shader_parameter("lid_out", _lid_out)


## Vrai si l'œil de l'os `bone` garde la paupière de la peau : un visage de mât emporte les siens ailleurs.
func has_hood(bone: int) -> bool:
	return bone != _mast


## Ferme un œil à `lid` (0 ouvert, 1 clos) : globe, coque et peau du corps ensemble.
func _close(e: Dictionary, lid: float) -> void:
	e.lid = lid
	for m: ShaderMaterial in e.mats:
		m.set_shader_parameter("lid", lid)
	var hood: int = e.hood
	if hood < 0:
		return
	_lid_up[hood].w = lid
	_hide.set_shader_parameter("lid_up", _lid_up)
	var moving := false
	for at in _lid_up:
		moving = moving or at.w > 0.0
	_hide.set_shader_parameter("lids_move", moving)
	# La tête bouge pendant ce temps, même morte : la peau suit son os. Œil ouvert, plus rien à suivre.
	if moving != _skeleton.skeleton_updated.is_connected(_turn_lids):
		if moving:
			_skeleton.skeleton_updated.connect(_turn_lids)
		else:
			_skeleton.skeleton_updated.disconnect(_turn_lids)
	if moving:
		_turn_lids()


func _turn_lids() -> void:
	var ups := PackedVector3Array()
	var outs := PackedVector3Array()
	ups.resize(_lid_up.size())
	outs.resize(_lid_up.size())
	for e: Dictionary in _eyes:
		var hood: int = e.hood
		if hood < 0:
			continue
		var bone: int = e.bone
		var turn := (
			_skeleton.get_bone_global_pose(bone).basis
			* _skeleton.get_bone_global_rest(bone).basis.inverse()
		)
		var up := _lid_up[hood]
		ups[hood] = turn * Vector3(up.x, up.y, up.z)
		outs[hood] = turn * _lid_out[hood]
	_hide.set_shader_parameter("lid_up_now", ups)
	_hide.set_shader_parameter("lid_out_now", outs)


## La nuit, de 0 à 1 : le tapis des yeux se met à répondre, et le leurre éclaire autour de lui.
func night(value: float) -> void:
	_dark = value
	_light_up()
	for e: Dictionary in _eyes:
		(e.mats[0] as ShaderMaterial).set_shader_parameter("night", value)


## Mouillure de 0 à 1 : paupières et appendices foncent et brillent comme la peau.
func soak(value: float) -> void:
	for m in _appendages:
		m.set_shader_parameter("soak", value)
	for e: Dictionary in _eyes:
		(e.mats[1] as ShaderMaterial).set_shader_parameter("soak", value)


## Les bulbes et le leurre pâlissent avec la faim.
func vigor(value: float) -> void:
	if absf(value - _vigor) < 0.02:
		return
	_vigor = value
	_light_up()


## `_lights` : [matière ou lampe, force, faite pour l'ombre]. En plein jour, une lueur si faible
## n'éclaire ni l'eau ni la roche : les lampes s'éteignent.
func _light_up() -> void:
	for light: Array in _lights:
		if light[0] is ShaderMaterial:
			var shown: float = lerpf(DAY_GLOW, 1.0, _dark) if light[2] else 1.0
			(light[0] as ShaderMaterial).set_shader_parameter("glow", light[1] * _vigor * shown)
		else:
			var lamp: Light3D = light[0]
			lamp.light_energy = light[1] * _vigor * _dark
			lamp.visible = lamp.light_energy > 0.001


func call_out() -> void:
	_call = 1.6


## `effort` de 0 à 1, `breath` phase du souffle, `alarm` de 0 à 1, `drift` vitesse du corps.
## `nape` : vitesse vraie de la tête ; `wind` : le vent, en m/s.
func live(
	delta: float,
	effort: float,
	breath: float,
	alarm: float,
	drift: Vector3,
	nape := Vector3.ZERO,
	wind := Vector3.ZERO
) -> void:
	_clock += delta
	_call = maxf(_call - delta, 0.0)
	var dt := clampf(delta, 0.002, 0.034)
	var jolt := ((nape - _nape) / maxf(delta, 0.001)).limit_length(50.0)
	_nape = nape
	var goal := ((wind - drift) * 0.05).limit_length(0.55)
	_trail_pace += ((goal - _trail) * 110.0 - _trail_pace * 6.0 - jolt * 0.22) * dt
	_trail += _trail_pace * dt
	var lag := _trail.limit_length(TRAIL)
	for m in _appendages:
		m.set_shader_parameter("lag", lag)
	# La voile dort couchée au repos, se dresse à l'alerte, à l'effort (elle évacue la chaleur).
	var up := clampf(
		0.72 + alarm * 0.3 + effort * 0.35 + sin(_clock * 0.6) * 0.06 - drift.length() * 0.03,
		0.2,
		1.0
	)
	for m in _sails:
		m.set_shader_parameter("raise", up)
	var cry := sin(PI * clampf(1.0 - _call / 1.6, 0.0, 1.0)) if _call > 0.0 else 0.0
	# Les crins se couchent à la vitesse, et se hérissent à l'alerte.
	var bristled := clampf(0.85 + alarm * 0.3 - drift.length() * 0.09, 0.4, 1.0)
	for m in _manes:
		m.set_shader_parameter("raise", bristled)
	for s: Dictionary in _sacs:
		var swell: float = 1.0 + s.voice * cry * (1.0 + 0.08 * sin(_clock * 31.0))
		swell += s.beat * sin(breath + s.phase * 0.15) * (0.5 + effort)
		(s.node as Node3D).scale = s.size * swell
		_swing_sac(s, dt, delta)
	for e: Dictionary in _eyes:
		e.wait -= delta
		if e.wait < 0.0:
			# Irrégulier : parfois deux coups de suite, parfois un long regard.
			var twice := _random.randf() < 0.18
			e.wait = 0.3 if twice else _random.randf_range(1.8, 8.0) * (1.0 - 0.6 * alarm)
			e.blink = 0.0
		if e.blink >= 1.0:
			continue
		e.blink = minf(e.blink + delta / 0.22, 1.0)
		var lid: float = sin(PI * e.blink) if e.blink < 1.0 else 0.0
		if lid == e.lid:
			continue
		_close(e, lid)


## Un mort : paupières à demi closes (`shut` de 0 à 1), voile et crins couchés, sacs vides. À appeler
## une fois ; `live` ne doit plus l'être ensuite.
func lie_still(shut: float) -> void:
	for e: Dictionary in _eyes:
		_close(e, shut)
	for m in _sails:
		m.set_shader_parameter("raise", 0.2)
	for m in _manes:
		m.set_shader_parameter("raise", 0.4)
	for m in _appendages:
		m.set_shader_parameter("lag", Vector3.ZERO)
	for s: Dictionary in _sacs:
		(s.node as Node3D).scale = s.size


## Une poche pend au bout d'un ressort : elle retarde sur l'os qui la porte.
func _swing_sac(s: Dictionary, dt: float, delta: float) -> void:
	var node: Node3D = s.node
	var holder: Node3D = node.get_parent()
	if holder == null or not holder.is_inside_tree():
		return
	var at := holder.global_transform * (s.rest as Vector3)
	var speed: Vector3 = Vector3.ZERO if s.was == Vector3.INF else (at - s.was) / maxf(delta, 0.001)
	if speed.length() > 80.0:
		speed = s.went
	var jolt: Vector3 = ((speed - s.went) / maxf(delta, 0.001)).limit_length(60.0)
	s.was = at
	s.went = speed
	s.pace += (-s.off * 260.0 - s.pace * 7.0 - jolt * 0.5) * dt
	s.off += s.pace * dt
	var most: float = (s.size as Vector3).y * 0.45
	var off: Vector3 = s.off
	off *= most / (most + off.length())
	node.position = s.rest + holder.global_basis.inverse() * off
