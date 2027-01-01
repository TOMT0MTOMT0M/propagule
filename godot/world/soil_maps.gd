extends RefCounted
## Les cartes de sol du monde ouvert : ce que devient chaque côte, une valeur par case de 48 m, tiré des champs
## de la carte du monde (`PlanetMap.overview`). Calculées une fois au chargement, dans un fil. Le shader du sol
## (`open_ground.gdshaderinc`) et `soil.gd` lisent les mêmes images, avec la même interpolation.
##
## Des poids lissés, jamais un code de biome. C'est ici que se règlent la couleur du sable, la part de
## plages, de galets et de vase, l'herbe (`LAWN`) et le sol (`EARTH`, `CLOAK`) de chaque biome ; ce qui se
## passe au mètre près est dans `open_beach` et `open_country`.

const CELLS := Vector2i(1344, 672)
const CELL := 48.0
const SIZE := Vector2(64512.0, 32256.0)
## Côte, sable, herbe, terre, couverture.
const MAPS := 5
## Couches de la carte du monde lues par le calcul : altitude, climat, nature du sol.
const FIELDS := 3

const SOURCE := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, std430) restrict readonly buffer Altitude { float altitude[]; };
layout(set = 0, binding = 1, std430) restrict readonly buffer Climate { uint climate[]; };
layout(set = 0, binding = 2, std430) restrict readonly buffer Ground { uint ground[]; };
layout(set = 0, binding = 3, std430) restrict writeonly buffer Coast { vec4 coast_out[]; };
layout(set = 0, binding = 4, std430) restrict writeonly buffer Sand { vec4 sand_out[]; };
layout(set = 0, binding = 5, std430) restrict writeonly buffer Lawn { vec4 lawn_out[]; };
layout(set = 0, binding = 6, std430) restrict writeonly buffer Earth { vec4 earth_out[]; };
layout(set = 0, binding = 7, std430) restrict writeonly buffer Cloak { vec4 cloak_out[]; };

const ivec2 CELLS = ivec2(1344, 672);
const uint ICE = 0u;
const uint MARSH = 9u;
const uint VOLCANIC = 11u;
// Sable sec, réflectances linéaires : pays froid, tempéré, chaud ; sable de basalte près d'un volcan.
const vec3 COLD_SAND = vec3(0.215, 0.200, 0.178);
const vec3 MILD_SAND = vec3(0.345, 0.298, 0.228);
const vec3 WARM_SAND = vec3(0.480, 0.428, 0.342);
const vec3 BLACK_SAND = vec3(0.038, 0.037, 0.038);

// L'herbe de chaque biome : part du sol couverte, taille (1 : le pré de la rive), sécheresse, bois
// (1 : sous les arbres) ou roseaux (-1). Glace, toundra, taïga, forêt tempérée, forêt humide, prairie,
// maquis, savane, désert, marais, littoral, volcan. Fondue d'une case à l'autre : jamais un code.
const vec4 LAWN[12] = vec4[](
	vec4(0.00, 0.4, 0.60, 0.0), vec4(0.80, 0.42, 0.62, 0.0), vec4(0.36, 0.75, 0.42, 1.0), vec4(0.42, 0.95, 0.30, 1.0),
	vec4(0.34, 1.10, 0.08, 1.0), vec4(0.94, 1.75, 0.46, 0.0), vec4(0.34, 0.90, 0.78, 0.3), vec4(0.62, 1.65, 0.98, 0.1),
	vec4(0.03, 0.70, 1.00, 0.0), vec4(0.74, 1.20, 0.14, -1.0), vec4(0.66, 0.95, 0.60, 0.0), vec4(0.12, 0.60, 0.70, 0.0));

// Le sol de chaque biome, loin des rives, dans le même ordre. La terre nue, à sec (réflectance linéaire,
// parente de `SOIL` de `satellite/tints.gd`, plus sombre : le satellite voit aussi la paille), puis la
// mousse (positif) ou le lichen (négatif).
const vec4 EARTH[12] = vec4[](
	vec4(0.640, 0.690, 0.750, 0.00), vec4(0.120, 0.100, 0.074, -0.85), vec4(0.080, 0.064, 0.045, 1.00), vec4(0.092, 0.071, 0.048, 0.80),
	vec4(0.125, 0.070, 0.038, 0.75), vec4(0.094, 0.071, 0.047, 0.03), vec4(0.255, 0.200, 0.138, 0.00), vec4(0.225, 0.126, 0.064, 0.00),
	vec4(0.440, 0.300, 0.180, 0.00), vec4(0.032, 0.027, 0.020, 0.40), vec4(0.180, 0.150, 0.100, 0.08), vec4(0.046, 0.041, 0.038, 0.04));
// Ce qui la couvre : litière de feuilles, chaume couché, pierres, puis la part de sable dans la terre.
const vec4 CLOAK[12] = vec4[](
	vec4(0.00, 0.00, 0.06, 1.0), vec4(0.00, 0.22, 0.40, 0.0), vec4(0.80, 0.05, 0.10, 0.0), vec4(1.00, 0.10, 0.06, 0.0),
	vec4(0.92, 0.00, 0.03, 0.0), vec4(0.06, 0.82, 0.03, 0.0), vec4(0.14, 0.34, 0.52, 0.1), vec4(0.06, 0.42, 0.10, 0.2),
	vec4(0.00, 0.03, 0.50, 1.0), vec4(0.04, 0.30, 0.00, 0.0), vec4(0.10, 0.50, 0.12, 0.2), vec4(0.00, 0.06, 0.62, 0.3));

int cell(ivec2 c) {
	return clamp(c.y, 0, CELLS.y - 1) * CELLS.x + (c.x + CELLS.x * 4) % CELLS.x;
}

// Mélange PCG de Melissa O'Neill (Apache-2.0 ou MIT, © 2014-2017) : https://github.com/imneme/pcg-c
float hash(ivec2 c, uint salt) {
	uint v = uint(c.x) * 1664525u + uint(c.y) * 1013904223u + salt * 747796405u;
	v = ((v >> ((v >> 28u) + 4u)) ^ v) * 277803737u;
	v = (v >> 22u) ^ v;
	v = ((v >> ((v >> 28u) + 4u)) ^ v) * 277803737u;
	return float((v >> 22u) ^ v) / 4294967295.0;
}

// Bruit de maille `pitch` cases, un diviseur de 1 344 : l'est rejoint l'ouest.
float noise(ivec2 at, int pitch, uint salt) {
	vec2 p = (vec2(at) + 0.5) / float(pitch);
	ivec2 i = ivec2(floor(p));
	vec2 f = p - vec2(i);
	f = f * f * (3.0 - 2.0 * f);
	int turn = CELLS.x / pitch;
	ivec2 e = ivec2((i.x + 1) % turn, i.y);
	return mix(mix(hash(i, salt), hash(e, salt), f.x),
			mix(hash(i + ivec2(0, 1), salt), hash(e + ivec2(0, 1), salt), f.x), f.y);
}

void main() {
	ivec2 here = ivec2(gl_GlobalInvocationID.xy);
	float sea = 0.0;
	float all = 0.0;
	float land = 1e-4;
	float hard = 0.0;
	float marsh = 0.0;
	float ice = 0.0;
	float warmth = 0.0;
	float lean = 0.0;
	float fire = 0.0;
	float wide = 1e-4;
	vec4 lawn = LAWN[10] * 1e-4;
	vec4 earth = EARTH[10] * 1e-4;
	vec4 cloak = CLOAK[10] * 1e-4;
	float turf = 1e-4;
	float moist = 0.5e-4;
	for (int j = -6; j <= 6; j++) {
		for (int i = -6; i <= 6; i++) {
			float r2 = float(i * i + j * j);
			// Le feu d'un volcan noircit le sable jusqu'à un demi-kilomètre.
			int far = cell(here + 2 * ivec2(i, j));
			float broad = exp(-0.5 * r2 / 7.0);
			fire += (climate[far] >> 24u) == VOLCANIC ? broad : 0.0;
			wide += (ground[far] & 255u) == 1u ? 0.0 : broad;
			ivec2 c = here + ivec2(i, j);
			int k = cell(c);
			bool wet = (ground[k] & 255u) == 1u;
			float close = exp(-0.5 * r2 / 2.6);
			sea += wet ? close : 0.0;
			all += close;
			float w = exp(-0.5 * r2 / 6.0);
			// La raideur du rivage : terre et fond proches, en mètres par mètre.
			vec2 g = vec2(altitude[cell(c + ivec2(1, 0))] - altitude[cell(c - ivec2(1, 0))],
					altitude[cell(c + ivec2(0, 1))] - altitude[cell(c - ivec2(0, 1))]) / 96.0;
			if (wet) {
				continue;
			}
			uint kind = climate[k] >> 24u;
			land += w;
			lean += length(g) * w;
			hard += float(ground[k] >> 24u) / 255.0 * w;
			warmth += (float(climate[k] & 255u) / 255.0 * 80.0 - 20.0) * w;
			marsh += kind == MARSH ? w : 0.0;
			ice += kind == ICE ? w : 0.0;
			// Le littoral prend l'herbe de l'arrière-pays.
			float g2 = exp(-0.5 * r2 / 4.0) * (kind == 10u ? 0.25 : 1.0);
			lawn += LAWN[min(kind, 11u)] * g2;
			earth += EARTH[min(kind, 11u)] * g2;
			cloak += CLOAK[min(kind, 11u)] * g2;
			moist += float((ground[k] >> 16u) & 255u) / 255.0 * g2;
			turf += g2;
		}
	}
	lean /= land;
	hard /= land;
	warmth /= land;
	marsh /= land;
	ice /= land;
	fire = smoothstep(0.06, 0.40, fire / wide);
	// D'une côte à la suivante, et d'une anse à l'autre.
	float reach = noise(here, 16, 1u) * 0.65 + noise(here, 6, 2u) * 0.35 - 0.5;
	float sort = noise(here, 21, 3u) * 0.6 + noise(here, 7, 4u) * 0.4 - 0.5;
	float still = noise(here, 12, 5u) * 0.6 + noise(here, 4, 6u) * 0.4 - 0.5;
	// Plage dans les anses douces, côte nue aux caps raides et durs.
	float beach = 1.0 - smoothstep(0.075, 0.150, lean + 0.040 * (hard - 0.35) - 0.110 * reach);
	// Galets : roche dure, pente, froid. Sable : l'inverse.
	float stony = smoothstep(-0.30, 0.42, 0.55 * (hard - 0.40) + 2.6 * (lean - 0.075)
			+ 0.22 * smoothstep(8.0, -4.0, warmth) + 1.25 * sort);
	float mud = smoothstep(0.42, 0.72, marsh + 0.85 * still - 3.0 * max(lean - 0.06, 0.0)) * (1.0 - ice);
	vec3 sand = mix(mix(COLD_SAND, MILD_SAND, smoothstep(-6.0, 8.0, warmth)), WARM_SAND,
			smoothstep(12.0, 26.0, warmth + 10.0 * sort));
	sand *= 1.0 + 0.30 * still;
	sand = mix(sand, BLACK_SAND, fire);
	int at = here.y * CELLS.x + here.x;
	coast_out[at] = vec4(beach, stony, mud, sea / all);
	sand_out[at] = vec4(sand, fire);
	lawn /= turf;
	lawn.z = clamp(lawn.z + 0.30 * (0.5 - moist / turf) + 0.16 * sort, 0.0, 1.0);
	lawn.y *= 1.0 + 0.35 * still;
	lawn_out[at] = lawn;
	// D'un canton à l'autre, la terre est plus ou moins claire, plus ou moins pierreuse.
	earth /= turf;
	earth.rgb *= 1.0 + 0.30 * sort;
	earth_out[at] = earth;
	cloak /= turf;
	cloak.z *= 1.0 + 0.9 * reach;
	cloak_out[at] = cloak;
}
"""

## Lues par le shader : part de plage, de galets, de vase, voisinage de la mer ; couleur du sable, feu.
var coast: ImageTexture
var sand: ImageTexture
## Herbe : part couverte, taille, sécheresse, bois (positif) ou roseaux (négatif).
var lawn: ImageTexture
## Terre nue du pays (couleur), mousse ou lichen ; ce qui la couvre : litière, chaume, pierres, sable.
var earth: ImageTexture
var cloak: ImageTexture
## Climat de la carte du monde (température, eau, lumière, biome), que l'air du pays prend une fois (`open_air.gd`).
var climate := PackedByteArray()

var _map: Object
var _images: Array[Image] = []
## Couches déjà prises au pont.
var _fields: Array[PackedByteArray] = []
## Le calcul en cours dans un fil (-1 : aucun), et les tableaux qu'il remplit : à lui seul jusqu'à sa fin.
var _task := -1
var _made: Array[Image] = []
var _shown: Array[ImageTexture] = []


## Le fil n'écrit que dans des tableaux à lui, mais le pont graphique ne doit pas partir sous lui.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)


## Lance le calcul de la carte sur les fils du pont ; `poll` en prendra les couches.
func open(world_seed: int) -> void:
	if not ClassDB.class_exists("PlanetMap"):
		push_error("OPEN WORLD: PlanetMap is missing from the bridge")
		return
	_map = ClassDB.instantiate("PlanetMap")
	_map.call("configure", world_seed)


## Une image d'attente. Vrai une seule fois : les cartes viennent d'être faites. Le pont ne répond que
## sur le fil principal : une couche par image, puis la carte du monde est rendue et le reste (shader,
## calcul, relecture, conversion, envoi) se fait dans un fil.
func poll() -> bool:
	if _map != null:
		if not _map.call("is_ready"):
			return false
		_fields.append(_map.call("overview", _fields.size()))
		if _fields.size() == FIELDS:
			climate = _fields[1]
			_map = null
			_task = WorkerThreadPool.add_task(_bake.bind(_fields, _made, _shown), true, "soil maps")
			_fields = []
		return false
	if _task < 0 or not WorkerThreadPool.is_task_completed(_task):
		return false
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	if _shown.size() < MAPS:
		return false
	_images = _made
	coast = _shown[0]
	sand = _shown[1]
	lawn = _shown[2]
	earth = _shown[3]
	cloak = _shown[4]
	return true


## Vrai tant que les cartes sont attendues, calcul dans le fil compris.
func is_waiting() -> bool:
	return _map != null or _task >= 0


## Les cinq cartes en un point du monde (m), comme le shader les lit : B-spline cubique.
func read(at: Vector2) -> Array[Vector4]:
	var out: Array[Vector4] = []
	out.resize(MAPS)
	if _images.is_empty():
		return out
	var spot := at / CELL - Vector2.ONE * 0.5
	var base := spot.floor()
	var along := _spline(spot.x - base.x)
	var down := _spline(spot.y - base.y)
	for j in 4:
		var y := clampi(int(base.y) + j - 1, 0, CELLS.y - 1)
		for i in 4:
			var x := posmod(int(base.x) + i - 1, CELLS.x)
			for k in MAPS:
				var c := _images[k].get_pixel(x, y)
				out[k] += Vector4(c.r, c.g, c.b, c.a) * along[i] * down[j]
	return out


## Une seule des cinq cartes (sa place dans `read`) : la même valeur, au bit près, pour cinq fois moins de
## lectures.
func read_one(at: Vector2, map: int) -> Vector4:
	var out := Vector4.ZERO
	if _images.is_empty():
		return out
	var image := _images[map]
	var spot := at / CELL - Vector2.ONE * 0.5
	var base := spot.floor()
	var along := _spline(spot.x - base.x)
	var down := _spline(spot.y - base.y)
	for j in 4:
		var y := clampi(int(base.y) + j - 1, 0, CELLS.y - 1)
		for i in 4:
			var c := image.get_pixel(posmod(int(base.x) + i - 1, CELLS.x), y)
			out += Vector4(c.r, c.g, c.b, c.a) * along[i] * down[j]
	return out


## Vrai si la mer touche un carré du monde (m), ou si les cartes ne sont pas prêtes. La part de mer est lissée :
## une case sur deux suffit, et la mer s'annonce une centaine de mètres à l'avance.
func meets_sea(corner: Vector2, side: float) -> bool:
	if _images.is_empty():
		return true
	var first := Vector2i((corner / CELL).floor())
	var cells := ceili(side / CELL)
	for y in range(0, cells + 1, 2):
		for x in range(0, cells + 1, 2):
			var at := Vector2i(posmod(first.x + x, CELLS.x), clampi(first.y + y, 0, CELLS.y - 1))
			if _images[0].get_pixelv(at).a > 0.02:
				return true
	return false


static func _spline(t: float) -> PackedFloat32Array:
	var u := 1.0 - t
	var a := u * u * u / 6.0
	var b := (3.0 * t * t * t - 6.0 * t * t + 4.0) / 6.0
	var d := t * t * t / 6.0
	return PackedFloat32Array([a, b, 1.0 - a - b - d, d])


## Dans un fil : ne touche qu'à ses arguments. Remplit `images` et `textures`, ou les laisse vides.
static func _bake(
	fields: Array[PackedByteArray], images: Array[Image], textures: Array[ImageTexture]
) -> void:
	var device := RenderingServer.create_local_rendering_device()
	if not is_instance_valid(device):
		push_error("OPEN WORLD: no compute device for the soil maps")
		return
	var source := RDShaderSource.new()
	source.source_compute = SOURCE
	var spirv := device.shader_compile_spirv_from_source(source)
	if spirv.compile_error_compute != "":
		push_error("OPEN WORLD: soil maps do not compile: " + spirv.compile_error_compute)
		device.free()
		return
	var shader := device.shader_create_from_spirv(spirv)
	var pipeline := device.compute_pipeline_create(shader)
	var buffers: Array[RID] = []
	for field in fields:
		buffers.append(device.storage_buffer_create(field.size(), field))
	for _k in MAPS:
		buffers.append(device.storage_buffer_create(CELLS.x * CELLS.y * 16))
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
	for k in MAPS:
		var image := Image.create_from_data(
			CELLS.x, CELLS.y, false, Image.FORMAT_RGBAF, device.buffer_get_data(buffers[3 + k])
		)
		image.convert(Image.FORMAT_RGBAH)
		images.append(image)
	for one: RID in [bound, pipeline, shader] + buffers:
		device.free_rid(one)
	device.free()
	for image in images:
		textures.append(ImageTexture.create_from_image(image))
