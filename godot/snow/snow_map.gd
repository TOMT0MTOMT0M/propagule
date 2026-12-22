extends Node
## Ce que les corps font à la neige : une carte repliée qui suit la créature (creux en mètres,
## bourrelet poussé, tassement), écrite par une passe de calcul. La neige qui tombe la recomble.

const RES := 1024
const SIZE := 20.0
const MAX_STAMPS := 96
## Sortes d'empreintes.
const CAPSULE := 0.0
const PAW := 1.0
const BLAST := 2.0

const SOURCE := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, rgba32f) uniform restrict image2D carve;
layout(set = 0, binding = 1, std430) restrict readonly buffer Stamps { vec4 stamps[]; };
layout(push_constant, std430) uniform Params {
	vec2 center; vec2 before; ivec2 offset; float size; float fill; int mode; int index;
} p;

float oval(vec2 q, vec2 r) { float k = length(q / r); return (k - 1.0) * min(r.x, r.y); }

// Patte inventée (la même que dans la boue) : sole en haricot et trois doigts. +y vers l'avant.
float paw(vec2 q) {
	float d = oval(q - vec2(0.0, -0.18), vec2(0.30, 0.25));
	for (int i = -1; i <= 1; i++) {
		float t = float(i) * 0.55; vec2 o = q - vec2(0.0, -0.12);
		o = vec2(o.x * cos(t) - o.y * sin(t), o.x * sin(t) + o.y * cos(t));
		d = min(d, oval(o - vec2(0.0, 0.38), vec2(0.10, 0.19)));
	}
	return d;
}

void main() {
	int res = imageSize(carve).x;
	ivec2 c = (ivec2(gl_GlobalInvocationID.xy) + p.offset) & (res - 1);
	vec2 w = (vec2(c) + 0.5) / float(res) * p.size;
	w -= p.size * round((w - p.center) / p.size);
	vec4 v = imageLoad(carve, c);
	if (p.mode == 0) {
		vec2 old = abs(w - p.before);
		if (max(old.x, old.y) > p.size * 0.5) v = vec4(0.0);
		v.r = max(v.r - p.fill, 0.0);
		v.g = max(v.g - p.fill * 0.8, 0.0);
		v.b *= exp(-p.fill * 14.0);
	} else {
		vec4 a = stamps[p.index * 2], b = stamps[p.index * 2 + 1];
		float radius = b.x, depth = b.y, inside = 0.0, rim = 0.0;
		if (b.z < 0.5) { // membre ou tronc : segment de a.xy à a.zw
			vec2 ab = a.zw - a.xy;
			float t = clamp(dot(w - a.xy, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
			float d = length(w - a.xy - ab * t) / radius;
			inside = smoothstep(1.25, 0.55, d);
			rim = exp(-pow((d - 1.42) / 0.34, 2.0)) * depth * 0.42;
		} else if (b.z < 1.5) { // pas : a.z cap, radius longueur du pied
			vec2 q = w - a.xy;
			q = vec2(q.x * cos(a.z) - q.y * sin(a.z), q.x * sin(a.z) + q.y * cos(a.z)) / radius;
			if (dot(q, q) < 2.0) {
				float d = paw(q);
				inside = smoothstep(0.045, -0.045, d);
				rim = exp(-pow((d - 0.13) / 0.08, 2.0)) * depth * 0.34;
			}
		} else { // souffle : la poudre est chassée du centre vers un anneau
			float d = length(w - a.xy) / radius;
			float ragged = 0.75 + 0.5 * fract(sin(dot(floor(w * 14.0), vec2(12.9898, 78.233))) * 43758.5453);
			v.r = max(v.r, depth * smoothstep(1.0, 0.1, d) * ragged);
			rim = exp(-pow((d - 1.05) / 0.22, 2.0)) * depth * 0.55 * ragged;
		}
		if (inside > 0.0) {
			v.r = max(v.r, depth * inside);
			v.g *= 1.0 - inside;
			v.b = max(v.b, inside);
		}
		v.g = max(v.g, rim * (1.0 - inside) * (1.0 - clamp(v.r / 0.025, 0.0, 1.0)));
	}
	imageStore(carve, c, v);
}
"""

var texture := Texture2DRD.new()
var center := Vector2.ZERO

var _stamps := PackedFloat32Array()
var _before := Vector2(1e6, 1e6)
var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _set: RID
var _buffer: RID
var _image: RID


func _ready() -> void:
	RenderingServer.call_on_render_thread(_create)


## Segment qui enfonce la neige de `depth` mètres sur un rayon `radius`.
func capsule(a: Vector2, b: Vector2, radius: float, depth: float) -> void:
	_add([a.x, a.y, b.x, b.y, radius, depth, CAPSULE, 0.0])


func paw(at: Vector2, heading: float, length: float, depth: float) -> void:
	_add([at.x, at.y, heading, 0.0, length, depth, PAW, 0.0])


func blast(at: Vector2, radius: float, depth: float) -> void:
	_add([at.x, at.y, 0.0, 0.0, radius, depth, BLAST, 0.0])


func _add(values: Array) -> void:
	if _stamps.size() >= MAX_STAMPS * 8:
		return
	var at := Vector2(values[0], values[1])
	if maxf(absf(at.x - center.x), absf(at.y - center.y)) < SIZE * 0.45:
		_stamps.append_array(PackedFloat32Array(values))


## La carte repart vierge à la prochaine passe.
func forget() -> void:
	_before = Vector2(1e6, 1e6)
	_stamps.clear()


## Une fois par image : recombler de `fill` mètres, puis poser les empreintes reçues.
func advance(at: Vector2, fill: float) -> void:
	center = at
	RenderingServer.call_on_render_thread(_dispatch.bind(at, _before, fill, _stamps.duplicate()))
	_before = at
	_stamps.clear()


func _create() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		return
	var text := RDShaderSource.new()
	text.source_compute = SOURCE
	var spirv := _rd.shader_compile_spirv_from_source(text)
	if not spirv.compile_error_compute.is_empty():
		push_error("snow map: " + spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv)
	_pipeline = _rd.compute_pipeline_create(_shader)
	var info := RDTextureFormat.new()
	info.width = RES
	info.height = RES
	info.format = RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
	info.usage_bits = (
		RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
	)
	_image = _rd.texture_create(info, RDTextureView.new())
	_rd.texture_clear(_image, Color(0, 0, 0, 0), 0, 1, 0, 1)
	_buffer = _rd.storage_buffer_create(MAX_STAMPS * 32)
	var uniforms: Array[RDUniform] = []
	for index in 2:
		var entry := RDUniform.new()
		entry.binding = index
		entry.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE if index == 0 else RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		entry.add_id(_image if index == 0 else _buffer)
		uniforms.append(entry)
	_set = _rd.uniform_set_create(uniforms, _shader, 0)
	texture.texture_rd_rid = _image


func _dispatch(at: Vector2, before: Vector2, fill: float, stamps: PackedFloat32Array) -> void:
	if not _set.is_valid():
		return
	if not stamps.is_empty():
		_rd.buffer_update(_buffer, 0, stamps.size() * 4, stamps.to_byte_array())
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, _set, 0)
	_pass(list, at, before, fill, 0, 0, Vector2i.ZERO, Vector2i(RES, RES))
	for i in stamps.size() / 8:
		var s := i * 8
		var low := Vector2(stamps[s], stamps[s + 1])
		var high := low
		if stamps[s + 6] == CAPSULE:
			var end := Vector2(stamps[s + 2], stamps[s + 3])
			low = low.min(end)
			high = high.max(end)
		var reach := Vector2.ONE * stamps[s + 4] * (2.4 if stamps[s + 6] != PAW else 1.5)
		var first := Vector2i(((low - reach) / SIZE * RES).floor())
		var last := Vector2i(((high + reach) / SIZE * RES).ceil())
		_rd.compute_list_add_barrier(list)
		_pass(list, at, before, 0.0, 1, i, first, (last - first).clampi(1, RES))
	_rd.compute_list_end()


func _pass(list: int, at: Vector2, before: Vector2, fill: float, mode: int, index: int, offset: Vector2i, extent: Vector2i) -> void:
	var push := PackedByteArray()
	push.resize(40)
	push.encode_float(0, at.x)
	push.encode_float(4, at.y)
	push.encode_float(8, before.x)
	push.encode_float(12, before.y)
	push.encode_s32(16, offset.x)
	push.encode_s32(20, offset.y)
	push.encode_float(24, SIZE)
	push.encode_float(28, fill)
	push.encode_s32(32, mode)
	push.encode_s32(36, index)
	_rd.compute_list_set_push_constant(list, push, 40)
	_rd.compute_list_dispatch(list, ceili(extent.x / 8.0), ceili(extent.y / 8.0), 1)


func _exit_tree() -> void:
	texture.texture_rd_rid = RID()
	RenderingServer.call_on_render_thread(_free_all)


func _free_all() -> void:
	if _rd == null:
		return
	for rid: RID in [_set, _buffer, _pipeline, _shader, _image]:
		if rid.is_valid():
			_rd.free_rid(rid)
