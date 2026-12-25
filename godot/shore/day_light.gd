extends RefCounted
## Du jour finissant à la nuit, puis à l'aube, sur le soleil et le ciel du paysage. Lumière
## seulement : l'heure vient de la règle (0 départ, 1 crépuscule, 2 nuit, 3 aube).

const Place := preload("res://landscape/place.gd")
const DUSK_TURN := 56.0
const DAWN_TURN := 208.0
const MOON := Vector2(30.0, -62.0)
const MOON_TONE := Color(0.60, 0.72, 1.0)
const MOON_POWER := 1.7
const NIGHT_AIR := Color(0.30, 0.44, 0.74)
const AURORA_AIR := Color(0.30, 0.80, 0.60)
## Air de la nuit : assez clair pour lire les pentes et les falaises.
const NIGHT_POWER := 1.8
## Lune sous un ciel couvert : part qui reste, éparpillée (ni reflet, ni ombre nette) ; et ce que
## l'air de nuit gagne pour garder le relief lisible.
const MOON_VEILED := 0.45
const VEILED_SHADOW := 0.3
const VEILED_AIR := 0.12
## Éclat des ronds de pluie la nuit : ils renvoient le ciel, qui n'éclaire presque plus.
const NIGHT_RINGS := 0.15
## Exposition de jour. À 0,95, un quart à la moitié du sol tombait dans le noir (L* < 20).
const DAY_EXPOSURE := 1.22
## Balance des blancs : part de la teinte du soleil rendue au neutre en plein jour, comme un
## appareil photo. Un soleil orange fond les verts, les bruns et les gris en une seule couleur.
## Elle s'efface quand il descend : le soir reste doré.
const DAY_BALANCE := 0.45
const LOW_TONE := Color(1.0, 0.42, 0.16)
## Nuit réussie : le soleil monte encore de tant de degrés, doré, à travers une brume qui passe.
const DAWN_LIFT := 13.0
const DAWN_GOLD := Color(1.0, 0.70, 0.40)
const DAWN_MIST := 0.0038
## Le ciel ne se recalcule que tous les tant de degrés.
const SKY_STEP := 0.6

var night := 0.0
## Force de l'aurore, de 0 à 1 : elle teinte l'air de la nuit (posée par le ciel de nuit).
var aurora := 0.0

var _land: Node3D
var _day_power := 4.4
var _day_tone := Color.WHITE
## Voile des nuages sur la lune, de 0 (nuit claire) à 1 (couvert).
var _veil := 0.0
var _fog_power := 0.55
var _seen := INF
var _rings := 1.0
## Densité de la brume volumétrique avant l'aube, ou -1.
var _mist := -1.0
## L'éclairage global du profil étouffe l'air de nuit : on le coupe quand il fait déjà sombre.
var _bounce := true


func _init(land: Node3D) -> void:
	_land = land
	_fog_power = land._environment.fog_light_energy


## Après chaque passage de la météo sur le soleil : c'est sa valeur que la nuit module.
func take_day() -> void:
	_day_power = _land._sun.light_energy
	_day_tone = _land._sun.light_color
	_veil = smoothstep(0.3, 0.95, _land._grade.cloud)
	_seen = INF


func height_at(hour: float) -> float:
	if hour < 1.0:
		return lerpf(14.0, 3.0, smoothstep(0.35, 1.0, hour))
	if hour < 2.0:
		return lerpf(3.0, -9.0, hour - 1.0)
	return lerpf(-9.0, 5.0, smoothstep(2.55, 3.0, hour))


## `rise` : l'aube d'une nuit réussie, de 0 à 1.
func apply(hour: float, rise := 0.0) -> void:
	var high := height_at(hour) + DAWN_LIFT * smoothstep(0.0, 1.0, rise)
	apply_at(high, DUSK_TURN if hour < 2.3 else DAWN_TURN, rise)


## Le soleil à `high` degrés au-dessus de l'horizon, à l'azimut `turn` (menu de debug).
func apply_at(high: float, turn: float, rise := 0.0) -> void:
	var toward := _way(high, turn)
	var day := smoothstep(-1.5, 5.0, high)
	night = 1.0 - smoothstep(-6.0, 4.0, high)
	var sun: DirectionalLight3D = _land._sun
	var moon := smoothstep(-2.5, -7.0, high)
	var cover: float = _day_power / 4.4
	if moon > 0.0:
		sun.basis = Basis.looking_at(-_way(MOON.x, MOON.y))
		sun.light_energy = MOON_POWER * moon * (0.7 + 0.3 * cover) * lerpf(1.0, MOON_VEILED, _veil)
		sun.light_color = MOON_TONE
		sun.light_specular = 1.0 - _veil
		sun.shadow_opacity = lerpf(1.0, VEILED_SHADOW, _veil)
	else:
		sun.basis = Basis.looking_at(-toward)
		sun.light_energy = _day_power * day
		var tone := _balanced(_day_tone, DAY_BALANCE * smoothstep(5.0, 13.0, high))
		sun.light_color = tone.lerp(LOW_TONE, 0.6 * (1.0 - smoothstep(2.0, 12.0, high)))
		sun.light_specular = 1.0
		sun.shadow_opacity = 1.0
	if rise > 0.0:
		sun.light_energy = maxf(sun.light_energy, _day_power) * (1.0 + 0.35 * rise)
		sun.light_color = sun.light_color.lerp(DAWN_GOLD, 0.8 * rise)
	_land._contact.sun = sun.basis.z
	var air: Environment = _land._environment
	air.background_energy_multiplier = lerpf(1.0, 0.075, night)
	var rings := lerpf(1.0, NIGHT_RINGS, night)
	if rings != _rings:
		_rings = rings
		_land.ground.near_material.set_shader_parameter("ring_light", rings)
		_land._water.set_shader_parameter("ring_light", rings)
	air.ambient_light_color = NIGHT_AIR.lerp(AURORA_AIR, 0.2 * aurora * night)
	air.ambient_light_sky_contribution = 1.0 - 0.92 * night
	air.ambient_light_energy = lerpf(air.ambient_light_energy, NIGHT_POWER * (1.0 + VEILED_AIR * _veil * moon), night)
	_set_bounce(air, night)
	air.adjustment_saturation = Place.get_value("saturation") * (1.0 - 0.35 * night)
	air.fog_light_energy = _fog_power * lerpf(1.0, 0.05, night)
	air.volumetric_fog_ambient_inject = 0.12 * (1.0 - night)
	air.tonemap_exposure = lerpf(DAY_EXPOSURE, 2.0, night)
	if rise > 0.0:
		if _mist < 0.0:
			_mist = air.volumetric_fog_density
		# La brume prend la lumière, puis se lève.
		air.volumetric_fog_density = _mist + DAWN_MIST * sin(rise * PI)
		air.fog_light_color = air.fog_light_color.lerp(DAWN_GOLD, 0.02)
		air.ambient_light_energy += 0.5 * rise
		air.tonemap_exposure += 0.3 * rise
	elif _mist >= 0.0:
		air.volumetric_fog_density = _mist
		_mist = -1.0
	if absf(high - _seen) > SKY_STEP:
		_seen = high
		_land._dome.set_shader_parameter("sun_dir", toward)
		_land._water.set_shader_parameter("sun_dir", toward)


## La même lumière, sa teinte rapprochée du gris de `part` ; la luminance ne change pas.
func _balanced(tone: Color, part: float) -> Color:
	var light := tone.srgb_to_linear()
	var grey := light.get_luminance()
	return light.lerp(Color(grey, grey, grey), part).linear_to_srgb()


func _way(high: float, turn: float) -> Vector3:
	return Basis.from_euler(Vector3(deg_to_rad(-high), PI + deg_to_rad(turn), 0.0)).z


## Bascule avec un écart entre l'aller et le retour, pour ne pas clignoter au crépuscule.
func _set_bounce(air: Environment, dark: float) -> void:
	var wanted := _bounce
	if dark > 0.85:
		wanted = false
	elif dark < 0.6:
		wanted = true
	if wanted == _bounce:
		return
	_bounce = wanted
	var profile: Variant = _land.get("_profile")
	var allowed: bool = profile is Dictionary and bool(profile.get("sdfgi", false))
	air.sdfgi_enabled = wanted and allowed
