extends MeshInstance3D
## Le corps hérité en ombre, à sa taille, ailes repliées, derrière le corps choisi : le repère qui
## dit d'un coup d'œil « plus grand », « plus rond ».

const BodyBuild := preload("res://creature/build/body_build.gd")
const Membrane := preload("res://ui/membrane.gd")
const Bones := preload("res://editor/trame_bones.gd")
const VEIL := preload("res://editor/trame_shadow.gdshader")
const SPEED := 4.0

## Sa force, 0 à 1 (0 : cachée) : elle y va en fondu, sauf avec les animations réduites.
var wanted := 0.0

var _strength := 0.0
var _paint := ShaderMaterial.new()


func _init() -> void:
	_paint.shader = VEIL
	material_override = _paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


## Prend la peau de cette construction, si elle est prête et si rien n'est encore pris : la
## première de l'écran est toujours celle du corps hérité.
func take(build: BodyBuild) -> void:
	if mesh == null and build != null and build.is_ready():
		mesh = _folded((build.get("_skin") as MeshInstance3D).mesh, build.plan)
		position = build.position


## La peau, ailes repliées comme les os, sans les rayons d'aile : des tubes à part, qui ne
## laissent aucun trou et brouilleraient le contour.
static func _folded(skin: Mesh, plan: RefCounted) -> ArrayMesh:
	var from := skin.surface_get_arrays(0)
	var places: PackedVector3Array = from[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = from[Mesh.ARRAY_NORMAL]
	var held: PackedInt32Array = from[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = from[Mesh.ARRAY_WEIGHTS]
	var each := held.size() / places.size()
	var placed := Bones.folded(plan)
	var moved: Array[Transform3D] = []
	var still := PackedByteArray()
	for i in plan.bones.size():
		moved.append(placed[i] * plan.bones[i].rest.affine_inverse())
		still.append(int(moved[i].is_equal_approx(Transform3D.IDENTITY)))
	for v in places.size():
		var point := Vector3.ZERO
		var normal := Vector3.ZERO
		var changed := false
		for k in range(v * each, (v + 1) * each):
			var bone := held[k]
			if bone >= moved.size() or weights[k] <= 0.0:
				continue
			changed = changed or still[bone] == 0
			point += moved[bone] * places[v] * weights[k]
			normal += moved[bone].basis * normals[v] * weights[k]
		if changed:
			places[v] = point
			normals[v] = normal.normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = places
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = _without_rays(from[Mesh.ARRAY_INDEX], held, each, plan)
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


## Les triangles dont les trois sommets tiennent à un rayon d'aile sont laissés de côté.
static func _without_rays(
	indices: PackedInt32Array, held: PackedInt32Array, each: int, plan: RefCounted
) -> PackedInt32Array:
	var rays := {}
	for wing: RefCounted in plan.wings:
		for ray: Variant in wing.rays:
			for bone: int in ray:
				rays[bone] = true
	var kept := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		var ray := true
		for k in 3:
			ray = ray and rays.has(held[indices[i + k] * each])
		if not ray:
			kept.append_array(indices.slice(i, i + 3))
	return kept


func _process(delta: float) -> void:
	_strength = wanted if Membrane.reduced else move_toward(_strength, wanted, delta * SPEED)
	visible = _strength > 0.0
	_paint.set_shader_parameter("strength", _strength)
