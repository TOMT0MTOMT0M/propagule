extends SceneTree
## La coupe en marche : une bête du jeu marche de profil dans le studio ; une coupe lumineuse va de
## la queue à la tête. Devant elle, la peau ; derrière, les muscles ; plus loin, le squelette seul.
## À lancer comme le dit `docs/technique/cameras-et-bancs.md` : par le jeton de fenêtre et avec un
## `APPDATA` à part, jamais celui de Tom.
##
##   godot --path godot --windowed --resolution 960x540 --fixed-fps 60 \
##     --script res://tools/film/corps_transparence.gd -- --espece=32
##
##   --mode=coupe|peau|muscles|os   défaut coupe ; les trois autres se superposent à l'image près
##                       (même marche, même caméra), pour refaire la coupe au montage
##   --espece=32         numéro dans `species.json`
##   --dossier=<dossier> recettes et `species.json` ; défaut `res://tools/film/especes`, la faune de
##                       la graine 1 (mêmes numéros que `faune_allures.gd --seed=1`)
##   --avant=1.5 --utile=5 --apres=1.5   durées (s)
##   --coupe=1.2,5.7     début et fin de la coupe (s)
##   --ecart=0.36        de la peau aux os, en part de la longueur   --nappe=1   lumière, 0 et plus
##   --lignes=0.4        lignes du sol, 0 à 1                           --sol=0.31  clarté du sol
##   --large=0.68        part de la largeur de l'image que prend la bête
##
## C'est le `Creature` du jeu qui marche, pas `BodyBuild` : sur son squelette animé on accroche les
## os de `bone_view.gd` et une seconde instance de sa peau, peinte en muscles. Un seul squelette, une
## seule pose : os, muscles et peau ne peuvent pas se décaler. La coupe est un plan du monde, droit,
## qui avance avec la bête. Chaque shader est recopié en mémoire avec un `discard` ; aucun fichier
## du jeu ne change. Le corps coupé est montré plein de muscle : le jeu ne calcule pas de viscères.
## La bête regarde +Z ; caméra sur son flanc droit : la tête est à droite de l'image.

const Take := preload("res://tools/film/prise.gd")
const Creature := preload("res://locomotion/creature.gd")
const Looks := preload("res://creature/scripts/skin_presets.gd")
const LivingSkin := preload("res://creature/scripts/living_skin.gd")
const BoneView := preload("res://creature/build/bone_view.gd")
const Job := preload("res://creature/build/body_job.gd")
const EYE := preload("res://creature/shaders/eye.gdshader")
const MUSCLE := preload("res://creature/build/build_muscle.gdshader")
const BONE := preload("res://creature/build/build_bone.gdshader")

## Fiches et recettes de la faune de la graine 1, lieu `meltwater_pool`, relevées le 26/12/2026.
const SPECIES := "res://tools/film/especes"
const STEP := 1.0 / 60.0
const BONES := 80
## Pas faits avant la prise, sans image, les mêmes à chaque lancement : la réserve se superpose.
const WARM := 240
const FAR := 1.0e5
## Lumière de la coupe, linéaire.
const LINE := Vector3(0.45, 0.85, 1.0)
## Caméra : [image, azimut, élévation]. De profil ; d'abord un peu en avant de la bête, puis un peu
## en arrière : les tranches s'ouvrent vers nous. Le recul vient de la taille de la bête
## (`_framed`).
const RAIL: Array[Array] = [[-40.0, -77.0, 6.0], [230.0, -91.0, 5.0], [540.0, -106.0, 5.0]]
const LENS := 24.0
## Part de la hauteur au plus, et de combien la bête monte au-dessus du milieu (place pour un
## texte).
const TALL := 0.84
const RAISED := 0.025
const OPEN := "void fragment() {"
## Bus des pas, celui du monde ouvert.
const MOVES := &"WorldMoves"

## Le bord coupé. `cut_at` : normale du plan et sa place ; on garde ce qui est devant.
const CUT_HEAD := """
uniform vec4 cut_at = vec4(0.0, 0.0, 1.0, -1e5);
uniform vec4 cut_glow = vec4(0.0, 0.0, 0.0, 0.003);
uniform float cut_end = 1e5; // muscles : cachés au-delà, sous la peau
uniform vec3 cut_home = vec3(0.0);
"""
const CUT_TEST := """
	vec3 cut_world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float cut_over = dot(cut_at.xyz, cut_world) - cut_at.w;
	if (cut_over < 0.0) {
		discard;
	}
"""
## Corps plein : l'envers vu par l'ouverture est la tranche. Elle se peint à plat, là où le regard
## perce le plan. De l'autre côté du plan, l'envers n'est jamais vu ; dans une ombre (projection
## droite), on le garde.
const CUT_SOLID := """
	vec3 cut_spot = VERTEX;
	if (!FRONT_FACING && PROJECTION_MATRIX[3][3] < 0.5) {
		float cut_from = dot(cut_at.xyz, CAMERA_POSITION_WORLD) - cut_at.w;
		if (cut_from >= 0.0) {
			discard;
		}
		cut_spot = VERTEX * (cut_from / (cut_from - cut_over));
		LIGHT_VERTEX = cut_spot;
	}
"""
const CUT_END := """
	if (dot(cut_at.xyz, cut_world) > cut_end) {
		discard;
	}
"""
const CUT_LINE := """
	float cut_near = cut_over / cut_glow.a;
	EMISSION += cut_glow.rgb * (exp(-cut_near * cut_near) + 0.07 * exp(-cut_near / 7.0));
"""
const SKIN_FACE := """
	if (!FRONT_FACING) {
		ALBEDO = vec3(0.42, 0.17, 0.13);
		NORMAL = normalize((VIEW_MATRIX * vec4(-cut_at.xyz, 0.0)).xyz);
		ROUGHNESS = 0.5;
		SPECULAR = 0.4;
		CLEARCOAT = 0.0;
		SSS_STRENGTH = 0.0;
		BACKLIGHT = vec3(0.0);
		AO = 1.0;
		EMISSION = cut_glow.rgb * 0.10;
	}
"""
## La tranche des muscles : des faisceaux serrés dans leurs gaines pâles.
const FLESH_FACE := """
	if (!FRONT_FACING) {
		vec3 cut_p = (INV_VIEW_MATRIX * vec4(cut_spot, 1.0)).xyz - cut_home;
		float cut_b; vec3 cut_s; vec3 cut_t; vec3 cut_r;
		cells(cut_p / (size * 0.040), 0.95, cut_b, cut_s, cut_t, cut_r);
		float cut_f; vec3 cut_u; vec3 cut_v; vec3 cut_w;
		cells(cut_p / (size * 0.0085), 0.95, cut_f, cut_u, cut_v, cut_w);
		vec3 cut_c = mix(vec3(0.13, 0.010, 0.011), vec3(0.27, 0.036, 0.027), cut_r.x * 0.6 + cut_w.y * 0.4);
		cut_c = mix(cut_c, vec3(0.34, 0.13, 0.10), (1.0 - smoothstep(0.0, 0.12, cut_f)) * 0.35);
		cut_c = mix(cut_c, vec3(0.52, 0.36, 0.27), (1.0 - smoothstep(0.015, 0.06, cut_b)) * 0.8);
		ALBEDO = cut_c;
		NORMAL = normalize((VIEW_MATRIX * vec4(-cut_at.xyz, 0.0)).xyz);
		ROUGHNESS = 0.42;
		SPECULAR = 0.45;
		RIM = 0.0;
		BACKLIGHT = vec3(0.0);
		AO = 1.0;
		EMISSION = cut_c * 0.18 + cut_glow.rgb * 0.02;
	} else {
		// La lumière de la peau qu'on coupe déborde sur la chair qui se découvre.
		float cut_spill = max(cut_end - dot(cut_at.xyz, cut_world), 0.0) / (size * 0.030);
		EMISSION += vec3(0.45, 0.85, 1.0) * 0.16 * exp(-cut_spill);
	}
"""
## La nappe de lumière (droite, presque de profil) et sa trace au sol.
const SHEET := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 tone = vec3(0.45, 0.85, 1.0);
uniform float force = 0.0;
uniform float line = 0.0; // 1 : la trace au sol, un trait fin
void fragment() {
	vec2 q = abs(UV * 2.0 - 1.0);
	float soft = (1.0 - smoothstep(0.55, 1.0, q.x)) * (1.0 - smoothstep(0.75, 1.0, q.y));
	float thin = exp(-q.y * q.y * 90.0) + 0.10 * exp(-q.y * q.y * 6.0);
	ALBEDO = tone * force * mix(soft, thin * (1.0 - smoothstep(0.35, 1.0, q.x)), line);
}
"""

var _take: Take
var _options := {}
var _studio: Node3D
var _beast: Creature
var _bones := BoneView.new()
var _flesh := ShaderMaterial.new()
var _muscle := MeshInstance3D.new()
## Matériaux que coupe le plan de la peau, puis ceux que coupe le plan des muscles.
var _outer: Array[ShaderMaterial] = []
var _inner: Array[ShaderMaterial] = []
var _shaders := {}
var _sheet := MeshInstance3D.new()
var _trace := MeshInstance3D.new()
var _mode := "coupe"
var _size := 1.0
## Le corps en marche, dans le repère de son avancée : boîte, puis bouts arrière et avant (m).
var _box := AABB()
var _low := INF
var _high := -INF
var _nose := 0.0
## Bouts d'os et leur rayon sur un cycle de marche : ce que le cadre doit contenir.
var _ends: Array[Array] = []
var _rail: Array[Array] = []
## Image de la prise, -1 avant.
var _rolling := -1
var _steps := PackedStringArray()
var _mix: GDScript
var _sounds: Array[AudioStreamWAV] = []


func _init() -> void:
	_run.call_deferred()


func _number(key: String, fallback: float) -> float:
	return _take.number(key, fallback)


func _fail(why: String) -> void:
	_take.fail(why)


func _run() -> void:
	var rules := {
		"mode": ["choix", "coupe", "peau", "muscles", "os"],
		"espece": ["entier", 0, 999],
		"dossier": ["texte"],
		"avant": ["nombre", 0, 60],
		"utile": ["nombre", 0.1, 600],
		"apres": ["nombre", 0, 60],
		"coupe": ["suite", 2, 0, 720],
		"ecart": ["nombre", 0, 2],
		"nappe": ["nombre", 0, 20],
		"lignes": ["nombre", 0, 1],
		"sol": ["nombre", 0, 1],
		"large": ["nombre", 0.05, 1],
	}
	_take = Take.new(self, rules)
	if _take.failed:
		return
	_options = _take.options
	var span := _take.numbers("coupe", [1.2, 5.7])
	if span[1] <= span[0]:
		_fail("--coupe : la fin vient après le début")
		return
	_mode = str(_options.get("mode", "coupe"))
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	_studio = load("res://tools/film/studio_creature.gd").new()
	root.add_child(_studio)
	_studio.setup(root)
	_studio.grid(_number("lignes", 0.4))
	# Une seule ombre, celle de la clé.
	_studio.one_shadow(_number("sol", 0.31))
	if not await _raise():
		return
	# Aucune image pendant l'élan : chacune coûterait autant qu'une image du plan.
	for i in WARM:
		_walk()
		if i >= WARM - 100:
			_measure()
	print("CORPS: s'étend de %.2f à %.2f m, vitesse %.2f m/s" % [_low, _high, _beast.motor.speed])
	_studio.size_up(_box)
	# Couche 2 : ce qu'éclaire le contre-jour, lui qui n'atteint pas le sol.
	for node: GeometryInstance3D in _beast.find_children("*", "GeometryInstance3D", true, false):
		node.layers = 3
	for key: Array in RAIL:
		_rail.append(_framed(key))
	_light_sheet()
	var before := roundi(_number("avant", 1.5) * 60.0)
	var useful := roundi(_number("utile", 5.0) * 60.0)
	var frames := before + useful + roundi(_number("apres", 1.5) * 60.0)
	# L'image se pose (ombres, shaders) sans que la bête avance ; les trois couches sont à l'écran.
	for i in 16:
		_look(0)
		_cut(0.5)
		await process_frame
	_take.expect(frames)
	print("FILM: DEBUT %d" % Engine.get_process_frames())
	for i in frames:
		_rolling = i
		_walk()
		_look(i)
		_cut(_swept(i))
		if i % 30 == 0:
			_tell(i)
		await process_frame
	print("FILM: FIN %d" % Engine.get_process_frames())
	print(
		(
			"CORPS: UTILE de %.2f s à %.2f s dans le fichier ; mode %s"
			% [before / 60.0, (before + useful) / 60.0, _mode]
		)
	)
	print("CORPS: PAS (s dans le fichier) ", ", ".join(_steps))
	_studio.queue_free()
	await process_frame
	await process_frame
	quit()


## Avancée de la coupe à l'image `i`, 0 à 1, à vitesse constante.
func _swept(i: int) -> float:
	var span := _take.numbers("coupe", [1.2, 5.7])
	return clampf(inverse_lerp(span[0], span[1], i / 60.0), 0.0, 1.0)


# --- La bête ---


func _raise() -> bool:
	var folder := str(_options.get("dossier", SPECIES))
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder + "/species.json"))
	if not data is Dictionary:
		_fail("pas de species.json dans " + folder)
		return false
	var entry := {}
	for one: Dictionary in data["species"]:
		if int(one["number"]) == int(_number("espece", 32)):
			entry = one
	if entry.is_empty():
		_fail("espèce absente")
		return false
	var recipe := FileAccess.get_file_as_bytes("%s/%s" % [folder, entry["recipe"]])
	print("CORPS: recette de %d octets" % recipe.size())
	# Même apparence que le banc des espèces (`species_shot.gd`).
	var big := 0.85 * pow(float(entry["mass_g"]) / float(data["player"]["mass_g"]), 1.0 / 3.0)
	var look: Dictionary = Looks.species(entry, big)
	var spent := _time_body(recipe, look["pattern"])
	seed(11)
	_beast = Creature.new()
	_beast.species_seed = int(entry["seed"])
	_beast.stands_tall = entry.get("stands_tall", false)
	_beast.links_hocks = true
	if not _beast.grow(recipe, look):
		_fail("recette refusée")
		return false
	while not _beast.is_grown():
		# Peu d'images pendant l'attente : elles partent toutes dans le film brut.
		OS.delay_msec(40)
		await process_frame
	var skin: Dictionary = _beast._taken
	var eyes: Array = skin["eyes"]
	var mouth: Vector4 = skin["mouth"]
	var points: PackedVector3Array = skin["vertices"]
	var triangles: int = (skin["indices"] as PackedInt32Array).size() / 3
	var rest := AABB(points[0], Vector3.ZERO)
	for p in points:
		rest = rest.expand(p)
	_size = maxf(rest.size.x, maxf(rest.size.y, rest.size.z))
	var plan := _beast.plan
	_nose = maxf(rest.end.z - plan.bones[plan.head].tail.z, 0.0)
	_studio.player = _beast
	_studio.add_child(_beast)
	# Le sol doit exister pour les rayons des pieds.
	await physics_frame
	await physics_frame
	_beast.setup(Vector2.ZERO, 0.0)
	_beast.set_rain(0.0)
	_beast.set_cold(0.0)
	while not LivingSkin.down_ready():
		OS.delay_msec(40)
		await process_frame
	_mix = load("res://audio/ambience/ambience_mix.gd")
	_mix.bus(MOVES)
	var voices: GDScript = load("res://audio/ambience/ambience_voices.gd")
	for i in 4:
		_sounds.append(voices.render("pierre_%d" % i))
	_slice_skin()
	var from := Time.get_ticks_usec()
	_bones.shape(plan, eyes, mouth)
	var bones_ms := (Time.get_ticks_usec() - from) / 1000.0
	_hang_bones()
	_hang_muscles(plan, eyes, mouth)
	_beast.rig.footfall.connect(_on_step)
	var bone_triangles := 0
	for piece in _bones.pieces:
		bone_triangles += piece.mesh.surface_get_array_index_len(0) / 3
	print(
		(
			"CORPS: monde %d, espèce %d, %s, %s, %d pattes, %.1f kg, hanche %.2f m, long %.2f m"
			% [
				int(data["world_seed"]),
				int(entry["number"]),
				entry.get("breed", entry["stature"]),
				entry["habitat"],
				plan.legs.size(),
				float(_beast.body.capabilities()["mass"]),
				plan.hip_height,
				rest.size.z
			]
		)
	)
	print(
		(
			"CORPS: %d os animés, dessinés en %d pièces (%d triangles) ; peau %d triangles, %d sommets ; les muscles sont la même maille"
			% [plan.bones.size(), _bones.pieces.size(), bone_triangles, triangles, points.size()]
		)
	)
	print(
		(
			"CORPS: corps calculé depuis sa recette en %.0f ms (premier calcul, machine partagée ; os dessinés en %.0f ms de plus)"
			% [spent, bones_ms]
		)
	)
	return true


## De la recette à la peau prête, en ms. Le premier calcul seulement : le pont garde ensuite la peau
## en mémoire.
func _time_body(recipe: PackedByteArray, pattern: Dictionary) -> float:
	var probe := CreatureBody.new()
	var from := Time.get_ticks_usec()
	if not probe.load(recipe):
		return 0.0
	probe.grow_skin(pattern)
	while not probe.skin_ready():
		OS.delay_msec(1)
	probe.take_skin()
	return (Time.get_ticks_usec() - from) / 1000.0


func _walk() -> void:
	_beast.wish = Vector2(0.0, 1.0)
	_beast.wish_speed = _beast.motor.walk_speed
	_beast.water_level = -INF
	_beast.bed_level = 0.0
	_beast.advance(STEP)
	# Les muscles respirent et se tendent comme la peau.
	var paint: ShaderMaterial = _beast._skin.material_override
	for key: String in ["breath", "tone"]:
		_flesh.set_shader_parameter(key, paint.get_shader_parameter(key))


func _on_step(_at: Vector3, _normal: Vector3, _yaw: float, _radius: float) -> void:
	if _rolling < 0:
		return
	_steps.append("%.2f" % (_rolling / 60.0))
	# Le pas du jeu sur la pierre, plus sourd et plus fort si la bête est lourde.
	var mass: float = _beast.motor.mass / 30.0
	var level := clampf(-14.0 + 5.0 * log(mass) / log(10.0), -28.0, -9.0)
	var pitch := clampf(pow(mass, -0.16), 0.6, 1.2)
	_mix.shot(_studio, _sounds[(_steps.size() * 7) % 4], MOVES, level, pitch)


func _home() -> Vector3:
	return Vector3(_beast.motor.position.x, 0.0, _beast.motor.position.y)


func _measure() -> void:
	var skeleton: Skeleton3D = _beast._skeleton
	var plan := _beast.plan
	for i in plan.bones.size():
		var bone := plan.bones[i]
		var pose := skeleton.get_bone_global_pose(i)
		var head := _beast.position + pose.origin - _home()
		var tail := head + pose.basis.y.normalized() * bone.length()
		for end: Array in [[head, bone.radius_head], [tail, bone.radius_tail]]:
			var ball := AABB(end[0], Vector3.ZERO).grow(end[1])
			_box = ball if _low == INF else _box.merge(ball)
			_low = minf(_low, ball.position.z)
			_high = maxf(_high, ball.end.z)
			_ends.append([end[0], end[1]])
		if i == plan.head:
			_high = maxf(_high, tail.z + _nose)
			_ends.append([tail + pose.basis.y.normalized() * _nose, 0.01])


# --- Trois couches sur un squelette ---


## Le shader du jeu, recopié avec la coupe. `solid` : corps plein, dont on voit la tranche.
func _sliced(source: Shader, solid: bool, before: String, after: String) -> Shader:
	var key := [source, solid, before, after]
	if _shaders.has(key):
		return _shaders[key]
	var code := source.code
	# Une inclusion relative ne se résout pas dans un shader sans fichier.
	var place := source.resource_path.get_base_dir()
	code = code.replace('#include "', '#include "%s/' % place).replace(place + "/res://", "res://")
	if solid:
		code = code.replace("cull_back", "cull_disabled")
	var at := code.find(OPEN)
	if at < 0:
		push_error("coupe : pas de fragment dans " + source.resource_path)
		return source
	var first := at + OPEN.length()
	var end := first
	var deep := 1
	while deep > 0:
		var letter := code[end]
		deep += int(letter == "{") - int(letter == "}")
		end += 1
	end -= 1
	var out := Shader.new()
	out.code = (
		code.substr(0, at)
		+ CUT_HEAD
		+ OPEN
		+ CUT_TEST
		+ (CUT_SOLID if solid else "")
		+ before
		+ code.substr(first, end - first)
		+ CUT_LINE
		+ after
		+ code.substr(end)
	)
	_shaders[key] = out
	return out


## La peau et tout ce qu'elle porte (paupières, duvet, organes, voiles) ; les globes vont avec la
## chair.
func _slice_skin() -> void:
	for node: GeometryInstance3D in _beast.find_children("*", "GeometryInstance3D", true, false):
		if node is CPUParticles3D:
			continue
		var paint := node.material_override as ShaderMaterial
		if paint == null:
			print("CORPS: ATTENTION, non coupé : ", node.get_path())
			continue
		if _outer.has(paint) or _inner.has(paint):
			continue
		var globe: bool = paint.shader == EYE and paint.get_shader_parameter("shell") != 1.0
		var whole := node == _beast._skin
		paint.shader = _sliced(paint.shader, whole, "", SKIN_FACE if whole else "")
		if globe:
			_inner.append(paint)
		else:
			_outer.append(paint)


func _hang_bones() -> void:
	_bones.attach(_beast._skeleton)
	_bones.grow(1.0)
	for piece in _bones.pieces:
		piece.node.set_instance_shader_parameter("fresh", 0.0)
	_bones._material.shader = _sliced(BONE, false, "", "")


## La peau une seconde fois, peinte en chair (`body_build.gd` `_dress_muscles`), sur le squelette
## qui marche.
func _hang_muscles(plan: RefCounted, eyes: Array, mouth: Vector4) -> void:
	_flesh.shader = _sliced(MUSCLE, true, CUT_END, FLESH_FACE)
	var heads := PackedVector3Array()
	var tails := PackedVector3Array()
	var rays := PackedFloat32Array()
	heads.resize(BONES)
	tails.resize(BONES)
	rays.resize(BONES)
	var of_ray: Dictionary = Job.ray_bones(plan)
	for i in mini(plan.bones.size(), BONES):
		heads[i] = plan.bones[i].head
		tails[i] = plan.bones[i].tail
		rays[i] = 1.0 if of_ray.has(i) else 0.0
	var orbits := PackedVector4Array()
	for eye: Dictionary in eyes:
		var at: Vector3 = eye["center"]
		orbits.append(Vector4(at.x, at.y, at.z, eye["radius"]))
	_flesh.set_shader_parameter("orbit_count", mini(orbits.size(), 8))
	orbits.resize(8)
	_flesh.set_shader_parameter("orbits", orbits)
	_flesh.set_shader_parameter("bone_head", heads)
	_flesh.set_shader_parameter("bone_tail", tails)
	_flesh.set_shader_parameter("bone_ray", rays)
	_flesh.set_shader_parameter("size", _size)
	_flesh.set_shader_parameter("mouth", mouth)
	# Entière : l'ordre de pousse (UV.y) n'est pas écrit dans cette maille.
	_flesh.set_shader_parameter("muscle_front", 1000.0)
	var skin: MeshInstance3D = _beast._skin
	_muscle.mesh = skin.mesh
	_muscle.skin = skin.skin
	_muscle.custom_aabb = skin.custom_aabb
	_muscle.material_override = _flesh
	_beast._skeleton.add_child(_muscle)
	_muscle.skeleton = _muscle.get_path_to(_beast._skeleton)


# --- La coupe ---


func _light_sheet() -> void:
	var paint := Shader.new()
	paint.code = SHEET
	var wide := _box.size.x * 2.2 + 0.15
	for node: MeshInstance3D in [_sheet, _trace]:
		var flat := QuadMesh.new()
		flat.size = Vector2(wide, _box.end.y * 1.22 if node == _sheet else _size * 0.10)
		node.mesh = flat
		var tint := ShaderMaterial.new()
		tint.shader = paint
		tint.set_shader_parameter("line", 0.0 if node == _sheet else 1.0)
		node.material_override = tint
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = _mode == "coupe"
		_studio.add_child(node)
	_trace.rotation.x = -PI * 0.5


## Places des deux coupes, peau puis chair, devant la bête (m).
func _places(u: float) -> Vector2:
	var long := _high - _low
	var apart := long * _number("ecart", 0.36)
	var at := lerpf(_low - long * 0.04, _high + long * 0.04 + apart, u)
	return Vector2(at, at - apart)


## `u` : avancée de la coupe, 0 (toute la peau) à 1 (plus que les os).
func _cut(u: float) -> void:
	var home := _home()
	var places := _places(u)
	var room := (_high - _low) * 0.04
	var light := 3.2
	match _mode:
		"peau":
			places = Vector2(-FAR, -FAR)
			light = 0.0
		"muscles":
			places = Vector2(FAR, -FAR)
			light = 0.0
		"os":
			places = Vector2(FAR, FAR)
			light = 0.0
	var fine := _size * 0.0036
	var skin_plane := Vector4(0.0, 0.0, 1.0, home.z + places.x)
	var flesh_plane := Vector4(0.0, 0.0, 1.0, home.z + places.y)
	var first := Vector4(LINE.x * light, LINE.y * light, LINE.z * light, fine)
	# La seconde coupe est plus discrète : une seule ligne mène l'œil.
	var second := Vector4(first.x * 0.22, first.y * 0.22, first.z * 0.22, fine)
	for paint in _outer:
		_place(paint, skin_plane, first, home)
	for paint in _inner:
		_place(paint, flesh_plane, second, home)
	_place(_flesh, flesh_plane, second, home)
	_flesh.set_shader_parameter("cut_end", home.z + places.x)
	# Les os s'arrêtent dans la tranche des muscles, à un cheveu.
	var hold := Vector4(0.0, 0.0, -1.0, -(home.z + places.y + _size * 0.004))
	_place(_bones._material, hold, Vector4(0.0, 0.0, 0.0, fine), home)
	var there := smoothstep(_low - room, _low + room, places.x)
	there *= 1.0 - smoothstep(_high - room, _high + room, places.x)
	var veil := there * _number("nappe", 1.0)
	var middle := _box.get_center().x
	_sheet.position = home + Vector3(middle, _box.end.y * 0.55, places.x)
	_trace.position = home + Vector3(middle, 0.001, places.x)
	(_sheet.material_override as ShaderMaterial).set_shader_parameter("force", veil * 0.035)
	(_trace.material_override as ShaderMaterial).set_shader_parameter("force", veil * 0.45)


func _place(paint: ShaderMaterial, plane: Vector4, glow: Vector4, home: Vector3) -> void:
	paint.set_shader_parameter("cut_at", plane)
	paint.set_shader_parameter("cut_glow", glow)
	paint.set_shader_parameter("cut_home", home)


func _look(i: int) -> void:
	var at: float = _studio._paced(float(i), -40.0, 540.0)
	var moved := _home()
	for axis in 3:
		moved[axis] += _studio.along(_rail, 7 + axis, at, false)
	_studio.look(_rail, float(i), -40.0, 540.0, moved)


## Une clé de `RAIL` en clé du studio : la bête, sur tout un cycle de marche, tient dans l'image et
## en prend la part demandée. Suit le déplacement du point visé (x, y, z).
func _framed(key: Array) -> Array:
	var back: Vector3 = _studio.direction(key[1], key[2])
	var side := Vector3.UP.cross(back).normalized()
	var up := back.cross(side)
	var tall := tan(deg_to_rad(LENS) * 0.5)
	var wide := tall * 16.0 / 9.0
	var target := _box.get_center()
	var far := _box.size.length() / tall
	var low := Vector2.ZERO
	var high := Vector2.ZERO
	for turn in 40:
		low = Vector2(INF, INF)
		high = -low
		for end: Array in _ends:
			var off: Vector3 = end[0] - target
			var deep := maxf(far - off.dot(back), 0.05)
			var spot := Vector2(off.dot(side), off.dot(up)) / deep
			var fat: Vector2 = Vector2.ONE * (end[1] / deep)
			low = low.min(spot - fat)
			high = high.max(spot + fat)
		var middle := (low + high) * 0.5
		target += (side * middle.x + up * (middle.y - RAISED * 2.0 * tall)) * far
		var need := (high.x - low.x) / (2.0 * wide * _number("large", 0.68))
		far *= clampf(maxf(need, (high.y - low.y) / (2.0 * tall * TALL)), 0.7, 1.4)
	print(
		(
			"CORPS: cadre, azimut %.0f : %.0f %% de la largeur, %.0f %% de la hauteur, recul %.2f m"
			% [key[1], (high.x - low.x) / wide * 50.0, (high.y - low.y) / tall * 50.0, far]
		)
	)
	var shift := target - _box.get_center()
	return [
		key[0],
		key[1],
		key[2],
		far * tall / (_box.size.length() * 0.5),
		0.0,
		0.0,
		LENS,
		shift.x,
		shift.y,
		shift.z
	]


## Où est la coupe dans l'image (part de la largeur) : sert à la refaire au montage avec la réserve.
func _tell(i: int) -> void:
	var camera: Camera3D = _studio.camera
	var wide := root.get_visible_rect().size.x
	var places := _places(_swept(i))
	var seen := []
	for z: float in [places.x, places.y]:
		var spot := _home() + Vector3(_box.position.x, _box.end.y * 0.5, z)
		seen.append(camera.unproject_position(spot).x / wide)
	print(
		(
			"CORPS: %.2f s, coupe peau à %.3f de l'image, chair à %.3f, vitesse %.2f m/s"
			% [i / 60.0, seen[0], seen[1], _beast.motor.speed]
		)
	)
