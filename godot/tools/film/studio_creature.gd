extends Node3D
## Le studio des créatures : lumière, sol sans horizon, fond, caméra sur rail. Ne se lance pas
## seul ; exemple complet : `corps_transparence.gd`.
##   var studio = load("res://tools/film/studio_creature.gd").new()
##   root.add_child(studio) ; studio.setup(root)
##   studio.player = <le Creature montré>       ajouté SOUS le studio : il est alors toujours
##                                              calculé en plein
##   studio.size_up(boite_du_corps)             AABB du corps au repos : elle règle recul et sol
##   studio.look(cles, image, premiere, derniere, deplacement)   à chaque image
## Repère : la bête regarde +Z. Azimut 0 : devant elle ; -90 : son flanc droit, tête à droite.

## Images de départ et d'arrêt adoucis de la caméra.
const EASE := 60.0

const BACKDROP := """
uniform vec3 dark : source_color = vec3(0.040, 0.046, 0.058);
uniform vec3 halo : source_color = vec3(0.235, 0.262, 0.310);
uniform vec3 halo_way = vec3(0.0, 0.0, 1.0);
vec3 backdrop(vec3 way) {
	float a = acos(clamp(dot(way, halo_way), -1.0, 1.0));
	return mix(dark, halo, exp(-a * a * 9.0));
}
"""
const DOME := """
varying vec3 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() { ALBEDO = backdrop(normalize(at - CAMERA_POSITION_WORLD)); }
"""
## Le sol prend la lumière et les ombres près du corps, puis devient le fond, sans ligne d'horizon.
const FLOOR := """
uniform vec3 tone : source_color = vec3(0.27, 0.28, 0.30);
uniform vec3 centre = vec3(0.0);
uniform float reach = 5.0;
uniform float grid = 0.0; // fines lignes tous les 25 cm : elles disent le mouvement
varying vec3 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float away = smoothstep(reach * 0.12, reach, distance(at.xz, centre.xz));
	ALBEDO = tone * (1.0 - away);
	EMISSION = backdrop(normalize(at - CAMERA_POSITION_WORLD)) * away;
	if (grid > 0.0) {
		vec2 px = max(fwidth(at.xz), vec2(1e-5));
		vec2 gap = abs(fract(at.xz / 0.25 - 0.5) - 0.5) * 0.25;
		vec2 line = (1.0 - smoothstep(px * 0.6, px * 1.8, gap)) * clamp(0.02 / px, 0.0, 1.0);
		EMISSION += vec3(0.055, 0.070, 0.090) * max(line.x, line.y) * grid * (1.0 - away) * (1.0 - away);
	}
	ROUGHNESS = mix(0.72, 1.0, away);
	SPECULAR = 0.25 * (1.0 - away);
}
"""

## Le corps que `Creature` prend pour celui du joueur : jamais allégé ni sauté hors champ.
var player: Node3D
var camera := Camera3D.new()
var environment := Environment.new()

var _dome := MeshInstance3D.new()
var _dome_paint := ShaderMaterial.new()
var _floor_paint := ShaderMaterial.new()
var _lamps: Array[DirectionalLight3D] = []
var _box := AABB(Vector3(-0.2, 0.0, -0.4), Vector3(0.4, 0.6, 0.8))


func setup(view: Viewport) -> void:
	var fine := str(load("res://bake/video.gd").value("preset")) == "ultra"
	# Calculé deux fois plus grand puis réduit : ni traînée derrière ce qui pousse, ni crénelage.
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	view.scaling_3d_scale = 2.0 if fine else 1.0
	view.msaa_3d = Viewport.MSAA_2X if fine else Viewport.MSAA_4X
	view.use_debanding = true
	RenderingServer.directional_shadow_atlas_set_size(8192 if fine else 4096, false)
	RenderingServer.directional_soft_shadow_filter_set_quality(
		(
			RenderingServer.SHADOW_QUALITY_SOFT_ULTRA
			if fine
			else RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
		)
	)
	RenderingServer.sub_surface_scattering_set_quality(
		RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_HIGH
	)
	var env := environment
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.040, 0.046, 0.058)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.47, 0.58)
	env.ambient_light_energy = 0.40
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.25
	env.ssao_enabled = true
	env.ssao_radius = 0.16
	env.ssao_intensity = 2.0
	env.ssil_enabled = fine
	env.ssil_radius = 0.6
	env.glow_enabled = true
	env.glow_intensity = 0.18
	env.glow_hdr_threshold = 1.1
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	# Clé chaude devant, du côté de la caméra ; contre-jour froid derrière, qui détache la
	# silhouette et couche une ombre vers nous ; un filet chaud sur la croupe et l'échine.
	_lamp(-18.0, 46.0, Color(1.0, 0.93, 0.84), 2.1, true)
	_lamp(112.0, 30.0, Color(0.74, 0.84, 1.0), 2.6, true)
	_lamp(176.0, 38.0, Color(1.0, 0.86, 0.72), 0.9, false)
	var ball := SphereMesh.new()
	ball.radius = 60.0
	ball.height = 120.0
	_dome.mesh = ball
	_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dome_paint.shader = _shader("render_mode unshaded, cull_disabled, shadows_disabled;", DOME)
	_dome.material_override = _dome_paint
	add_child(_dome)
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(110.0, 110.0)
	var ground := MeshInstance3D.new()
	ground.mesh = sheet
	# Un cheveu plus bas que les semelles.
	ground.position.y = -0.003
	_floor_paint.shader = _shader("", FLOOR)
	ground.material_override = _floor_paint
	add_child(ground)
	# Ce que touchent les rayons des pieds : le dessus est à y = 0.
	var slab := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(110.0, 1.0, 110.0)
	shape.shape = box
	slab.add_child(shape)
	slab.position.y = -0.5
	add_child(slab)
	camera.near = 0.02
	camera.far = 200.0
	add_child(camera)
	camera.make_current()


## Lignes du sol, de 0 (rien) à 1.
func grid(amount: float) -> void:
	_floor_paint.set_shader_parameter("grid", amount)


## Une seule ombre au sol, celle de la clé : contre-jour et filet n'éclairent plus que la couche 2,
## où l'appelant met le corps. `clear` : clarté du sol, qui n'a plus qu'une lumière (0,27 d'origine,
## avec les trois).
func one_shadow(clear: float) -> void:
	_floor_paint.set_shader_parameter("tone", Color(clear, clear * 1.037, clear * 1.11))
	for i in [1, 2]:
		_lamps[i].light_cull_mask = 2


func size_up(box: AABB) -> void:
	_box = box
	_floor_paint.set_shader_parameter("reach", box.size.length() * 5.0)


## Pour un corps très large (ailes) : rayon du sol éclairé et portée des ombres depuis la caméra, en
## mètres.
func widen(pool: float, shadows: float) -> void:
	_floor_paint.set_shader_parameter("reach", pool)
	for lamp in _lamps:
		lamp.directional_shadow_max_distance = shadows


## `keys` : [image, azimut, élévation (degrés), recul, avant, haut, champ]. Recul 1 : la sphère qui
## contient le corps remplit la hauteur. Avant, haut : point visé, en part de la longueur et de la
## hauteur du corps, depuis son milieu. `first`, `last` : images où la caméra part et s'arrête.
## `moved` : le corps s'est déplacé d'autant.
func look(keys: Array, f: float, first: float, last: float, moved := Vector3.ZERO) -> void:
	var at := _paced(f, first, last)
	var way := direction(along(keys, 1, at, false), along(keys, 2, at, false))
	var lens := along(keys, 6, at, false)
	var target := _box.get_center() + moved
	target.z += along(keys, 4, at, false) * _box.size.z
	target.y += along(keys, 5, at, false) * _box.size.y
	var far := along(keys, 3, at, false) * _box.size.length() * 0.5 / tan(deg_to_rad(lens) * 0.5)
	var eye := target + way * far
	eye.y = maxf(eye.y, 0.05)
	camera.fov = lens
	camera.global_transform = Transform3D(Basis.looking_at(target - eye), eye)
	_dome.position = eye
	var halo := Vector3(target.x - eye.x, 0.0, target.z - eye.z).normalized() + Vector3.UP * 0.03
	for paint: ShaderMaterial in [_dome_paint, _floor_paint]:
		paint.set_shader_parameter("halo_way", halo.normalized())
	_floor_paint.set_shader_parameter("centre", Vector3(target.x, 0.0, target.z))


static func direction(azimuth: float, height: float) -> Vector3:
	var a := deg_to_rad(azimuth)
	var h := deg_to_rad(height)
	return Vector3(sin(a) * cos(h), sin(h), cos(a) * cos(h))


## Colonne `column` de `keys` à l'image `f`, sans jamais dépasser ses clés (pente de Fritsch et
## Carlson). `rest` : arrêté aux deux bouts ; sinon lancé.
static func along(keys: Array, column: int, f: float, rest: bool) -> float:
	var last := keys.size() - 1
	if f <= keys[0][0]:
		return keys[0][column]
	if f >= keys[last][0]:
		return keys[last][column]
	var k := 0
	while f >= keys[k + 1][0]:
		k += 1
	var long: float = keys[k + 1][0] - keys[k][0]
	var here := _slope(keys, column, k)
	var enter := _tangent(_slope(keys, column, k - 1), here) if k > 0 else (0.0 if rest else here)
	var leave := (
		_tangent(here, _slope(keys, column, k + 1)) if k + 1 < last else (0.0 if rest else here)
	)
	var u: float = (f - keys[k][0]) / long
	var v := 1.0 - u
	var from: float = keys[k][column]
	var to: float = keys[k + 1][column]
	return (
		from * (1.0 + 2.0 * u) * v * v
		+ enter * long * u * v * v
		+ to * u * u * (3.0 - 2.0 * u)
		- leave * long * u * u * v
	)


static func _slope(keys: Array, column: int, k: int) -> float:
	return (keys[k + 1][column] - keys[k][column]) / float(keys[k + 1][0] - keys[k][0])


static func _tangent(a: float, b: float) -> float:
	return 0.0 if a * b <= 0.0 else 2.0 * a * b / (a + b)


## Le temps de la caméra : lancée et arrêtée en douceur près des deux bouts, juste entre les deux.
static func _paced(f: float, first: float, last: float) -> float:
	if f < first + EASE:
		return first + EASE - _coast(first + EASE - f)
	if f > last - EASE:
		return last - EASE + _coast(f - last + EASE)
	return f


## Chemin parcouru `x` images après le début d'un arrêt qui en dure `EASE`.
static func _coast(x: float) -> float:
	var left := 1.0 - clampf(x / EASE, 0.0, 1.0)
	return EASE * (0.5 - left * left * left + left * left * left * left * 0.5)


func _shader(modes: String, code: String) -> Shader:
	var out := Shader.new()
	out.code = "shader_type spatial;\n" + modes + BACKDROP + code
	return out


## Lumière qui vient de `azimuth` à `height` degrés de haut.
func _lamp(azimuth: float, height: float, color: Color, energy: float, shadows: bool) -> void:
	var lamp := DirectionalLight3D.new()
	lamp.basis = Basis.looking_at(-direction(azimuth, height))
	lamp.light_color = color
	lamp.light_energy = energy
	lamp.light_angular_distance = 1.6
	lamp.shadow_enabled = shadows
	lamp.shadow_bias = 0.02
	lamp.shadow_normal_bias = 0.8
	lamp.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	lamp.directional_shadow_max_distance = 9.0
	add_child(lamp)
	_lamps.append(lamp)
