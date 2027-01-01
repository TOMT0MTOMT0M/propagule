extends RefCounted
## La forme des empreintes et ce que chaque sol en garde. Affichage seul : rien d'ici n'est une
## règle. Page : docs/systemes/empreintes.md.
##
## La silhouette est celle du pied du maillage : les triangles de l'os de la patte proches de son
## point le plus bas, vus de dessus, en pose de repos, à l'échelle 1. Elle devient une tuile de
## `TILE` points (distance signée au contour, hauteur sous la plante) que `traces.gd` estampe.

const TILE := 128
const SLOTS := 64
## Demi-côté de la tuile, en part de la plus grande portée du pied : de la place pour le bourrelet.
const MARGIN := 1.45
## Largeur de pied (m) à partir de laquelle la matière répond en plein. En dessous, tout ce qui est
## donné en millimètres (creux, bourrelet, sillon) rapetisse avec le pied.
const FULL_WIDTH := 0.04
const G := 9.81
## Maillages dont on garde les plantes. Au suivant, le plus anciennement demandé s'en va ; un corps
## vivant garde les siennes.
const KEPT := 32
## Pas en attente posés par image, une fois leur plante tirée.
const LATE_BY_FRAME := 24
const MEMO := &"soles"

## Sol : `from` pression (kPa) sous laquelle rien ne marque, `span` pression en plus pour 63 % du
## fond, `deep` creux le plus grand (m), `load` force (N) qui marque quelle que soit la pression.
## `bear` : ce que la croûte porte (kPa, voir `crust_of`) ; dessous, la marque s'efface.
## `slide` : sillon d'une glissade (part de `deep`, 0 : aucun), `claws` : rayures plutôt que sillon.
const SOILS := {
	&"neige": {"from": 1.0, "span": 25.0, "deep": 0.30, "load": 0.0, "bear": 52.0, "slide": 0.9, "claws": false},
	&"vase": {"from": 2.0, "span": 100.0, "deep": 0.085, "load": 0.0, "slide": 0.6, "claws": false},
	&"cendre": {"from": 3.0, "span": 120.0, "deep": 0.065, "load": 0.0, "slide": 0.7, "claws": false},
	&"boue": {"from": 4.0, "span": 150.0, "deep": 0.075, "load": 0.0, "slide": 0.6, "claws": false},
	&"sable": {"from": 7.0, "span": 220.0, "deep": 0.050, "load": 0.0, "slide": 0.7, "claws": false},
	&"mousse": {"from": 8.0, "span": 200.0, "deep": 0.035, "load": 700.0, "slide": 0.5, "claws": false},
	&"herbe": {"from": 12.0, "span": 200.0, "deep": 0.032, "load": 700.0, "slide": 0.4, "claws": true},
	&"terre_seche": {"from": 60.0, "span": 220.0, "deep": 0.014, "load": 700.0, "slide": 0.35, "claws": true},
	# Des pierres ne cèdent qu'à une force : un corps léger n'y laisse rien, si petit que soit son pied.
	&"galets": {"from": INF, "span": 250.0, "deep": 0.035, "load": 700.0, "slide": 0.35, "claws": true},
	&"pierre": {"from": INF, "span": 1.0, "deep": 0.002, "load": 900.0, "slide": 1.0, "claws": true},
}

## Silhouettes déjà tirées : empreinte du masque -> {slot, half, area, width, image}. Une seule par
## tuile de l'atlas : celle dont la tuile est reprise s'en va.
var _known := {}
var _next := 0
## Un maillage -> {soles, asked} : ses pattes (liste parallèle à `plan.legs`), et le tour où on les
## a demandées.
var _kinds := {}
var _turn := 0
## Un maillage -> son tirage en cours, sur un fil.
var _drawing := {}
## Pas pris pendant un tirage : {key, traces, act}. `rebase.gd` décale leurs places.
var _late: Array[Dictionary] = []


## Le tirage des plantes d'un maillage. Une ressource : `rebase.gd` n'y entre pas, un fil y écrit.
class Draw:
	extends Resource
	var task := -1
	## Par patte : {half, area, width}, et {mark, web, image} si l'os a de la peau.
	var soles: Array[Dictionary] = []


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for draw: Draw in _drawing.values():
			WorkerThreadPool.wait_for_task_completion(draw.task)


## Pression sous un pied, en kPa, et force en newtons. `impact` : vitesse verticale à la pose (m/s),
## `support` : pieds qui portent ensemble, `contact` : durée de l'appui qui l'arrête (s).
static func load_of(mass: float, area: float, support: float, impact: float, contact: float) -> Vector2:
	var force := mass * G / maxf(support, 1.0) * (1.0 + impact / (G * maxf(contact, 0.02)))
	return Vector2(force / maxf(area, 0.00001) / 1000.0, force)


## Ce que ce sol garde : `Vector2(creux en m, tassement 0..1)` ; nul quand il ne marque pas.
## `width` : largeur du pied ; un pied étroit creuse moins. `heap` : part de la marque pleine.
static func sink(soil: StringName, pressure: float, force: float, width: float, heap: float) -> Vector2:
	var s: Dictionary = SOILS.get(soil, SOILS[&"herbe"])
	var over := 0.0
	if pressure > s["from"]:
		over = (pressure - s["from"]) / s["span"]
	if s["load"] > 0.0 and force > s["load"]:
		over = maxf(over, (force - s["load"]) / s["load"] * 0.8 + 0.25)
	if over <= 0.0:
		return Vector2.ZERO
	var full := 1.0 - exp(-over)
	# Un petit pied enfonce moins loin : sa marque suit sa largeur (12 cm : le creux entier).
	var deep := float(s["deep"]) * full * clampf(width / 0.12, 0.45, 1.0) * heap
	var least := minf(minf(0.003, width * 0.08), float(s["deep"]))
	return Vector2(maxf(deep, least), clampf(0.45 + 0.55 * full, 0.0, 1.0))


## Part de la marque pleine que la croûte laisse passer, 0 à 1 : 1 dès `bear` kPa. `rest` : le poids
## entier sur un seul pied (kPa), sans l'allure : une petite bête court presque toujours, et l'élan de sa
## course suffirait sinon à crever la croûte. Le creux la suit (`press`), et le bourrelet encore.
static func crust_of(soil: StringName, rest: float) -> float:
	return pow(minf(rest / float(SOILS.get(soil, {}).get("bear", 0.001)), 1.0), 1.8)


## Pression qui creuse : tant que la croûte tient, elle amortit l'allure ; percée, il reste `pressure`.
static func felt_of(pressure: float, rest: float, crust: float) -> float:
	return pressure if crust >= 1.0 else lerpf(rest, pressure, crust)


static func _rest_of(mass: float, area: float) -> float:
	return mass * G / maxf(area, 0.00001) / 1000.0


static func small_of(width: float) -> float:
	return minf(width / FULL_WIDTH, 1.0)


## Les pieds d'un corps, tirés de `body.feet_mesh`. Vide s'il n'a pas de maillage, ou tant que le
## tirage de son espèce n'est pas fini (`is_drawing`).
func feet_of(body: Object) -> Array:
	var held: Variant = body.get("feet_mesh")
	if held == null or (held as Dictionary).is_empty():
		return []
	var memo: Dictionary = body.get_meta(MEMO, {})
	var points: int = (held as Dictionary)["vertices"].size()
	if memo.is_empty() or not is_same(memo["mesh"], held) or memo["points"] != points:
		# La clé se calcule une fois par corps, et de nouveau quand sa peau est refaite.
		var key := key_of(body.get("plan"), held)
		memo = {"mesh": held, "points": points, "key": key, "soles": []}
		body.set_meta(MEMO, memo)
	if memo["soles"].is_empty():
		memo["soles"] = _soles_of(memo["key"], body.get("plan"), held)
	return memo["soles"]


## Les plantes de ce corps sont en cours de tirage : ses pas se confient à `hold`.
func is_drawing(body: Object) -> bool:
	return _drawing.has((body.get_meta(MEMO, {}) as Dictionary).get("key"))


## Garde un pas de ce corps ; il se pose dans `traces` dès que la plante est tirée. `act` :
## `leg`, `soil`, `at` (Vector2), et ce que lit `press` ou `drag`.
func hold(body: Object, traces: Node, act: Dictionary) -> void:
	# Un pas hors de la fenêtre n'aurait rien laissé.
	if traces.covers(act["at"]):
		_late.append({"key": body.get_meta(MEMO)["key"], "traces": traces, "act": act})


## Ce qui fait la plante : la peau entière et la place des pattes. Deux corps d'une espèce qui
## diffèrent par la taille ou par une retouche ont deux clés.
static func key_of(plan: RefCounted, mesh: Dictionary) -> Array:
	var key := [mesh["vertices"].size(), mesh.get("web_from", -1)]
	for title: String in ["vertices", "bones", "weights", "indices"]:
		key.append(hash(mesh[title]))
	for leg: RefCounted in plan.legs:
		var bone: RefCounted = plan.bones[leg.paw]
		key.append_array([leg.paw, bone.radius_head, bone.head.x, bone.head.z])
	return key


func _soles_of(key: Array, plan: RefCounted, mesh: Dictionary) -> Array:
	if _kinds.has(key):
		_turn += 1
		_kinds[key]["asked"] = _turn
		return _kinds[key]["soles"]
	if _drawing.has(key) or plan.legs.is_empty():
		return []
	var legs: Array[Dictionary] = []
	for leg: RefCounted in plan.legs:
		var bone: RefCounted = plan.bones[leg.paw]
		var origin := Vector2(bone.head.x, bone.head.z)
		legs.append({"paw": leg.paw, "radius": bone.radius_head, "origin": origin})
	var draw := Draw.new()
	# Le fil reçoit ses propres références : le corps peut partir avant la fin.
	var work := _draw.bind(
		draw,
		legs,
		mesh["vertices"],
		mesh["bones"],
		mesh["weights"],
		mesh["indices"],
		mesh.get("web_from", mesh["vertices"].size())
	)
	draw.task = WorkerThreadPool.add_task(work, false, "footprint soles")
	_drawing[key] = draw
	_wake(true)
	return []


func _wake(on: bool) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if on and not tree.process_frame.is_connected(_poll):
		tree.process_frame.connect(_poll)
	elif not on and tree.process_frame.is_connected(_poll):
		tree.process_frame.disconnect(_poll)


## Une fois par image tant qu'un tirage ou un pas attend ; n'attend jamais le fil.
func _poll() -> void:
	for key: Array in _drawing.keys():
		var draw: Draw = _drawing[key]
		if WorkerThreadPool.is_task_completed(draw.task):
			WorkerThreadPool.wait_for_task_completion(draw.task)
			_drawing.erase(key)
			_keep(key, draw.soles)
	var later: Array[Dictionary] = []
	var laid := 0
	for one in _late:
		if _drawing.has(one["key"]) or laid >= LATE_BY_FRAME:
			later.append(one)
			continue
		laid += 1
		var kind: Dictionary = _kinds.get(one["key"], {})
		if not is_instance_valid(one["traces"]) or kind.is_empty():
			continue
		var act: Dictionary = one["act"]
		if act.has("last"):
			drag(one["traces"], kind["soles"][act["leg"]], act)
		else:
			stamp(one["traces"], kind["soles"][act["leg"]], act)
	_late = later
	if _drawing.is_empty() and _late.is_empty():
		_wake(false)


## Range les plantes d'un maillage. Les tuiles se donnent ici, sur le fil principal.
func _keep(key: Array, drawn: Array[Dictionary]) -> void:
	var soles := []
	for one in drawn:
		if not one.has("mark"):
			soles.append({"slot": -1, "half": one["half"], "area": one["area"], "width": one["width"]})
			continue
		if not _known.has(one["mark"]):
			var slot := _next % SLOTS
			_next += 1
			for mark: int in _known.keys():
				if _known[mark]["slot"] == slot:
					_known.erase(mark)
			_known[one["mark"]] = {
				"slot": slot,
				"half": one["half"],
				"area": one["area"],
				"width": one["width"],
				"image": one["image"],
				"web": one["web"]
			}
		soles.append(_known[one["mark"]].duplicate())
	_turn += 1
	_kinds[key] = {"soles": soles, "asked": _turn}
	if _kinds.size() > KEPT:
		var oldest: Array = key
		for other: Array in _kinds:
			if _kinds[other]["asked"] < _kinds[oldest]["asked"]:
				oldest = other
		_kinds.erase(oldest)


## Pression, force et creux d'un pas décrit par `act` : `mass`, `support`, `impact`, `contact`.
static func press(sole: Dictionary, act: Dictionary) -> Dictionary:
	var felt := load_of(act["mass"], sole["area"], act["support"], act["impact"], act["contact"])
	var rest := _rest_of(act["mass"], sole["area"])
	var crust := crust_of(act["soil"], rest)
	var heap := crust * small_of(sole["width"])
	var mark := sink(act["soil"], felt_of(felt.x, rest, crust), felt.y, sole["width"], heap)
	return {
		"sole": sole,
		"pressure": felt.x,
		"force": felt.y,
		"depth": mark.x,
		"packed": mark.y,
		"heap": heap
	}


## Pose un pas ; `landing` : une réception, dont le bourrelet déborde et la matière gicle.
static func stamp(traces: Node, sole: Dictionary, act: Dictionary) -> void:
	var hit := press(sole, act)
	if hit["depth"] <= 0.0:
		return
	var more := 2.0 * float(act["landing"]) + 4.0 * float(act["soil"] == &"galets")
	traces.print_at(act["at"], act["yaw"], sole, hit["depth"], hit["packed"] + more, hit["heap"])
	if act["landing"] and act["soil"] != &"pierre":
		traces.splash(act["at"], float(sole["half"]) * 0.6, hit["depth"] * 0.7)


## Une patte traînée de `last` à `at` : rainure ou rayures, et matière poussée devant.
static func drag(traces: Node, sole: Dictionary, act: Dictionary) -> void:
	var soil: StringName = act["soil"]
	var at: Vector2 = act["at"]
	var last: Vector2 = act["last"]
	var made: Dictionary = SOILS[soil]
	var felt := load_of(act["mass"], sole["area"], act["support"], 0.0, 0.2)
	var rest := _rest_of(act["mass"], sole["area"])
	var crust := crust_of(soil, rest)
	var heap := crust * small_of(sole["width"])
	var mark := sink(soil, felt_of(felt.x * 1.5, rest, crust), felt.y * 1.5, sole["width"], heap)
	if mark == Vector2.ZERO:
		return
	var deep := mark.x * float(made["slide"])
	if soil == &"neige":
		deep = minf(mark.x, act["snow"] * 0.85)
	var width: float = sole["width"]
	if made["claws"]:
		# Trois griffes : des rayures, pas un sillon.
		var across: Vector2 = act["across"] * width * 0.32
		var thin := maxf(width * 0.07, 0.007 * small_of(width))
		for k in [-1.0, 0.0, 1.0]:
			traces.groove(last + across * k, at + across * k, thin, maxf(deep, 0.001 * heap), mark.y)
	else:
		traces.groove(last, at, width * 0.42, deep, mark.y)
	if soil != &"pierre":
		traces.pile(at, act["ahead"], width * 0.9, maxf(deep * 0.7, 0.006 * heap))


## Les silhouettes de toutes les pattes, sur un fil : un passage sur les sommets, un sur les
## triangles, puis une tuile par patte. Ne touche à rien d'autre que `draw`.
static func _draw(
	draw: Draw,
	legs: Array[Dictionary],
	points: PackedVector3Array,
	bones: PackedInt32Array,
	weights: PackedFloat32Array,
	indices: PackedInt32Array,
	web_from: int
) -> void:
	var leg_of := {}
	for i in legs.size():
		if not leg_of.has(legs[i]["paw"]):
			leg_of[legs[i]["paw"]] = i
	# Un sommet est à l'os qui le porte le plus : une patte au plus, -1 sinon.
	var mine := PackedInt32Array()
	mine.resize(points.size())
	var lowest := PackedFloat64Array()
	lowest.resize(legs.size())
	lowest.fill(INF)
	for v in points.size():
		var best := v * 4
		for k in range(v * 4 + 1, v * 4 + 4):
			if weights[k] > weights[best]:
				best = k
		var leg: int = leg_of.get(bones[best], -1)
		mine[v] = leg
		if leg >= 0 and v < web_from:
			lowest[leg] = minf(lowest[leg], points[v].y)
	# La plante et les doigts : ce qui descend à moins d'un demi-rayon du point le plus bas.
	var bands := PackedFloat64Array()
	var girths := PackedFloat64Array()
	for leg in legs:
		var girth: float = leg["radius"]
		girths.append(girth)
		bands.append(maxf(0.002, girth * 0.6))
	# La palmure, tendue un peu au-dessus de la plante au repos, s'écrase au sol sous le poids. Elle
	# reste à la limite de la bande (hauteur nulle dans la tuile) : elle marque à peine, et ne porte
	# rien dans la pression.
	var pressed := points.duplicate()
	for v in range(web_from, points.size()):
		var leg := mine[v]
		if leg < 0 or lowest[leg] == INF:
			continue
		if points[v].y <= lowest[leg] + girths[leg] * 1.4:
			pressed[v].y = lowest[leg] + bands[leg]
	var faces: Array[PackedVector3Array] = []
	for leg in legs:
		faces.append(PackedVector3Array())
	for t in range(0, indices.size(), 3):
		var a := mine[indices[t]]
		var b := mine[indices[t + 1]]
		var c := mine[indices[t + 2]]
		# Deux sommets sur trois au moins sont à la patte.
		var leg := a if a == b or a == c else (b if b == c else -1)
		if leg < 0 or lowest[leg] == INF:
			continue
		var corners := PackedVector3Array()
		var under := INF
		for k in 3:
			var v := indices[t + k]
			var p := pressed[v] if mine[v] == leg else points[v]
			under = minf(under, p.y)
			corners.append(p)
		if under > lowest[leg] + bands[leg]:
			continue
		var origin: Vector2 = legs[leg]["origin"]
		for p in corners:
			faces[leg].append(Vector3(p.x - origin.x, p.y - lowest[leg], p.z - origin.y))
	var soles: Array[Dictionary] = []
	for i in legs.size():
		var first: int = leg_of[legs[i]["paw"]]
		if first < i:
			soles.append(soles[first])
		elif lowest[i] == INF:
			var radius: float = legs[i]["radius"]
			var area := PI * radius * radius
			soles.append({"half": radius * 3.0, "area": area, "width": radius * 2.0})
		else:
			soles.append(_silhouette(faces[i], bands[i]))
	draw.soles = soles


static func _silhouette(sole: PackedVector3Array, band: float) -> Dictionary:
	var reach := 0.002
	for p in sole:
		reach = maxf(reach, maxf(absf(p.x), absf(p.z)))
	var half := reach * MARGIN
	# Hauteur la plus basse vue en chaque point ; au-delà de la bande, le point reste vide.
	var height := PackedFloat32Array()
	height.resize(TILE * TILE)
	height.fill(INF)
	var scale := TILE / (half * 2.0)
	for t in range(0, sole.size(), 3):
		_fill(height, sole[t], sole[t + 1], sole[t + 2], half, scale)
	var inside := PackedByteArray()
	inside.resize(TILE * TILE)
	var covered := 0
	var low := TILE
	var high := 0
	for i in TILE * TILE:
		if height[i] <= band + 1e-5:
			inside[i] = 1
			if height[i] > band - 1e-5:
				continue
			covered += 1
			low = mini(low, i % TILE)
			high = maxi(high, i % TILE)
	var texel := half * 2.0 / TILE
	var area := maxf(covered * texel * texel, 0.00001)
	var width := maxf((high - low + 1) * texel, texel)
	var mark := hash([inside, snappedf(half, 0.002)])
	var webbed := inside.count(1) - covered > covered * 0.2
	return {
		"mark": mark,
		"half": half,
		"area": area,
		"width": width,
		"image": _tile(inside, height, band),
		"web": webbed
	}


static func _fill(height: PackedFloat32Array, a: Vector3, b: Vector3, c: Vector3, half: float, scale: float) -> void:
	var p := Vector2(a.x + half, a.z + half) * scale
	var q := Vector2(b.x + half, b.z + half) * scale
	var r := Vector2(c.x + half, c.z + half) * scale
	var area := (q - p).cross(r - p)
	if absf(area) < 1e-6:
		return
	var from := Vector2i(p.min(q).min(r).floor()).clamp(Vector2i.ZERO, Vector2i.ONE * (TILE - 1))
	var to := Vector2i(p.max(q).max(r).ceil()).clamp(Vector2i.ZERO, Vector2i.ONE * (TILE - 1))
	for j in range(from.y, to.y + 1):
		for i in range(from.x, to.x + 1):
			var at := Vector2(i + 0.5, j + 0.5)
			var v := (at - p).cross(r - p) / area
			var w := (q - p).cross(at - p) / area
			if v < -0.02 or w < -0.02 or v + w > 1.02:
				continue
			var y := a.y + (b.y - a.y) * v + (c.y - a.y) * w
			height[j * TILE + i] = minf(height[j * TILE + i], y)


## Rouge : distance signée au contour, en demi-côtés (négative dedans). Vert : 1 au plus bas de la
## plante, 0 au bord de la bande.
static func _tile(inside: PackedByteArray, height: PackedFloat32Array, band: float) -> Image:
	var out_of := _distance(inside, 1)
	var into := _distance(inside, 0)
	var data := PackedFloat32Array()
	data.resize(TILE * TILE * 2)
	for i in TILE * TILE:
		var d := (0.5 - into[i]) if inside[i] == 1 else (out_of[i] - 0.5)
		data[i * 2] = d * 2.0 / TILE
		data[i * 2 + 1] = 1.0 - clampf(height[i] / band, 0.0, 1.0) if inside[i] == 1 else 0.0
	var image := Image.create_from_data(TILE, TILE, false, Image.FORMAT_RGF, data.to_byte_array())
	image.convert(Image.FORMAT_RGH)
	return image


## Distance (points) au point le plus proche dont `inside` vaut `value` : chanfrein en deux passes.
static func _distance(inside: PackedByteArray, value: int) -> PackedFloat32Array:
	var d := PackedFloat32Array()
	d.resize(TILE * TILE)
	for i in TILE * TILE:
		d[i] = 0.0 if inside[i] == value else 1e4
	for turn in 2:
		var way := 1 if turn == 0 else -1
		for row in TILE:
			var j := row if turn == 0 else TILE - 1 - row
			for col in TILE:
				var i := col if turn == 0 else TILE - 1 - col
				var at := j * TILE + i
				var best := d[at]
				if best == 0.0:
					continue
				var pi := i - way
				var pj := j - way
				if pi >= 0 and pi < TILE:
					best = minf(best, d[j * TILE + pi] + 1.0)
				if pj >= 0 and pj < TILE:
					best = minf(best, d[pj * TILE + i] + 1.0)
					if pi >= 0 and pi < TILE:
						best = minf(best, d[pj * TILE + pi] + 1.414)
					var ni := i + way
					if ni >= 0 and ni < TILE:
						best = minf(best, d[pj * TILE + ni] + 1.414)
				d[at] = best
	return d
