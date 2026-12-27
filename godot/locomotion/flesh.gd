extends RefCounted
## Le corps vu par ce qui le touche : une capsule à deux rayons le long de chaque os, mesurée sur
## la peau calculée (muscles compris). Les voiles et les organes s'appuient dessus sans la
## traverser. Purement visuel.

const Plan := preload("body_plan.gd")
## Part des sommets de peau que la capsule doit couvrir.
const COVER := 0.93
const STRIDE := 3
## Espèces dont les capsules mesurées restent en mémoire : deux bêtes de même recette ont les mêmes.
const KEPT := 12
## Empreintes de tout ce que lit la mesure -> [`thick`, `taper`]. Jamais donné sans copie.
static var _kept := {}

var count := 0
var trunk := PackedInt32Array()
## Os du dos et de la queue, puis tête et cou.
var rear := PackedInt32Array()
var front := PackedInt32Array()
## Os des pattes, à droite (0) et à gauche (1).
var legs: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
var from := PackedVector3Array()
var axis := PackedVector3Array()
var square := PackedFloat32Array()
var thick := PackedFloat32Array()
var taper := PackedFloat32Array()
var _rest_axis := PackedVector3Array()


func setup(plan: Plan, skin: Dictionary) -> void:
	count = plan.bones.size()
	from.resize(count)
	axis.resize(count)
	square.resize(count)
	thick.resize(count)
	taper.resize(count)
	_rest_axis.resize(count)
	for i in count:
		var length := plan.bones[i].length()
		_rest_axis[i] = Vector3(0, length, 0)
		square[i] = maxf(length * length, 0.000001)
	_measure(plan, skin)
	trunk = plan.trunk.duplicate()
	rear = plan.trunk.duplicate()
	rear.append_array(plan.tail)
	front = plan.neck.duplicate()
	front.append(plan.head)
	for leg in plan.legs:
		for i in [leg.root, leg.upper, leg.lower]:
			if i >= 0:
				legs[1 if leg.side > 0 else 0].append(i)


## Rayons des capsules, lus sur la peau ; ceux des os sans elle.
func _measure(plan: Plan, skin: Dictionary) -> void:
	var points: PackedVector3Array = skin.get("vertices", PackedVector3Array())
	var bones: PackedInt32Array = skin.get("bones", PackedInt32Array())
	var weights: PackedFloat32Array = skin.get("weights", PackedFloat32Array())
	var ends_at := PackedVector3Array()
	var radii := PackedFloat32Array()
	for bone in plan.bones:
		ends_at.append_array([bone.head, bone.tail])
		radii.append_array([bone.radius_head, bone.radius_tail])
	var key := [hash(points), hash(bones), hash(weights), hash(ends_at), hash(radii)]
	if _kept.has(key):
		thick = _kept[key][0].duplicate()
		taper = _kept[key][1].duplicate()
		return
	var spans: Array[PackedFloat32Array] = []
	for i in count * 2:
		spans.append(PackedFloat32Array())
	for v in range(0, points.size(), STRIDE):
		var best := v * 4
		for k in range(v * 4 + 1, v * 4 + 4):
			if weights[k] > weights[best]:
				best = k
		var bone := plan.bones[bones[best]]
		var way := bone.tail - bone.head
		var t := (points[v] - bone.head).dot(way) / way.length_squared()
		if t < -0.1 or t > 1.1:
			continue
		var gap := points[v].distance_to(bone.head + way * clampf(t, 0.0, 1.0))
		spans[bones[best] * 2 + (0 if t < 0.5 else 1)].append(gap)
	for i in count:
		var bone := plan.bones[i]
		var ends := [bone.radius_head, bone.radius_tail]
		for e in 2:
			var span := spans[i * 2 + e]
			if span.size() > 8:
				span.sort()
				ends[e] = maxf(ends[e], span[int(span.size() * COVER)])
		thick[i] = ends[0]
		taper[i] = ends[1] - ends[0]
	while _kept.size() >= KEPT:
		_kept.erase(_kept.keys()[0])
	_kept[key] = [thick.duplicate(), taper.duplicate()]


func follow(pose: Array[Transform3D]) -> void:
	for i in count:
		from[i] = pose[i].origin
		axis[i] = pose[i].basis * _rest_axis[i]


## `point` sorti des os de `among`, à `margin` de la peau.
func push(point: Vector3, margin: float, among: PackedInt32Array) -> Vector3:
	for i in among:
		var off := point - from[i]
		var t := clampf(off.dot(axis[i]) / square[i], 0.0, 1.0)
		var away := off - axis[i] * t
		var radius := thick[i] + taper[i] * t + margin
		var gap := away.length_squared()
		if gap < radius * radius:
			point += away * (radius / sqrt(maxf(gap, 0.00000001)) - 1.0)
	return point


## Profondeur d'un point sous la peau, 0 dehors.
func depth(point: Vector3, among: PackedInt32Array) -> float:
	return point.distance_to(push(point, 0.0, among))
