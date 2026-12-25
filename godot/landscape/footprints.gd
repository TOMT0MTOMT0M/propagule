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
const G := 9.81

## Sol : `from` pression (kPa) sous laquelle rien ne marque, `span` pression en plus pour 63 % du
## fond, `deep` creux le plus grand (m), `load` force (N) qui marque quelle que soit la pression.
## `slide` : sillon d'une glissade (part de `deep`, 0 : aucun), `claws` : rayures plutôt que sillon.
const SOILS := {
	&"neige": {"from": 1.0, "span": 25.0, "deep": 0.30, "load": 0.0, "slide": 0.9, "claws": false},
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

## Silhouettes déjà tirées : empreinte du masque -> {slot, half, area, width, image}.
var _known := {}
var _next := 0
## Un corps -> ses pattes (liste parallèle à `plan.legs`), tirées au premier pas.
var _of := {}


## Pression sous un pied, en kPa, et force en newtons. `impact` : vitesse verticale à la pose (m/s),
## `support` : pieds qui portent ensemble, `contact` : durée de l'appui qui l'arrête (s).
static func load_of(mass: float, area: float, support: float, impact: float, contact: float) -> Vector2:
	var force := mass * G / maxf(support, 1.0) * (1.0 + impact / (G * maxf(contact, 0.02)))
	return Vector2(force / maxf(area, 0.0002) / 1000.0, force)


## Ce que ce sol garde : `Vector2(creux en m, tassement 0..1)` ; nul quand il ne marque pas.
## `width` : largeur du pied ; un pied étroit creuse moins.
static func sink(soil: StringName, pressure: float, force: float, width: float) -> Vector2:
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
	var deep := float(s["deep"]) * full * clampf(width / 0.12, 0.45, 1.0)
	return Vector2(maxf(deep, minf(0.003, float(s["deep"]))), clampf(0.45 + 0.55 * full, 0.0, 1.0))


## Les pieds d'un corps, tirés de `body.feet_mesh`. Vide s'il n'a pas de maillage.
func feet_of(body: Object) -> Array:
	var held: Variant = body.get("feet_mesh")
	if held == null or (held as Dictionary).is_empty():
		return []
	var key := body.get_instance_id()
	var found: Array = _of.get(key, [])
	if found.is_empty() or found[0]["mesh"] != (held as Dictionary)["vertices"].size():
		found = []
		var plan: RefCounted = body.get("plan")
		for leg: RefCounted in plan.legs:
			var one := _silhouette(plan, leg, held)
			one["mesh"] = (held as Dictionary)["vertices"].size()
			found.append(one)
		_of[key] = found
	return found


func _silhouette(plan: RefCounted, leg: RefCounted, mesh: Dictionary) -> Dictionary:
	var paw: int = leg.paw
	var bone: RefCounted = plan.bones[paw]
	var points: PackedVector3Array = mesh["vertices"]
	var bones: PackedInt32Array = mesh["bones"]
	var weights: PackedFloat32Array = mesh["weights"]
	var indices: PackedInt32Array = mesh["indices"]
	var mine := PackedByteArray()
	mine.resize(points.size())
	var lowest := INF
	for v in points.size():
		var best := v * 4
		for k in range(v * 4 + 1, v * 4 + 4):
			if weights[k] > weights[best]:
				best = k
		if bones[best] == paw:
			mine[v] = 1
			if v < int(mesh.get("web_from", points.size())):
				lowest = minf(lowest, points[v].y)
	var radius: float = bone.radius_head
	if lowest == INF:
		return {"slot": -1, "half": radius * 3.0, "area": PI * radius * radius, "width": radius * 2.0}
	# La plante et les doigts : ce qui descend à moins d'un demi-rayon du point le plus bas.
	var band := maxf(0.006, radius * 0.6)
	# La palmure, tendue un peu au-dessus de la plante au repos, s'écrase au sol sous le poids. Elle
	# reste à la limite de la bande (hauteur nulle dans la tuile) : elle marque à peine, et ne porte
	# rien dans la pression.
	points = points.duplicate()
	for v in range(int(mesh.get("web_from", points.size())), points.size()):
		if mine[v] == 1 and points[v].y <= lowest + radius * 1.4:
			points[v].y = lowest + band
	var origin := Vector2(bone.head.x, bone.head.z)
	var sole := PackedVector3Array()
	var reach := 0.01
	for t in range(0, indices.size(), 3):
		var a := indices[t]
		var b := indices[t + 1]
		var c := indices[t + 2]
		if mine[a] + mine[b] + mine[c] < 2 or minf(points[a].y, minf(points[b].y, points[c].y)) > lowest + band:
			continue
		for v: int in [a, b, c]:
			var p := Vector3(points[v].x - origin.x, points[v].y - lowest, points[v].z - origin.y)
			sole.append(p)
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
	var area := maxf(covered * texel * texel, 0.0002)
	var width := maxf((high - low + 1) * texel, 0.02)
	var mark := hash([inside, snappedf(half, 0.002)])
	if _known.has(mark):
		return (_known[mark] as Dictionary).duplicate()
	var webbed := inside.count(1) - covered > covered * 0.2
	var out := {"slot": _next % SLOTS, "half": half, "area": area, "width": width, "image": _tile(inside, height, band), "web": webbed}
	_next += 1
	_known[mark] = out
	return out.duplicate()


func _fill(height: PackedFloat32Array, a: Vector3, b: Vector3, c: Vector3, half: float, scale: float) -> void:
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
func _tile(inside: PackedByteArray, height: PackedFloat32Array, band: float) -> Image:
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
func _distance(inside: PackedByteArray, value: int) -> PackedFloat32Array:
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
