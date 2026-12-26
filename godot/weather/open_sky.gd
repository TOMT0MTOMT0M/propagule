extends Node
## Le ciel du monde ouvert au fil des heures (spec 037, `docs/systemes/nuit-du-monde-ouvert.md`). Il ne
## dessine rien : il pose les réglages de nuit du ciel affiché (`landscape/shaders/sky.gdshader`), et
## éteint avec le soleil les nuages, cuits une fois pour un soleil à 14°. `open_lakes.gd` recopie ces
## réglages vers les lacs. Affichage seulement : aucune règle ne lit la lune ni les étoiles.
##
## Appelé par la lumière à la fin de `apply` (`world/open_light.gd`). `--night-sky=off` : il n'existe pas.

const DayLight := preload("res://shore/day_light.gd")

## Ce qui reste des nuages selon la hauteur du soleil (degrés) : `LIT`, la lumière directe, que l'air
## rougit puis que la Terre cache ; `SHADE`, celle du ciel, sur leurs côtés à l'ombre.
const HIGH: Array[float] = [-6.0, -3.0, -1.8, -0.6, 0.6, 1.8, 3.0, 5.0, 10.6, 14.0]
const LIT: Array[Vector3] = [
	Vector3.ZERO,
	Vector3(0.001, 0.001, 0.002),
	Vector3(0.005, 0.004, 0.007),
	Vector3(0.19, 0.03, 0.014),
	Vector3(0.39, 0.11, 0.03),
	Vector3(0.54, 0.24, 0.07),
	Vector3(0.66, 0.37, 0.15),
	Vector3(0.78, 0.56, 0.33),
	Vector3(0.95, 0.88, 0.80),
	Vector3.ONE,
]
const SHADE: Array[float] = [0.0, 0.012, 0.04, 0.13, 0.28, 0.42, 0.54, 0.68, 0.91, 1.0]

## Hauteurs du soleil (degrés) où percent les premières étoiles, les plus vives, et où toutes y sont.
const STARS_FROM := -2.0
const STARS_FULL := -6.0
## L'éclairage global ne lit l'ambiance que dans la carte du ciel, et la lumière le garde jusqu'à cette part
## de nuit (`_set_bounce`). Sans l'air de nuit dans cette carte, le sol est noir entre soleil et lune.
const BOUNCED := 0.85
## Ce que l'éclairage global perd dans l'herbe et sous les arbres, en plein crépuscule : il faut l'air
## d'autant plus fort dans la carte. Calé en jeu, prairie, de h 1,15 à 1,6.
const LOST := 2.1

var _seed := 1
var _dome: ShaderMaterial
var _light: RefCounted
var _sent := {}


## `light` : la lumière du jour, déjà posée à l'heure dite quand `follow` est appelé.
func _init(world_seed: int, dome: ShaderMaterial, light: RefCounted) -> void:
	_seed = world_seed
	_dome = dome
	_light = light


## Une image, juste après la lumière.
func follow(day: int, hour: float) -> void:
	var air: Environment = _light._land._environment
	var energy := air.background_energy_multiplier
	_put(&"night", _light.night)
	_put(&"night_gain", 1.0 / maxf(energy, 0.01))
	_put(&"moon_dir", moon_way(moon_age(_seed, day), hour))
	var high: float = _light.height_at(hour)
	_put(&"cloud_day", cloud_day(high))
	_put(&"cloud_shade", cloud_shade(high))
	_put(&"star_light", star_light(high))
	_put(&"dusk_air", dusk_air(_light.night, energy))
	# Heure figée : la lumière ne rend pas l'ambiance à chaque image, on n'y touche pas.
	if _light.runs:
		air.ambient_light_energy *= far_share(_light.night, air.ambient_light_sky_contribution)


## Lumière directe qui reste aux nuages sous un soleil à `high` degrés.
static func cloud_day(high: float) -> Vector3:
	var at := _between(high)
	return LIT[int(at)].lerp(LIT[int(at) + 1], fposmod(at, 1.0)) if at < HIGH.size() - 1 else LIT[-1]


## Lumière du ciel qui reste sur leurs côtés à l'ombre.
static func cloud_shade(high: float) -> float:
	var at := _between(high)
	return lerpf(SHADE[int(at)], SHADE[int(at) + 1], fposmod(at, 1.0)) if at < HIGH.size() - 1 else SHADE[-1]


## Éclat des étoiles ; la Voie lactée, plus pâle, le prend deux fois et vient donc après.
static func star_light(high: float) -> float:
	return smoothstep(STARS_FROM, STARS_FULL, high)


## L'air de nuit de la lumière, pour la carte du ciel, tant que l'éclairage global tourne ; `energy` :
## celle du fond, qui multiplie cette carte.
static func dusk_air(night: float, energy: float) -> Vector3:
	var air := DayLight.NIGHT_AIR.srgb_to_linear()
	return Vector3(air.r, air.g, air.b) * _dusk(night) * _need(night) / maxf(energy, 0.01)


## Hors de portée de l'éclairage global, le sol reçoit la carte et la couleur d'ambiance : ce qu'il faut
## garder de leur somme pour que `LOST` n'y compte pas. Sans cela, les collines luisent.
static func far_share(night: float, from_sky: float) -> float:
	var plain := 1.0 - from_sky
	var added := from_sky * _dusk(night)
	return (plain + added) / maxf(plain + added * _need(night), 0.001) if added > 0.0 else 1.0


static func _dusk(night: float) -> float:
	return DayLight.NIGHT_POWER * night * (1.0 - smoothstep(BOUNCED, 1.0, night))


static func _need(night: float) -> float:
	return 1.0 + LOST * smoothstep(0.0, 0.9, night)


## 0 nouvelle, 0,5 pleine. Toujours pleine jusqu'à l'étape 2 de la spec.
static func moon_age(_world_seed: int, _day: int) -> float:
	return 0.5


## Vers la lune : celle de la lampe (`shore/day_light.gd`), fixe jusqu'à l'étape 2.
static func moon_way(_age: float, _hour: float) -> Vector3:
	var turn := PI + deg_to_rad(DayLight.MOON.y)
	return Basis.from_euler(Vector3(deg_to_rad(-DayLight.MOON.x), turn, 0.0)).z


## Part de lumière de la lune, de 0 à 1 ; entière jusqu'à l'étape 2.
static func moon_share(_age: float) -> float:
	return 1.0


## Rang dans `HIGH`, avec sa part entre deux.
static func _between(high: float) -> float:
	for i in HIGH.size() - 1:
		if high < HIGH[i + 1]:
			return i + clampf(inverse_lerp(HIGH[i], HIGH[i + 1], high), 0.0, 1.0)
	return HIGH.size() - 1


func _put(key: StringName, value: Variant) -> void:
	if _sent.get(key) != value:
		_sent[key] = value
		_dome.set_shader_parameter(key, value)
