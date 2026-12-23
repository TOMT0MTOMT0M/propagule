extends MeshInstance3D
## Le corps hérité en ombre, à sa taille et au repos, autour du corps choisi : le repère qui dit
## d'un coup d'œil « plus grand », « plus rond ».

const BodyBuild := preload("res://creature/build/body_build.gd")
const Membrane := preload("res://ui/membrane.gd")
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
		mesh = _trunk_of((build.get("_skin") as MeshInstance3D).mesh, build.plan)
		position = build.position


## Cette peau sans ses rayons d'aile, qui traverseraient tout l'écran.
static func _trunk_of(skin: Mesh, plan: RefCounted) -> ArrayMesh:
	var from := skin.surface_get_arrays(0)
	var held: PackedInt32Array = from[Mesh.ARRAY_BONES]
	var indices: PackedInt32Array = from[Mesh.ARRAY_INDEX]
	var each := held.size() / (from[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var kept := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		var bone := held[indices[i] * each]
		if bone < plan.bones.size() and plan.bones[bone].veil == 0:
			kept.append_array(indices.slice(i, i + 3))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = from[Mesh.ARRAY_VERTEX]
	arrays[Mesh.ARRAY_NORMAL] = from[Mesh.ARRAY_NORMAL]
	arrays[Mesh.ARRAY_INDEX] = kept
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


func _process(delta: float) -> void:
	_strength = wanted if Membrane.reduced else move_toward(_strength, wanted, delta * SPEED)
	visible = _strength > 0.0
	_paint.set_shader_parameter("strength", _strength)
