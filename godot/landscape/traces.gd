extends Node
## LA carte des traces au sol, pour toutes les matières et tous les corps : une fenêtre repliée qui
## suit la créature, écrite par une seule passe de calcul. Elle garde ce que les corps ont fait,
## jamais sur quoi : c'est le shader de chaque matière qui interprète (`traces.gdshaderinc`).
##
## `texture` : r creux (m), g bourrelet (m), b tassement (0 à 1), a usure (s, voir `advance`).
## `bend`, deux fois moins fine : g plante couchée (0 à 1), ba sens du couché.
## `trail.gd` la possède et lui donne ses empreintes ; rien n'est calculé quand rien ne trace.

## Côté de la carte en points, à moins qu'un paysage en demande plus (`res`).
const RES := 2048
const MAX_STAMPS := 192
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
const GROOVE := 4.0
const PILE := 5.0
const SPLASH := 6.0
## Atlas des silhouettes de pieds (`footprints.gd`) : 8 x 8 tuiles.
const PRINT_TILE := 128
const PRINT_SIDE := 8

const SOURCE := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, rgba16f) uniform restrict image2D marks;
layout(set = 0, binding = 1, rgba16f) uniform restrict image2D bend;
layout(set = 0, binding = 2, std430) restrict readonly buffer Stamps { vec4 stamps[]; };
layout(set = 0, binding = 3, rg16f) uniform restrict readonly image2D soles;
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

float grain(vec2 w) {
	vec2 i = floor(w), f = fract(w); f = f * f * (3.0 - 2.0 * f);
	#define H(o) fract(sin(dot(i + o, vec2(12.9898, 78.233))) * 43758.5453)
	return mix(mix(H(vec2(0, 0)), H(vec2(1, 0)), f.x), mix(H(vec2(0, 1)), H(vec2(1, 1)), f.x), f.y);
}

// Grains projetés : au plus une motte ronde par case, placée et taillée au hasard. Un bruit seuillé
// donnerait des pavés alignés sur la carte.
float pellets(vec2 w) {
	vec2 i = floor(w), f = fract(w);
	float out_ = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(x, y);
			vec3 h = fract(sin(vec3(dot(i + o, vec2(12.9898, 78.233)), dot(i + o, vec2(39.346, 11.135)),
					dot(i + o, vec2(73.156, 52.235)))) * 43758.5453);
			if (h.z > 0.45) continue;
			float size = 0.16 + 0.5 * h.z;
			out_ = max(out_, smoothstep(size, size * 0.4, length(o + h.xy - f)) * (0.5 + h.z));
		}
	}
	return out_;
}

// Tuile `slot` de l'atlas en `uv` (0 à 1) : r distance signée (demi-côtés), g hauteur sous la plante.
vec2 sole(int slot, vec2 uv) {
	const int T = 128;
	vec2 at = clamp(uv * float(T) - 0.5, vec2(0.0), vec2(float(T) - 1.001));
	ivec2 i = ivec2(at), o = ivec2(slot % 8, slot / 8) * T;
	vec2 f = fract(at);
	vec2 top = mix(imageLoad(soles, o + i).rg, imageLoad(soles, o + i + ivec2(1, 0)).rg, f.x);
	vec2 low = mix(imageLoad(soles, o + i + ivec2(0, 1)).rg, imageLoad(soles, o + i + ivec2(1, 1)).rg, f.x);
	return mix(top, low, f.y);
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
	float radius = b.x, depth = b.y, inside = 0.0, rim = 0.0, flat_ = 0.0, packed = 1.0;
	vec2 q = w - a.xy, ahead = vec2(sin(a.z), cos(a.z)), way = ahead;
	vec4 v = imageLoad(marks, c);
	if (b.z < 0.5) { // membre ou tronc : segment de a.xy à a.zw
		vec2 ab = a.zw - a.xy;
		float t = clamp(dot(q, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
		float d = length(q - ab * t) / radius;
		inside = smoothstep(1.25, 0.55, d);
		rim = exp(-pow((d - 1.42) / 0.34, 2.0)) * depth * 0.42;
	} else if (b.z < 1.5) { // pas : a.z cap, a.w tuile (-1 : patte inventée) + part de bourrelet ôtée, radius demi-côté
		vec2 o = vec2(q.x * cos(a.z) - q.y * sin(a.z), q.x * sin(a.z) + q.y * cos(a.z)) / radius;
		if (max(abs(o.x), abs(o.y)) < 1.0) {
			vec2 s = a.w < 0.0 ? vec2(paw(o) * 0.5, 0.6) : sole(int(a.w), o * 0.5 + 0.5);
			// Sur des galets (b.w + 4) les pierres roulent : le contour s'arrondit, les doigts s'y perdent.
			float webbed = step(7.5, b.w);
			float loose = step(3.5, b.w - 8.0 * webbed);
			float bits = b.w - 8.0 * webbed - 4.0 * loose;
			s.x -= loose * 0.014 / radius;
			s.y = max(s.y, loose * 0.7);
			// Bord cassé : la matière cède par grains de quelques millimètres.
			float d = s.x * radius + (grain(w * 130.0) - 0.5) * 0.003 + (grain(w * 47.0) - 0.5) * 0.002;
			float px = p.size / float(imageSize(marks).x) * 0.6;
			// Paroi en pente, d'autant plus large que le creux est profond : un côté prend la
			// lumière, l'autre l'ombre. Assez étroite pour que les doigts restent des doigts.
			inside = smoothstep(px, -max(px, mix(clamp(depth * 0.2, 0.0, 0.007), 0.025, loose)), d);
			// Bourrelet en mottes, serré au contour ; à la réception (b.w + 2), plus large et plus haut.
			float hit = step(1.5, bits);
			// Bête légère ou petit pied : le bourrelet s'amincit et s'efface (1 : bourrelet plein).
			float heap = a.w < 0.0 ? 1.0 : 1.0 - fract(a.w) / 0.99;
			float wide = mix(clamp(radius * 0.036, 0.006, 0.016), 0.028, loose) * (1.0 + 1.4 * hit) * mix(0.5, 1.0, heap);
			rim = exp(-pow((d - wide * 1.1) / (wide * 0.7), 2.0)) * depth * (0.24 + 0.14 * hit) * (0.45 + 1.1 * grain(w * 55.0));
			// Les galets chassés font un cordon de graviers, motte à motte.
			rim *= 1.0 + loose * (2.5 * pellets(w * 36.0) - 0.3);
			rim *= (1.0 - 0.6 * webbed) * heap;
			rim *= smoothstep(1.0, 0.85, max(abs(o.x), abs(o.y)));
			depth *= mix(0.28, 0.55 + 0.45 * s.y, smoothstep(0.0, 0.06, s.y));
			packed = bits - 2.0 * hit;
		}
	} else if (b.z < 2.5) { // souffle : la poudre est chassée du centre vers un anneau
		float d = length(q) / radius;
		float ragged = 0.75 + 0.5 * fract(sin(dot(floor(w * 14.0), vec2(12.9898, 78.233))) * 43758.5453);
		v.r = max(v.r, depth * smoothstep(1.0, 0.1, d) * ragged);
		rim = exp(-pow((d - 1.05) / 0.22, 2.0)) * depth * 0.55 * ragged;
	} else if (b.z < 3.5) { // corps qui passe : il couche les plantes devant lui et sur les côtés
		flat_ = smoothstep(1.0, 0.55, length(q) / radius) * depth;
		way = normalize(normalize(q + 1e-5) * 0.75 + ahead * 0.9 + 1e-5);
	} else if (b.z < 4.5) { // rainure de glissade : de a.xy à a.zw, bords déchiquetés
		vec2 ab = a.zw - a.xy;
		float t = clamp(dot(q, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
		float d = length(q - ab * t) / radius + (grain(w * 90.0) - 0.5) * 0.45;
		inside = smoothstep(1.2, 0.6, d);
		rim = exp(-pow((d - 1.55) / 0.4, 2.0)) * depth * 0.30 * (0.3 + 1.4 * grain(w * 38.0));
		packed = b.w;
	} else if (b.z > 5.5) { // éjectas : des grains projetés en couronne, plus rares au loin
		float d = length(q) / radius;
		float thrown = max(pellets(w * 31.0), pellets(mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * w * 47.0 + 3.1));
		rim = thrown * depth * smoothstep(0.45, 0.7, d) * smoothstep(1.9, 1.0, d);
	} else { // matière poussée devant le pied : un croissant de mottes
		vec2 o = vec2(q.x * cos(a.z) - q.y * sin(a.z), q.x * sin(a.z) + q.y * cos(a.z)) / radius;
		float d = length(o);
		float heap = exp(-pow((d - 0.85) / 0.35, 2.0)) * smoothstep(-0.1, 0.6, o.y / max(d, 1e-4));
		rim = heap * depth * clamp(grain(w * 33.0) * 1.9 - 0.2, 0.0, 1.5);
	}
	if (inside > 0.0) {
		v.r = max(v.r, depth * inside);
		v.g *= 1.0 - inside;
		v.b = max(v.b, inside * packed);
	}
	v.g = max(v.g, rim * (1.0 - inside) * (1.0 - clamp(v.r / max(depth * 0.8, 0.012), 0.0, 1.0)));
	if (max(inside, rim * 300.0) > 0.05) v.a = 0.0;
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
## Côté de la carte, en points ; à choisir avant d'entrer dans l'arbre.
var res := RES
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
var _soles: RID
var _atlas := Image.create_empty(PRINT_TILE * PRINT_SIDE, PRINT_TILE * PRINT_SIDE, false, Image.FORMAT_RGH)
var _atlas_new := false
## Tuiles déjà posées dans l'atlas.
var _printed := {}


func _ready() -> void:
	RenderingServer.call_on_render_thread(_create)


## Segment qui enfonce le sol de `depth` mètres sur un rayon `radius` : patte qui traîne, ventre, queue.
func capsule(a: Vector2, b: Vector2, radius: float, depth: float) -> void:
	_add([a.x, a.y, b.x, b.y, radius, depth, CAPSULE, 0.0])


## Pied posé par un corps sans maillage : la patte inventée. Cap (0 regarde +Z), longueur du pied.
func paw(at: Vector2, heading: float, length: float, depth: float) -> void:
	_add([at.x, at.y, heading, -1.0, length, depth, PAW, 1.0])


## Pied posé à sa vraie forme : `sole` vient de `footprints.gd` (tuile, demi-côté), `depth` en
## mètres, `packed` de 0 à 1, `heap` part du bourrelet (0 à 1). Un pied plus étroit que la carte ne sait
## le montrer s'efface au lieu de s'élargir.
func print_at(at: Vector2, heading: float, sole: Dictionary, depth: float, packed: float, heap := 1.0) -> void:
	var slot: int = sole["slot"]
	var shown := minf(float(sole["width"]) / (size / res * 1.5), 1.0)
	depth *= shown * shown
	if slot >= 0 and _printed.get(slot) != sole["image"]:
		_printed[slot] = sole["image"]
		_atlas.blit_rect(sole["image"], Rect2i(0, 0, PRINT_TILE, PRINT_TILE), Vector2i(slot % PRINT_SIDE, slot / PRINT_SIDE) * PRINT_TILE)
		_atlas_new = true
	# +8 : une palmure, dont le contour large ne soulève presque rien.
	_add([at.x, at.y, heading, slot + (1.0 - heap) * 0.99 if slot >= 0 else -1.0, sole["half"], depth, PAW, packed + (8.0 if sole.get("web", false) else 0.0)])


## Rainure d'une glissade, de `a` à `b`.
func groove(a: Vector2, b: Vector2, radius: float, depth: float, packed: float) -> void:
	_add([a.x, a.y, b.x, b.y, radius, depth, GROOVE, packed])


## Grains projetés en couronne à la réception d'un saut, hauts de `height`.
func splash(at: Vector2, radius: float, height: float) -> void:
	_add([at.x, at.y, 0.0, 0.0, radius, height, SPLASH, 0.0])


## Matière poussée en croissant devant un pied qui glisse vers `heading`.
func pile(at: Vector2, heading: float, radius: float, height: float) -> void:
	_add([at.x, at.y, heading, 0.0, radius, height, PILE, 0.0])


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
	if _atlas_new:
		_atlas_new = false
		RenderingServer.call_on_render_thread(_upload.bind(_atlas.get_data()))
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
	_marks = _image(res)
	_bend = _image(res / 2)
	var info := RDTextureFormat.new()
	info.width = PRINT_TILE * PRINT_SIDE
	info.height = PRINT_TILE * PRINT_SIDE
	info.format = RenderingDevice.DATA_FORMAT_R16G16_SFLOAT
	info.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT
	_soles = _rd.texture_create(info, RDTextureView.new())
	_buffer = _rd.storage_buffer_create(MAX_STAMPS * 32)
	var uniforms: Array[RDUniform] = []
	for rid: RID in [_marks, _bend, _buffer]:
		var entry := RDUniform.new()
		entry.binding = uniforms.size()
		entry.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER if rid == _buffer else RenderingDevice.UNIFORM_TYPE_IMAGE
		entry.add_id(rid)
		uniforms.append(entry)
	var soles := RDUniform.new()
	soles.binding = 3
	soles.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	soles.add_id(_soles)
	uniforms.append(soles)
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
		# Pour les bancs : relire la carte.
		| RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	)
	var out := _rd.texture_create(info, RDTextureView.new())
	_rd.texture_clear(out, Color(0, 0, 0, 0), 0, 1, 0, 1)
	return out


func _upload(data: PackedByteArray) -> void:
	if _set.is_valid():
		_rd.texture_update(_soles, 0, data)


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
		_pass(list, push, 0, 0, Vector2i.ZERO, Vector2i(res, res))
	# Chaque empreinte ne calcule que son rectangle.
	for i in stamps.size() / 8:
		var s := i * 8
		var low := Vector2(stamps[s], stamps[s + 1])
		var high := low
		if stamps[s + 6] == CAPSULE or stamps[s + 6] == GROOVE:
			var end := Vector2(stamps[s + 2], stamps[s + 3])
			low = low.min(end)
			high = high.max(end)
		var reach := Vector2.ONE * stamps[s + 4] * (2.4 if stamps[s + 6] in [CAPSULE, BLAST, GROOVE, SPLASH] else 1.5)
		var first := Vector2i(((low - reach) / window * res).floor())
		var last := Vector2i(((high + reach) / window * res).ceil())
		_rd.compute_list_add_barrier(list)
		_pass(list, push, 1, i, first, (last - first).clampi(1, res))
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
	for rid: RID in [_set, _buffer, _pipeline, _shader, _marks, _bend, _soles]:
		if rid.is_valid():
			_rd.free_rid(rid)
