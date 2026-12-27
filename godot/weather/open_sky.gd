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
## L'éclairage global ne lit l'ambiance que dans la carte du ciel, et il reste allumé toute la nuit
## (`open_light.gd`, `_set_bounce`) : lui seul la cache sous les arbres. Sans l'air de nuit dans cette carte,
## le sol est noir.
## Par part de nuit : `NEED`, combien l'air doit être plus fort dans la carte pour que le sol en garde assez
## (l'éclairage global le compte deux fois à l'énergie du fond, voir `HELD`) ; `FAR`, ce que la couleur d'ambiance donne
## hors de portée de l'éclairage global, donc aux collines, et partout quand il est coupé. Calés en jeu et
## par le calcul de `open_sky_proof.gd` : le sol ne fait que s'assombrir du coucher à la lune, et une colline
## reste sous le ciel derrière elle.
const NIGHTS: Array[float] = [0.0, 0.19, 0.35, 0.47, 0.62, 0.78, 0.91, 1.0]
const NEED: Array[float] = [1.0, 1.24, 1.70, 1.90, 2.50, 3.10, 2.50, 2.10]
const FAR: Array[float] = [0.0, 0.176, 0.29, 0.49, 0.72, 0.74, 0.74, 1.56]
## À l'aube, l'air de nuit s'en va moins vite que le soir : le sol baissait d'un sixième avant le soleil.
const DAWN_KEEP: Array[float] = [1.0, 2.2, 2.1, 1.6, 1.25, 1.0, 1.0, 1.0]
## Ce qui reste de l'air de nuit sans lune, à découvert : le corps se lit encore. Sans éclairage global, la
## couleur d'ambiance est seule : elle garde ses 1,66 d'avant ce ciel (règle 7), `FAR` n'en laissant que 1,56.
const MOONLESS := 0.52
const MOONLESS_FLAT := 1.062
## Sous les arbres, une fois la nuit faite : ce que la couleur d'ambiance donne au plus (sans éclairage global,
## rien ne la cache et les troncs luisent), et ce qui reste de l'air de nuit sans lune : elle y entrait peu.
## Couvert, de 0 à 1, entre lesquels cela vient, et part de nuit où la lune et le couvert se mettent à compter.
const UNDER := 0.76
const UNDER_MOONLESS := 0.9
const COVER_FROM := 0.2
const COVER_FULL := 0.85
const NIGHT_MADE := 0.85
## Ce qu'une feuille laisse passer du ciel (`leaf_glow`, `cloud_light.gdshaderinc`) était le même à midi et à
## minuit : les fougères luisaient. Gain une fois la nuit venue, et part de nuit où il est entier.
const LEAF_GAIN := Vector3(1.1, 1.1, 1.2)
const LEAF_NIGHT := 0.5
## Parts de nuit entre lesquelles les feuilles elles-mêmes perdent leur couleur et leur éclat (`leaf_dull`).
const LEAF_DULL := Vector2(0.5, 0.85)
## Éclat d'une tache de lune sous les arbres, en part de la lumière de la lune à découvert.
const GAPS := 0.8
## Déchirure de leur bord (`moon_gap`), au plus 0,2 : au-delà, la fenêtre où le shader la lit serait trop étroite.
const TORN := 0.2
## Énergie du fond gardée la nuit : celle de h = 1,5. Le moteur la met dans la carte du ciel, puis l'éclairage
## global multiplie la carte par elle une seconde fois. À 0,075, l'air de nuit n'arrivait plus qu'au quart, et
## le sol sans lune était noir. Le ciel qu'on voit n'en change pas : `night_gain` la défait. Sous la lune, à
## découvert, elle descend jusqu'à `MOONLIT` : la lampe éclaire, et les ombres restent profondes. Plus bas,
## entrer dans un bois multipliait l'air par 3,7.
const HELD := 0.275
const MOONLIT := 0.095
const HELD_NIGHT := 0.77
## Hauteurs du soleil (degrés) entre lesquelles la lampe devient lune (`day_light.gd`).
const LAMP_FROM := -2.5
const LAMP_FULL := -7.0
## Parts de nuit entre lesquelles la brume de distance cesse de lire la carte du ciel, très floue, où l'air
## de nuit est bien plus fort que le ciel qu'on voit ; et sa clarté, sous celle du ciel à l'horizon, par part de
## nuit (`HAZE_NIGHTS`). Le soleil au ras de l'horizon, elle passait de trois fois celle du ciel opposé.
const HAZE_FROM := 0.12
const HAZE_ALONE := 0.32
const HAZE_NIGHTS: Array[float] = [0.10, 0.16, 0.22, 0.28, 0.35, 0.43, 0.50, 0.65]
const HAZE: Array[float] = [0.22, 0.17, 0.125, 0.080, 0.046, 0.028, 0.018, 0.007]
## Le soir, elle s'en va au rythme où l'air de nuit monte sur les pentes : partie plus vite, elle laissait une
## colline s'assombrir jusqu'à h = 1,33, puis s'éclaircir.
const DUSK_NIGHTS: Array[float] = [0.10, 0.16, 0.22, 0.28, 0.35, 0.44, 0.52, 0.62, 0.70, 0.78, 0.90]
const HAZE_DUSK: Array[float] = [0.22, 0.17, 0.125, 0.080, 0.046, 0.0345, 0.0245, 0.0118, 0.0092, 0.0073, 0.007]
## Hauteurs du soleil (degrés) entre lesquelles le bas du ciel, loin de lui, est rempli (`low_sky`).
const LOW_DARK := Vector2(-6.0, -3.2)
const LOW_LIGHT := Vector2(2.2, 7.0)
## La ceinture de Vénus (`dusk_belt`), dos au soleil, aube et soir. L'ombre de la Terre monte à mesure que le soleil
## s'enfonce de `d` : son bord se voit à d + d² / 2(BELT_AIR − d), là où la ligne du regard en sort à une dizaine de
## kilomètres d'altitude ; `BELT_LEAST` de plus, l'air sale de l'horizon. Hauteurs du soleil (degrés) où elle paraît
## et s'en va, où l'ombre s'efface, et où le rose pâlit.
const BELT_AIR := 3.6
const BELT_LEAST := 1.5
const BELT_DARK := Vector2(-6.0, -4.0)
const BELT_LIGHT := Vector2(4.0, 11.0)
const BELT_SHADOW := Vector2(-0.2, 1.4)
const BELT_ROSE := Vector2(0.0, 3.5)
## Le soir, dos au couchant, le côté des nuages à l'ombre n'est plus bleu-vert (`cloud_dusk`) : hauteurs du soleil
## (degrés) entre lesquelles cette teinte s'en va. L'aube garde la sienne ; la nuit, il ne reste rien à teinter.
const DUSK_TINT := Vector2(2.0, 7.0)
## Écart au cap de cuisson des nuages (degrés) où leurs bords rouges sont du mauvais côté, et hauteurs du
## soleil entre lesquelles ils reviennent à leur cuisson : une fois levé, son relief vaut mieux.
const TURNED_FROM := 30.0
const TURNED_FULL := 90.0
const PLAIN_FROM := -0.6
const PLAIN_FULL := 1.6
## La lune : nuits d'un cycle ; âge de la première nuit, tiré de la graine ; plus haut de sa course (degrés) et
## son cap, celui du soleil à midi ; ce qu'elle tourne pendant une nuit, de part et d'autre.
const CYCLE := 8.0
const FIRST_AGE := Vector2(0.40, 0.50)
const MOON_TOP := 55.0
const MOON_NOON := (DayLight.DUSK_TURN + DayLight.DAWN_TURN) * 0.5
const MOON_SWING := 45.0
## Taille du disque, la lune de la rive valant 1 : 1,5° au lieu de 2,4.
const MOON_SIZE := 0.625
## Hauteurs (degrés) entre lesquelles elle se met à éclairer, et celle sous laquelle l'air la rougit.
const MOON_FROM := 2.0
const MOON_FULL := 9.0
const MOON_RED := 10.0
const MOON_LOW_TONE := Vector3(0.80, 0.42, 0.19)
## Part de la Voie lactée qu'une pleine lune efface.
const MOON_DROWNS := 0.65

## `--moon=off`, pour comparer : la lune d'avant, fixe et pleine, et ses nuages gris.
static var still := "--moon=off" in OS.get_cmdline_user_args()

## `--night-floor=off`, pour comparer : l'énergie du fond descend à 0,075 partout.
static var sinks := "--night-floor=off" in OS.get_cmdline_user_args()

## `--low-sky=off`, pour comparer : le bas du ciel sombre loin du soleil, et la brume plus claire que lui.
static var bare_low := "--low-sky=off" in OS.get_cmdline_user_args()

## `--leaf-sky=off` et `--moon-gaps=off`, pour comparer : les feuillages qui luisent, la lune absente des bois.
static var glows := "--leaf-sky=off" in OS.get_cmdline_user_args()
static var closed := "--moon-gaps=off" in OS.get_cmdline_user_args()

## `--moon-torn=off`, pour comparer : des taches de lune au bord rond et lisse.
static var smooth := "--moon-torn=off" in OS.get_cmdline_user_args()

## `--dusk-belt=off`, pour comparer : le ciel orange dos au soleil, à l'aube et le soir.
static var orange := "--dusk-belt=off" in OS.get_cmdline_user_args()

## `--cloud-dusk=off`, pour comparer : le dessous des nuages bleu-vert le soir.
static var teal := "--cloud-dusk=off" in OS.get_cmdline_user_args()
## La couche de pluie, à l'horizon puis au zénith : celle de `rain_layer` (`night_sky.gdshaderinc`), que les flaques
## renvoient (`open_mirror`, `open_ground.gdshaderinc`).
const RAIN_SKY: Array[Vector3] = [Vector3(0.405, 0.427, 0.465), Vector3(0.525, 0.552, 0.595)]
## `--rain-sky=thin`, pour comparer : sous la pluie, le voile gris d'avant, qui laissait voir soleil et cumulus.
static var thin_lid := "--rain-sky=thin" in OS.get_cmdline_user_args()

var _seed := 1
var _dome: ShaderMaterial
var _light: RefCounted
var _sent := {}
## Part du ciel dans la brume de distance, telle que le paysage la règle.
var _haze_sky := 0.0


## `light` : la lumière du jour, déjà posée à l'heure dite quand `follow` est appelé.
func _init(world_seed: int, dome: ShaderMaterial, light: RefCounted) -> void:
	_seed = world_seed
	_dome = dome
	_light = light
	_haze_sky = light._land._environment.fog_aerial_perspective


## Les feuillages et les ombres sont à tout le jeu : on les rend comme on les a trouvés.
func _exit_tree() -> void:
	_share(&"leaf_sky", leaf_sky(0.0))
	_share(&"moon_gaps", 0.0)
	_share(&"moon_torn", 0.0)
	_share(&"leaf_dull", 0.0)


## Une image, juste après la lumière.
func follow(day: int, hour: float) -> void:
	var air: Environment = _light._land._environment
	var high: float = _light.height_at(hour)
	var moon := moon_light(moon_age(_seed, day), hour)
	var cover := _cover()
	var energy := air.background_energy_multiplier
	if not sinks:
		var moonlit := moon * smoothstep(LAMP_FROM, LAMP_FULL, high) * (1.0 - cover)
		# Par rapport, et non par écart : chaque pas vers le bois change l'air d'autant.
		var held := maxf(energy, HELD)
		energy = held * pow(maxf(energy, MOONLIT) / held, moonlit)
		air.background_energy_multiplier = energy
	_put(&"night", _light.night)
	_put(&"night_gain", 1.0 / maxf(energy, 0.01))
	_follow_moon(moon_age(_seed, day), hour)
	_put(&"cloud_day", cloud_day(high))
	_put(&"cloud_shade", cloud_shade(high))
	_put(&"cloud_turn", cloud_turn(high, _light._course()))
	_put(&"cloud_dusk", Vector3.ZERO if teal or hour < 0.5 or hour > 2.3 else cloud_dusk(high, _light._course()))
	_put(&"cloud_hides", 1.0)
	_put(&"star_light", star_light(high))
	_put(&"star_air", 1.0)
	_put(&"rain_lid", 0.0 if thin_lid else 1.0)
	_mirror(cloud_shade(high) * energy, 0.0 if thin_lid else _light.shut(_light._land._grade.cloud) * (1.0 - _light.night))
	_put(&"low_sky", 0.0 if bare_low else low_sky(high))
	_put(&"dusk_belt", Vector4.ZERO if orange else dusk_belt(high))
	var made := smoothstep(NIGHT_MADE, 1.0, _light.night)
	_share(&"leaf_sky", leaf_sky(0.0 if glows else _light.night))
	_share(&"moon_gaps", 0.0 if closed else GAPS * cover * made)
	_share(&"moon_torn", 0.0 if smooth else TORN)
	_share(&"leaf_dull", 0.0 if glows else leaf_dull(_light.night))
	var dim := lerpf(1.0, moonless(moon, cover, air.sdfgi_enabled), made)
	if hour > 2.3 and _light.runs and _light._slow:
		dim *= _along(DAWN_KEEP, _light.night)
	_put(&"dusk_air", dusk_air(_light.night, energy) * dim)
	# Heure figée : la lumière ne rend pas l'ambiance à chaque image, on n'y touche pas.
	if _light.runs:
		air.ambient_light_energy *= far_share(_light.night, air.ambient_light_sky_contribution, cover * made) * dim
		var alone := smoothstep(HAZE_FROM, HAZE_ALONE, _light.night)
		var haze := _along(HAZE, _light.night, HAZE_NIGHTS)
		if hour < 2.3:
			haze = _along(HAZE_DUSK, _light.night, DUSK_NIGHTS)
		if bare_low:
			alone = smoothstep(0.35, 0.47, _light.night)
			haze = lerpf(0.018, 0.007, smoothstep(0.5, 0.65, _light.night))
		air.fog_aerial_perspective = _haze_sky * (1.0 - alone)
		var bright := air.fog_light_color.srgb_to_linear().get_luminance() * air.fog_light_energy
		air.fog_light_energy *= lerpf(1.0, minf(haze / maxf(bright, 0.001), 1.0), alone)


## La couche de pluie que les flaques renvoient, dite au sol. `day` : sa clarté à cette heure ; `share` : part du reflet
## calculé, le reste au moteur, qui a le vrai ciel, clair ou de nuit.
func _mirror(day: float, share: float) -> void:
	var ground: Variant = _light._land.get(&"ground")
	if ground == null or ground.get(&"near_material") == null:
		return
	var low := RAIN_SKY[0] * day
	var seen := [Vector4(low.x, low.y, low.z, share), RAIN_SKY[1] * day]
	if _sent.get(&"pool_sky") == seen:
		return
	_sent[&"pool_sky"] = seen
	ground.near_material.set_shader_parameter(&"pool_sky_low", seen[0])
	ground.near_material.set_shader_parameter(&"pool_sky_high", seen[1])


## Lumière directe qui reste aux nuages sous un soleil à `high` degrés.
static func cloud_day(high: float) -> Vector3:
	var at := _between(high)
	return LIT[int(at)].lerp(LIT[int(at) + 1], fposmod(at, 1.0)) if at < HIGH.size() - 1 else LIT[-1]


## Lumière du ciel qui reste sur leurs côtés à l'ombre.
static func cloud_shade(high: float) -> float:
	var at := _between(high)
	return lerpf(SHADE[int(at)], SHADE[int(at) + 1], fposmod(at, 1.0)) if at < HIGH.size() - 1 else SHADE[-1]


## Vers le vrai soleil, à plat, long de la part où les nuages sont teintés d'après lui ; nul quand il est
## du côté de la cuisson. `turn` : son cap.
static func cloud_turn(high: float, turn: float) -> Vector3:
	var apart := absf(wrapf(turn - DayLight.DUSK_TURN, -180.0, 180.0))
	var part := smoothstep(TURNED_FROM, TURNED_FULL, apart) * (1.0 - smoothstep(PLAIN_FROM, PLAIN_FULL, high))
	var way := PI + deg_to_rad(turn)
	return Vector3(sin(way), 0.0, cos(way)) * part


## Vers le soleil du soir, à plat, long de la part où l'ombre des nuages prend la teinte du crépuscule.
static func cloud_dusk(high: float, turn: float) -> Vector3:
	var way := PI + deg_to_rad(turn)
	return Vector3(sin(way), 0.0, cos(way)) * smoothstep(-8.0, -6.0, high) * (1.0 - smoothstep(DUSK_TINT.x, DUSK_TINT.y, high))


## Éclat des étoiles ; la Voie lactée, plus pâle, le prend deux fois et vient donc après.
static func star_light(high: float) -> float:
	return smoothstep(STARS_FROM, STARS_FULL, high)


## Ce que les feuilles lisent du ciel : gain, puis part de nuit. (1, 1, 1, 0) de jour.
static func leaf_sky(night: float) -> Vector4:
	var part := smoothstep(0.0, LEAF_NIGHT, night)
	var gain := Vector3.ONE.lerp(LEAF_GAIN, part)
	return Vector4(gain.x, gain.y, gain.z, part)


## Part de nuit où les feuilles perdent leur couleur : nulle au crépuscule et à l'aube.
static func leaf_dull(night: float) -> float:
	return smoothstep(LEAF_DULL.x, LEAF_DULL.y, night)


## La ceinture de Vénus : part, sinus du haut de l'ombre, force de l'ombre, force du rose.
static func dusk_belt(high: float) -> Vector4:
	var part := smoothstep(BELT_DARK.x, BELT_DARK.y, high) * (1.0 - smoothstep(BELT_LIGHT.x, BELT_LIGHT.y, high))
	if part <= 0.0:
		return Vector4.ZERO
	var down := maxf(-high, 0.0)
	var top := minf(BELT_LEAST + down + down * down / (2.0 * maxf(BELT_AIR - down, 0.9)), 7.0)
	var shadow := 1.0 - smoothstep(BELT_SHADOW.x, BELT_SHADOW.y, high)
	return Vector4(part, sin(deg_to_rad(top)), shadow, 1.0 - smoothstep(BELT_ROSE.x, BELT_ROSE.y, high))


## Part du remplissage du ciel bas : nulle de jour et en pleine nuit.
static func low_sky(high: float) -> float:
	return smoothstep(LOW_DARK.x, LOW_DARK.y, high) * (1.0 - smoothstep(LOW_LIGHT.x, LOW_LIGHT.y, high))


## L'air de nuit de la lumière, pour la carte du ciel que lit l'éclairage global ; `energy` :
## celle du fond, qui multiplie cette carte.
static func dusk_air(night: float, energy: float) -> Vector3:
	var air := DayLight.NIGHT_AIR.srgb_to_linear()
	return Vector3(air.r, air.g, air.b) * _dusk(night) * _need(night) / maxf(energy, 0.01)


## Ce qu'il faut garder de la couleur d'ambiance pour qu'elle donne `FAR`, ou `UNDER` au plus à couvert.
static func far_share(night: float, from_sky: float, cover := 0.0) -> float:
	var plain := (1.0 - from_sky) * lerpf(1.0, DayLight.NIGHT_POWER, night)
	var far := _along(FAR, night)
	return minf(lerpf(far, minf(far, UNDER), cover) / plain, 1.0) if plain > 0.0 else 1.0


## Part de l'air de nuit que laisse une lune qui éclaire de `moon` (0 à 1). `bounced` : l'éclairage global tourne.
static func moonless(moon: float, cover: float, bounced := true) -> float:
	var open := MOONLESS if bounced else MOONLESS_FLAT
	return lerpf(lerpf(open, UNDER_MOONLESS, cover), 1.0, moon)


## Couvert des arbres autour du joueur, de 0 à 1, sur une quinzaine de mètres : il vient et s'en va en marchant.
func _cover() -> float:
	return 0.0 if _light.night <= HELD_NIGHT else covered()


## Le même, à toute heure.
func covered() -> float:
	var shade: Variant = _light._land.ground.get("shade")
	if shade == null:
		return 0.0
	var sum := 0.0
	for k in 9:
		sum += shade.canopy_at(shade.eye + Vector2(k % 3 - 1, int(k / 3.0) - 1) * 6.0)
	return smoothstep(COVER_FROM, COVER_FULL, sum / 9.0)


static func _dusk(night: float) -> float:
	return DayLight.NIGHT_POWER * night


static func _need(night: float) -> float:
	return _along(NEED, night)


## La valeur de `row` à cette part de nuit.
static func _along(row: Array[float], night: float, nights := NIGHTS) -> float:
	for i in nights.size() - 1:
		if night < nights[i + 1]:
			return lerpf(row[i], row[i + 1], clampf(inverse_lerp(nights[i], nights[i + 1], night), 0.0, 1.0))
	return row[-1]


## 0 nouvelle, 0,5 pleine. Le premier jour est 1. `rand_from_seed` : même graine, même lune.
static func moon_age(world_seed: int, day: int) -> float:
	var drawn := float(absi(rand_from_seed(world_seed)[0]) % 1000) / 999.0
	return fposmod(lerpf(FIRST_AGE.x, FIRST_AGE.y, drawn) + (day - 1) / CYCLE, 1.0)


## Vers la lune. Pleine, elle est au plus haut au milieu de la nuit ; au premier quartier elle s'y couche,
## au dernier elle s'y lève.
static func moon_way(age: float, hour: float) -> Vector3:
	if still:
		var turn := PI + deg_to_rad(DayLight.MOON.y)
		return Basis.from_euler(Vector3(deg_to_rad(-DayLight.MOON.x), turn, 0.0)).z
	return _on_course(_moon_turn(age, hour))


## D'où le soleil éclaire la lune : sur la même course, en avance de son âge.
static func moon_sun(age: float, hour: float) -> Vector3:
	return _on_course(_moon_turn(age, hour) + 360.0 * age)


## Part de lumière de la lune selon son âge : 1 pleine, 0,45 à la moitié, 0 nouvelle.
static func moon_share(age: float) -> float:
	return pow(0.5 - 0.5 * cos(TAU * age), 1.15)


## Ce qu'elle éclaire à cette heure, de 0 à 1 : rien sous l'horizon.
static func moon_light(age: float, hour: float) -> float:
	if still:
		return 1.0
	return moon_share(age) * smoothstep(MOON_FROM, MOON_FULL, _moon_high(age, hour))


static func _moon_high(age: float, hour: float) -> float:
	return rad_to_deg(asin(clampf(moon_way(age, hour).y, -1.0, 1.0)))


## Degrés depuis le plus haut de la course, vers le couchant.
static func _moon_turn(age: float, hour: float) -> float:
	return 180.0 * (1.0 - 2.0 * age) + MOON_SWING * (hour - 2.0)


static func _on_course(turned: float) -> Vector3:
	var cap := PI + deg_to_rad(MOON_NOON)
	var top := deg_to_rad(MOON_TOP)
	var noon := Vector3(sin(cap) * cos(top), sin(top), cos(cap) * cos(top))
	var west := PI + deg_to_rad(MOON_NOON - 90.0)
	var turn := deg_to_rad(turned)
	return noon * cos(turn) + Vector3(sin(west), 0.0, cos(west)) * sin(turn)


func _follow_moon(age: float, hour: float) -> void:
	var light := moon_light(age, hour)
	_put(&"moon_dir", moon_way(age, hour))
	if still:
		return
	_put(&"moon_sun", moon_sun(age, hour))
	_put(&"moon_size", MOON_SIZE)
	_put(&"moon_tone", MOON_LOW_TONE.lerp(Vector3.ONE, smoothstep(0.0, MOON_RED, _moon_high(age, hour))))
	_put(&"moon_light", light)
	_put(&"milky_light", 1.0 - MOON_DROWNS * light)
	_put(&"cloud_moon", 1.0)


## Rang dans `HIGH`, avec sa part entre deux.
static func _between(high: float) -> float:
	for i in HIGH.size() - 1:
		if high < HIGH[i + 1]:
			return i + clampf(inverse_lerp(HIGH[i], HIGH[i + 1], high), 0.0, 1.0)
	return HIGH.size() - 1


## Réglage commun à tous les shaders (`project.godot`), et non au seul ciel.
func _share(key: StringName, value: Variant) -> void:
	if _sent.get(key) != value:
		_sent[key] = value
		RenderingServer.global_shader_parameter_set(key, value)


func _put(key: StringName, value: Variant) -> void:
	if _sent.get(key) != value:
		_sent[key] = value
		_dome.set_shader_parameter(key, value)
