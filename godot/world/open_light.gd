extends "res://shore/day_light.gd"
## La lumière du monde ouvert : celle de la rive, dont le jour recommence. Le soleil y va
## de l'est à l'ouest, sans saut quand l'horloge repart de zéro.

## Hauteur ajoutée au plus haut de la course (degrés), et cap dont le ciel attend le changement.
const NOON := 24.0
const TURN_STEP := 3.0
## L'aube : le soleil quitte son plus bas en douceur, puis monte à cette vitesse (degrés par heure), celle du
## matin qui suit. Près de l'horizon, tout change en quelques degrés : une montée plus vive se voit.
const DAWN_PACE := 28.5
const DAWN_EASE := 0.24
const DAWN_STEADY := 3.0 - (14.0 - DAWN_PACE * DAWN_EASE * 0.5) / DAWN_PACE
## Le soleil près de l'horizon (degrés), et le pas du ciel tant qu'il y est : par pas de `SKY_STEP`, le ciel
## saute de 14 niveaux sur 255 d'une image à l'autre.
const LOW_SUN := 9.0
const LOW_STEP := 0.04

## Hauteur du soleil (degrés) sous laquelle la lampe est la lune (`day_light.gd`).
const MOON_LAMP := -2.5

## Le soleil sous une couche de pluie : la couverture où il commence à se perdre et celle où il n'est plus (la
## pluie est à 0,92) ; puis ce qui reste de sa lampe, déjà baissée par la météo : une clarté un peu plus forte d'un
## côté, 8 % du beau temps, sans reflet. L'ombre garde sa force : allégée, le jour entrerait sous les arbres.
const SHUT_FROM := 0.0
const SHUT_FULL := 0.85
const SHUT_LEFT := 0.3
## La couche rend au ciel une part de la lumière qu'elle éparpille : au loin (`SHUT_AIR`), et au sol proche, là où
## l'éclairage global remplace l'ambiance et ignore `SHUT_AIR` (`SHUT_GROUND`, le chiffre à reprendre si le premier
## plan est trop sombre ou trop clair sous l'averse ; 1 : comme avant). Ni le ciel, ni le voile, ni les traits ne
## lisent ce second gain. Un bois serré n'en reçoit rien.
const SHUT_AIR := 1.3
const SHUT_GROUND := 1.9

## Le jour tourne ; sinon l'heure est figée, comme avant.
var runs := false
## `--dawn=off`, pour comparer : l'aube d'avant, plus brusque et par paliers.
var _slow := not "--dawn=off" in OS.get_cmdline_user_args()
## `--night-bounce=off`, pour comparer : l'éclairage global coupé la nuit, comme sur la rive.
var _bounced := not "--night-bounce=off" in OS.get_cmdline_user_args()
## `--rain-sky=thin`, pour comparer : le soleil net sous la pluie, comme sur la rive.
var _pierces := "--rain-sky=thin" in OS.get_cmdline_user_args()
## Le ciel de nuit (`weather/open_sky.gd`), s'il y en a un, et le jour qu'il est.
var sky: Node
var day := 1
## L'air du pays (`open_air.gd`) ; nul, celui d'avant.
var country: RefCounted
var _hour := 0.0
var _turned := INF
## L'air du jour, que la nuit efface et que l'aube doit rendre.
var _air_power := 1.0


func take_day() -> void:
	_air_power = _land._environment.ambient_light_energy
	super()
	if country != null:
		country.take()


func apply(hour: float, rise := 0.0) -> void:
	_hour = hour
	if runs and absf(_course() - _turned) > TURN_STEP:
		_turned = _course()
		_seen = INF
	if runs and _slow and absf(height_at(hour)) < LOW_SUN and absf(height_at(hour) - _seen) > LOW_STEP:
		_seen = INF
	if runs:
		_land._environment.ambient_light_energy = _air_power
	# L'étalonnage lit l'heure sur le ciel : la lampe devient lune à −2,5°, et l'image faisait un cran. Sans
	# ciel de nuit, il lit la lampe, comme avant : c'est le témoin.
	_land._grade.set(&"sky_sun", _way(height_at(hour), _course()) if runs and sky != null else Vector3.ZERO)
	super(hour, rise)
	var closed := shut(_land._grade.cloud)
	if runs:
		_land._environment.ambient_light_energy *= lerpf(1.0, SHUT_AIR, closed * (1.0 - night))
	_land._environment.sdfgi_energy = _ground_gain(closed * (1.0 - night))
	if height_at(hour) >= MOON_LAMP:
		_land._sun.light_energy *= lerpf(1.0, SHUT_LEFT, closed)
		_land._sun.light_specular = 1.0 - closed
	if sky != null and height_at(hour) < MOON_LAMP:
		_land._sun.light_energy *= sky.moon_light(sky.moon_age(sky._seed, day), hour)
	if country != null:
		country.apply(hour, height_at(hour), night, sky)
	if sky != null:
		sky.follow(day, hour)


## Part du soleil que la couche de pluie arrête : 0 par beau temps, 1 exactement sous la pluie.
func shut(cloud: float) -> float:
	return 0.0 if _pierces else smoothstep(SHUT_FROM, SHUT_FULL, cloud)


## Gain de l'éclairage global : 1 par beau temps et la nuit, `SHUT_GROUND` à découvert sous la pluie.
func _ground_gain(closed: float) -> float:
	if closed <= 0.0:
		return 1.0
	# Au carré : le gain part dès les premiers arbres.
	var bare: float = 1.0 - (sky.covered() if sky != null else 0.0)
	return lerpf(1.0, SHUT_GROUND, closed * bare * bare)


func height_at(hour: float) -> float:
	if not runs or (hour >= 1.0 and (hour < 2.0 or not _slow)):
		return super(hour)
	if hour >= DAWN_STEADY:
		return 5.0 - DAWN_PACE * (3.0 - hour)
	if hour >= 2.0:
		return -9.0 + DAWN_PACE * pow(maxf(hour - DAWN_STEADY + DAWN_EASE, 0.0), 2.0) / (2.0 * DAWN_EASE)
	return lerpf(5.0, 3.0, hour) + (NOON if country == null else NOON + country.noon) * sin(PI * hour)


## L'éclairage global reste allumé toute la nuit : `open_sky.gd` met l'air de nuit dans la carte qu'il lit.
## Coupé, l'ambiance entrait sous les arbres sans que rien ne la cache.
func _set_bounce(air: Environment, dark: float) -> void:
	super(air, 0.0 if runs and _bounced and sky != null else dark)


func _course() -> float:
	return lerpf(DAWN_TURN, DUSK_TURN, clampf(_hour, 0.0, 1.0)) if _hour < 2.3 else DAWN_TURN


func _way(high: float, turn: float) -> Vector3:
	var moon := high == MOON.x and turn == MOON.y
	if moon and sky != null:
		return sky.moon_way(sky.moon_age(sky._seed, day), _hour)
	return super(high, _course() if runs and not moon else turn)
