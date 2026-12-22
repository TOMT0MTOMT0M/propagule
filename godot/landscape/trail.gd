extends Node
## Carte de déformation qui suit la créature : empreintes dans la terre meuble, herbe couchée qui se
## relève, ondes à la surface de l'eau. Deux petites passes de calcul sur le GPU de rendu, fenêtre
## repliée sur elle-même (le monde ne glisse jamais dans la texture).

const RES := 1024
const WAVE_RES := 512
const MAX_STAMPS := 16
## Pas d'onde (à 60 par seconde) après la dernière `ripple` : au-delà l'eau est plate et dort.
const WAVE_TICKS := 900

const SOURCE := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, rgba16f) uniform restrict image2D trail;
layout(set = 0, binding = 1, rg16f) uniform restrict image2D wave_a;
layout(set = 0, binding = 2, rg16f) uniform restrict image2D wave_b;
layout(set = 0, binding = 3, std430) restrict readonly buffer Stamps { vec4 stamps[]; };
layout(push_constant, std430) uniform Params { vec2 center; vec2 before; float size; float dt; int mode; int count; } p;

vec2 place(ivec2 c, float res, vec2 center) {
	vec2 w = (vec2(c) + 0.5) / res * p.size;
	return w - p.size * round((w - center) / p.size);
}
float oval(vec2 q, vec2 r) { float k = length(q / r); return (k - 1.0) * min(r.x, r.y); }
float blend(float a, float b, float k) { float h = max(k - abs(a - b), 0.0) / k; return min(a, b) - h * h * k * 0.25; }

// Patte inventée : sole en haricot, trois doigts écartés, griffes courtes. Repère : +y vers l'avant, longueur 1.
float paw(vec2 q) {
	float d = oval(q - vec2(0.0, -0.18), vec2(0.27, 0.22));
	for (int i = -1; i <= 1; i++) {
		float t = float(i) * 0.55; vec2 o = q - vec2(0.0, -0.12); o = vec2(o.x * cos(t) - o.y * sin(t), o.x * sin(t) + o.y * cos(t));
		d = blend(d, oval(o - vec2(0.0, 0.36), vec2(0.085, 0.17)), 0.06);
		d = min(d, oval(o - vec2(0.0, 0.60), vec2(0.025, 0.06)));
	}
	return d;
}

void press(ivec2 c) {
	vec2 w = place(c, float(imageSize(trail).x), p.center);
	vec4 v = imageLoad(trail, c);
	vec2 old = abs(w - p.before);
	if (max(old.x, old.y) > p.size * 0.5) v = vec4(0.0);
	v.r *= exp(-p.dt / 260.0); v.g *= exp(-p.dt / 26.0);
	for (int i = 0; i < p.count; i++) {
		vec4 a = stamps[i * 2], b = stamps[i * 2 + 1]; vec2 q = w - a.xy;
		if (b.x < 0.5) { // pas : angle, longueur du pied
			q = vec2(q.x * cos(a.z) - q.y * sin(a.z), -(q.x * sin(a.z) + q.y * cos(a.z))) / a.w;
			if (dot(q, q) < 1.3) {
				float d = paw(q), deep = smoothstep(0.035, -0.07, d), rim = exp(-pow((d - 0.075) / 0.05, 2.0)) * 0.42;
				v.r = mix(v.r - rim * (1.0 - deep) * step(v.r, 0.3), max(v.r, deep), step(0.02, deep));
				v.g = max(v.g, smoothstep(0.25, 0.0, d));
			}
		} else if (b.x < 1.5) { // corps : rayon, sens de la marche
			float r = length(q) / a.w, k = smoothstep(1.0, 0.55, r) * b.y;
			vec2 way = normalize(normalize(q + 1e-5) * 0.75 + vec2(sin(a.z), cos(a.z)) * -0.9 + 1e-5);
			if (k > v.g) { v.g = k; v.ba = mix(v.ba, way, 0.35); }
			else if (k > 0.05) v.ba = mix(v.ba, way, 0.06 * k);
		}
	}
	v.r = clamp(v.r, -0.6, 1.0);
	imageStore(trail, c, v);
}

void wave(ivec2 c, bool flip) {
	int res = imageSize(wave_a).x;
	vec2 w = place(c, float(res), p.center); vec2 old = abs(w - p.before);
	#define AT(o) (flip ? imageLoad(wave_b, (c + o + res) % res).rg : imageLoad(wave_a, (c + o + res) % res).rg)
	vec2 s = AT(ivec2(0)); float around = 0.0;
	around += AT(ivec2(1, 0)).r + AT(ivec2(-1, 0)).r + AT(ivec2(0, 1)).r + AT(ivec2(0, -1)).r;
	float corner = AT(ivec2(1, 1)).r + AT(ivec2(-1, 1)).r + AT(ivec2(1, -1)).r + AT(ivec2(-1, -1)).r;
	float lap = around * 0.2 + corner * 0.05 - s.r;
	float speed = s.g + lap * 0.62; float h = s.r + speed;
	speed *= 0.9935; h *= 0.9985;
	if (!flip) for (int i = 0; i < p.count; i++) if (stamps[i * 2 + 1].x > 1.5) {
		vec4 a = stamps[i * 2]; float r = length(w - a.xy) / a.w; speed += stamps[i * 2 + 1].y * exp(-r * r * 2.5) * (1.0 - r * r * 1.4);
	}
	vec2 rim = abs(w - p.center) / (p.size * 0.5);
	float keep = smoothstep(1.0, 0.86, max(rim.x, rim.y)) * step(max(old.x, old.y), p.size * 0.5);
	vec4 o = vec4(clamp(vec2(h, speed) * keep, -4.0, 4.0), 0.0, 0.0);
	if (flip) imageStore(wave_a, c, o); else imageStore(wave_b, c, o);
}
void main() {
	ivec2 c = ivec2(gl_GlobalInvocationID.xy);
	if (p.mode == 0) press(c); else wave(c, p.mode == 2);
}
"""

var map := Texture2DRD.new()
var waves := Texture2DRD.new()
var center := Vector2.ZERO
var size := 16.0
## Les empreintes fines n'existent que pour une créature assez petite pour les voir.
var active := true

var _stamps := PackedFloat32Array()
var _before := Vector2(1e6, 1e6)
var _clock := 0.0
var _calm := WAVE_TICKS
var _rd: RenderingDevice
var _pipeline: RID
var _shader: RID
var _set: RID
var _buffer: RID
var _textures: Array[RID] = []
var _materials: Array[ShaderMaterial] = []


func _ready() -> void:
	RenderingServer.call_on_render_thread(_create)


func bind(material: ShaderMaterial) -> void:
	material.set_shader_parameter("trail", map)
	material.set_shader_parameter("waves", waves)
	_materials.append(material)


## Pied posé : angle de marche, longueur du pied.
func step(at: Vector2, heading: float, length: float) -> void:
	_add([at.x, at.y, heading, length, 0.0, 1.0])


func body(at: Vector2, heading: float, radius: float, weight: float) -> void:
	_add([at.x, at.y, heading, radius, 1.0, weight])


func ripple(at: Vector2, radius: float, power: float) -> void:
	_calm = 0
	_add([at.x, at.y, 0.0, radius, 2.0, power])


func _add(values: Array) -> void:
	if _stamps.size() < MAX_STAMPS * 8:
		_stamps.append_array(PackedFloat32Array(values + [0.0, 0.0]))


func advance(at: Vector2, window: float, delta: float) -> void:
	var resized := not is_equal_approx(window, size)
	size = window
	center = at
	if resized:
		_before = Vector2(1e6, 1e6)
	for material in _materials:
		material.set_shader_parameter("trail_frame", Vector4(center.x, center.y, size, 1.0 if active else 0.0))
	if not active:
		_stamps.clear()
		_before = Vector2(1e6, 1e6)
		return
	_clock += delta
	var ticks := mini(int(_clock * 60.0), 2)
	_clock = fmod(_clock, 1.0 / 60.0)
	if ticks == 0 and _stamps.is_empty() and center.is_equal_approx(_before):
		return
	var wave_ticks := ticks if _calm < WAVE_TICKS else 0
	# Les dernières rides sont effacées une fois, pour ne pas rester figées.
	var flatten := _calm < WAVE_TICKS and _calm + ticks >= WAVE_TICKS
	_calm = mini(_calm + ticks, WAVE_TICKS)
	RenderingServer.call_on_render_thread(_dispatch.bind(center, _before, size, delta, _stamps.duplicate(), wave_ticks, flatten))
	_before = center
	_stamps.clear()


func _create() -> void:
	_rd = RenderingServer.get_rendering_device()
	var text := RDShaderSource.new()
	text.source_compute = SOURCE
	var spirv := _rd.shader_compile_spirv_from_source(text)
	if not spirv.compile_error_compute.is_empty():
		push_error("landscape trail: " + spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv)
	_pipeline = _rd.compute_pipeline_create(_shader)
	_textures = [
		_texture(RES, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT),
		_texture(WAVE_RES, RenderingDevice.DATA_FORMAT_R16G16_SFLOAT),
		_texture(WAVE_RES, RenderingDevice.DATA_FORMAT_R16G16_SFLOAT),
	]
	_buffer = _rd.storage_buffer_create(MAX_STAMPS * 32)
	var uniforms: Array[RDUniform] = []
	for index in 4:
		var entry := RDUniform.new()
		entry.binding = index
		entry.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE if index < 3 else RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		entry.add_id(_textures[index] if index < 3 else _buffer)
		uniforms.append(entry)
	_set = _rd.uniform_set_create(uniforms, _shader, 0)
	map.texture_rd_rid = _textures[0]
	waves.texture_rd_rid = _textures[1]


func _texture(res: int, format: RenderingDevice.DataFormat) -> RID:
	var info := RDTextureFormat.new()
	info.width = res
	info.height = res
	info.format = format
	info.usage_bits = (
		RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
	)
	var out := _rd.texture_create(info, RDTextureView.new())
	_rd.texture_clear(out, Color(0, 0, 0, 0), 0, 1, 0, 1)
	return out


func _dispatch(at: Vector2, before: Vector2, window: float, delta: float, stamps: PackedFloat32Array, ticks: int, flatten: bool) -> void:
	if not _set.is_valid():
		return
	if not stamps.is_empty():
		_rd.buffer_update(_buffer, 0, stamps.size() * 4, stamps.to_byte_array())
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, _set, 0)
	for pass_index in 1 + ticks * 2:
		var push := PackedFloat32Array([at.x, at.y, before.x, before.y, window, delta]).to_byte_array()
		push.resize(32)
		push.encode_s32(24, 0 if pass_index == 0 else 1 + (pass_index - 1) % 2)
		push.encode_s32(28, stamps.size() / 8 if pass_index < 2 else 0)
		if pass_index > 0:
			_rd.compute_list_add_barrier(list)
		_rd.compute_list_set_push_constant(list, push, 32)
		var groups := (RES if pass_index == 0 else WAVE_RES) / 8
		_rd.compute_list_dispatch(list, groups, groups, 1)
	_rd.compute_list_end()
	if flatten:
		for index in [1, 2]:
			_rd.texture_clear(_textures[index], Color(0, 0, 0, 0), 0, 1, 0, 1)


func _exit_tree() -> void:
	map.texture_rd_rid = RID()
	waves.texture_rd_rid = RID()
	RenderingServer.call_on_render_thread(_free_all)


func _free_all() -> void:
	if _rd == null:
		return
	for rid: RID in [_set, _buffer, _pipeline, _shader] + _textures:
		if rid.is_valid():
			_rd.free_rid(rid)
