extends RefCounted
## Le ciel physique, cuit : les deux intégrales lentes de `sky_light` (atmosphere.gdshaderinc),
## diffusion de l'air (`ray`) et de la brume (`haze`), ne dépendent que de trois nombres : la
## hauteur du regard, l'angle entre le regard et le soleil, la hauteur du soleil. Pour un soleil
## donné, elles tiennent dans deux petites cartes, recalculées seulement quand il bouge. Le ciel,
## la cuvette de reflets et l'eau n'y font plus que deux lectures par pixel, au lieu de 120, 84 et
## 42 itérations ; les fonctions de phase, qui dessinent le halo du soleil, restent par pixel.

const WIDTH := 128 # angle au soleil, de -1 à 1
const HEIGHT := 256 # hauteur du regard, serrée vers l'horizon
const STEPS := 20 # ceux du ciel vu en face : la cuvette (12) et l'eau (6) y gagnent

const SOURCE := """
#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(rgba16f, set = 0, binding = 0) uniform restrict writeonly image2D ray_out;
layout(rgba16f, set = 0, binding = 1) uniform restrict writeonly image2D haze_out;
layout(push_constant, std430) uniform Params {
	float sun_up;
	float steps;
	float width;
	float height;
} params;

// Mêmes constantes et mêmes pas que atmosphere.gdshaderinc. Longueurs en kilomètres.
const float PLANET = 6371.0;
const float AIR_TOP = 6451.0;
const vec3 RAYLEIGH = vec3(5.8e-3, 13.5e-3, 33.1e-3);
const vec3 OZONE = vec3(0.65e-3, 1.88e-3, 0.085e-3);
const float MIE = 3.2e-3;

vec3 air_density(float r) {
	float h = max(r - PLANET, 0.0);
	return vec3(exp(-h / 8.0), exp(-h / 1.1), max(0.0, 1.0 - abs(h - 25.0) / 15.0));
}

vec3 extinction(vec3 depth) {
	return exp(-(RAYLEIGH * depth.x + vec3(MIE * 1.1) * depth.y + OZONE * depth.z));
}

// Du point (rayon `r`, produit `b` avec la direction du soleil) vers le soleil.
vec3 sun_through(float r, float b) {
	float len = -b + sqrt(max(b * b - r * r + AIR_TOP * AIR_TOP, 0.0));
	vec3 depth = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		float t0 = float(i) / 6.0;
		float t1 = float(i + 1) / 6.0;
		float a = t0 * t0 * len;
		float c = t1 * t1 * len;
		float s = (a + c) * 0.5;
		depth += air_density(sqrt(r * r + 2.0 * s * b + s * s)) * (c - a);
	}
	return extinction(depth);
}

void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	float mu = float(at.x) / (params.width - 1.0) * 2.0 - 1.0;
	float v = float(at.y) / (params.height - 1.0);
	float up = 0.004 + 0.996 * v * v;
	float start = PLANET + 0.25;
	float b0 = start * up;
	float len = -b0 + sqrt(max(b0 * b0 - start * start + AIR_TOP * AIR_TOP, 0.0));
	int steps = int(params.steps);
	vec3 depth = vec3(0.0);
	vec3 ray = vec3(0.0);
	vec3 haze = vec3(0.0);
	for (int i = 0; i < steps; i++) {
		float t0 = float(i) / float(steps);
		float t1 = float(i + 1) / float(steps);
		float a = t0 * t0 * len;
		float c = t1 * t1 * len;
		float t = (a + c) * 0.5;
		float r = sqrt(start * start + 2.0 * t * b0 + t * t);
		vec3 dens = air_density(r) * (c - a);
		depth += dens * 0.5;
		vec3 light = extinction(depth) * sun_through(r, start * params.sun_up + t * mu);
		ray += light * dens.x;
		haze += light * dens.y;
		depth += dens * 0.5;
	}
	imageStore(ray_out, at, vec4(ray, 1.0));
	imageStore(haze_out, at, vec4(haze, 1.0));
}
"""

var ray := Texture2DRD.new()
var haze := Texture2DRD.new()

var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _set: RID
var _textures: Array[RID] = []
var _sun_up := INF


func _init() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		return
	var text := RDShaderSource.new()
	text.source_compute = SOURCE
	var spirv := _rd.shader_compile_spirv_from_source(text)
	if not spirv.compile_error_compute.is_empty():
		push_error("sky bake: " + spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv)
	_pipeline = _rd.compute_pipeline_create(_shader)
	_textures = [_texture(), _texture()]
	var uniforms: Array[RDUniform] = []
	for index in 2:
		var entry := RDUniform.new()
		entry.binding = index
		entry.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		entry.add_id(_textures[index])
		uniforms.append(entry)
	_set = _rd.uniform_set_create(uniforms, _shader, 0)
	ray.texture_rd_rid = _textures[0]
	haze.texture_rd_rid = _textures[1]


## Vrai si les cartes existent : sans elles (pilote sans calcul), le ciel garde ses boucles.
func ready() -> bool:
	return _set.is_valid()


## Donne les cartes à une matière qui inclut atmosphere.gdshaderinc.
func bind(material: ShaderMaterial) -> void:
	if not ready():
		return
	material.set_shader_parameter("sky_ray", ray)
	material.set_shader_parameter("sky_haze", haze)
	material.set_shader_parameter("sky_baked", true)


## À appeler quand le soleil a pu bouger : les cartes ne sont refaites que si sa hauteur a changé.
func follow(sun: Vector3) -> void:
	var up := sun.normalized().y
	if not ready() or absf(up - _sun_up) < 1e-6:
		return
	_sun_up = up
	var push := PackedFloat32Array([up, float(STEPS), float(WIDTH), float(HEIGHT)]).to_byte_array()
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, _set, 0)
	_rd.compute_list_set_push_constant(list, push, push.size())
	_rd.compute_list_dispatch(list, WIDTH / 8, HEIGHT / 8, 1)
	_rd.compute_list_end()


func _texture() -> RID:
	var info := RDTextureFormat.new()
	info.width = WIDTH
	info.height = HEIGHT
	info.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	info.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
	return _rd.texture_create(info, RDTextureView.new())


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd != null:
		ray.texture_rd_rid = RID()
		haze.texture_rd_rid = RID()
		for rid: RID in [_set, _pipeline, _shader] + _textures:
			if rid.is_valid():
				_rd.free_rid(rid)
