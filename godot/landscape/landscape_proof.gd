extends Node3D
## Preuve de rendu : un méandre en fin de journée, quelques millénaires après nous.
## Arguments après `--` : `--quality=0..3`, `--shots=dossier` (trois captures puis sortie).
## Essais de météo : 7 sec, 8 pluie, 9 neige, 0 vent et crue ; ou `--weather=pluie`.
## Chargement : seule dans l'arbre, la scène se construit d'un bloc. Un parent qui a un écran de
## chargement pose `deferred_build = true` AVANT `add_child`, puis appelle `build_steps(loader)`.
## Touches : 1 à 4 pour la qualité, + et - (ou Page haut et bas) pour la taille, Échap pour libérer la souris.

const GpuBake := preload("gpu_bake.gd")
const Ground := preload("ground.gd")
const Cover := preload("cover.gd")
const Remains := preload("remains.gd")
const Walker := preload("walker.gd")
const Trail := preload("trail.gd")
const DetailLayers := preload("detail_layers.gd")
const ContactShadows := preload("contact_shadows.gd")
const Bench := preload("bench.gd")
const River := preload("river.gd")
const Undergrowth := preload("undergrowth.gd")
const WeatherHook := preload("weather_hook.gd")
const Splash := preload("splash.gd")
const Place := preload("place.gd")
const Shelter := preload("shelter.gd")
const Features := preload("features.gd")
const Grade := preload("grade.gd")
const Lens := preload("lens.gd")
const Optics := preload("optics.gd")
const SkyBake := preload("sky_bake.gd")
const DiveVeil := preload("dive_veil.gd")

const SUN_HEIGHT := 14.0
const SUN_TURN := 56.0
## Brume d'air par temps clair : le relief lointain prend la couleur du ciel.
const AIR_DENSITY := 0.00036
## Force du reflet direct de l'astre sur l'eau : soleil de jour, soleil rasant, lune. Au-delà,
## le jour, la traînée devient une plaque blanche qui efface vaguelettes et reflets.
const GLINT := Vector3(0.17, 0.34, 0.55)
## Halo des hautes lumières : force, et part de chaque étage de flou, du plus fin au plus large.
const GLOW := 0.38
const GLOW_LEVELS := [0.0, 0.6, 1.0, 0.8, 0.5, 0.35, 0.2]
## Humeurs de la chasseuse qui valent danger (`core_sim::shore::Mood`), et secondes que l'image met
## à s'éclaircir, puis à reprendre son flou de bougé.
const WARNS := 3
const CHARGES := 4
const ALARM_RISE := 0.2
const ALARM_FALL := 1.5
## Ce que la nuit dit au ciel et que l'eau doit aussi savoir pour le refléter.
const SKY_SHARED := [
	"night", "night_gain", "moon_dir", "aurora", "shower", "radiant", "star_from", "star_to",
	"star_age",
]

const PROFILES := [
	{"name": "bas", "lod_px": 2.0, "blade_lod": true, "litter_lod": true, "plant_shade": 10.0, "grass_shade": 11.0, "prop_shade": 10.0, "far_cells": 64, "ground_proxy": true, "river_lod": true, "shadow_proxy": true, "caster_min": 0.18, "contact": false, "scale": 0.5, "sdfgi": false, "ssil": false, "ssao": false, "fog": false, "shadow": 2048, "reach": 110.0, "density": 0.40, "spread": 0.65, "blades": false, "rays": 0, "dof": false, "motion_blur": false, "glow": true, "flare": false, "ground_relief": false, "hex_tiling": false, "sky_reflection": false, "tint": false, "vignette": false, "grain": false, "fringe": false},
	{"name": "moyen", "lod_px": 1.5, "blade_lod": true, "litter_lod": true, "plant_shade": 12.0, "grass_shade": 12.0, "prop_shade": 12.0, "far_cells": 64, "ground_proxy": true, "river_lod": true, "shadow_proxy": true, "caster_min": 0.18, "contact": true, "scale": 0.59, "sdfgi": false, "ssil": false, "ssao": true, "fog": true, "shadow": 2048, "reach": 150.0, "density": 0.65, "spread": 0.8, "blades": false, "rays": 14, "dof": false, "motion_blur": false, "glow": true, "flare": false, "ground_relief": false, "hex_tiling": true, "sky_reflection": true, "tint": true, "vignette": true, "grain": true, "fringe": false},
	{"name": "eleve", "lod_px": 1.5, "blade_lod": true, "litter_lod": true, "plant_shade": 16.0, "grass_shade": 11.5, "prop_shade": 14.0, "far_cells": 64, "ground_proxy": true, "river_lod": true, "shadow_proxy": true, "caster_min": 0.18, "contact": true, "scale": 0.67, "sdfgi": true, "ssil": false, "ssao": true, "fog": true, "shadow": 4096, "reach": 190.0, "density": 0.85, "spread": 1.0, "blades": true, "rays": 22, "dof": true, "motion_blur": true, "glow": true, "flare": true, "ground_relief": true, "hex_tiling": true, "sky_reflection": true, "tint": true, "vignette": true, "grain": true, "fringe": true},
	{"name": "ultra", "lod_px": 1.0, "blade_lod": false, "litter_lod": false, "plant_shade": 0.0, "grass_shade": 17.0, "prop_shade": 45.0, "far_cells": 128, "ground_proxy": false, "river_lod": false, "shadow_proxy": false, "caster_min": 0.12, "contact": true, "scale": 1.0, "sdfgi": true, "ssil": true, "ssao": true, "fog": true, "shadow": 8192, "reach": 240.0, "density": 1.0, "spread": 1.25, "blades": true, "rays": 32, "dof": true, "motion_blur": true, "glow": true, "flare": true, "ground_relief": true, "hex_tiling": true, "sky_reflection": true, "tint": true, "vignette": true, "grain": true, "fringe": true},
]

## Les clés de `PROFILES` que le joueur peut régler une à une (`VideoSettings.value`), dans
## l'ordre d'affichage. `type` : bool, int ou float ; bornes `min`/`max`/`step` ou `choices`.
## Facultatif : `names` (libellé de chaque valeur de `choices`, dans le même ordre) et `suffix`
## (unité ; « % » : la valeur est une part, à multiplier par 100).
const OPTIONS := [
	{"key": "shadow", "label": "Finesse des ombres", "type": "int", "choices": [2048, 4096, 8192], "names": ["Normales", "Fines", "Très fines"], "suffix": "px"},
	{"key": "reach", "label": "Portée des ombres", "type": "float", "min": 80.0, "max": 300.0, "step": 10.0, "suffix": "m"},
	{"key": "contact", "label": "Ombres de contact", "type": "bool"},
	{"key": "ssao", "label": "Ombrage des creux", "type": "bool"},
	{"key": "sdfgi", "label": "Lumière rebondie", "type": "bool"},
	{"key": "ssil", "label": "Lumière indirecte proche", "type": "bool"},
	{"key": "fog", "label": "Brume en volume", "type": "bool"},
	{"key": "density", "label": "Densité de l'herbe", "type": "float", "min": 0.25, "max": 1.0, "step": 0.05, "suffix": "%"},
	{"key": "spread", "label": "Portée de l'herbe", "type": "float", "min": 0.5, "max": 1.35, "step": 0.05, "suffix": "%"},
	{"key": "blades", "label": "Ombres de l'herbe", "type": "bool"},
	{"key": "hex_tiling", "label": "Sol sans motifs répétés", "type": "bool"},
	{"key": "ground_relief", "label": "Relief du sol de près", "type": "bool"},
	{"key": "rays", "label": "Reflets du paysage dans l'eau", "type": "int", "choices": [0, 14, 22, 32], "names": ["Aucun", "Légers", "Fins", "Très fins"]},
	{"key": "sky_reflection", "label": "Ciel reflété dans l'eau", "type": "bool"},
	{"key": "dof", "label": "Profondeur de champ", "type": "bool"},
	{"key": "motion_blur", "label": "Flou de mouvement", "type": "bool"},
	{"key": "glow", "label": "Halo des lumières", "type": "bool"},
	{"key": "flare", "label": "Reflets du soleil dans l'objectif", "type": "bool"},
	{"key": "tint", "label": "Teinte selon l'heure", "type": "bool"},
	{"key": "vignette", "label": "Bords assombris", "type": "bool"},
	{"key": "grain", "label": "Grain de l'image", "type": "bool"},
	{"key": "fringe", "label": "Franges colorées au bord", "type": "bool"},
]

## Clés de `PROFILES` qui ne règlent que la quantité de géométrie (docs/monde/triangles-de-la-rive.md).
const GEOMETRY_KEYS := ["lod_px", "blade_lod", "litter_lod", "plant_shade", "grass_shade", "prop_shade", "far_cells", "ground_proxy", "river_lod", "shadow_proxy", "caster_min"]

## Étapes de construction, dans l'ordre : identifiant, libellé, poids (dixièmes de seconde), méthode.
const STAGES := [
	[&"shore.matter", "Les matières", 4.0, &"_stage_matter"],
	[&"shore.ground", "Le relief", 11.0, &"_stage_ground"],
	[&"shore.rocks", "Les roches et les ruines", 19.0, &"_stage_rocks"],
	[&"shore.clouds", "Le ciel", 1.0, &"_stage_clouds"],
	[&"shore.trees", "L'herbe et les arbres", 18.0, &"_stage_cover"],
	[&"shore.water", "La lumière et l'eau", 2.0, &"_stage_water"],
	[&"shore.place", "Le lieu", 9.0, &"_stage_features"],
	[&"shore.river", "La rivière", 3.0, &"_stage_river"],
	[&"shore.undergrowth", "Le sous-bois", 4.0, &"_stage_undergrowth"],
	[&"shore.weather", "Le temps qu'il fait", 4.0, &"_stage_weather"],
]

## Vrai : `_ready` ne construit rien, le parent appellera `build_steps`. À poser avant `add_child`.
var deferred_build := false
var ground: Node3D
var _cover: Node3D
var _remains: Node3D
var _features: Node3D
var walker: Node3D
var layers := DetailLayers.new()
var trail: Node
var _skin: ShaderMaterial
var _contact: CompositorEffect
var _profile: Dictionary
var _water: ShaderMaterial
var _environment: Environment
var _sun: DirectionalLight3D
var _lens: CameraAttributesPractical
## Mise au point : règle `_lens` à chaque image.
var _focus: Lens
## De 0 à 1 : un danger est déclaré ; le flou de bougé s'efface, la bête reste nette.
var _alarm := 0.0
## Chemins des pixels et soleil visible, pour la passe d'image.
var _optics: Optics
## Le voile des pixels mouillés quand l'œil passe la surface ; éteint, et réglé par `world/open_dive.gd`.
var _dive_veil: DiveVeil
var _grade: Grade
## `--grain=0`, `--vignette=0`, `--tint=0` : captures sans la passe d'image.
var _muted := PackedStringArray()
var _shots := ""
var _views: Array = []
var _only := ""
var river: Node3D
var undergrowth: Node3D
var weather: Node
var _splash: Node3D
var _dome: ShaderMaterial
var _sky_bake: SkyBake
var _haze: ShaderMaterial
var _weather := "sec"
## Gardés d'une étape de construction à l'autre.
var _bake: RefCounted
var _solids: Array = []
var _plants: Array = []
var _clouds: ImageTexture
var _quality := 2
var _measured := PackedStringArray()
var _started := 0
var _start := 0.0
## Pas de calcul GPU (sans fenêtre) : les étapes suivantes ne font rien.
var _blind := false
var _hex := true
var _den: Node3D


func _ready() -> void:
	if deferred_build:
		return
	# D'un bloc : aucune étape n'attend, sauf les imposteurs du couvert (deux images).
	for stage: Array in STAGES:
		await _run_stage(null, stage[3])


## Construction par étapes pour un écran de chargement (`deferred_build` posé avant `add_child`).
## `is_built()` / `_profile` ne deviennent vrais qu'à la dernière étape.
func build_steps(loader: BakeLoader) -> void:
	if not deferred_build:
		push_error("LANDSCAPE: build_steps needs deferred_build set before add_child")
		return
	for stage: Array in STAGES:
		loader.add_step(stage[0], stage[1], stage[2], _run_stage.bind(stage[3]))


## `step` est nul quand la scène se construit seule.
func _run_stage(step: BakeStep, method: StringName) -> void:
	if not _blind:
		await call(method, step)


## Rend la main le temps d'une image, à l'intérieur d'une étape ; sans effet hors chargement.
func _breathe(step: BakeStep) -> void:
	if step != null:
		step.advance()
		await get_tree().process_frame


func _read_arguments() -> void:
	_quality = -1
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--quality="):
			_quality = clampi(int(argument.trim_prefix("--quality=")), 0, 3)
		elif argument.begins_with("--shots="):
			_shots = argument.trim_prefix("--shots=")
		elif argument.begins_with("--scale="):
			layers.set_scale(float(argument.trim_prefix("--scale=")))
		elif argument.begins_with("--only="):
			_only = argument.trim_prefix("--only=")
		elif argument.begins_with("--weather="):
			_weather = argument.trim_prefix("--weather=")
		elif argument in ["--grain=0", "--vignette=0", "--tint=0"]:
			_muted.append(argument.trim_prefix("--").trim_suffix("=0"))
		elif argument.begins_with("--off="):
			# Banc : `--off=trace_relief,contact,tint,vignette,grain` coupe ces effets un à un.
			_muted.append_array(argument.trim_prefix("--off=").split(","))
		elif argument.begins_with("--bench="):
			_measured = argument.trim_prefix("--bench=").split(",")
	if _quality < 0:
		_quality = VideoSettings.preset_index()


func _elapsed() -> int:
	return Time.get_ticks_msec() - _started


func _stage_matter(step: BakeStep) -> void:
	_read_arguments()
	_started = Time.get_ticks_msec()
	Place.choose(_find_site())
	print("LANDSCAPE: place %s" % Place.id)
	# Les globaux de la météo avant tout shader qui les lit.
	WeatherHook.ensure()
	_bake = GpuBake.new()
	if not _bake.is_ready():
		print("LANDSCAPE: no compute device (headless?), nothing to draw")
		_blind = true
		return
	if step != null:
		step.set_total(2)
	_solids = _bake.texture_arrays(0, 9, 1024, "mat", [0, 2, 3, 4, 5, 7])
	await _breathe(step)
	_plants = _bake.texture_arrays(16, 6, 1024, "leaf", [0, 1, 2, 3, 4, 5])
	print("LANDSCAPE: textures %d ms" % _elapsed())


func _stage_ground(step: BakeStep) -> void:
	ground = Ground.new()
	add_child(ground)
	ground.mounds = Remains.mounds()
	trail = Trail.new()
	add_child(trail)
	var pause := Callable()
	if step != null:
		step.set_total(4)
		pause = _breathe.bind(step)
	await ground.build(_bake, _solids[0], _solids[1], pause)
	print("LANDSCAPE: ground %d ms" % _elapsed())


func _stage_rocks(_step: BakeStep) -> void:
	_remains = Remains.new()
	add_child(_remains)
	_remains.setup(ground, _solids[0], _solids[1])
	for material: ShaderMaterial in [ground.near_material, ground.far_material]:
		material.set_shader_parameter("dice", _remains.dice())
	await _remains.build(_bake, _plants[0], _plants[1])
	print("LANDSCAPE: solids %d ms" % _elapsed())


func _stage_clouds(_step: BakeStep) -> void:
	var toward := Basis.from_euler(Vector3(deg_to_rad(-SUN_HEIGHT), PI + deg_to_rad(SUN_TURN), 0.0)).z
	_clouds = _bake.clouds(1536, toward, _soft_clouds())
	print("LANDSCAPE: clouds %d ms" % _elapsed())
	_bake.dispose()
	_bake = null


## La rive garde sa voûte ; le monde ouvert prend la sienne (`docs/systemes/nuages.md`).
func _soft_clouds() -> bool:
	return false


func _stage_cover(_step: BakeStep) -> void:
	_cover = Cover.new()
	add_child(_cover)
	await _cover.build(ground, trail, _plants[0], _plants[1], _remains.material(7, 0.8, 0.45, 0.0, 0.25, 0.8))
	print("LANDSCAPE: cover %d ms" % _elapsed())


func _stage_water(step: BakeStep) -> void:
	var skin := ShaderMaterial.new()
	skin.shader = load("res://landscape/shaders/creature.gdshader")
	skin.set_shader_parameter("layers", _solids[0])
	skin.set_shader_parameter("layer_detail", _solids[1])
	_skin = skin
	walker = Walker.new()
	add_child(walker)
	walker.setup(ground, _remains.blockers, skin)
	walker.trail = trail
	# Entre deux étapes, la doublure ne bouge pas tant qu'elle n'est pas posée.
	if step != null:
		walker.process_mode = Node.PROCESS_MODE_DISABLED
	_light(_clouds)
	_add_water(_solids[0], _solids[1])


func _stage_features(_step: BakeStep) -> void:
	_features = Features.new()
	add_child(_features)
	await _features.build(self)


func _stage_river(_step: BakeStep) -> void:
	_start = ground.river_x(1.0) + ground.river_half(1.0) + 2.4
	river = River.new()
	add_child(river)
	await river.build(ground, _remains.rocks, _remains.material(2, 1.4, 0.3, 0.2, 0.03, 0.9))
	_water.set_shader_parameter("flow_map", river.texture)


func _stage_undergrowth(_step: BakeStep) -> void:
	undergrowth = Undergrowth.new()
	add_child(undergrowth)
	await undergrowth.build(ground, _cover, _remains, Vector2(_start, 1.0))
	print("LANDSCAPE: river and undergrowth %d ms, %d edibles" % [_elapsed(), undergrowth.edibles.size()])


func _stage_weather(_step: BakeStep) -> void:
	weather = WeatherHook.new()
	add_child(weather)
	weather.changed.connect(_on_weather)
	_splash = Splash.new()
	_splash.trail = trail
	add_child(_splash)
	walker.entered_water.connect(splash)
	# La pluie et la neige qui tombent viennent du module météo ; le ciel et le soleil restent ceux d'ici.
	var falling: Node3D = load("res://weather/weather_director.tscn").instantiate()
	falling.site = "marais_affaisse"
	falling.automatic = false
	add_child(falling)
	falling.set_ground(ground.height, Vector2(_start, 1.0), 96.0)
	weather.sky = falling
	walker.process_mode = Node.PROCESS_MODE_INHERIT
	walker.place(_start, 1.0, 0.12)
	set_quality(_quality)
	set_creature_scale(layers.scale)
	weather.apply(_weather)
	var riffle := Vector3(ground.river_x(1.5), ground.water_y(1.5) - 0.05, 1.5)
	print("LANDSCAPE: flow_at riffle %s" % flow_at(riffle))
	print("LANDSCAPE: ready %d ms, quality %s" % [_elapsed(), PROFILES[_quality].name])
	if not _shots.is_empty():
		_begin_shots()
	elif not _measured.is_empty():
		var bench := Bench.new()
		bench.proof = self
		bench.profiles = _measured
		add_child(bench)


func _exit_tree() -> void:
	if _bake != null:
		_bake.dispose()
		_bake = null
	RenderingServer.gi_set_use_half_resolution(ProjectSettings.get_setting("rendering/global_illumination/gi/use_half_resolution", false))


## Le lieu de naissance : donné par la rive qui nous porte, sinon par `--site=<id>`.
func _find_site() -> StringName:
	var parent := get_parent()
	var given: Variant = parent.get("state") if parent != null else null
	if given is Dictionary and str(given.get("site", "")) != "":
		return StringName(given["site"])
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--site="):
			return StringName(argument.trim_prefix("--site="))
	return Place.FALLBACK


## Le gîte propre au lieu : `den.gd` ne pose alors pas sa dalle.
func build_shelter(den: Node3D) -> bool:
	Shelter.build(self, den)
	_den = den
	# La pluie et la neige s'arrêtent au toit.
	var roofed := Shelter.cover(den)
	ground.near_material.set_shader_parameter("shelter", roofed)
	if weather != null and weather.sky != null:
		weather.sky.renderer.set_shelter(roofed)
	if not _hex:
		_tile_hex(den)
	return true


func set_quality(index: int) -> void:
	# Le préréglage, puis ce que le joueur a réglé lui-même. La netteté de la 3D (`scale`) ne
	# vient plus d'ici : c'est un réglage à part de `VideoSettings`.
	var profile: Dictionary = PROFILES[index].duplicate()
	for option: Dictionary in OPTIONS:
		var key: String = option.key
		if VideoSettings.has(key):
			profile[key] = type_convert(VideoSettings.value(key, profile[key]), typeof(profile[key]))
	VideoSettings.apply(get_viewport())
	RenderingServer.gi_set_use_half_resolution(index < 3)
	if _hex != profile.hex_tiling:
		_hex = profile.hex_tiling
		_tile_hex(self)
		if is_instance_valid(_den):
			_tile_hex(_den)
	RenderingServer.directional_shadow_atlas_set_size(profile.shadow, true)
	_sun.directional_shadow_max_distance = profile.reach
	_environment.sdfgi_enabled = profile.sdfgi
	_environment.ssil_enabled = profile.ssil
	_environment.ssao_enabled = profile.ssao
	_environment.volumetric_fog_enabled = profile.fog
	_environment.glow_enabled = profile.glow and not "glow" in _muted
	_focus.enabled = profile.dof and not "dof" in _muted
	# Les ombres de contact du moteur sont actives au projet : la clé les coupe sur le soleil.
	_sun.shadow_contact_shadows_allow = profile.contact and not "contact" in _muted
	for key: String in ["tint", "vignette", "grain", "fringe", "motion_blur", "flare"]:
		_grade.set(key, profile[key] and not key in _muted)
	_grade.taps = 14 if index >= 3 else 9
	_grade.refresh()
	_water.set_shader_parameter("reflection_steps", profile.rays)
	_water.set_shader_parameter("sky_reflection", 1.0 if profile.sky_reflection else 0.0)
	_cover.set_quality(profile.density, profile.spread, profile.blades)
	_profile = profile
	_apply_ground_relief()
	apply_geometry(profile)
	# Les ombres de contact du moteur (4.8) remplacent la passe maison quand le réglage de projet est actif.
	_contact.enabled = profile.contact and not ProjectSettings.get_setting("rendering/lights_and_shadows/contact_shadow/enabled", false)
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if index >= 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_split_1 = 0.035 if index >= 2 else 0.12
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_LOW if index < 2 else RenderingServer.ENV_SSAO_QUALITY_MEDIUM, true, 0.5, 2, 50.0, 300.0)
	RenderingServer.environment_set_sdfgi_ray_count(RenderingServer.ENV_SDFGI_RAY_COUNT_8 if index < 3 else RenderingServer.ENV_SDFGI_RAY_COUNT_16)
	RenderingServer.environment_set_sdfgi_frames_to_update_light(RenderingServer.ENV_SDFGI_UPDATE_LIGHT_IN_8_FRAMES)
	_reach_changed()


## La part géométrique d'un profil : niveaux de détail, maillages allégés, doubles d'ombre.
func apply_geometry(profile: Dictionary) -> void:
	get_viewport().mesh_lod_threshold = profile.lod_px
	_cover.set_geometry(profile.blade_lod, profile.litter_lod, profile.plant_shade, profile.grass_shade)
	undergrowth.set_geometry(profile.prop_shade)
	ground.set_geometry(profile.far_cells, profile.ground_proxy)
	river.set_geometry(not profile.river_lod, 0.5 if profile.river_lod else 1.0)
	_remains.set_geometry(profile.shadow_proxy, profile.caster_min)
	_features.set_geometry(profile.shadow_proxy)


## Relit tous les réglages vidéo du joueur (le menu l'appelle après un changement).
func apply_video() -> void:
	if not _profile.is_empty():
		set_quality(VideoSettings.preset_index())


## Pose `hex_tiling` sur les matières du sol et des pierres déjà en place sous `root`.
func _tile_hex(root: Node) -> void:
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		var materials: Array = [node.material_override]
		var mesh: Mesh = null
		if node is MeshInstance3D:
			mesh = node.mesh
		elif node is MultiMeshInstance3D and node.multimesh != null:
			mesh = node.multimesh.mesh
		if mesh != null:
			for surface in mesh.get_surface_count():
				materials.append(mesh.surface_get_material(surface))
				if node is MeshInstance3D and node.mesh != null:
					materials.append(node.get_surface_override_material(surface))
		for material in materials:
			if material is ShaderMaterial and material.shader != null and material.shader.resource_path.get_file() in ["terrain.gdshader", "terrain_salt.gdshader", "solid.gdshader", "ruin.gdshader", "rust.gdshader"]:
				material.set_shader_parameter("hex_tiling", _hex)


## Taille de la créature, de 0 (6 cm) à 1 (12 m) : allume, éclaircit ou éteint les couches de détail.
func set_creature_scale(value: float) -> void:
	layers.set_scale(value)
	# L'occlusion garde la taille des creux que le regard distingue.
	_environment.ssao_radius = clampf(0.6 * layers.ratio, 0.15, 1.6)
	walker.set_ratio(layers.ratio)
	_cover.set_scale_factor(layers)
	undergrowth.set_scale_factor(layers)
	ground.show_distant(layers.alive("relief"))
	trail.active = layers.alive("prints")
	ground.near_material.set_shader_parameter("fine_grain", layers.weight("grain"))
	ground.near_material.set_shader_parameter("trace_relief", not "trace_relief" in _muted)
	_apply_ground_relief()
	_contact.reach = clampf(0.22 * layers.ratio, 0.04, 0.8)
	_reach_changed()
	print("LANDSCAPE: scale %.2f, %.2f m, layers %s" % [layers.scale, layers.length, " ".join(layers.names())])


func _apply_ground_relief() -> void:
	var wanted: bool = _profile.get("ground_relief", true) and not "ground_relief" in _muted
	ground.near_material.set_shader_parameter("ground_relief", wanted)
	for material: ShaderMaterial in [ground.near_material, ground.far_material]:
		material.set_shader_parameter("rich_ground", _profile.name == "ultra")


func _reach_changed() -> void:
	ground.near_material.set_shader_parameter("grass_reach", 165.0 * _profile.spread * layers.stretch)
	_sun.directional_shadow_max_distance = _profile.reach * layers.stretch


func _unhandled_key_input(event: InputEvent) -> void:
	if not _profile.is_empty() and event.is_pressed() and not event.is_echo():
		var index: int = event.keycode - KEY_1
		if index >= 0 and index < PROFILES.size():
			set_quality(index)
		elif event.keycode in [KEY_EQUAL, KEY_KP_ADD, KEY_PAGEUP]:
			set_creature_scale(layers.scale + 0.1)
		elif event.keycode in [KEY_MINUS, KEY_KP_SUBTRACT, KEY_PAGEDOWN, KEY_6]:
			set_creature_scale(layers.scale - 0.1)


func _process(delta: float) -> void:
	if walker == null or _profile.is_empty():
		return
	var at: Vector3 = walker.global_position
	var subject := _subject()
	var menace := _menace()
	_alarm = move_toward(_alarm, 0.0 if menace == null else 1.0, delta / (ALARM_FALL if menace == null else ALARM_RISE))
	_optics.steady = _alarm
	_focus.alarm = _alarm
	_focus.threat = _middle(menace if menace != null else _of_shore("hunter"))
	_focus.follow(walker.camera, Vector3(subject.x, subject.y, subject.z), subject.w, delta)
	_grade.subject = subject
	var eye: Vector3 = walker.camera.global_position
	_grade.sunk = eye.y < ground.water_y(eye.z) + river.rise
	_cover.clear = clampf(0.45 * layers.ratio, 0.10, 0.8)
	_cover.follow(walker.camera.global_position)
	_haze.set_shader_parameter("eye", walker.camera.global_position)
	for key: String in SKY_SHARED:
		var value: Variant = _dome.get_shader_parameter(key)
		if value != null:
			_water.set_shader_parameter(key, value)
	# D'autres écrivent le soleil du ciel directement (shore/day_light.gd) : on le relit ici.
	var toward: Variant = _dome.get_shader_parameter("sun_dir")
	if toward != null:
		_sky_bake.follow(toward)
	var night: Variant = _dome.get_shader_parameter("night")
	_focus.night = float(night) if night != null else 0.0
	var high := rad_to_deg(asin(clampf(_grade.sun_way().y, -1.0, 1.0)))
	var by_day := lerpf(GLINT.y, GLINT.x, smoothstep(3.0, 14.0, high))
	_water.set_shader_parameter("glint_gain", lerpf(by_day, GLINT.z, float(night) if night != null else 0.0))
	undergrowth.follow(walker.camera.global_position)
	trail.advance(Vector2(at.x, at.z), clampf(20.0 * layers.ratio, 5.0, 120.0), delta)
	ground.near_material.set_shader_parameter("walker", Vector4(at.x, at.y, at.z, 0.24 * layers.ratio))


## Milieu du corps du joueur et sa plus grande dimension (w, ailes ouvertes en vol) : la créature de la rive qui nous
## porte si elle en a une, sinon la doublure.
func _subject() -> Vector4:
	var parent := get_parent()
	var player: Variant = parent.get("player") if parent != null else null
	if player is Node3D and player.has_method("span") and player.get("rig") != null and not player.rig.pose.is_empty():
		var at: Vector3 = player.rig.pose[0].origin
		var wide: float = player.span() if player.motor.flying else 0.0
		return Vector4(at.x, at.y, at.z, maxf(wide, layers.length))
	var spot: Vector3 = walker.global_position + Vector3.UP * 0.22 * layers.ratio
	return Vector4(spot.x, spot.y, spot.z, layers.length)


## Le corps qui menace en ce moment : la bête embusquée qui annonce ou frappe, sinon la chasseuse
## qui avertit ou charge ; aucun hors danger. Même lecture que la flèche du HUD (`shore_stage.gd`).
func _menace() -> Node3D:
	if _of_shore("_finished") == true:
		return null
	var cast: Variant = _of_shore("_cast")
	if cast is Node and cast.has_method("striking"):
		var beast: Node3D = cast.body_of(cast.striking())
		if beast != null:
			return beast
	var now: Variant = _of_shore("now")
	return _of_shore("hunter") if now is Dictionary and now.get("mood", 0) in [WARNS, CHARGES] else null


## Ce que la scène qui porte le paysage sait, null si elle ne le sait pas.
func _of_shore(what: String) -> Variant:
	var parent := get_parent()
	return parent.get(what) if parent != null else null


## Milieu d'un corps visible, infini sinon.
func _middle(body: Variant) -> Vector3:
	if body is Node3D and body.get("rig") != null and body.is_visible_in_tree() and not body.rig.pose.is_empty():
		return body.rig.pose[0].origin
	return Vector3.INF


## Quelque chose entre dans l'eau : `at` sur la surface, `force` de 0 (un pas) à 1 (un plongeon).
func splash(at: Vector3, force: float) -> void:
	_splash.burst(at + Vector3.UP * (river.rise if river != null else 0.0), force)


## À appeler pendant la chauffe des shaders : rend le nombre de matières confiées à `warmup`.
func warm_splash(warmup: Node) -> int:
	return _splash.warm(warmup)


## Vitesse de l'eau au point donné, pour la créature qui sera emportée.
func flow_at(at: Vector3) -> Vector3:
	return river.flow_at(at) if river != null else Vector3.ZERO


## Lumière et air sous le temps d'essai ; les matières, elles, lisent les globaux.
func _on_weather(values: Dictionary) -> void:
	var cloud: float = values.wx_cloud
	var rain: float = values.wx_rain
	var snow: float = values.wx_snow
	river.rise = values.wx_river
	_sun.light_energy = 4.4 * float(Place.get_value("power")) * (1.0 - 0.80 * cloud)
	_sun.light_color = Color(1.0, 0.70, 0.38).linear_to_srgb().lerp(Color(0.86, 0.90, 1.0), cloud) * (Place.get_value("sun") as Color)
	var haze: float = Place.get_value("haze")
	var air: Color = Place.get_value("fog")
	_environment.fog_density = AIR_DENSITY + haze + 0.0028 * rain + 0.0012 * snow
	_environment.fog_light_color = air.lerp(air * Color(0.82, 0.83, 0.85), cloud)
	_environment.ambient_light_energy = 1.0 + 0.25 * cloud - 0.2 * snow
	_contact.power = 0.35 * (1.0 - 0.6 * cloud)
	_grade.cloud = cloud
	# Le ciel d'ambiance est recalculé.
	_dome.set_shader_parameter("sun_dir", _sun.global_basis.z)


func _light(clouds: ImageTexture) -> void:
	_sun = DirectionalLight3D.new()
	_sun.rotation = Vector3(deg_to_rad(-SUN_HEIGHT), PI + deg_to_rad(SUN_TURN), 0.0)
	# Teinte et force tirées de la transmission du ciel à cette hauteur (atmosphere.gdshaderinc).
	_sun.light_color = Color(1.0, 0.70, 0.38).linear_to_srgb() * (Place.get_value("sun") as Color)
	_sun.light_energy = 4.4 * float(Place.get_value("power"))
	_sun.light_angular_distance = 0.53
	_sun.light_volumetric_fog_energy = 0.8
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_sun.directional_shadow_split_1 = 0.035
	_sun.directional_shadow_split_2 = 0.12
	_sun.directional_shadow_split_3 = 0.36
	_sun.directional_shadow_blend_splits = true
	_sun.shadow_bias = 0.03
	_sun.shadow_normal_bias = 1.0
	_sun.shadow_blur = 0.8
	add_child(_sun)
	var toward := _sun.global_basis.z
	var dome := ShaderMaterial.new()
	dome.shader = load("res://landscape/shaders/sky.gdshader")
	_dome = dome
	dome.set_shader_parameter("site_sky", Place.get_value("sky"))
	dome.set_shader_parameter("sun_dir", toward)
	dome.set_shader_parameter("dome", clouds)
	# L'atmosphère est cuite dans deux petites cartes, refaites quand le soleil change de hauteur.
	_sky_bake = SkyBake.new()
	_sky_bake.bind(dome)
	_sky_bake.follow(toward)
	var sky := Sky.new()
	sky.sky_material = dome
	# Le ciel de nuit vit (TIME) : la cuvette se refait par tranches.
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	_environment = Environment.new()
	_environment.background_mode = Environment.BG_SKY
	_environment.sky = sky
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	_environment.tonemap_exposure = 0.95
	_environment.sdfgi_cascades = 4
	_environment.sdfgi_min_cell_size = 0.25
	_environment.sdfgi_use_occlusion = true
	_environment.sdfgi_bounce_feedback = 0.4
	_environment.ssao_radius = 0.6
	_environment.ssao_intensity = 2.2
	_environment.ssao_power = 1.6
	_environment.ssao_detail = 0.8
	# Un soupçon sur le soleil direct : sans lui, un caillou au soleil ne tient pas au sol.
	_environment.ssao_light_affect = 0.18
	_environment.ssil_radius = 3.0
	_environment.glow_enabled = true
	_environment.glow_intensity = GLOW
	# Un cœur serré et une aura large et pâle, comme autour d'un soleil photographié.
	for level in GLOW_LEVELS.size():
		_environment.set_glow_level(level, GLOW_LEVELS[level])
	_environment.glow_normalized = true
	_environment.glow_bloom = 0.0
	# Le halo revient au soleil, à ses reflets et aux lueurs ; les nuages blancs restent nets.
	_environment.glow_hdr_threshold = 3.0
	# Le disque du soleil dépasse de loin les nuages : sans ce plafond relevé, son halo est le leur.
	_environment.glow_hdr_luminance_cap = 60.0
	_environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	_environment.fog_enabled = true
	_environment.fog_light_color = Place.get_value("fog")
	_environment.fog_light_energy = 0.55
	_environment.fog_density = AIR_DENSITY + float(Place.get_value("haze"))
	_environment.fog_aerial_perspective = 0.82
	_environment.fog_sun_scatter = 0.04
	_environment.fog_sky_affect = 0.0
	_environment.volumetric_fog_density = Place.get_value("mist")
	_environment.volumetric_fog_albedo = Color(0.95, 0.95, 0.97)
	_environment.volumetric_fog_anisotropy = 0.6
	_environment.volumetric_fog_length = 140.0
	_environment.volumetric_fog_detail_spread = 2.2
	_environment.volumetric_fog_ambient_inject = 0.12
	_environment.volumetric_fog_sky_affect = 0.0
	_environment.adjustment_enabled = true
	_environment.adjustment_contrast = Place.get_value("contrast")
	_environment.adjustment_saturation = Place.get_value("saturation")
	var world := WorldEnvironment.new()
	world.environment = _environment
	add_child(world)
	# Brume en nappes, sur l'eau et dans les creux.
	var mist := FogVolume.new()
	mist.size = Vector3(380.0, 9.0, 380.0)
	mist.position = Vector3(0.0, 4.0, 0.0)
	var haze := ShaderMaterial.new()
	haze.shader = load("res://landscape/shaders/mist.gdshader")
	ground.bind(haze)
	_haze = haze
	mist.material = haze
	add_child(mist)
	_lens = CameraAttributesPractical.new()
	_focus = Lens.new(_lens)
	walker.camera.attributes = _lens
	_contact = ContactShadows.new()
	_contact.sun = _sun.global_basis.z
	var chain := Compositor.new()
	_optics = Optics.new()
	_dive_veil = DiveVeil.new()
	chain.compositor_effects = [_contact, _dive_veil, _optics]
	world.compositor = chain
	_grade = Grade.new()
	add_child(_grade)
	_grade.setup(_sun, _dome, _environment, walker.camera, _optics)


func _add_water(layers: Texture2DArray, detail: Texture2DArray) -> void:
	_water = ShaderMaterial.new()
	_water.shader = load("res://landscape/shaders/water.gdshader")
	ground.bind(_water)
	trail.bind(_water)
	trail.bind(ground.near_material)
	_water.set_shader_parameter("meander", Place.get_value("meander"))
	_water.set_shader_parameter("width", Place.get_value("width"))
	_water.set_shader_parameter("opening", Vector2(Place.get_value("open_down"), Place.get_value("open_up")))
	_water.set_shader_parameter("lake", Place.get_value("round"))
	_water.set_shader_parameter("layers", layers)
	_water.set_shader_parameter("layer_detail", detail)
	_water.set_shader_parameter("sun_dir", _sun.global_basis.z)
	_water.set_shader_parameter("dome", _dome.get_shader_parameter("dome"))
	_sky_bake.bind(_water)
	var plane := PlaneMesh.new()
	plane.size = Vector2(Ground.FAR_SIZE, Ground.FAR_SIZE)
	plane.subdivide_depth = 32
	plane.subdivide_width = 32
	var node := MeshInstance3D.new()
	node.mesh = plane
	node.material_override = _water
	# Même pente que `water_y` : l'eau descend vers les z négatifs.
	node.rotation.x = -atan(0.003)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)


func _begin_shots() -> void:
	DirAccess.make_dir_recursive_absolute(_shots)
	walker.driven = false
	var window := get_window()
	window.borderless = true
	window.size = Vector2i(1920, 1080)
	window.position = DisplayServer.screen_get_position()
	var start := Vector2(walker.global_position.x, walker.global_position.z)
	var spot: Vector3 = _remains.ruin_spot
	var bank: float = ground.river_x(7.0) + ground.river_half(7.0)
	# Nom, échelle, position de la créature, cap, caméra libre (position, cible, champ) ou vide.
	var tree: Vector3 = _cover.nearest_tree(spot + Vector3(6, 0, 4))
	_views = [
		["troisieme-personne", 0.47, start, 0.12, []],
		["feuillage", 0.47, start, 0.12, [tree + Vector3(-4.5, 2.6, 5.0), tree + Vector3(0.3, 4.6, 0.0), 42.0]],
		["traces-de-pas", 0.47, Vector2(bank + 0.7, 4.0), 0.0, [Vector3(bank + 1.5, 0.85, 7.0), Vector3(ground.river_x(5.6) + ground.river_half(5.6) + 0.35, 0.1, 5.6), 50.0]],
		["vestige", 0.47, start, 0.12, [spot + Vector3(-1.6, 1.25, 3.7), spot + Vector3(1.3, 0.45, 0.0), 46.0]],
		["echelle-petite", 0.12, start, 0.12, []],
		["echelle-grande", 0.92, start, 0.12, []],
		["comestibles", 0.47, start + Vector2(0.4, 0.2), 0.0, [_eye(start + Vector2(0.2, -0.2), 0.75), _eye(start + Vector2(1.1, -2.6), 0.1), 52.0]],
		["sous-bois", 0.30, start + Vector2(2.0, -2.4), 0.0, [_eye(start + Vector2(1.7, -2.1), 0.55), _eye(start + Vector2(3.1, -3.8), 0.05), 55.0]],
		["riviere", 0.47, start, 0.12, [Vector3(ground.river_x(-6.0) + ground.river_half(-6.0) - 0.4, 1.5, -6.0), Vector3(ground.river_x(2.0) - 0.5, -0.2, 2.0), 52.0]],
		["pluie", 0.47, start, 0.12, [], "pluie"],
		["neige", 0.47, start, 0.12, [], "neige"],
		["sol-pluie", 0.30, start, 0.12, [_eye(start + Vector2(-0.9, 0.9), 0.75), _eye(start + Vector2(-1.7, -1.2), 0.0), 55.0], "pluie"],
		["ombres-nuages", 0.47, start, 0.12, [_eye(start + Vector2(3.0, 14.0), 17.0), _eye(start + Vector2(0.0, -45.0), 0.0), 62.0]],
		["eau-peu-profonde", 0.30, start + Vector2(2.0, 0.0), 0.12, [_shore(3.2, 0.9, 0.9), _shore(3.2, -1.3, -0.1), 55.0]],
		["lointain", 0.47, start, 0.12, [_eye(start + Vector2(2.0, 6.0), 5.0), _eye(start + Vector2(-6.0, -90.0), 4.0), 40.0]],
		["bois-et-baies", 0.30, start + Vector2(2.0, -2.4), 0.0, [_eye(start + Vector2(0.9, -2.0), 0.55), _eye(start + Vector2(2.0, -2.7), 0.12), 42.0]],
		["flaques", 0.30, start, 0.12, [_eye(start + Vector2(0.9, 1.4), 1.1), _eye(start + Vector2(0.9, -1.8), 0.0), 55.0], "pluie"],
		["eclaboussure", 0.47, Vector2(_wade(3.0), 3.0), 1.4, [_shore(4.4, -1.7, 0.75), Vector3(_wade(3.0), ground.water_y(3.0) + 0.15, 3.0), 45.0]],
	]
	for view in _views.duplicate():
		if not _only.is_empty() and not view[0] in _only.split(","):
			_views.erase(view)
	while not _views.is_empty():
		var view: Array = _views.pop_front()
		set_creature_scale(view[1])
		weather.apply(view[5] if view.size() > 5 else _weather)
		var goal: Vector2 = view[2]
		var way := Vector2(sin(view[3]), cos(view[3]))
		# La créature arrive en marchant : ses traces sont celles du jeu, pas un décor.
		for i in 100:
			var at := goal + way * (1.0 - i / 99.0) * 4.0 * layers.ratio
			if view[0] == "traces-de-pas":
				at = Vector2(ground.river_x(at.y) + ground.river_half(at.y) + 0.35, at.y)
			walker.place(at.x, at.y, view[3])
			walker.mark(4.0 * layers.ratio / 99.0)
			if not view[4].is_empty():
				_aim(view[4])
			await get_tree().process_frame
		for i in 60:
			if not view[4].is_empty():
				_aim(view[4])
			if view[0] == "eclaboussure" and i == 50:
				splash(Vector3(goal.x, ground.water_y(goal.y), goal.y), 1.0)
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		var path := "%s/%s.png" % [_shots, view[0]]
		if image.save_png(path) != OK:
			push_error("LANDSCAPE: cannot write " + path)
		print("LANDSCAPE: saved %s %s" % [path, image.get_size()])
	get_tree().quit()


## Point près de la rive droite : `out` mètres vers la berge (négatif : dans l'eau), `up` au-dessus de l'eau.
func _shore(z: float, out: float, up: float) -> Vector3:
	return Vector3(ground.river_x(z) + ground.river_half(z) + out, ground.water_y(z) + up, z)


## Abscisse d'une eau peu profonde (12 cm) en venant de la rive droite.
func _wade(z: float) -> float:
	var x: float = ground.river_x(z) + ground.river_half(z) + 2.0
	while x > ground.river_x(z) and ground.water_y(z) - ground.height(x, z) < 0.12:
		x -= 0.1
	return x


## Point à `up` mètres au-dessus du sol.
func _eye(at: Vector2, up: float) -> Vector3:
	return Vector3(at.x, ground.height(at.x, at.y) + up, at.y)


func _aim(lens: Array) -> void:
	var eye: Vector3 = lens[0]
	eye.y += ground.height(eye.x, eye.z) if eye.y < 2.0 and lens[2] == 50.0 else 0.0
	walker.camera.global_transform = Transform3D(Basis.IDENTITY, eye).looking_at(lens[1])
	walker.camera.fov = lens[2]
