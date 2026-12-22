extends CompositorEffect
## Ombres de contact : quelques pas de rayon vers le soleil dans la profondeur, juste après l'opaque.
## Ancre l'herbe, les pierres et la créature au sol, là où la carte d'ombre est trop grossière.

const SOURCE := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, rgba16f) uniform restrict image2D color;
layout(set = 0, binding = 1) uniform sampler2D depth;
layout(push_constant, std430) uniform Params { vec4 sun; vec2 size; vec2 scale; float near; float far; float reach; float power; float frame; float a; float b; float c; } p;

float line(vec2 uv) { return p.near * p.far / (p.near + textureLod(depth, uv, 0.0).r * (p.far - p.near)); }
void main() {
	ivec2 c = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(c, ivec2(p.size)))) return;
	vec2 uv = (vec2(c) + 0.5) / p.size;
	float z = line(uv);
	if (z > p.reach * 220.0) return;
	vec3 at = vec3((uv.x * 2.0 - 1.0) / p.scale.x, (1.0 - uv.y * 2.0) / p.scale.y, -1.0) * z;
	float len = p.reach * (0.6 + z * 0.10 / p.reach * 0.25);
	const int STEPS = 9; float hit = 0.0;
	float noise = fract(52.9829189 * fract(dot(vec2(c) + p.frame * 5.588238, vec2(0.06711056, 0.00583715))));
	at.z += z * 0.0015;
	for (int i = 0; i < STEPS; i++) {
		float t = (float(i) + 0.3 + noise * 0.9) / float(STEPS); vec3 q = at + p.sun.xyz * len * t * t;
		if (q.z > -p.near) break;
		vec2 s = vec2(q.x * p.scale.x, -q.y * p.scale.y) / -q.z * 0.5 + 0.5;
		if (any(lessThan(s, vec2(0.0))) || any(greaterThan(s, vec2(1.0)))) break;
		float gap = -q.z - line(s);
		if (gap > z * 0.0012 && gap < len * 0.55) { hit = 1.0 - t * 0.7; break; }
	}
	if (hit > 0.0) { vec4 v = imageLoad(color, c); v.rgb *= 1.0 - hit * p.power * smoothstep(p.reach * 220.0, p.reach * 60.0, z); imageStore(color, c, v); }
}
"""

var sun := Vector3.UP
var near := 0.05
var far := 6000.0
var reach := 0.22
var power := 0.35

var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _sampler: RID


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_OPAQUE
	RenderingServer.call_on_render_thread(_create)


func _create() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		return
	var text := RDShaderSource.new()
	text.source_compute = SOURCE
	var spirv := _rd.shader_compile_spirv_from_source(text)
	if not spirv.compile_error_compute.is_empty():
		push_error("landscape contact shadows: " + spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv)
	_pipeline = _rd.compute_pipeline_create(_shader)
	_sampler = _rd.sampler_create(RDSamplerState.new())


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
	var size := buffers.get_internal_size()
	if size.x == 0:
		return
	var view := scene.get_cam_transform().basis.inverse() * sun
	var lens := scene.get_cam_projection()
	var values := PackedFloat32Array([
		view.x, view.y, view.z, 0.0, size.x, size.y, lens.x.x, absf(lens.y.y), near, far, reach, power, Engine.get_frames_drawn() % 8, 0.0, 0.0, 0.0,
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
