extends RefCounted
## Les os au fond des plaies (spec 054, règle 18) : ceux de `bone_view.gd`, côtes ouvertes vers la peau, calculés dans un
## fil à la première bouchée. Ne pose que les os qu'un creux découvre vraiment.

const Plan := preload("res://locomotion/body_plan.gd")
const BoneView := preload("res://creature/build/bone_view.gd")
const SHADER := preload("res://creature/shaders/bone_bitten.gdshader")

## Un os se montre s'il est découvert sur tant de mètres et si cette part de ce qui passe sous les creux en sort ; une
## côte, si une autre l'est aussi sur ce corps. Un seul bout qui perce la chair se lit comme un éclat.
const BARED := 0.05
const SEEN := 0.3
const RIBS_TOGETHER := 2
## Ouverture (`lean_open`) passé laquelle un membre montre son os entier et les côtes ne sont plus des maillages.
const LAID_BARE := 0.35


## Un os au repos, prêt à comparer aux creux.
class Shape:
	var piece: BoneView.Piece
	var points := PackedVector3Array()
	var box := AABB()
	var rib := false


var _plan: Plan
var _skeleton: Skeleton3D
var _given := {}
var _material := ShaderMaterial.new()
var _shapes: Array[Shape] = []
var _holders := {}
var _placed := {}
## Le calcul en cours, son résultat, et les creux reçus entre-temps.
var _task := -1
var _bared := PackedInt32Array()
var _next: Array = []
var _opened := PackedFloat32Array()
var _asked := false
var _work := {}


func setup(
	plan: Plan, skeleton: Skeleton3D, mesh: Dictionary, eyes: Array, mouth: Vector4, ribbed: PackedInt32Array
) -> void:
	_plan = plan
	_skeleton = skeleton
	_material.shader = SHADER
	# Le fil lit ses propres copies.
	_given = {
		"vertices": mesh["vertices"],
		"bones": mesh["bones"],
		"weights": mesh["weights"],
		"web_from": mesh.get("web_from", (mesh["vertices"] as PackedVector3Array).size()),
		"eyes": eyes.duplicate(true),
		"mouth": mouth,
		"ribbed": ribbed,
	}


## Cherche quels os ces creux découvrent. Les creux ne changent plus une fois donnés. `opened` : ouverture de chaque os.
func bare(holes: Array, opened: PackedFloat32Array) -> void:
	_next = holes.duplicate()
	_opened = opened
	_asked = true
	_start()


func is_busy() -> bool:
	return _asked or _task >= 0


## À chaque image : pose ce que le fil a trouvé.
func poll() -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_place()
	_start()


func close() -> void:
	_finish()
	for holder: Node in _holders.values():
		if is_instance_valid(holder):
			holder.queue_free()
	_holders.clear()
	_placed.clear()
	_shapes.clear()


## Le fil se termine avant que ce script parte.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _finish() -> void:
	_asked = false
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _start() -> void:
	if not _asked or _task >= 0:
		return
	_asked = false
	var holes := _next
	var work := {"plan": _plan, "given": _given, "shapes": _shapes, "holes": holes, "opened": _opened, "bared": PackedInt32Array(), "kept": {}}
	_work = work
	_task = WorkerThreadPool.add_task(_search.bind(work))


func _place() -> void:
	_shapes = _work["shapes"]
	_bared = _work["bared"]
	var kept: Dictionary = _work["kept"]
	_work = {}
	if not _shapes.is_empty():
		_given = {}
	var shown := {}
	for i in _bared:
		shown[i] = true
		var piece := _shapes[i].piece
		if _placed.has(i):
			(_placed[i] as MeshInstance3D).mesh = _cut(piece, kept[i])
			continue
		var node := MeshInstance3D.new()
		node.mesh = _cut(piece, kept[i])
		node.material_override = _material
		node.transform = Transform3D(piece.basis, piece.origin)
		_holder(piece.bone).add_child(node)
		_placed[i] = node
	for i: int in _placed:
		(_placed[i] as MeshInstance3D).visible = shown.has(i)


## L'os réduit aux triangles qui passent sous un creux arrivé à l'os : ailleurs, il percerait la viande.
func _cut(piece: BoneView.Piece, kept: PackedInt32Array) -> ArrayMesh:
	var arrays: Array = piece.arrays.duplicate()
	if (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() == kept.size():
		return piece.mesh
	arrays[Mesh.ARRAY_INDEX] = kept
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _holder(bone: int) -> BoneAttachment3D:
	if not _holders.has(bone):
		var made := BoneAttachment3D.new()
		made.bone_name = _skeleton.get_bone_name(bone)
		_skeleton.add_child(made)
		_holders[bone] = made
	return _holders[bone]


# --- Dans un fil ---


static func _search(work: Dictionary) -> void:
	var shapes: Array[Shape] = work["shapes"]
	var plan: Plan = work["plan"]
	if shapes.is_empty():
		var given: Dictionary = work["given"]
		shapes = _shape(plan, given)
		work["shapes"] = shapes
	var holes: Array = work["holes"]
	var found := bared(shapes, holes)
	work["bared"] = found
	var kept := {}
	for i in found:
		kept[i] = _under(shapes[i], holes)
	var opened: PackedFloat32Array = work["opened"]
	var caged := false
	for bone in plan.trunk:
		caged = caged or (bone < opened.size() and opened[bone] > LAID_BARE)
	var shown := PackedInt32Array()
	for i in shapes.size():
		var piece := shapes[i].piece
		if shapes[i].rib and caged:
			continue # la peau les peint toutes, d'un seul tenant
		if piece.bone < opened.size() and opened[piece.bone] > LAID_BARE and not plan.trunk.has(piece.bone):
			kept[i] = piece.arrays[Mesh.ARRAY_INDEX]
			shown.append(i)
		elif found.has(i):
			shown.append(i)
	work["bared"] = shown
	work["kept"] = kept


static func _shape(plan: Plan, given: Dictionary) -> Array[Shape]:
	var view := BoneView.new()
	var eyes: Array = given["eyes"]
	var mouth: Vector4 = given["mouth"]
	view.shape(plan, eyes, mouth, given)
	var out: Array[Shape] = []
	for piece: BoneView.Piece in view.pieces:
		var made := Shape.new()
		made.piece = piece
		var bone: Plan.Bone = plan.bones[piece.bone]
		# Jamais relus dans le maillage : ce serait attendre la carte graphique, une fois par os.
		made.points = bone.rest * Transform3D(piece.basis, piece.origin) * piece.points
		made.box = AABB(made.points[0], Vector3.ZERO)
		for p in made.points:
			made.box = made.box.expand(p)
		made.rib = piece.key.contains("rib")
		out.append(made)
	return out


## Les triangles de cet os dont un sommet au moins est sous un creux arrivé à l'os.
static func _under(one: Shape, holes: Array) -> PackedInt32Array:
	var inside := PackedByteArray()
	inside.resize(one.points.size())
	for hole: Object in holes:
		var layer: int = hole.layer
		if layer < 2:
			continue
		for v in one.points.size():
			if inside[v] != 0:
				continue
			var depth: float = hole.depth(one.points[v])
			if depth > 0.0:
				inside[v] = 1
	var out := PackedInt32Array()
	var index: PackedInt32Array = one.piece.arrays[Mesh.ARRAY_INDEX]
	for t in range(0, index.size(), 3):
		if inside[index[t]] + inside[index[t + 1]] + inside[index[t + 2]] > 0:
			out.append_array([index[t], index[t + 1], index[t + 2]])
	return out


## Les rangs des os découverts par ces creux (`Hole` de `wounds.gd`), tous ensemble : une côte passe de l'un à l'autre.
static func bared(shapes: Array[Shape], holes: Array) -> PackedInt32Array:
	var found := PackedInt32Array()
	var ribs := PackedInt32Array()
	for i in shapes.size():
		var one := shapes[i]
		var box := AABB()
		var least := BARED
		var seen := 0
		var under_it := 0
		for hole: Object in holes:
			var deep: float = hole.deep
			var layer: int = hole.layer
			if deep <= 0.0 or layer < 2: # il y reste de la viande : aucun éclat blanc n'y pointe
				continue
			var at: Vector3 = hole.at
			var long: float = hole.long
			var tear: float = hole.tear
			var wide: float = hole.wide
			if not AABB(at, Vector3.ZERO).grow(long + tear + wide).intersects(one.box):
				continue
			for p in one.points:
				var under: float = hole.under(p)
				if under <= -0.05 or under >= deep * 1.5:
					continue
				var down: float = hole.depth(p)
				if down <= 0.0:
					continue
				if down > deep * 0.4:
					under_it += 1
				if under < down - 0.001:
					box = box.expand(p) if seen > 0 else AABB(p, Vector3.ZERO)
					seen += 1
					least = minf(least, long)
		if seen == 0 or box.size.length() <= least or seen < under_it * SEEN:
			continue
		if one.rib:
			ribs.append(i)
		else:
			found.append(i)
	if ribs.size() >= RIBS_TOGETHER:
		found.append_array(ribs)
	return found
