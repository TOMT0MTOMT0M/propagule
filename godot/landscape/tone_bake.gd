extends RefCounted
## Les grandes zones de teinte, cuites : `tone_zones` (cinq bruits) et les plaques roussies du pré
## (un bruit) ne dépendent que de la place dans le monde. Elles tiennent dans une carte de la
## zone jouable, calculée une fois par la carte graphique avec les mêmes formules que
## tone.gdshaderinc. Chaque sommet d'herbe et chaque pixel du sol proche n'y font plus qu'une
## lecture au lieu de six bruits.

const RES := 2048 # 0,19 m par texel pour 384 m : six texels dans la plus petite maille de bruit

const SOURCE := """
#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(rgba16f, set = 0, binding = 0) uniform restrict writeonly image2D tone_out;
layout(push_constant, std430) uniform Params {
	float res;
	float size;
	float pad0;
	float pad1;
} params;

// Copie exacte de tone.gdshaderinc.
float tone_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float tone_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(tone_hash(i), tone_hash(i + vec2(1.0, 0.0)), f.x),
		mix(tone_hash(i + vec2(0.0, 1.0)), tone_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec2 tone_zones(vec2 w) {
	vec2 warp = w + 3.0 * vec2(tone_noise(w * 0.11), tone_noise(w * 0.11 + 31.0));
	float patch_ = tone_noise(warp * 0.31) * 0.65 + tone_noise(warp * 0.83 + 17.0) * 0.35;
	return vec2(patch_ - 0.5, tone_noise(warp * 0.027 + 7.0) - 0.5);
}

void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	// Centre du texel, comme `map_uv` le relit.
	vec2 w = ((vec2(at) + 0.5) / params.res - 0.5) * params.size;
	// r, g : `tone_zones` ; b : bruit des plaques roussies de `meadow_tint_dry` ; a : plaques
	// d'échelle du sol (terrain.gdshader).
	imageStore(tone_out, at, vec4(tone_zones(w), tone_noise(w * 0.19 + 53.0), tone_noise(w * 0.23)));
}
"""

var map := Texture2DRD.new()

var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _set: RID
var _texture: RID


## `size` : côté de la zone couverte (m), celui de la carte proche du terrain.
func _init(size: float) -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		return
	var text := RDShaderSource.new()
	text.source_compute = SOURCE
	var spirv := _rd.shader_compile_spirv_from_source(text)
	if not spirv.compile_error_compute.is_empty():
		push_error("tone bake: " + spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv)
	_pipeline = _rd.compute_pipeline_create(_shader)
	var info := RDTextureFormat.new()
	info.width = RES
	info.height = RES
	info.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	info.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
	_texture = _rd.texture_create(info, RDTextureView.new())
	var entry := RDUniform.new()
	entry.binding = 0
	entry.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	entry.add_id(_texture)
	_set = _rd.uniform_set_create([entry], _shader, 0)
	map.texture_rd_rid = _texture
	var push := PackedFloat32Array([float(RES), size, 0.0, 0.0]).to_byte_array()
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, _set, 0)
	_rd.compute_list_set_push_constant(list, push, push.size())
	_rd.compute_list_dispatch(list, RES / 8, RES / 8, 1)
	_rd.compute_list_end()


## Vrai si la carte existe : sans elle (pilote sans calcul), les shaders gardent leurs bruits.
func ready() -> bool:
	return _set.is_valid()


## Donne la carte à une matière qui inclut ground.gdshaderinc.
func bind(material: ShaderMaterial) -> void:
	if not ready():
		return
	material.set_shader_parameter("tone_map", map)
	material.set_shader_parameter("tone_baked", true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd != null:
		map.texture_rd_rid = RID()
		for rid: RID in [_set, _pipeline, _shader, _texture]:
			if rid.is_valid():
				_rd.free_rid(rid)
