extends Node
## Sous la surface, dans le monde ouvert (spec 032, étape 2 bis) : l'eau devant l'œil, l'envers de la nappe
## et la lentille qui ondule. Tout suit la place de l'œil, dans l'image même où il passe la surface ; au
## sec, rien n'est écrit. Page : `docs/systemes/sous-l-eau.md`.
##
## La brume et le soleil appartiennent à d'autres (météo, heure, réglages), qui y écrivent quand ils
## veulent. Ici on garde leur dernière valeur, on pose la nôtre par-dessus, et on rend la leur en sortant.
##
## `--under-water=off` : comme avant.

const WaterMotes := preload("water_motes.gd")

enum Water { LAKE, POOL, SEA }

## Voile (sRGB) de chaque eau, dans l'ordre de `Water`, et part de la vue perdue par mètre.
const VEIL: Array[Color] = [
	Color(0.29, 0.365, 0.31), Color(0.30, 0.32, 0.22), Color(0.12, 0.32, 0.36)
]
const DENSITY: Array[float] = [0.22, 0.45, 0.13]
## Clarté du voile à fleur d'eau, en plein jour : une eau pleine de lumière, pas un mur sombre.
const GLOW := 2.4
## Le corps garde au moins 55 % de son contraste : densité au plus cette part sur sa distance.
const BODY_KEPT := 0.6
## La lumière qui reste par mètre de profondeur, et son plancher de jour.
const SINK := 0.24
const DEEPEST := 0.35
## De nuit : la teinte du clair de lune, sa part dans le voile, et ce que le voile garde de sa clarté. Plus
## clair que le vrai : on doit voir son corps et savoir où est le haut.
const MOONLIT := Color(0.16, 0.34, 0.38)
const MOON_SHARE := 0.7
const NIGHT_VEIL := 0.22
## Ce qui reste au voile sans lune : la même part qu'au haut du ciel de nuit (`night_sky.gdshaderinc`).
const MOONLESS := 0.55
## Planchers de nuit, en descendant : le voile, puis la lune sur le sol et le corps. Le voile baisse moins,
## sinon le haut de l'image passe sous la clarté du fond.
const NIGHT_DEEPEST := 0.8
const MOON_DEEPEST := 0.5
## Le brillant du soleil, éteint : un fond noyé ne luit pas comme un sable mouillé, et cette traînée rendait
## le bas de l'image plus clair que le haut.
const GLOSS := 0.0
## De nuit, clarté que la fenêtre ronde ne dépasse pas : claire, sans trou blanc.
const NIGHT_CEILING := 0.25
## Clarté de l'image du regard baissé au regard levé (`lift`) : de jour, de nuit.
const LIFT_DAY := Vector2(0.74, 1.28)
const LIFT_NIGHT := Vector2(0.62, 1.35)
## Vitesse du passage d'une eau à l'autre, et de la densité quand la caméra recule (par seconde).
const BLEND := 2.0
## En sortant, la brume volumétrique renaît vide et se remplit en une demi-seconde : l'air paraîtrait noir.
## Pendant ces images-là, elle ne se mêle pas à celle d'avant et se remplit d'un coup.
const REFILL := 3

const LENS := """
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform vec3 tone = vec3(0.85, 0.98, 0.88);
uniform vec3 rim = vec3(0.02, 0.05, 0.03);
// Hauteur du regard de chaque pixel : la ligne y du repère de l'œil, et sa demi-ouverture.
uniform vec3 tilt = vec3(0.0, 1.0, 0.0);
uniform vec2 spread = vec2(1.0, 0.6);
uniform vec2 lift = vec2(0.74, 1.28);
// À 1, l'œil passe la surface (`open_dive.gd`) : rien que sur les pixels mouillés. La ligne d'eau est celle de
// `dive_veil.gd` et de `dive_glass.gdshader`, à garder pareille : hauteur de l'œil, rayon de la vitre, houle, clapot (m).
uniform float parted = 0.0;
uniform vec4 glass = vec4(0.0, 0.2, 0.0, 0.0);
uniform float phase = 0.0;
float glass_wave(float x) {
	return glass.z * (0.5 * sin(5.0 * x + phase) + 0.3 * sin(11.0 * x - 1.7 * phase + 1.3) + 0.2 * sin(19.0 * x + 2.6 * phase + 4.1))
			+ glass.w * sin(3.0 * x + 3.0 * phase);
}
void fragment() {
	vec2 uv = SCREEN_UV;
	uv += vec2(sin(uv.y * 19.0 + TIME * 1.7) + sin(uv.y * 43.0 - TIME * 2.3) * 0.4,
			cos(uv.x * 17.0 + TIME * 1.3)) * 0.0018;
	float edge = smoothstep(0.34, 0.86, length(SCREEN_UV - 0.5));
	vec3 seen = textureLod(screen, uv, edge * 1.6).rgb;
	vec3 ray = normalize(vec3((SCREEN_UV * 2.0 - 1.0) * vec2(1.0, -1.0) * spread, -1.0));
	seen *= tone * mix(lift.x, lift.y, smoothstep(-0.55, 0.55, dot(ray, tilt)));
	float wet = 1.0;
	if (parted > 0.5) {
		float soft = 0.004 * glass.y;
		wet = 1.0 - smoothstep(-soft, soft, glass.x + glass.y * dot(ray, tilt) - glass_wave(ray.x));
	}
	COLOR = vec4(mix(seen, rim, edge * 0.45), wet);
}
"""

## Faux avec `--under-water=off`.
var enabled := not "--under-water=off" in OS.get_cmdline_user_args()
## L'œil est sous l'eau.
var under := false
## Posé par `open_dive.gd` avant `follow`, tant que la ligne d'eau est à l'écran : l'air et le soleil restent
## ceux du dehors, et c'est sa passe (`dive_veil.gd`) qui voile les pixels mouillés. Faux : tout comme sans elle.
var split := false
## Niveau de l'eau qu'il suit alors : celui de la place de l'œil peut manquer, au bord.
var split_level := 0.0
## Le voile de la dernière image : sa couleur (linéaire, lumière comprise) et la part de la vue perdue par mètre.
var veil_light := Vector3.ZERO
var veil_density := 0.0

## Niveau de l'eau à une place vue de dessus, `-INF` là où il n'y en a pas ; et laquelle (`Water`).
var _level: Callable
var _motes := WaterMotes.new()
var _kind: Callable
var _land: Node3D
var _air: Environment
var _sun: DirectionalLight3D
var _grade: CanvasLayer
## Matières des nappes. À chacune son shader d'en dessous ; sous l'eau, celui d'en haut est gardé.
var _sheets: Array[ShaderMaterial] = []
var _below: Array[Shader] = []
var _above: Array[Shader] = []
var _warmup: ShaderWarmup
var _layer := CanvasLayer.new()
var _lens := ShaderMaterial.new()
## Réglage de l'air ou du soleil -> ce que les autres y ont écrit, et ce que nous y avons mis.
var _theirs := {}
var _ours := {}
var _veil := Color.BLACK
var _density := 0.0
## `_veil` et `_density` suivent déjà une eau : la prochaine vient en fondu.
var _known := false
## Images qui restent à la brume pour se remplir, et la part d'avant qu'elle gardait.
var _refilling := 0
var _blended := 0.9


## `land` : le paysage, avec `_environment`, `_sun`, `_grade` et `_profile`. `sheets` : les matières de l'eau.
func setup(land: Node3D, sheets: Array[ShaderMaterial], level: Callable, kind: Callable) -> void:
	_land = land
	_air = land._environment
	_sun = land._sun
	_grade = land._grade
	_level = level
	_kind = kind
	_sheets = sheets
	for sheet in sheets:
		_below.append(from_below(sheet.shader))
	# Après `grade.gd`, qui réécrit le halo du soleil à chaque image.
	process_priority = 1
	set_process(false)


## La variante d'un shader d'eau, œil dessous.
static func from_below(shader: Shader) -> Shader:
	var made := Shader.new()
	made.code = shader.code.replace("shader_type spatial;", "shader_type spatial;\n#define UNDER")
	return made


func _ready() -> void:
	var lens := Shader.new()
	lens.code = LENS
	_lens.shader = lens
	var sheet := ColorRect.new()
	sheet.material = _lens
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.layer = -1
	_layer.visible = false
	_layer.add_child(sheet)
	add_child(_layer)
	add_child(_motes)


## Au chargement : dessine une fois les nappes d'en dessous et la lentille, pour que la première plongée
## n'attende aucune compilation.
func warm() -> void:
	if not enabled or DisplayServer.get_name() == "headless":
		return
	# Le nœud reste : un shader libéré perd ce qu'il a compilé.
	_warmup = ShaderWarmup.new()
	add_child(_warmup)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.BACK])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	var plain := ArrayMesh.new()
	plain.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	for shader in _below:
		var matter := ShaderMaterial.new()
		matter.shader = shader
		# Un lac et la mer n'ont que des places et des indices ; avec `--far-sea=off`, la mer est un plan du moteur.
		_warmup.add(plain, matter)
		_warmup.add(PlaneMesh.new(), matter)
	_warmup.add_canvas(_lens)
	_warmup.add_tree(_motes)
	await _warmup.run()


## Une image, après la lumière et la caméra. `body` : le corps que l'œil suit ; `night`, de 0 à 1.
func follow(camera: Camera3D, body: Vector3, delta: float, night: float) -> void:
	var eye := camera.global_position
	var flat := Vector2(eye.x, eye.z)
	var level: float = _level.call(flat) if enabled else -INF
	var shared := split and enabled
	if shared:
		level = split_level
	elif eye.y >= level:
		clear()
		return
	if eye.y < level and not under:
		_enter()
	elif eye.y >= level and under:
		_give_sheets()
	if shared:
		_give_air()
	elif _ours.is_empty():
		_refilled()
	_layer.visible = true
	_lens.set_shader_parameter("parted", 1.0 if shared else 0.0)
	var kind: int = _kind.call(flat)
	var share := 1.0 - exp(-delta * BLEND) if _known else 1.0
	_known = true
	var most := BODY_KEPT / maxf(eye.distance_to(body), 0.5)
	_veil = _veil.lerp(VEIL[kind], share)
	# Jamais plus dense que permis, même le temps d'un fondu.
	_density = minf(lerpf(_density, DENSITY[kind], share), most)
	var sunk := maxf(exp(-SINK * maxf(level - eye.y, 0.0)), DEEPEST)
	var energy := GLOW * lerpf(sunk, maxf(sunk, NIGHT_DEEPEST), night) * lerpf(1.0, NIGHT_VEIL, night)
	# L'âge et la hauteur de la lune (`weather/open_sky.gd`) ; sans ciel de nuit, elle est pleine.
	var told: Variant = _land._dome.get_shader_parameter("moon_light") if "_dome" in _land else null
	var moon := 1.0 if told == null else float(told)
	energy *= lerpf(1.0, lerpf(MOONLESS, 1.0, moon), night)
	var veil := _veil.lerp(MOONLIT, MOON_SHARE * night * moon)
	if not shared:
		_put(_air, &"fog_light_color", veil)
		_put(_air, &"fog_light_energy", energy)
		_put(_air, &"fog_density", _density)
		_put(_air, &"fog_aerial_perspective", 0.0)
		_put(_air, &"fog_sky_affect", 1.0)
		_put(_air, &"volumetric_fog_enabled", false)
		_put(_sun, &"light_energy", float(_heard(_sun, &"light_energy")) * lerpf(sunk, maxf(sunk, MOON_DEEPEST), night))
		_put(_sun, &"light_specular", float(_heard(_sun, &"light_specular")) * GLOSS)
	_paint(camera, veil, energy, night)
	var water := veil.srgb_to_linear() * energy
	veil_light = Vector3(water.r, water.g, water.b)
	veil_density = _density
	var low: bool = _land._profile.get("name", "") == "bas"
	_motes.fill(eye, level, kind, veil_light, night, low, delta)


## La vitre bombée de la plongée (`open_dive.gd`) : `glass`, hauteur de l'œil sur l'eau, rayon, houle et clapot
## (m) ; `phase` de la houle. Rayon nul : aucune nappe n'est percée.
func set_glass(glass: Vector4, phase: float) -> void:
	for sheet in _sheets:
		sheet.set_shader_parameter("glass_reach", glass.y)
	_lens.set_shader_parameter("glass", glass)
	_lens.set_shader_parameter("phase", phase)


## Le corps que l'œil suit, pour son double dans le miroir et sa ligne d'eau : milieu et rayon, puis le
## panneau debout où on le lit (`open_lakes.gd`, `_stand_panel`). Rayon nul : aucun.
func show_body(ball: Vector4, panel: Vector3) -> void:
	for sheet in _sheets:
		sheet.set_shader_parameter("under_ball", ball)
		sheet.set_shader_parameter("under_panel", panel)


## Rend l'air, le soleil et les nappes à ce que les autres en ont fait. À appeler aussi quand la vue saute
## ailleurs : voyage, mort.
func clear() -> void:
	_known = false
	if not under and not _layer.visible:
		return
	_layer.visible = false
	_motes.visible = false
	_give_air()
	_give_sheets()
	# La brume qu'on vient de rallumer a encore des images à compter.
	set_process(_refilling > 0)


## L'air et le soleil, à ce que les autres en ont fait.
func _give_air() -> void:
	if _ours.is_empty():
		return
	for key: StringName in _ours:
		var what: Object = _sun if key in [&"light_energy", &"light_specular"] else _air
		what.set(key, _heard(what, key))
	# Éteinte par nous ou par un réglage plus bas ? Seul le profil le sait.
	_air.volumetric_fog_enabled = _land._profile.get("fog", _theirs[&"volumetric_fog_enabled"])
	if _air.volumetric_fog_enabled:
		_blended = _air.volumetric_fog_temporal_reprojection_amount
		_air.volumetric_fog_temporal_reprojection_amount = 0.0
		_refilling = REFILL
		set_process(true)
	_theirs.clear()
	_ours.clear()


## Les nappes vues d'en haut.
func _give_sheets() -> void:
	if not under:
		return
	under = false
	for i in _sheets.size():
		_sheets[i].shader = _above[i]


func _enter() -> void:
	under = true
	set_process(true)
	_above.clear()
	for i in _sheets.size():
		_above.append(_sheets[i].shader)
		_sheets[i].shader = _below[i]


func _paint(camera: Camera3D, veil: Color, energy: float, night: float) -> void:
	var water := veil.srgb_to_linear() * energy
	var seen := Vector3(water.r, water.g, water.b)
	var clear_sky: float = (1.0 - night) * (1.0 - _grade.cloud)
	for sheet in _sheets:
		sheet.set_shader_parameter("under_veil", seen)
		sheet.set_shader_parameter("under_thick", _density)
		sheet.set_shader_parameter("under_sun", clear_sky)
		sheet.set_shader_parameter("under_ceiling", lerpf(100.0, NIGHT_CEILING, night))
	# La teinte de l'eau, sans sa clarté : elle éteint surtout le rouge.
	var most := maxf(veil.r, maxf(veil.g, veil.b))
	var tone := Color.WHITE.lerp(veil / most, 0.35)
	var rim := veil * 0.35 * lerpf(1.0, 0.3, night)
	var view := camera.global_basis
	var tall := tan(deg_to_rad(camera.fov) * 0.5)
	var size := camera.get_viewport().get_visible_rect().size
	_lens.set_shader_parameter("tone", Vector3(tone.r, tone.g, tone.b))
	_lens.set_shader_parameter("rim", Vector3(rim.r, rim.g, rim.b))
	_lens.set_shader_parameter("lift", LIFT_DAY.lerp(LIFT_NIGHT, night))
	_lens.set_shader_parameter("tilt", Vector3(view.x.y, view.y.y, view.z.y))
	_lens.set_shader_parameter("spread", Vector2(tall * size.x / maxf(size.y, 1.0), tall))


func _refilled() -> void:
	if _refilling > 0:
		_refilling = 0
		_air.volumetric_fog_temporal_reprojection_amount = _blended


## Seulement sous l'eau, après `grade.gd` : ni halo de soleil, ni reflet d'objectif, et des bords allégés,
## la lentille les assombrit déjà. Il réécrit tout cela à chaque image : rien à rendre.
func _process(_delta: float) -> void:
	# Pendant le partage, l'air est celui du dehors : il garde son halo, et la brume rallumée se remplit.
	if not under or split:
		if _refilling > 1:
			_refilling -= 1
		else:
			_refilled()
			set_process(under)
		return
	_air.fog_sun_scatter = 0.0
	_grade._paint.set_shader_parameter("flare", 0.0)
	_grade._paint.set_shader_parameter("vignette", 0.0)
	_grade._optics.sun_at = Vector2(-1.0, -1.0)


## Ce que les autres ont écrit là en dernier : la valeur d'aujourd'hui, sauf si c'est la nôtre.
func _heard(what: Object, key: StringName) -> Variant:
	var now: Variant = what.get(key)
	if not _ours.has(key) or now != _ours[key]:
		_theirs[key] = now
	return _theirs[key]


func _put(what: Object, key: StringName, value: Variant) -> void:
	_heard(what, key)
	what.set(key, value)
	# Relu : le moteur arrondit.
	_ours[key] = what.get(key)
