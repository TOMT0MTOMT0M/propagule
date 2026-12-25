extends RefCounted
## Les teintes des douze biomes, fondues d'une case à l'autre : trois images calculées une fois au
## chargement. C'est ici que se règle la couleur d'un biome.
##
## Une limite de biome tombe sur un bord de case de 48 m. Fondue sur cinq cases, elle devient une zone de
## passage où le shader fait suivre au couvert l'humidité, les crêtes et la pente.

const CELLS := Vector2i(1344, 672)

const SOURCE := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, std430) restrict readonly buffer Climate { uint climate[]; };
layout(set = 0, binding = 1, std430) restrict readonly buffer Ground { uint ground[]; };
layout(set = 0, binding = 2, std430) restrict writeonly buffer Soil { vec4 soil_out[]; };
layout(set = 0, binding = 3, std430) restrict writeonly buffer Leaf { vec4 leaf_out[]; };
layout(set = 0, binding = 4, std430) restrict writeonly buffer Growth { vec4 growth_out[]; };
layout(set = 0, binding = 5, std430) restrict writeonly buffer Cap { vec4 cap_out[]; };

// Glace, toundra, taïga, forêt tempérée, forêt humide, prairie, maquis, savane, désert, marais,
// littoral, volcan. Réflectances linéaires, d'après des vues satellite en couleurs vraies.
const vec3 SOIL[12] = vec3[](
	vec3(0.74, 0.79, 0.84), vec3(0.150, 0.128, 0.086), vec3(0.105, 0.096, 0.056), vec3(0.120, 0.118, 0.052),
	vec3(0.090, 0.100, 0.036), vec3(0.205, 0.168, 0.088), vec3(0.215, 0.168, 0.108), vec3(0.250, 0.172, 0.086),
	vec3(0.470, 0.325, 0.195), vec3(0.085, 0.083, 0.046), vec3(0.190, 0.168, 0.102), vec3(0.066, 0.052, 0.041));
const vec3 LEAF[12] = vec3[](
	vec3(0.66, 0.74, 0.82), vec3(0.078, 0.078, 0.040), vec3(0.027, 0.040, 0.021), vec3(0.036, 0.058, 0.019),
	vec3(0.021, 0.044, 0.014), vec3(0.092, 0.106, 0.038), vec3(0.060, 0.066, 0.031), vec3(0.090, 0.086, 0.034),
	vec3(0.370, 0.232, 0.128), vec3(0.040, 0.060, 0.025), vec3(0.076, 0.084, 0.037), vec3(0.098, 0.086, 0.048));
// Couvert végétal moyen, arbres, sable de désert.
const vec3 GROWTH[12] = vec3[](
	vec3(0.30, 0.0, 0.0), vec3(0.55, 0.0, 0.0), vec3(0.84, 0.90, 0.0), vec3(0.80, 0.85, 0.0),
	vec3(0.93, 1.0, 0.0), vec3(0.58, 0.02, 0.0), vec3(0.56, 0.22, 0.0), vec3(0.44, 0.10, 0.0),
	vec3(0.34, 0.0, 1.0), vec3(0.66, 0.25, 0.0), vec3(0.66, 0.12, 0.1), vec3(0.42, 0.0, 0.0));
const ivec2 CELLS = ivec2(1344, 672);

void main() {
	ivec2 here = ivec2(gl_GlobalInvocationID.xy);
	vec4 soil = vec4(SOIL[10], 0.0) * 1e-5;
	vec4 leaf = vec4(LEAF[10], 0.0) * 1e-5;
	vec4 growth = vec4(GROWTH[10], 0.0) * 1e-5;
	float sum = 1e-5;
	// Une case se resserre vers les pôles : le fondu garde la même largeur en mètres sur la sphère.
	float lean = 1.0 / max(sin((float(here.y) + 0.5) / float(CELLS.y) * 3.14159265), 0.004);
	vec3 cap = vec3(0.0); // mer, banquise, somme : trois fois plus large
	for (int j = -6; j <= 6; j++) {
		for (int i = -6; i <= 6; i++) {
			ivec2 far = ivec2((here.x + int(round(float(i * 3) * lean)) + CELLS.x * 8) % CELLS.x,
					clamp(here.y + j * 3, 0, CELLS.y - 1));
			int spot = far.y * CELLS.x + far.x;
			float broad = exp(-0.5 * float(i * i + j * j) / 6.0);
			bool wet = (ground[spot] & 255u) == 1u;
			cap += vec3(wet ? 1.0 : 0.0, wet && (climate[spot] >> 24u) == 0u ? 1.0 : 0.0, 1.0) * broad;
			ivec2 c = ivec2((here.x + int(round(float(i) * lean)) + CELLS.x * 4) % CELLS.x,
					clamp(here.y + j, 0, CELLS.y - 1));
			int cell = c.y * CELLS.x + c.x;
			int kind = min(int(climate[cell] >> 24u), 11);
			bool sea = (ground[cell] & 255u) == 1u;
			if (sea && kind != 0) {
				continue; // la mer n'a pas de biome à elle
			}
			// Un volcan s'étale plus que les autres. Le littoral se teinte de l'arrière-pays.
			float wide = kind == 11 ? 3.2 : 2.1;
			float w = exp(-0.5 * float(i * i + j * j) / (wide * wide)) * (kind == 10 ? 0.35 : 1.0);
			soil += vec4(SOIL[kind], kind == 0 ? 1.0 : 0.0) * w;
			leaf += vec4(LEAF[kind], GROWTH[kind].z) * w;
			growth += vec4(GROWTH[kind].xy, kind == 11 ? 1.0 : 0.0, 0.0) * w;
			sum += w;
		}
	}
	int at = here.y * CELLS.x + here.x;
	soil_out[at] = soil / sum;
	leaf_out[at] = leaf / sum;
	growth_out[at] = growth / sum;
	cap_out[at] = vec4(cap.xy / cap.z, 0.0, 0.0);
}
"""


## Rend `tint_soil` (sol, glace), `tint_leaf` (feuillage, sable) et `tint_growth` (couvert, arbres, volcan)
## et `tint_cap` (mer et banquise, pour les pôles).
static func make(climate: PackedByteArray, ground: PackedByteArray) -> Dictionary:
	var device := RenderingServer.create_local_rendering_device()
	var source := RDShaderSource.new()
	source.source_compute = SOURCE
	var spirv := device.shader_compile_spirv_from_source(source)
	if spirv.compile_error_compute != "":
		push_error("SATELLITE: tints do not compile: " + spirv.compile_error_compute)
		device.free()
		return {}
	var shader := device.shader_create_from_spirv(spirv)
	var pipeline := device.compute_pipeline_create(shader)
	var size := CELLS.x * CELLS.y * 16
	var buffers: Array[RID] = [
		device.storage_buffer_create(climate.size(), climate),
		device.storage_buffer_create(ground.size(), ground),
	]
	for _k in 4:
		buffers.append(device.storage_buffer_create(size))
	var uniforms: Array[RDUniform] = []
	for k in buffers.size():
		var one := RDUniform.new()
		one.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		one.binding = k
		one.add_id(buffers[k])
		uniforms.append(one)
	var bound := device.uniform_set_create(uniforms, shader, 0)
	var list := device.compute_list_begin()
	device.compute_list_bind_compute_pipeline(list, pipeline)
	device.compute_list_bind_uniform_set(list, bound, 0)
	device.compute_list_dispatch(list, CELLS.x / 8, CELLS.y / 8, 1)
	device.compute_list_end()
	device.submit()
	device.sync()
	var out := {}
	for k in 4:
		var picture := Image.create_from_data(
			CELLS.x, CELLS.y, false, Image.FORMAT_RGBAF, device.buffer_get_data(buffers[2 + k])
		)
		picture.convert(Image.FORMAT_RGBAH)
		out[["tint_soil", "tint_leaf", "tint_growth", "tint_cap"][k]] = ImageTexture.create_from_image(picture)
	for one: RID in [bound, pipeline, shader] + buffers:
		device.free_rid(one)
	device.free()
	return out
