extends Node
## LA carte des traces au sol, pour toutes les matières et tous les corps : une fenêtre repliée qui
## suit la créature, écrite par une seule passe de calcul. Elle garde ce que les corps ont fait,
## jamais sur quoi : c'est le shader de chaque matière qui interprète (`traces.gdshaderinc`).
##
## `texture` : r creux (m), g bourrelet (m), b tassement (0 à 1), a usure (s, voir `advance`).
## `bend`, deux fois moins fine : g plante couchée (0 à 1), ba sens du couché.
## `trail.gd` la possède et lui donne ses empreintes ; rien n'est calculé quand rien ne trace.

const RES := 2048
const MAX_STAMPS := 96
## Usure au-delà de laquelle plus aucune matière ne montre de trace.
const LIFE := 900.0
## Chemin (m) avant de nettoyer le bord qui entre dans la fenêtre ; ce bord n'est pas montré.
const SLACK := 0.3
## L'usure et le recomblement avancent par petits pas trop fins pour se voir.
const AGE_STEP := 0.5
const FILL_STEP := 0.002
## Sortes d'empreintes.
const CAPSULE := 0.0
const PAW := 1.0
const BLAST := 2.0
const LAY := 3.0

const SOURCE := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, rgba16f) uniform restrict image2D marks;
layout(set = 0, binding = 1, rgba16f) uniform restrict image2D bend;
layout(set = 0, binding = 2, std430) restrict readonly buffer Stamps { vec4 stamps[]; };
layout(push_constant, std430) uniform Params {
	vec2 center; vec2 before; ivec2 offset; float size; float fill; float age; float rest; int mode; int index;
} p;

float oval(vec2 q, vec2 r) { float k = length(q / r); return (k - 1.0) * min(r.x, r.y); }
float blend(float a, float b, float k) { float h = max(k - abs(a - b), 0.0) / k; return min(a, b) - h * h * k * 0.25; }

// Patte inventée : sole en haricot, trois doigts écartés, griffes courtes. +y vers l'avant, longueur 1.
float paw(vec2 q) {
	float d = oval(q - vec2(0.0, -0.18), vec2(0.29, 0.24));
	for (int i = -1; i <= 1; i++) {
		float t = float(i) * 0.55; vec2 o = q - vec2(0.0, -0.12);
		o = vec2(o.x * cos(t) - o.y * sin(t), o.x * sin(t) + o.y * cos(t));
		d = blend(d, oval(o - vec2(0.0, 0.38), vec2(0.095, 0.18)), 0.05);
		d = min(d, oval(o - vec2(0.0, 0.62), vec2(0.032, 0.07)));
	}
	return d;
}

// Le temps passe : la neige recomble, la trace s'use, l'herbe se relève.
void settle(ivec2 c, vec2 w) {
	vec4 v = imageLoad(marks, c);
	vec4 g = imageLoad(bend, c / 2);
	vec2 old = abs(w - p.before);
	if (max(old.x, old.y) > p.size * 0.5) { v = vec4(0.0); g = vec4(0.0); }
	v.r = max(v.r - p.fill, 0.0);
	v.g = max(v.g - p.fill * 0.8, 0.0);
	v.b *= exp(-p.fill * 14.0);
	v.a = min(v.a + p.age, 900.0);
	g.g *= exp(-p.rest / 26.0);
	imageStore(marks, c, v);
	if ((c.x & 1) == 0 && (c.y & 1) == 0) imageStore(bend, c / 2, g);
}

void press(ivec2 c, vec2 w) {
	vec4 a = stamps[p.index * 2], b = stamps[p.index * 2 + 1];
	float radius = b.x, depth = b.y, inside = 0.0, rim = 0.0, flat_ = 0.0;
	vec2 q = w - a.xy, ahead = vec2(sin(a.z), cos(a.z)), way = ahead;
	vec4 v = imageLoad(marks, c);
	if (b.z < 0.5) { // membre ou tronc : segment de a.xy à a.zw
		vec2 ab = a.zw - a.xy;
		float t = clamp(dot(q, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
		float d = length(q - ab * t) / radius;
		inside = smoothstep(1.25, 0.55, d);
		rim = exp(-pow((d - 1.42) / 0.34, 2.0)) * depth * 0.42;
	} else if (b.z < 1.5) { // pas : a.z cap, radius longueur du pied
		vec2 o = vec2(q.x * cos(a.z) - q.y * sin(a.z), q.x * sin(a.z) + q.y * cos(a.z)) / radius;
		if (dot(o, o) < 2.0) {
			float d = paw(o);
			inside = smoothstep(0.045, -0.045, d);
			rim = exp(-pow((d - 0.13) / 0.08, 2.0)) * depth * 0.34;
			flat_ = smoothstep(0.25, 0.0, d);
		}
	} else if (b.z < 2.5) { // souffle : la poudre est chassée du centre vers un anneau
		float d = length(q) / radius;
		float ragged = 0.75 + 0.5 * fract(sin(dot(floor(w * 14.0), vec2(12.9898, 78.233))) * 43758.5453);
		v.r = max(v.r, depth * smoothstep(1.0, 0.1, d) * ragged);
		rim = exp(-pow((d - 1.05) / 0.22, 2.0)) * depth * 0.55 * ragged;
	} else { // corps qui passe : il couche les plantes devant lui et sur les côtés
		flat_ = smoothstep(1.0, 0.55, length(q) / radius) * depth;
		way = normalize(normalize(q + 1e-5) * 0.75 + ahead * 0.9 + 1e-5);
	}
	if (inside > 0.0) {
		v.r = max(v.r, depth * inside);
		v.g *= 1.0 - inside;
		v.b = max(v.b, inside);
	}
	v.g = max(v.g, rim * (1.0 - inside) * (1.0 - clamp(v.r / 0.025, 0.0, 1.0)));
	if (max(inside, rim * 50.0) > 0.02) v.a = 0.0;
	imageStore(marks, c, v);
	if (flat_ > 0.0 && (c.x & 1) == 0 && (c.y & 1) == 0) {
		vec4 g = imageLoad(bend, c / 2);
		if (flat_ > g.g) { g.g = flat_; g.ba = mix(g.ba, way, 0.35); }
		else if (flat_ > 0.05) g.ba = mix(g.ba, way, 0.06 * flat_);
		imageStore(bend, c / 2, g);
	}
}

void main() {
	int res = imageSize(marks).x;
	ivec2 c = (ivec2(gl_GlobalInvocationID.xy) + p.offset) & (res - 1);
	vec2 w = (vec2(c) + 0.5) / float(res) * p.size;
	w -= p.size * round((w - p.center) / p.size);
	if (p.mode == 0) settle(c, w); else press(c, w);
}
"""

var texture := Texture2DRD.new()
var bend := Texture2DRD.new()
var center := Vector2.ZERO
## Côté de la fenêtre, en mètres.
var size := 20.0
## Faux tant que rien n'a tracé : ni calcul, ni lecture par les shaders.
var awake := false

var _stamps := PackedFloat32Array()
## Centre de la dernière remise à jour : c'est lui qui dit où tombe chaque point de la carte.
var _swept := Vector2(1e6, 1e6)
var _calm := 0.0
var _owed_fill := 0.0
var _owed_age := 0.0
var _owed_rest := 0.0
var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _set: RID
var _buffer: RID
var _marks: RID
var _bend: RID


func _ready() -> void:
	RenderingServer.call_on_render_thread(_create)


## Segment qui enfonce le sol de `depth` mètres sur un rayon `radius` : patte qui traîne, ventre, queue.
func capsule(a: Vector2, b: Vector2, radius: float, depth: float) -> void:
	_add([a.x, a.y, b.x, b.y, radius, depth, CAPSULE, 0.0])


## Pied posé : cap (0 regarde +Z), longueur du pied, enfoncement en mètres.
func paw(at: Vector2, heading: float, length: float, depth: float) -> void:
	_add([at.x, at.y, heading, 0.0, length, depth, PAW, 0.0])


## Souffle (atterrissage, battement d'ailes) qui creuse et rejette autour.
func blast(at: Vector2, radius: float, depth: float) -> void:
	_add([at.x, at.y, 0.0, 0.0, radius, depth, BLAST, 0.0])


## Corps qui passe : il couche les plantes, sans creuser. `weight` de 0 à 1.
func lay(at: Vector2, heading: float, radius: float, weight: float) -> void:
	_add([at.x, at.y, heading, 0.0, radius, weight, LAY, 0.0])


## Ce point est dans la fenêtre : une empreinte y sera gardée.
func covers(at: Vector2) -> bool:
	return maxf(absf(at.x - center.x), absf(at.y - center.y)) < size * 0.45


func _add(values: Array) -> void:
	if _stamps.size() < MAX_STAMPS * 8 and covers(Vector2(values[0], values[1])):
		_stamps.append_array(PackedFloat32Array(values))


## La carte redevient vierge et s'endort.
func clear() -> void:
	_stamps.clear()
	_swept = Vector2(1e6, 1e6)
	if awake:
		awake = false
		RenderingServer.call_on_render_thread(_wipe)


## Une fois par image. `fill` : mètres de neige tombés ou fondus depuis la dernière. `wear` : vitesse
## de l'usure (1 par temps calme, plus sous la pluie et le grand vent, 0 sous la neige).
func advance(at: Vector2, window: float, delta: float, fill: float, wear: float) -> void:
	if not is_equal_approx(window, size):
		clear()
		size = window
	center = at
	if not _stamps.is_empty():
		_calm = 0.0
		awake = true
	if not awake:
		return
	_calm += delta * wear
	if _calm > LIFE:
		clear()
		return
	_owed_fill += fill
	_owed_age += delta * wear
	_owed_rest += delta
	var due := _owed_fill > FILL_STEP or maxf(_owed_age, _owed_rest) > AGE_STEP
	var sweep := due or at.distance_to(_swept) > SLACK
	if not sweep and _stamps.is_empty():
		return
	var before := _swept
	var owed := Vector3.ZERO
	if sweep:
		_swept = at
		owed = Vector3(_owed_fill, _owed_age, _owed_rest)
		_owed_fill = 0.0
		_owed_age = 0.0
		_owed_rest = 0.0
	RenderingServer.call_on_render_thread(_dispatch.bind(_swept, before, size, sweep, owed, _stamps.duplicate()))
	_stamps.clear()


func _create() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		return
	var text := RDShaderSource.new()
	text.source_compute = SOURCE
	var spirv := _rd.shader_compile_spirv_from_source(text)
	if not spirv.compile_error_compute.is_empty():
		push_error("traces: " + spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv)
	_pipeline = _rd.compute_pipeline_create(_shader)
	_marks = _image(RES)
	_bend = _image(RES / 2)
	_buffer = _rd.storage_buffer_create(MAX_STAMPS * 32)
	var uniforms: Array[RDUniform] = []
	for rid: RID in [_marks, _bend, _buffer]:
		var entry := RDUniform.new()
		entry.binding = uniforms.size()
		entry.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER if rid == _buffer else RenderingDevice.UNIFORM_TYPE_IMAGE
		entry.add_id(rid)
		uniforms.append(entry)
	_set = _rd.uniform_set_create(uniforms, _shader, 0)
	texture.texture_rd_rid = _marks
	bend.texture_rd_rid = _bend


func _image(res: int) -> RID:
	var info := RDTextureFormat.new()
	info.width = res
	info.height = res
	info.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	info.usage_bits = (
		RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
	)
	var out := _rd.texture_create(info, RDTextureView.new())
	_rd.texture_clear(out, Color(0, 0, 0, 0), 0, 1, 0, 1)
	return out


func _wipe() -> void:
	if _set.is_valid():
		for rid: RID in [_marks, _bend]:
			_rd.texture_clear(rid, Color(0, 0, 0, 0), 0, 1, 0, 1)


func _dispatch(at: Vector2, before: Vector2, window: float, sweep: bool, owed: Vector3, stamps: PackedFloat32Array) -> void:
	if not _set.is_valid():
		return
	if not stamps.is_empty():
		_rd.buffer_update(_buffer, 0, stamps.size() * 4, stamps.to_byte_array())
	var push := PackedFloat32Array([at.x, at.y, before.x, before.y, 0.0, 0.0, window, owed.x, owed.y, owed.z, 0.0, 0.0]).to_byte_array()
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, _set, 0)
	if sweep:
		_pass(list, push, 0, 0, Vector2i.ZERO, Vector2i(RES, RES))
	# Chaque empreinte ne calcule que son rectangle.
	for i in stamps.size() / 8:
		var s := i * 8
		var low := Vector2(stamps[s], stamps[s + 1])
		var high := low
		if stamps[s + 6] == CAPSULE:
			var end := Vector2(stamps[s + 2], stamps[s + 3])
			low = low.min(end)
			high = high.max(end)
		var reach := Vector2.ONE * stamps[s + 4] * (2.4 if stamps[s + 6] in [CAPSULE, BLAST] else 1.5)
		var first := Vector2i(((low - reach) / window * RES).floor())
		var last := Vector2i(((high + reach) / window * RES).ceil())
		_rd.compute_list_add_barrier(list)
		_pass(list, push, 1, i, first, (last - first).clampi(1, RES))
	_rd.compute_list_end()


func _pass(list: int, push: PackedByteArray, mode: int, index: int, offset: Vector2i, extent: Vector2i) -> void:
	push.encode_s32(16, offset.x)
	push.encode_s32(20, offset.y)
	push.encode_s32(40, mode)
	push.encode_s32(44, index)
	_rd.compute_list_set_push_constant(list, push, 48)
	_rd.compute_list_dispatch(list, ceili(extent.x / 8.0), ceili(extent.y / 8.0), 1)


func _exit_tree() -> void:
	texture.texture_rd_rid = RID()
	bend.texture_rd_rid = RID()
	RenderingServer.call_on_render_thread(_free_all)


func _free_all() -> void:
	if _rd == null:
		return
	for rid: RID in [_set, _buffer, _pipeline, _shader, _marks, _bend]:
		if rid.is_valid():
			_rd.free_rid(rid)
