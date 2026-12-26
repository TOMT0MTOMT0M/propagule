extends RefCounted
## Un corps à monter pour `BodyBuild` : tout ce qui se calcule sans toucher à la scène, dans un fil
## (`run`). Sans `data`, les os seuls ; avec, les os exacts et ce que la chair et la peau demandent.

const Plan := preload("res://locomotion/body_plan.gd")
const BoneView := preload("res://creature/build/bone_view.gd")
const LivingSkin := preload("res://creature/scripts/living_skin.gd")
const HeadGuess := preload("res://creature/build/head_guess.gd")

var recipe: PackedByteArray
var look := {}
var body: CreatureBody
var plan: Plan
var parts: Array = []
## La peau (`take_skin`) ; vide : les os seuls.
var data := {}
var view := BoneView.new()
var bounds := AABB()
var core := AABB()
var foci := PackedVector3Array()


func run() -> void:
	var rays := ray_bones(plan)
	if data.is_empty():
		var worn := HeadGuess.worn(plan, parts)
		view.shape(plan, HeadGuess.eyes(plan, worn), HeadGuess.mouth(plan, worn))
		_box_bones(rays)
		return
	view.shape(plan, data["eyes"], data["mouth"])
	_grow_order(plan, data, rays)
	_box_skin(rays)
	foci = _foci_of(data["vertices"])
	LivingSkin.prepare_here(data, look)


func _box_bones(rays: Dictionary) -> void:
	bounds = AABB(plan.bones[0].head, Vector3.ZERO)
	core = bounds
	for i in plan.bones.size():
		var bone := plan.bones[i]
		for end: Array in [[bone.head, bone.radius_head], [bone.tail, bone.radius_tail]]:
			var ball := AABB(end[0], Vector3.ZERO).grow(end[1])
			bounds = bounds.merge(ball)
			if not rays.has(i):
				core = core.merge(ball)


func _box_skin(rays: Dictionary) -> void:
	var held: PackedInt32Array = data["bones"]
	var vertices: PackedVector3Array = data["vertices"]
	bounds = AABB(vertices[0], Vector3.ZERO)
	core = AABB(plan.bones[0].head, Vector3.ZERO)
	for v in vertices.size():
		bounds = bounds.expand(vertices[v])
		var b := held[v * 4]
		if b < plan.bones.size() and not rays.has(b):
			core = core.expand(vertices[v])


## Les rayons d'aile : ni chair, ni place dans la taille du corps.
static func ray_bones(of: Plan) -> Dictionary:
	var rays := {}
	for wing in of.wings:
		for ray in wing.rays:
			for b in ray:
				rays[b] = true
	return rays


## La place de chaque sommet dans la pousse : distance à la racine le long de l'arbre des os, les
## gros os en avance. Rangée dans UV.y (le shader de peau ne lit que UV.x).
static func _grow_order(plan: Plan, data: Dictionary, rays: Dictionary) -> void:
	var count := plan.bones.size()
	var from := PackedFloat32Array()
	from.resize(count)
	var thick := 0.001
	for i in count:
		var bone := plan.bones[i]
		thick = maxf(thick, maxf(bone.radius_head, bone.radius_tail))
		if bone.parent >= 0:
			from[i] = from[bone.parent] + bone.head.distance_to(plan.bones[bone.parent].head)
	var vertices: PackedVector3Array = data["vertices"]
	var held: PackedInt32Array = data["bones"]
	var pull: PackedFloat32Array = data["weights"]
	var far := PackedFloat32Array()
	var bulk := PackedFloat32Array()
	far.resize(vertices.size())
	bulk.resize(vertices.size())
	var reach := 0.001
	for v in vertices.size():
		var total := 0.0
		for k in 4:
			var w := pull[v * 4 + k]
			var b := held[v * 4 + k]
			if w <= 0.0 or b >= count:
				continue
			var bone := plan.bones[b]
			var dir := bone.direction()
			var s := clampf((vertices[v] - bone.head).dot(dir), 0.0, bone.length())
			var out := (vertices[v] - bone.head - dir * s).length()
			far[v] += w * (from[b] + s + out * 0.35)
			bulk[v] += w * maxf(bone.radius_head, bone.radius_tail) / thick
			total += w
		far[v] /= maxf(total, 0.001)
		bulk[v] /= maxf(total, 0.001)
		reach = maxf(reach, far[v])
	var life: PackedVector2Array = data["life"]
	for v in vertices.size():
		life[v].y = far[v] / reach * 0.74 + (1.0 - bulk[v]) * 0.26
		# Négatif : un rayon d'aile, que la peau couvre de la racine vers le bout.
		if rays.has(held[v * 4]):
			life[v].y = -(0.25 + 0.75 * far[v] / reach)
	data["life"] = life


## Cinq foyers de pigment, écartés les uns des autres.
static func _foci_of(vertices: PackedVector3Array) -> PackedVector3Array:
	var step := maxi(vertices.size() / 1500, 1)
	var foci := PackedVector3Array([vertices[vertices.size() / 3]])
	while foci.size() < 5:
		var best := foci[0]
		var apart := 0.0
		for v in range(0, vertices.size(), step):
			var near := INF
			for f in foci:
				near = minf(near, vertices[v].distance_to(f))
			if near > apart:
				apart = near
				best = vertices[v]
		foci.append(best)
	return foci
