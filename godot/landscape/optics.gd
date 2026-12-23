extends CompositorEffect
## Ce que la passe d'image (`grade.gd`) ne peut pas lire elle-même, préparé sur la carte :
## - `path` : le chemin de chaque pixel pendant l'ouverture de l'obturateur (xy, en part
##   d'image) et la part de lui qui appartient au sujet, à garder net (z) ;
## - `sun` : la part du disque solaire que le décor laisse voir (un seul pixel, lissé).
## `CompositorEffect` est une interface expérimentale du moteur : elle ne sort pas de ce fichier.
## L'image elle-même n'est pas touchée ici : FSR 2 reçoit ce qu'il recevait.

const SOURCE := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, rgba16f) uniform restrict writeonly image2D path;
layout(set = 0, binding = 1) uniform sampler2D depth;
layout(set = 0, binding = 2) uniform sampler2D velocity;
layout(push_constant, std430) uniform Params {
	mat4 back; vec4 subject; vec2 size; vec2 scale; float near; float far; float shutter; float longest;
	float moving; float spare0; float spare1; float spare2;
} p;
// Longueur des organes fins posés sur le corps, en rayons du sujet.
const float REACH = 0.16;

// Un point de l'image : place devant l'œil, chemin mesuré, et part du sujet en mouvement.
vec3 at;
vec2 v;
vec2 tall;
float own_at(ivec2 c) {
	vec2 uv = (vec2(c) + 0.5) / p.size;
	float d = texelFetch(depth, c, 0).r;
	float z = p.near * p.far / (p.near + d * (p.far - p.near));
	at = vec3((uv.x * 2.0 - 1.0) / p.scale.x, (1.0 - uv.y * 2.0) / p.scale.y, -1.0) * z;
	v = texelFetch(velocity, c, 0).xy;
	// Ce que ferait ce point s'il était posé dans le monde : seul le mouvement de la caméra compte.
	vec3 q = (p.back * vec4(at, 1.0)).xyz;
	vec2 still = q.z < 0.0 ? vec2(q.x * p.scale.x, -q.y * p.scale.y) / -q.z * 0.5 + 0.5 - uv : vec2(0.0);
	// Le ciel et ce qui ne bouge pas n'écrivent pas de vecteur (le moteur y laisse -1).
	if (d <= 0.0 || any(lessThan(v, vec2(-0.99)))) v = still;
	float gap = distance(at, p.subject.xyz) / p.subject.w;
	if (d <= 0.0 || gap >= 1.35) return 0.0;
	// Le sujet en course ne va pas comme le sol : l'herbe autour de lui file, lui reste net.
	float apart = length((v - still) * tall) / max(length(still * tall), 1.0 / p.size.y);
	return (1.0 - smoothstep(1.0, 1.35, gap)) * mix(1.0, smoothstep(0.12, 0.4, apart), p.moving);
}

void main() {
	ivec2 c = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(c, ivec2(p.size)))) return;
	tall = vec2(p.size.x / p.size.y, 1.0);
	float own = own_at(c);
	vec3 here = at;
	vec2 way = v;
	float gap = distance(here, p.subject.xyz) / p.subject.w;
	if (gap < 1.35 && own < 0.99) {
		// Les branchies et les antennes, transparentes, n'écrivent pas de vecteur : ce qui touche
		// le corps est à lui.
		float wide = REACH * p.subject.w * p.scale.y * 0.5 * p.size.y / -here.z;
		for (int i = 0; i < 12; i++) {
			float turn = float(i) * 2.39996;
			ivec2 n = c + ivec2(vec2(cos(turn), sin(turn)) * wide * sqrt((float(i) + 0.5) / 12.0));
			if (any(lessThan(n, ivec2(0))) || any(greaterThanEqual(n, ivec2(p.size)))) continue;
			float other = own_at(n);
			own = max(own, other * (1.0 - smoothstep(0.7, 1.1, distance(at, here) / (REACH * p.subject.w))));
		}
		// Sous le corps, la traînée naît peu à peu : une patte posée ne va pas plus vite que le sol.
		way *= smoothstep(0.35, 1.35, gap);
	}
	way *= p.shutter;
	// Borne en hauteurs d'image.
	way *= min(1.0, p.longest / max(length(way * tall), 1e-6));
	imageStore(path, c, vec4(way * (1.0 - own), own, 1.0));
}
"""

const SUN_SOURCE := """#version 450
layout(local_size_x = 1, local_size_y = 1) in;
layout(set = 0, binding = 0, rgba16f) uniform restrict image2D sun;
layout(set = 0, binding = 1) uniform sampler2D depth;
layout(push_constant, std430) uniform Params { vec2 at; vec2 size; float ease; float a; float b; float c; } p;

void main() {
	float seen = 0.0;
	// Un disque de quinze points, large comme le soleil.
	for (int i = 0; i < 15; i++) {
		float turn = float(i) * 2.39996, wide = sqrt((float(i) + 0.5) / 15.0) * 0.006;
		vec2 uv = p.at + vec2(cos(turn) * p.size.y / p.size.x, sin(turn)) * wide;
		if (all(greaterThan(uv, vec2(0.0))) && all(lessThan(uv, vec2(1.0))))
			seen += texelFetch(depth, ivec2(uv * p.size), 0).r <= 0.0 ? 1.0 / 15.0 : 0.0;
	}
	float before = imageLoad(sun, ivec2(0)).r;
	imageStore(sun, ivec2(0), vec4(mix(before, seen, p.ease), 0.0, 0.0, 1.0));
}
"""

## Part gardée du trajet d'une image à l'autre : obturateur à 90°. À 180° (0,5), on ne lit plus
## le terrain quand la créature court en travers de l'image.
const SHUTTER := 0.25
## Trajet le plus long, en hauteurs d'image (19 pixels en 1080p) : un obstacle se lit encore.
const LONGEST := 0.018
## Allure, en longueurs de corps par seconde, à partir de laquelle le sujet court.
const MOVE_FROM := 0.5
const MOVE_FULL := 2.0
## Au-delà, c'est une coupe et non un mouvement : pas de traînée.
const CUT_ANGLE := 0.35
const CUT_STEP := 3.0

var blur := false
var flare := false
## Ces deux textures se branchent sur un `ShaderMaterial` ; noires tant que rien n'est calculé.
var path := Texture2DRD.new()
var sun := Texture2DRD.new()

## Sujet dans le monde (xyz) et rayon à garder net (w).
var subject := Vector4.ZERO
var sun_at := Vector2(-1.0, -1.0)
var near := 0.05
var far := 6000.0
var delta := 1.0 / 60.0
## De 0 à 1 : un danger est déclaré, l'image ne file plus.
var steady := 0.0
## Vue suivie : les autres vues du même monde ne passent pas ici.
var viewport := RID()

## Change quand `path` a pris une autre taille : le matériau doit recevoir de nouveau `path`,
## puis dire quelle version il tient (`taken`). L'ancienne carte n'est rendue qu'après.
var version := 0
var taken := 0

var _rd: RenderingDevice
var _path_shader: RID
var _path_pipeline: RID
var _sun_shader: RID
var _sun_pipeline: RID
var _sampler: RID
var _path_image: RID
var _sun_image: RID
var _path_size := Vector2i.ZERO
var _retired := RID()
var _retired_for := 0
var _before := Transform3D.IDENTITY
var _known := false
var _subject_before := Vector3.ZERO


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	needs_motion_vectors = true
	enabled = false
	RenderingServer.call_on_render_thread(_create)


## À appeler après un changement de `blur` ou de `flare`.
func refresh() -> void:
	enabled = blur or flare
	needs_motion_vectors = blur


func _create() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		return
	_path_shader = _compile(SOURCE)
	_sun_shader = _compile(SUN_SOURCE)
	if not _path_shader.is_valid() or not _sun_shader.is_valid():
		return
	_path_pipeline = _rd.compute_pipeline_create(_path_shader)
	_sun_pipeline = _rd.compute_pipeline_create(_sun_shader)
	_sampler = _rd.sampler_create(RDSamplerState.new())
	_sun_image = _image(Vector2i.ONE)
	_rd.texture_clear(_sun_image, Color(0.0, 0.0, 0.0, 1.0), 0, 1, 0, 1)
	sun.texture_rd_rid = _sun_image
	# Un pixel vide en attendant la première image : un matériau refuse une texture sans contenu.
	_path_image = _image(Vector2i.ONE)
	_rd.texture_clear(_path_image, Color(0.0, 0.0, 0.0, 1.0), 0, 1, 0, 1)
	path.texture_rd_rid = _path_image


func _compile(source: String) -> RID:
	var text := RDShaderSource.new()
	text.source_compute = source
	var spirv := _rd.shader_compile_spirv_from_source(text)
	if not spirv.compile_error_compute.is_empty():
		push_error("landscape optics: " + spirv.compile_error_compute)
		return RID()
	return _rd.shader_create_from_spirv(spirv)


func _image(size: Vector2i) -> RID:
	var format := RDTextureFormat.new()
	format.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	format.width = size.x
	format.height = size.y
	format.usage_bits = (
		RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
		| RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
		| RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
	)
	return _rd.texture_create(format, RDTextureView.new())


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd != null:
		path.texture_rd_rid = RID()
		sun.texture_rd_rid = RID()
		for rid: RID in [_path_image, _retired, _sun_image, _path_shader, _sun_shader, _sampler]:
			if rid.is_valid():
				_rd.free_rid(rid)


func _render_callback(_type: int, data: RenderData) -> void:
	if not _sun_pipeline.is_valid():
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
	var eye := scene.get_cam_transform()
	var lens := scene.get_cam_projection()
	if blur:
		_trace(buffers, size, eye, lens)
	if flare:
		_look_at_sun(buffers, size)
	_before = eye
	_known = true


func _trace(buffers: RenderSceneBuffersRD, size: Vector2i, eye: Transform3D, lens: Projection) -> void:
	# Tant que la passe d'image ne tient pas la nouvelle carte (paysage mis de côté, autre caméra),
	# l'ancienne vit : la rendre plus tôt casse le matériau.
	if _retired.is_valid() and taken == version:
		_retired_for -= 1
		if _retired_for <= 0:
			_rd.free_rid(_retired)
			_retired = RID()
	if size != _path_size and not _retired.is_valid():
		_retired = _path_image
		_retired_for = 4
		_path_image = _image(size)
		_path_size = size
		# Un objet neuf : changer la carte d'un objet déjà branché vide le matériau le temps d'une
		# image, et le moteur refuse de dessiner.
		path = Texture2DRD.new()
		path.texture_rd_rid = _path_image
		version += 1
	var back := _before.affine_inverse() * eye
	var turned := back.basis.get_rotation_quaternion().get_angle()
	# Une carte qui n'a pas encore la bonne taille ne dit rien de juste.
	var cut := size != _path_size or not _known or back.origin.length() > CUT_STEP or turned > CUT_ANGLE
	# Une image longue (chargement, à-coup) ne doit pas étirer la traînée.
	var shutter := 0.0 if cut else SHUTTER * (1.0 - steady) * minf(1.0, (1.0 / 30.0) / maxf(delta, 0.001))
	var body := eye.affine_inverse() * Vector3(subject.x, subject.y, subject.z)
	var b := back.basis
	var values := PackedFloat32Array([
		b.x.x, b.x.y, b.x.z, 0.0, b.y.x, b.y.y, b.y.z, 0.0, b.z.x, b.z.y, b.z.z, 0.0,
		back.origin.x, back.origin.y, back.origin.z, 1.0,
		body.x, body.y, body.z, subject.w,
		size.x, size.y, lens.x.x, absf(lens.y.y),
		near, far, shutter, LONGEST, _moving(), 0.0, 0.0, 0.0,
	])
	var inputs := [_storage(_path_image), _texture(1, buffers.get_depth_layer(0)), _texture(2, buffers.get_velocity_layer(0))]
	_run(_path_shader, _path_pipeline, inputs, values, ceili(size.x / 8.0), ceili(size.y / 8.0))


## Le sujet court-il ? De 0 à 1.
func _moving() -> float:
	var at := Vector3(subject.x, subject.y, subject.z)
	var pace := at.distance_to(_subject_before) / maxf(delta, 0.001) / maxf(subject.w, 0.01)
	_subject_before = at
	return smoothstep(MOVE_FROM, MOVE_FULL, pace) if _known else 0.0


func _look_at_sun(buffers: RenderSceneBuffersRD, size: Vector2i) -> void:
	var values := PackedFloat32Array([sun_at.x, sun_at.y, size.x, size.y, 1.0 - exp(-12.0 * maxf(delta, 0.004)), 0.0, 0.0, 0.0])
	_run(_sun_shader, _sun_pipeline, [_storage(_sun_image), _texture(1, buffers.get_depth_layer(0))], values, 1, 1)


func _storage(image: RID) -> RDUniform:
	var out := RDUniform.new()
	out.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	out.binding = 0
	out.add_id(image)
	return out


func _texture(binding: int, image: RID) -> RDUniform:
	var out := RDUniform.new()
	out.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	out.binding = binding
	out.add_id(_sampler)
	out.add_id(image)
	return out


func _run(shader: RID, pipeline: RID, inputs: Array, values: PackedFloat32Array, x: int, y: int) -> void:
	var bound := UniformSetCacheRD.get_cache(shader, 0, inputs)
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, pipeline)
	_rd.compute_list_bind_uniform_set(list, bound, 0)
	_rd.compute_list_set_push_constant(list, values.to_byte_array(), values.size() * 4)
	_rd.compute_list_dispatch(list, x, y, 1)
	_rd.compute_list_end()
