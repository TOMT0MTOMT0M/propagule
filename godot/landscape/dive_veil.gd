extends CompositorEffect
## Le voile de l'eau sur les seuls pixels mouillés, le temps que l'œil passe la surface. La brume du moteur ne
## sait voiler que toute l'image ; ici, on la refait pareille sous la ligne d'eau, après les transparents.
## Éteinte hors d'une plongée. Réglée par `world/open_dive.gd` ; page : `docs/systemes/sous-l-eau.md`.
##
## Ligne d'eau : l'œil est à `glass.x` mètres au-dessus de l'eau, au centre d'une vitre ronde de `glass.y` ; un
## pixel est mouillé si son regard perce la vitre sous l'eau. Même formule dans
## `world/shaders/glass_line.gdshaderinc`, dont se servent les nappes, la lentille et le ménisque : les changer ensemble.

const SOURCE := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, rgba16f) uniform restrict image2D color;
layout(set = 0, binding = 1) uniform sampler2D depth;
layout(push_constant, std430) uniform Params { vec2 size; vec2 scale; float near; float far; float density; float phase; vec4 water; vec4 tilt; vec4 glass; } p;

float glass_wave(float x) {
	return p.glass.z * (0.5 * sin(5.0 * x + p.phase) + 0.3 * sin(11.0 * x - 1.7 * p.phase + 1.3) + 0.2 * sin(19.0 * x + 2.6 * p.phase + 4.1))
			+ p.glass.w * sin(3.0 * x + 3.0 * p.phase);
}
float glass_dry(vec3 ray) {
	float wave = glass_wave(ray.x);
	if (p.glass.x < 0.0) wave = max(wave, p.glass.x);
	return p.glass.x + p.glass.y * dot(ray, p.tilt.xyz) - wave;
}
void main() {
	ivec2 c = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(c, ivec2(p.size)))) return;
	vec2 uv = (vec2(c) + 0.5) / p.size;
	vec3 aim = vec3((uv.x * 2.0 - 1.0) / p.scale.x, (1.0 - uv.y * 2.0) / p.scale.y, -1.0);
	vec3 ray = normalize(aim);
	float edge = 0.004 * p.glass.y;
	float wet = 1.0 - smoothstep(-edge, edge, glass_dry(ray));
	if (wet <= 0.0) return;
	// Ciel : 0. Comme la brume du moteur, on compte la longueur du regard, pas z.
	float d = textureLod(depth, uv, 0.0).r;
	float veil = 1.0;
	if (d > 0.0) {
		float z = p.near * p.far / (p.near + d * (p.far - p.near));
		veil = 1.0 - exp(-length(aim) * z * p.density);
	}
	vec4 v = imageLoad(color, c);
	v.rgb = mix(v.rgb, p.water.rgb, veil * wet);
	imageStore(color, c, v);
}
"""

## Le calcul est prêt : sans lui, la plongée laisse la brume du moteur basculer d'un coup.
var ready := false
## La seule vue à voiler, pas les portraits ni les cartes.
var viewport := RID()
var near := 0.05
var far := 6000.0
## Couleur de l'eau (linéaire, lumière comprise) et part de la vue perdue par mètre : celles d'`under_water.gd`.
var water := Vector3.ZERO
var density := 0.0
## Hauteur de l'œil sur l'eau, rayon de la vitre, houle, clapot (m), puis la phase de la houle.
var glass := Vector4(0.0, 0.2, 0.0, 0.0)
var phase := 0.0

var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _sampler: RID


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	enabled = false
	RenderingServer.call_on_render_thread(_create)


func _create() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		return
	var text := RDShaderSource.new()
	text.source_compute = SOURCE
	var spirv := _rd.shader_compile_spirv_from_source(text)
	if not spirv.compile_error_compute.is_empty():
		push_error("dive veil: " + spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv)
	if not _shader.is_valid():
		return
	_pipeline = _rd.compute_pipeline_create(_shader)
	_sampler = _rd.sampler_create(RDSamplerState.new())
	ready = _pipeline.is_valid() and _sampler.is_valid()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd != null:
		for rid: RID in [_shader, _sampler]:
			if rid.is_valid():
				_rd.free_rid(rid)


func _render_callback(_type: int, data: RenderData) -> void:
	if not _pipeline.is_valid():
		return
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	var scene := data.get_render_scene_data()
	if buffers == null or scene == null:
		return
	if viewport.is_valid() and buffers.get_render_target() != RenderingServer.viewport_get_render_target(viewport):
		return
	var size := buffers.get_internal_size()
	if size.x == 0:
		return
	var eye := scene.get_cam_transform().basis
	var lens := scene.get_cam_projection()
	var values := PackedFloat32Array([
		size.x, size.y, lens.x.x, absf(lens.y.y),
		near, far, density, phase,
		water.x, water.y, water.z, 0.0,
		eye.x.y, eye.y.y, eye.z.y, 0.0,
		glass.x, glass.y, glass.z, glass.w,
	])
	var image := RDUniform.new()
	image.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	image.binding = 0
	image.add_id(buffers.get_color_layer(0))
	var depth := RDUniform.new()
	depth.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	depth.binding = 1
	depth.add_id(_sampler)
	depth.add_id(buffers.get_depth_layer(0))
	var uniform_set := UniformSetCacheRD.get_cache(_shader, 0, [image, depth])
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, uniform_set, 0)
	_rd.compute_list_set_push_constant(list, values.to_byte_array(), values.size() * 4)
	_rd.compute_list_dispatch(list, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
	_rd.compute_list_end()
