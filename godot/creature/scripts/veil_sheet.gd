extends MeshInstance3D
## Voiles d'une créature : membranes des ailes, nageoires et palmures, tendues par Rust entre les
## os (`CreatureBody.veils`). Une seule épaisseur, visible des deux côtés, traversée par le jour.

const VEIL := preload("res://creature/shaders/veil.gdshader")


## `look` : l'apparence du corps. Son entrée « veil », si elle existe, règle le shader ; sinon la
## voile prend les couleurs de la peau.
func dress(data: Dictionary, skeleton: Skeleton3D, look: Dictionary) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = data["vertices"]
	arrays[Mesh.ARRAY_NORMAL] = data["normals"]
	arrays[Mesh.ARRAY_TEX_UV] = data["uv"]
	arrays[Mesh.ARRAY_TEX_UV2] = data["panel"]
	arrays[Mesh.ARRAY_BONES] = data["bones"]
	arrays[Mesh.ARRAY_WEIGHTS] = data["weights"]
	arrays[Mesh.ARRAY_INDEX] = data["indices"]
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = surface
	skin = skeleton.create_skin_from_rest_transforms()
	self.skeleton = get_path_to(skeleton)
	custom_aabb = AABB(Vector3(-4, -3, -4), Vector3(8, 7, 8))
	var coat: Dictionary = look["skin"]
	var paint := ShaderMaterial.new()
	paint.shader = VEIL
	paint.set_shader_parameter("root_color", coat.get("color_base", Color(0.1, 0.09, 0.08)))
	paint.set_shader_parameter("edge_color", coat.get("color_belly", Color(0.5, 0.35, 0.3)))
	paint.set_shader_parameter("mark_color", coat.get("color_mark", Color(0.05, 0.04, 0.05)))
	var own: Dictionary = look.get("veil", {})
	for key: String in own:
		paint.set_shader_parameter(key, own[key])
	material_override = paint
