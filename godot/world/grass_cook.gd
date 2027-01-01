extends RefCounted
## Le tri de l'herbe du monde ouvert (ADR 0007, spec 029, lot 2) : pour chaque quart de tuile, la carte graphique
## dresse la liste des touffes qui PEUVENT pousser, rangées par portée. Personne d'autre ne touche au
## `RenderingDevice` pour l'herbe.
##
## - `start` puis `prepare` : au chargement, tout ce qui est long (programmes, touffes rangées).
## - `open(place, famille)`, `close_family(place)` : un atlas par grille (`grass_beds.gd`), une densité par `set_shown`.
## - `cook(tuile)` : à envoyer, dans l'image même (`flush`, avant le dessin).
## - `counted` : les comptes d'une tuile, une ou deux images plus tard.
## - `families[n].atlas` : une case par nœud de la grille, `cap` numéros de touffe à la suite, -1 au-delà.
##
## La liste est un majorant : le shader garde son test, une touffe en trop s'y écrase, une touffe oubliée serait un
## trou. Elle ignore les pieds d'arbres et la plage. Le couvert des arbres pèse selon la distance au joueur : `Trees`
## dit ce que la tuile peut en voir.

## `counts` : huit nombres par quart, touffes dont le tirage de portée est au plus 1/8, 2/8… 1.
signal counted(family: int, place: int, counts: PackedInt32Array)

## Poids du couvert des arbres sur une tuile : inconnu (de 0 à 1), entier (près du joueur), nul (au loin). `RAW` : le
## sol ou le couvert n'est pas encore là, la liste garde toutes les touffes de sa densité.
enum Trees { ANY, WHOLE, NONE, RAW }

const GRASS := "res://landscape/shaders/grass.gdshader"
const PATCH := "res://world/shaders/open_ground.gdshaderinc"
const OURS := "res://world/shaders/open_grass.gdshaderinc"
const OpenShader := preload("res://world/open_shader.gd")
const Floor := preload("res://world/grass_floor.gd")
const QUARTERS := 4
const CLASSES := 8
## Largeur de l'atlas (px) ; une case tient toujours sur une ligne.
const WIDE := 8192
## Tuiles par envoi : la mémoire de travail s'arrête là.
const BATCH := 64
## Tirage d'une place vide, et rang d'une touffe absente d'une liste.
const NONE := 1e9

## Le majorant du bruit. `open_hash` finit par un `fract` d'un grand nombre : selon que le compilateur fusionne ou
## non ses opérations, un coin bascule de 0 à 1, et le premier `fract` déplace les autres de 0,16 au plus. Chaque
## coin est donc pris de quatre façons (premier `fract` arrondi ou exact, en x et en y), la plus haute gagne. Pour
## chacune, le reste ne s'écarte pas de 0,008 : 0,01 de plus, et 1 tout près de 0 ou de 1. Vérifié sur tous les
## coins des quatre bruits de la couverture, 192 façons d'arrondir.
const HASH := """
const float COOK_NEAR = 0.01;
float cook_hash(vec2 p) {
	precise vec2 whole = p * 0.1031;
	precise vec2 plain = whole - floor(whole);
	precise vec2 fused = fma(p, vec2(0.1031), -floor(whole));
	float most = 0.0;
	for (int k = 0; k < 4; k++) {
		precise vec3 q = vec3((k & 1) == 0 ? plain.x : fused.x, (k & 2) == 0 ? plain.y : fused.y, 0.0).xyx;
		q += dot(q, q.yzx + 33.33);
		precise float v = (q.x + q.y) * q.z;
		v -= floor(v);
		most = max(most, v < COOK_NEAR || v > 1.0 - COOK_NEAR ? 1.0 : min(v + COOK_NEAR, 1.0));
	}
	return most;
}
"""

## Le plus que la touffe puisse couvrir. Sous un poids d'arbres inconnu, la part d'herbe va d'un poids nul à un poids
## entier ; `open_share` monte jusqu'à la moitié puis peut redescendre : ses deux bouts, et le milieu s'il est entre.
const MOST := """
float cook_most(vec2 at, int trees) {
	vec4 a;
	vec4 b;
	vec4 shore;
	open_spot = at;
	open_lawn = open_tuft_maps(at, a, b, shore);
	float over = a.x - river_level(at.y);
	float most = 0.0;
	if (reed < 0.5) {
		float wood = textureLod(canopy_map, at / OPEN_SHADE, 0.0).r;
		if (trees > 0) {
			return cook_cover(cook_meadow(a, b, at.y, vec2(wood, trees == 1 ? 1.0 : 0.0)), b, over, vec4(0.0), reed);
		}
		float full = clamp(open_lawn.w, 0.0, 1.0) * (mix(2.1, 0.30, wood) - 1.0);
		float half_at = open_lawn.x > 0.0 && full != 0.0 ? (0.5 / open_lawn.x - 1.0) / full : 0.0;
		most = max(cook_meadow(a, b, at.y, vec2(wood, 0.0)), cook_meadow(a, b, at.y, vec2(wood, 1.0)));
		if (half_at > 0.0 && half_at < 1.0) {
			most = max(most, cook_meadow(a, b, at.y, vec2(wood, half_at)));
		}
	}
	return cook_cover(most, b, over, vec4(0.0), reed);
}
"""

## Ce que `MOST` suppose du texte du shader : s'il change, la cuisson se refuse au lieu de mentir.
const SHARE := "lawn.x * mix(1.0, mix(2.1, 0.30, shade.x), clamp(lawn.w, 0.0, 1.0) * shade.y)"

const COPIES := [
	["open_noise", {"open_noise(": "cook_noise(", "open_hash(": "cook_hash("}],
	["open_meadow", {"open_meadow(": "cook_meadow(", "open_noise(": "cook_noise("}],
	[
		"open_cover",
		{
			"open_cover(": "cook_cover(",
			"open_noise(": "cook_noise(",
			"textureLod(trunk_map, open_spot / OPEN_SHADE, 0.0).r": "0.0"
		}
	],
]

const PUSH := """
layout(push_constant, std430) uniform Push { int cap; int from; int count; int columns; vec4 shown; float reeds; float n0; float n1; float n2; } push;
"""

const EVALUATE := (
	"""#version 450
layout(local_size_x = 64) in;
layout(set = 0, binding = 0, std430) restrict readonly buffer Tufts { vec4 tufts[]; };
layout(set = 0, binding = 1, std430) restrict readonly buffer Jobs { vec4 jobs[]; };
layout(set = 0, binding = 2, std430) restrict writeonly buffer Kept { uint kept[]; };
"""
	+ PUSH
	+ "//# body\n"
	+ HASH
	+ "//# copies\n"
	+ MOST
	+ """
void main() {
	int i = int(gl_GlobalInvocationID.x);
	int j = int(gl_GlobalInvocationID.y);
	if (i >= push.cap || j >= push.count * 4) {
		return;
	}
	// x, z du coin de la tuile ; son rang dans la grille ; rang de la liste (densité, couverture) et poids des arbres.
	vec4 job = jobs[push.from + j / 4];
	int slot = ((j % 4) * push.cap + i) * 2;
	vec4 tuft = tufts[slot];
	int rank = int(job.w) % 4;
	bool grows = tufts[slot + 1][rank] < push.shown[rank];
	if (grows && int(job.w) / 4 < 3) {
		reed = push.reeds;
		grows = tuft.z <= cook_most(job.xy + tuft.xy, int(job.w) / 4) + 0.001;
	}
	kept[j * push.cap + i] = grows ? uint(clamp(int(ceil(tuft.w * 8.0)), 1, 8)) : 0u;
}
"""
)

const PACK := (
	"""#version 450
layout(local_size_x = 64) in;
layout(set = 0, binding = 0, std430) restrict readonly buffer Jobs { vec4 jobs[]; };
layout(set = 0, binding = 1, std430) restrict readonly buffer Kept { uint kept[]; };
layout(set = 0, binding = 2, std430) restrict writeonly buffer Counts { uint counts[]; };
layout(set = 0, binding = 3, r32f) uniform restrict writeonly image2D atlas;
"""
	+ PUSH
	+ """
void main() {
	int j = int(gl_GlobalInvocationID.x);
	if (j >= push.count * 4) {
		return;
	}
	int cell = int(jobs[push.from + j / 4].z) * 4 + j % 4;
	ivec2 home = ivec2((cell % push.columns) * push.cap, cell / push.columns);
	uint tally[8] = uint[8](0u, 0u, 0u, 0u, 0u, 0u, 0u, 0u);
	int n = 0;
	// Les touffes sont rangées par tirage de portée : la liste aussi, et chaque classe en est un début.
	for (int i = 0; i < push.cap; i++) {
		uint found = kept[j * push.cap + i];
		if (found > 0u) {
			imageStore(atlas, home + ivec2(n, 0), vec4(float(i)));
			tally[found - 1u]++;
			n++;
		}
	}
	for (int i = n; i < push.cap; i++) {
		imageStore(atlas, home + ivec2(i, 0), vec4(-1.0));
	}
	uint sum = 0u;
	for (int k = 0; k < 8; k++) {
		sum += tally[k];
		counts[(push.from * 4 + j) * 8 + k] = sum;
	}
}
"""
)

## Une famille : {cap, cells, columns, reeds, shown, tufts, ages, atlas (Texture2DRD), rids…}. Même ordre que `_beds`.
## `sheet` : ce que le shader lit de chaque touffe (`cook_tufts`).
var families: Array[Dictionary] = []
## Octets de mémoire vidéo tenus par les atlas et les touffes.
var held := 0
## Ce que coûte d'habitude un envoi sur le fil principal (µs) : `grass_beds.gd` le retient sur son budget.
var usual := 300
## La carte a refusé un atlas : `open_cover.gd` rend alors l'herbe d'avant le tri.
var broken := false

var _rd: RenderingDevice
var _told := {}
var _evaluate: RID
var _pack: RID
## Les programmes prêts à lancer, évaluer puis tasser ; rendus avec leur shader.
var _lines: Array[RID] = []
var _samplers: Array[RID] = []
var _kept: RID
var _kept_size := 0
var _floored := false
var _rows: RID
## Tuiles envoyées dont le compte n'est pas revenu.
var _flying := 0
## Combien de familles ouvertes depuis le début : le numéro de la prochaine.
var _opened := 0
var _material: ShaderMaterial
## Les touffes rangées de chaque famille, faites au chargement : elles ne changent pas avec la grille ou la densité.
var _sorted := {}
## Tuiles à envoyer : famille -> {place : coin x, coin z, place, rang + 4 × poids des arbres}.
var _waiting := {}
## Valeurs par défaut des uniformes que la matière ne porte pas.
var _defaults := {}


## Faux si la carte ou le texte du shader ne le permet pas, et rien ne reste alors sur la carte : l'herbe se dessine
## comme avant. `plain` : le bruit tel quel au lieu de son majorant, pour dire ce que le majorant ajoute ; jamais en jeu.
## `floored` : l'atlas porte aussi les valeurs de `grass_floor.gd`, pour la mesure.
func start(material: ShaderMaterial, plain := false, floored := false) -> bool:
	_material = material
	_floored = floored
	_rd = RenderingServer.get_rendering_device()
	var maker := OpenShader.new()
	_told = maker.build_cook(GRASS, PATCH, OURS, Floor.text(EVALUATE, Floor.EVALUATE) if floored else EVALUATE, ["reed"], 3, ["open_tuft_maps"], COPIES)
	if _told.is_empty():
		return false
	if not (_told.code as String).contains(SHARE):
		push_error("GRASS-COOK: open_share has changed, its upper bound must follow")
		return false
	if plain:
		var opening := "float cook_hash(vec2 p) {\n"
		_told.code = _told.code.replace(opening, opening + "\treturn open_hash(p);\n")
	if _rd == null:
		return false
	RenderingServer.call_on_render_thread(_ready_up)
	RenderingServer.force_sync()
	return not _lines.is_empty()


## Range les touffes de chaque famille : long, donc au chargement.
func prepare(beds: Array[Dictionary]) -> void:
	for bed in beds:
		if bed.lists.size() < 2 or _sorted.has(bed.name):
			continue
		var cap := 1
		for list: Dictionary in bed.lists[-1]:
			cap = maxi(cap, list.picks.size())
		cap = ceili(cap / 16.0) * 16
		var orders: Array[PackedInt32Array] = []
		var tufts := _tufts(bed, cap, orders)
		var pixels := PackedFloat32Array()
		pixels.resize(QUARTERS * cap * 8)
		for quarter in QUARTERS:
			var full: PackedFloat32Array = bed.lists[-1][quarter].rows
			for n in orders[quarter].size():
				var from := orders[quarter][n] * 16
				var at := (quarter * cap + n) * 8
				var told := [full[from + 3], full[from + 11], full[from], full[from + 2]]
				for k in 4:
					pixels[at + k] = told[k]
					pixels[at + 4 + k] = full[from + 12 + k]
		var image := Image.create_from_data(cap * 2, QUARTERS, false, Image.FORMAT_RGBAF, pixels.to_byte_array())
		_sorted[bed.name] = {
			"cap": cap, "tufts": tufts, "orders": orders, "sheet": ImageTexture.create_from_image(image)
		}


## Un atlas de `cells` cases à la place `index`, pour la famille de `bed`. `shown` : par rang, combien de touffes de la
## liste entière la densité garde.
func open(index: int, bed: Dictionary, cells: int, shown: PackedFloat32Array) -> Dictionary:
	while families.size() <= index:
		families.append({"on": false})
	close_family(index)
	var sorted: Dictionary = _sorted[bed.name]
	var cap: int = sorted.cap
	_opened += 1
	var family := {
		"serial": _opened, "on": true, "atlas": Texture2DRD.new(), "cap": cap, "cells": cells, "columns": WIDE / cap, "shown": shown,
		"reeds": 1.0 if bed.of == "reeds" else 0.0, "orders": sorted.orders, "ages": PackedInt32Array(),
		"sheet": sorted.sheet, "tufts": sorted.tufts
	}
	family.ages.resize(cells / QUARTERS)
	var rows := ceili(float(cells) / family.columns)
	family.held = cap * family.columns * rows * (16 if _floored else 4) + family.tufts.size() * 4
	held += family.held
	families[index] = family
	RenderingServer.call_on_render_thread(_make.bind(family, Vector2i(cap * family.columns, rows)))
	return family


func set_shown(index: int, shown: PackedFloat32Array) -> void:
	families[index].shown = shown


## Un atlas par famille allumée, à la taille de sa grille d'aujourd'hui : pour les preuves, qui trient à côté du jeu.
func lay_out(beds: Array[Dictionary], density: float) -> void:
	free_all()
	prepare(beds)
	for bed in beds:
		families.append({"on": false})
		if not bed.on or bed.lists.size() < 2 or bed.name != bed.of:
			continue
		var shown := PackedFloat32Array()
		for rank: Array in bed.lists:
			shown.append(float(int(rank[0].base * density * bed.live)))
		open(bed.index, bed, bed.side * bed.side * QUARTERS, shown)


## Deux vec4 par touffe : place dans la tuile, tirage de pousse, tirage de portée ; puis son rang dans la base de
## chacune des quatre listes (`picks`), `NONE` si elle n'y est pas. `orders` : numéro rangé -> numéro d'origine.
func _tufts(bed: Dictionary, cap: int, orders: Array[PackedInt32Array]) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(QUARTERS * cap * 8)
	out.fill(NONE)
	for quarter in QUARTERS:
		var full: PackedFloat32Array = bed.lists[-1][quarter].rows
		var count := full.size() / 16
		var keys: Array[Vector2] = []
		for i in count:
			keys.append(Vector2(full[i * 16 + 13], i))
		keys.sort()
		var order := PackedInt32Array()
		var into := PackedInt32Array()
		into.resize(count)
		for n in count:
			var i := int(keys[n].y)
			order.append(i)
			into[i] = n
			var at := (quarter * cap + n) * 8
			out[at] = full[i * 16 + 3]
			out[at + 1] = full[i * 16 + 11]
			out[at + 2] = full[i * 16 + 12]
			out[at + 3] = full[i * 16 + 13]
		orders.append(order)
		for rank in bed.lists.size():
			var list: Dictionary = bed.lists[rank][quarter]
			# Chaque liste est une sous-suite de la dernière, dans le même ordre : la place les accorde.
			var i := 0
			for n in list.picks.size():
				while full[i * 16 + 3] != list.rows[n * 16 + 3] or full[i * 16 + 11] != list.rows[n * 16 + 11]:
					i += 1
				out[(quarter * cap + into[i]) * 8 + 4 + rank] = float(list.picks[n])
				i += 1
	return out


## Une tuile à trier : `place` est son rang dans la grille, `corner` son coin dans le repère du shader.
func cook(family: int, place: int, corner: Vector2, rank: int, trees := Trees.ANY) -> void:
	if not families[family].on:
		return
	families[family].ages[place] += 1
	if not _waiting.has(family):
		_waiting[family] = {}
	_waiting[family][place] = Vector4(corner.x, corner.y, place, rank + 4 * trees)


## Vrai si toutes les tuiles demandées ont rendu leurs comptes.
func is_settled() -> bool:
	return _waiting.is_empty() and _flying == 0


func is_waiting(family: int, place: int) -> bool:
	return _waiting.has(family) and _waiting[family].has(place)


## Envoie tout ce qui attend. À appeler une fois par image, avant le dessin et après le sol.
func flush() -> void:
	if _waiting.is_empty():
		return
	var start := Time.get_ticks_usec()
	var textures: Array[RID] = []
	for entry: Array in _told.textures:
		var map: Texture = _material.get_shader_parameter(entry[0])
		if map == null:
			# Une carte n'est pas encore là : l'envoi attend l'image suivante.
			return
		textures.append(map.get_rid())
	var read := func(name: String) -> Variant:
		var value: Variant = _material.get_shader_parameter(name)
		if value == null:
			if not _defaults.has(name):
				_defaults[name] = RenderingServer.shader_get_parameter_default(_material.shader.get_rid(), name)
			value = _defaults[name]
		return value
	var values := OpenShader.pack(_told.uniforms, read)
	var sent := []
	for index: int in _waiting:
		var jobs := PackedVector4Array(_waiting[index].values())
		var ages := PackedInt32Array()
		for job in jobs:
			ages.append(families[index].ages[int(job.z)])
		sent.append([index, families[index], jobs, ages])
		_flying += jobs.size()
	_waiting.clear()
	RenderingServer.call_on_render_thread(_run.bind(sent, textures, values))
	# Un envoi d'arrivée, des milliers de tuiles, ne dit rien des suivants.
	usual = mini(lerpf(usual, Time.get_ticks_usec() - start, 0.1), 700)


## L'origine a glissé de `by` (m) sous des tuiles qui attendent encore.
func shift(by: Vector2) -> void:
	for index: int in _waiting:
		for place: int in _waiting[index]:
			_waiting[index][place] += Vector4(by.x, by.y, 0.0, 0.0)


func _back(bytes: PackedByteArray, index: int, serial: int, jobs: PackedVector4Array, ages: PackedInt32Array) -> void:
	_flying -= jobs.size()
	# La grille a été refaite entre-temps, ou la place a changé de tuile : ce compte ne vaut plus rien.
	if index >= families.size() or families[index].get("serial", 0) != serial:
		return
	var family := families[index]
	var all := bytes.to_int32_array()
	for j in jobs.size():
		var place := int(jobs[j].z)
		if family.ages[place] == ages[j]:
			counted.emit(index, place, all.slice(j * CLASSES * QUARTERS, (j + 1) * CLASSES * QUARTERS))


func free_all() -> void:
	for index in families.size():
		close_family(index)
	families = []
	_waiting.clear()


func close_family(index: int) -> void:
	if index >= families.size():
		return
	var family := families[index]
	_waiting.erase(index)
	if not family.on:
		return
	held -= family.held
	(family.atlas as Texture2DRD).texture_rd_rid = RID()
	RenderingServer.call_on_render_thread(_drop.bind(family))
	families[index] = {"on": false}


## Fin de vie : rien ne reste sur la carte.
func close() -> void:
	free_all()
	_sorted.clear()
	RenderingServer.call_on_render_thread(_drop_all)


# --- Fil de rendu ---
# Aucun calcul sur une valeur sans type ici : `docs/technique/gdscript-et-fils.md`.


func _make(family: Dictionary, size: Vector2i) -> void:
	var format := RDTextureFormat.new()
	format.width = size.x
	format.height = size.y
	format.format = (
		RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT if _floored else RenderingDevice.DATA_FORMAT_R32_SFLOAT
	)
	format.usage_bits = (
		RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
		| RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
		| RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	)
	# Rien à y mettre : une case n'est lue qu'une fois sa tuile triée.
	var texture := _rd.texture_create(format, RDTextureView.new())
	var tufts: PackedFloat32Array = family.tufts
	var bytes := tufts.to_byte_array()
	var buffer := _rd.storage_buffer_create(bytes.size(), bytes)
	family.rid = texture
	family.buffer = buffer
	if not texture.is_valid() or not buffer.is_valid():
		broken = true
		_drop(family)
		return
	(family.atlas as Texture2DRD).texture_rd_rid = family.rid


func _drop(family: Dictionary) -> void:
	for name: String in ["rid", "buffer"]:
		var rid: RID = family.get(name, RID())
		if rid.is_valid():
			_rd.free_rid(rid)
		family.erase(name)


func _drop_all() -> void:
	for rid: RID in [_evaluate, _pack, _kept, _rows] + _samplers:
		if rid.is_valid():
			_rd.free_rid(rid)
	_evaluate = RID()
	_pack = RID()
	_kept = RID()
	_rows = RID()
	_kept_size = 0
	_samplers = []
	_lines = []


func _compile(code: String) -> RID:
	var source := RDShaderSource.new()
	source.source_compute = code
	var spirv := _rd.shader_compile_spirv_from_source(source)
	if spirv.compile_error_compute != "":
		push_error("GRASS-COOK: " + spirv.compile_error_compute)
		return RID()
	return _rd.shader_create_from_spirv(spirv)


## Les programmes et les lecteurs de cartes : trente millisecondes, donc dès `start`. Tout ou rien.
func _ready_up() -> void:
	var usage := RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	var wide: int = _rd.limit_get(RenderingDevice.LIMIT_MAX_TEXTURE_SIZE_2D)
	if wide < WIDE or not _rd.texture_is_format_supported_for_usage(RenderingDevice.DATA_FORMAT_R32_SFLOAT, usage):
		return
	_evaluate = _compile(_told.code)
	_pack = _compile(Floor.text(PACK, Floor.PACK) if _floored else PACK)
	for program: RID in [_evaluate, _pack]:
		var line := _rd.compute_pipeline_create(program) if program.is_valid() else RID()
		if not line.is_valid():
			_drop_all()
			return
		_lines.append(line)
	for entry: Array in _told.textures:
		var state := RDSamplerState.new()
		var smooth: bool = entry[1]
		var again: bool = entry[2]
		if smooth:
			state.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
			state.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
		var wrap := (
			RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
			if again
			else RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
		)
		state.repeat_u = wrap
		state.repeat_v = wrap
		var sampler := _rd.sampler_create(state)
		if not sampler.is_valid():
			_drop_all()
			return
		_samplers.append(sampler)


func _run(sent: Array, textures: Array[RID], values: PackedByteArray) -> void:
	if _lines.is_empty():
		return
	_rd.capture_timestamp("Grass Cook")
	var passing: Array[RID] = [_rd.storage_buffer_create(values.size(), values)]
	var maps: Array[RDUniform] = []
	for k in textures.size():
		maps.append(
			_uniform(
				RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE,
				3 + k,
				[_samplers[k], RenderingServer.texture_get_rd_texture(textures[k])]
			)
		)
	maps.append(_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 3 + textures.size(), [passing[0]]))
	for entry: Array in sent:
		var family: Dictionary = entry[1]
		if not family.has("rid") or not _rd.texture_is_valid(family.rid):
			continue
		_sort(family, entry, maps, passing)
	_rd.capture_timestamp("Grass Cook End")
	# L'appareil garde ce qu'il emploie jusqu'à la fin de l'image.
	for rid in passing:
		_rd.free_rid(rid)


func _sort(family: Dictionary, entry: Array, maps: Array[RDUniform], passing: Array[RID]) -> void:
	var jobs: PackedVector4Array = entry[2]
	var cap: int = family.cap
	var room := mini(jobs.size(), BATCH) * QUARTERS * cap * 4
	if room > _kept_size:
		if _kept.is_valid():
			_rd.free_rid(_kept)
		_kept = _rd.storage_buffer_create(room)
		_kept_size = room
		if _floored:
			if _rows.is_valid():
				_rd.free_rid(_rows)
			_rows = _rd.storage_buffer_create(room * 4)
	var bytes := jobs.to_byte_array()
	var told := _rd.storage_buffer_create(bytes.size(), bytes)
	var counts := _rd.storage_buffer_create(jobs.size() * QUARTERS * CLASSES * 4)
	var buffer := RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	var first: Array[RDUniform] = [
		_uniform(buffer, 0, [family.buffer]), _uniform(buffer, 1, [told]), _uniform(buffer, 2, [_kept])
	]
	first.append_array(maps)
	if _floored:
		first.append(_uniform(buffer, 20, [_rows]))
	var second: Array[RDUniform] = [
		_uniform(buffer, 0, [told]), _uniform(buffer, 1, [_kept]), _uniform(buffer, 2, [counts]),
		_uniform(RenderingDevice.UNIFORM_TYPE_IMAGE, 3, [family.rid])
	]
	if _floored:
		second.append(_uniform(buffer, 4, [_rows]))
	var sets: Array[RID] = [
		_rd.uniform_set_create(first, _evaluate, 0), _rd.uniform_set_create(second, _pack, 0)
	]
	for from in range(0, jobs.size(), BATCH):
		var count := mini(jobs.size() - from, BATCH)
		var push := PackedInt32Array([cap, from, count, family.columns]).to_byte_array()
		push.append_array(family.shown.to_byte_array())
		push.append_array(PackedFloat32Array([family.reeds, 0.0, 0.0, 0.0]).to_byte_array())
		for k in 2:
			var list := _rd.compute_list_begin()
			_rd.compute_list_bind_compute_pipeline(list, _lines[k])
			_rd.compute_list_bind_uniform_set(list, sets[k], 0)
			_rd.compute_list_set_push_constant(list, push, push.size())
			if k == 0:
				_rd.compute_list_dispatch(list, ceili(cap / 64.0), count * QUARTERS, 1)
			else:
				_rd.compute_list_dispatch(list, ceili(count * QUARTERS / 64.0), 1, 1)
			_rd.compute_list_end()
	# La carte garde cette réponse jusqu'au bout, parfois après la fin du moteur : elle ne tient ni le tri ni une famille,
	# sinon leur `ImageTexture` se rendait trop tard.
	var me: WeakRef = weakref(self)
	var index: int = entry[0]
	var serial: int = family.serial
	var ages: PackedInt32Array = entry[3]
	_rd.buffer_get_data_async(
		counts,
		func(bytes_back: PackedByteArray) -> void:
			var cook_back: RefCounted = me.get_ref()
			if cook_back:
				cook_back.call_deferred(&"_back", bytes_back, index, serial, jobs, ages)
	)
	passing.append(counts)
	passing.append(told)


func _uniform(type: RenderingDevice.UniformType, binding: int, ids: Array[RID]) -> RDUniform:
	var out := RDUniform.new()
	out.uniform_type = type
	out.binding = binding
	for id in ids:
		out.add_id(id)
	return out
