extends RefCounted
## L'air de chaque pays du monde ouvert (`docs/systemes/air-des-pays.md`) : brume, soleil, bleu du ciel, brume du
## matin, tirés du climat sous le joueur. Il multiplie ce que l'heure et la météo ont posé, sans le remplacer ; la
## nuit et la pluie le ramènent à l'air commun. Affichage seulement ; par la hauteur du soleil de midi, la chaleur ressentie
## change d'un dixième de degré au plus, juste avant le soir.
##
## Pas de table par biome : douze causes, chacune de 0 à 1 et continue sur la carte. Leurs effets se multiplient,
## donc aucune frontière. La forêt tempérée n'en a aucune : c'est l'air d'avant, exactement.
##
## `--country-air=off` : cet objet n'existe pas.

const OpenSky := preload("res://weather/open_sky.gd")

enum { DRY, GOLD, SCRUB, STEPPE, HUMID, BOREAL, COLD, ICE, MARSH, ASH, SALT, HIGH }
const COUNT := 12
const NAMES: Array[StringName] = [
	&"sec", &"doré", &"maquis", &"steppe", &"moite", &"boréal", &"froid", &"glace", &"marais", &"cendre", &"sel", &"haut"
]

## Ce que fait chaque cause, entière, à l'air d'avant. La glace vient toujours avec le froid : elle lui reprend le
## bleu du ciel et du lointain, et lui rend la force du soleil sur la neige. Des facteurs : épaisseur de la brume, force du soleil, sa
## teinte, couleur de la brume (linéaire), part du ciel dans cette couleur, voile du ciel (`site_dust` : la part de
## Mie), son bleu (`site_ray`), saturation, contraste ; puis des degrés de plus ou de moins au soleil de midi.
const CAUSES: Array[Array] = [
	[0.66, 1.05, Vector3(1.02, 1.00, 0.95), Vector3(1.90, 1.50, 1.00), 0.62, Vector3(3.40, 2.70, 1.70), Vector3(1.00, 1.00, 1.00), 0.95, 1.03, 5.0],
	[1.05, 1.02, Vector3(1.03, 1.00, 0.93), Vector3(2.00, 1.60, 1.00), 0.66, Vector3(2.60, 2.00, 1.30), Vector3(1.00, 1.00, 1.00), 1.02, 1.00, 5.0],
	[0.75, 1.06, Vector3(1.00, 1.00, 1.00), Vector3(1.20, 1.40, 1.65), 0.80, Vector3(0.80, 0.80, 0.85), Vector3(1.00, 1.00, 1.00), 1.04, 1.03, 3.0],
	[0.85, 1.02, Vector3(1.00, 1.00, 0.99), Vector3(1.10, 1.20, 1.30), 0.90, Vector3(0.90, 0.90, 0.90), Vector3(1.00, 1.00, 1.00), 1.00, 1.01, 0.0],
	[1.75, 0.94, Vector3(1.02, 1.00, 0.96), Vector3(1.40, 1.95, 2.60), 0.62, Vector3(3.00, 3.10, 3.20), Vector3(1.00, 1.00, 1.00), 1.00, 0.98, 5.0],
	[0.85, 1.00, Vector3(0.99, 1.00, 1.02), Vector3(1.15, 1.45, 1.85), 0.72, Vector3(0.70, 0.70, 0.75), Vector3(1.00, 1.00, 1.00), 0.98, 1.00, -3.0],
	[0.68, 1.02, Vector3(0.97, 1.00, 1.05), Vector3(0.45, 1.15, 3.10), 0.75, Vector3(0.30, 0.30, 0.35), Vector3(0.76, 0.925, 1.025), 0.99, 0.99, -7.0],
	[1.00, 1.08, Vector3(1.00, 1.00, 1.00), Vector3(2.18, 1.17, 0.68), 1.00, Vector3(1.60, 1.60, 1.60), Vector3(1.316, 1.081, 0.976), 0.94, 1.05, 0.0],
	[1.30, 0.95, Vector3(1.00, 1.00, 0.96), Vector3(1.25, 1.05, 0.68), 0.90, Vector3(1.30, 1.30, 1.20), Vector3(1.00, 1.00, 1.00), 0.95, 0.97, 0.0],
	[1.35, 0.92, Vector3(1.00, 0.97, 0.93), Vector3(1.30, 1.00, 0.75), 0.80, Vector3(2.00, 1.80, 1.60), Vector3(1.00, 1.00, 1.00), 0.90, 1.00, 0.0],
	[1.35, 1.00, Vector3(1.00, 1.00, 1.00), Vector3(1.20, 1.24, 1.26), 0.95, Vector3(1.70, 1.70, 1.70), Vector3(1.00, 1.00, 1.00), 0.98, 0.985, 0.0],
	[0.75, 1.06, Vector3(0.99, 1.00, 1.03), Vector3(0.95, 1.08, 1.25), 0.80, Vector3(0.40, 0.40, 0.45), Vector3(1.00, 1.00, 1.00), 1.02, 1.02, 0.0],
]
## Place de chaque effet dans la somme : `CAUSES` à plat.
enum { THICK, POWER, SUN, HAZE = 5, SHARE = 8, DUST, RAY = 12, RICH = 15, PUNCH, NOON, WIDTH }
## Bornes de l'épaisseur : plus fin, on verrait le bord du sol dessiné, à 1 100 m ; plus épais, plus rien.
const THIN := 0.60
const MURKY := 2.60
## Et du voile du ciel : au-delà, le tour du soleil brûlerait.
const VEILED := 4.0

## Brume d'avant (1/m), sur laquelle l'épaisseur joue ; ce que la pluie y ajoute reste entier.
const AIR := 0.00036
## La brume du matin : la plus dense, en plus (1/m, brume en volume), et ce qu'elle ajoute alors au lointain.
const MIST := 0.0034
const MIST_FAR := 0.8
## Au marais, le ciel ouvert éclaire toute la brume : moins épaisse, moins de soleil dedans, plus de ciel, et froide.
## Sans cela elle prend la couleur de la poussière, sauf vers le soleil.
const MARSH_THICK := 0.62
const MARSH_LAMP := 0.45
const MARSH_SKY := 1.4
const MARSH_TINT := Vector3(0.84, 1.00, 1.20)
## La vapeur du pays moite, tout le jour (1/m, en volume) : à ciel ouvert, et ce qu'elle gagne sous les arbres, où
## le ciel n'éclaire plus qu'à moitié. Sa teinte, sous eux.
const STEAM := 0.0006
const STEAM_UNDER := 0.0035
const STEAM_TINT := Vector3(1.15, 1.04, 0.82)
## Son heure : elle vient à la fin de la nuit, pleine au lever (3,0, soit 0,0), partie en un quart de jour.
const MIST_RISES := Vector2(2.62, 2.90)
const MIST_LIFTS := Vector2(0.03, 0.25)
## Hauteur de l'œil au-dessus du sol (m) où on en sort : le moteur ne sait pas la poser en couche.
const MIST_TOP := Vector2(18.0, 70.0)

## Hauteurs du soleil (degrés) entre lesquelles teintes et couleurs viennent : à l'aube et au soir, celles du ciel
## commandent. Parts de nuit entre lesquelles l'épaisseur rend la place, là où `open_sky.gd` compense la brume.
const DAY := Vector2(2.0, 14.0)
const DARK := Vector2(0.12, 0.32)
## La couverture qui ferme le ciel (`open_light.gd`, `SHUT_FULL`), et ce que l'épaisseur du pays garde dessous.
const CLOSED := 0.85
const WASHED := 0.35

## Attente entre deux lectures de la carte (s), temps pour rejoindre ce qu'elle dit (s), et pas (m) qui n'est plus
## une marche mais un voyage : l'air y saute, derrière le rideau.
const EVERY := 0.5
const GLIDE := 5.0
const LEAP := 100.0
## Après un saut, le temps (s) où tout se pose encore d'un coup : le couvert des arbres arrive avec le sol.
const FRESH := 0.6
## Le soleil de midi change de hauteur à ce pas (degrés par seconde) au plus. Sa course du jour en fait 0,7 à 0,9.
const SUN_PACE := 0.05
## Pas du climat lissé : quatre cases de 48 m, lues en B-spline cubique. L'air change sur un demi-kilomètre.
const CELL := 192.0
const CELLS := Vector2i(336, 168)

## Degrés ajoutés au soleil de midi (`open_light.gd`).
var noon := 0.0
## Les causes, là où l'on est, puis la brume du matin que le lieu peut porter, et le couvert des arbres (0 à 1).
var causes := PackedFloat32Array()
var damp := 0.0
var cover := 0.0

static var _logs := PackedFloat32Array()

var _land: Node3D
var _climate: Image
var _goal := PackedFloat32Array()
var _damp_goal := 0.0
var _cover_goal := 0.0
var _fresh := 0.0
var _ground := 0.0
var _last := Vector2.INF
var _left := 0.0
var _mix := PackedFloat32Array()
var _sent := {&"site_dust": Vector3.ONE, &"site_ray": Vector3.ONE}
# Ce que le paysage a posé, avant nous.
var _mist := 0.0
var _albedo := Color.WHITE
var _lamp := 1.0
var _share := 0.0
var _punch := 1.0
var _density := 0.0
var _haze := Color.WHITE


static func wanted(told: String) -> bool:
	return told != "off"


## `climate` : la couche 1 de `PlanetMap.overview` (température, eau, lumière, biome). Vide : l'air d'avant.
func _init(land: Node3D, climate: PackedByteArray) -> void:
	_land = land
	var air: Environment = land._environment
	_mist = air.volumetric_fog_density
	_albedo = air.volumetric_fog_albedo
	_lamp = land._sun.light_volumetric_fog_energy
	_share = air.fog_aerial_perspective
	_punch = air.adjustment_contrast
	take()
	causes.resize(COUNT)
	_goal.resize(COUNT)
	_mix = mixed(causes)
	if climate.is_empty():
		push_error("OPEN WORLD: no climate, every country keeps the plain air")
		return
	_climate = Image.create_from_data(CELLS.x * 4, CELLS.y * 4, false, Image.FORMAT_RGBA8, climate)
	_climate.convert(Image.FORMAT_RGBAF)
	_climate.shrink_x2()
	_climate.shrink_x2()


## Juste après la météo, qui vient de reposer la brume et sa couleur.
func take() -> void:
	_density = _land._environment.fog_density
	_haze = _land._environment.fog_light_color


## Une image, avant la lumière. `place` : le corps, en mètres du monde.
func follow(place: Vector2, delta: float) -> void:
	if _climate == null:
		return
	if _last.distance_to(place) > LEAP:
		_fresh = FRESH
	var leapt := _fresh > 0.0
	_fresh -= delta
	_last = place
	_left -= delta
	if leapt or _left <= 0.0:
		_left = EVERY
		_look(place)
	var part := 1.0 if leapt else 1.0 - exp(-delta / GLIDE)
	var moved := false
	for k in COUNT:
		if causes[k] == _goal[k]:
			continue
		var next := lerpf(causes[k], _goal[k], part)
		causes[k] = _goal[k] if leapt or absf(next - _goal[k]) < 0.0005 else next
		moved = true
	damp = lerpf(damp, _damp_goal, part)
	cover = lerpf(cover, _cover_goal, part)
	if moved:
		_mix = mixed(causes)
	noon = _mix[NOON] if leapt else move_toward(noon, _mix[NOON], SUN_PACE * delta)


func _look(place: Vector2) -> void:
	var source: Object = _land.ground.source
	if not source.has_method("heard"):
		return
	var told: Dictionary = source.call("heard", int(place.x * 1000.0), int(place.y * 1000.0))
	if told.is_empty():
		return
	var weather := climate_at(place)
	_goal = causes_of(weather.x, weather.y, told)
	_damp_goal = damp_of(weather.x, weather.y, told)
	_ground = maxf(told.altitude, 0.0)
	_cover_goal = _covered()


## Couvert des arbres sur une quinzaine de mètres, comme `open_sky.gd` le lit la nuit.
func _covered() -> float:
	var shade: Variant = _land.ground.get("shade")
	if shade == null:
		return 0.0
	var sum := 0.0
	for k in 9:
		sum += shade.canopy_at(shade.eye + Vector2(k % 3 - 1, int(k / 3.0) - 1) * 6.0)
	return smoothstep(OpenSky.COVER_FROM, OpenSky.COVER_FULL, sum / 9.0)


## Température (°C) et eau (0 à 1) du pays, lissées.
func climate_at(place: Vector2) -> Vector2:
	var spot := place / CELL - Vector2.ONE * 0.5
	var base := spot.floor()
	var along := _spline(spot.x - base.x)
	var down := _spline(spot.y - base.y)
	var out := Vector2.ZERO
	for j in 4:
		var y := clampi(int(base.y) + j - 1, 0, CELLS.y - 1)
		for i in 4:
			var c := _climate.get_pixel(posmod(int(base.x) + i - 1, CELLS.x), y)
			out += Vector2(c.r, c.g) * along[i] * down[j]
	# `Climate::temperature` : °C = 0,8 × valeur − 20, la valeur allant de 0 à 100.
	return Vector2(out.x * 80.0 - 20.0, out.y)


static func _spline(t: float) -> PackedFloat32Array:
	var u := 1.0 - t
	var a := u * u * u / 6.0
	var b := (3.0 * t * t * t - 6.0 * t * t + 4.0) / 6.0
	var d := t * t * t / 6.0
	return PackedFloat32Array([a, b, 1.0 - a - b - d, d])


## Les causes d'un climat. `told` : ce que `WorldGround.heard` dit du lieu, continu lui aussi.
static func causes_of(warm: float, water: float, told: Dictionary) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(COUNT)
	var biomes: PackedFloat32Array = told.biomes
	out[DRY] = smoothstep(0.30, 0.06, water) * smoothstep(4.0, 14.0, warm)
	out[GOLD] = smoothstep(0.62, 0.46, water) * smoothstep(0.06, 0.28, water) * smoothstep(17.0, 23.0, warm)
	out[SCRUB] = smoothstep(0.58, 0.42, water) * smoothstep(0.08, 0.28, water) * smoothstep(10.0, 14.0, warm) * smoothstep(23.0, 17.0, warm)
	out[STEPPE] = smoothstep(0.50, 0.32, water) * smoothstep(-2.0, 3.0, warm) * smoothstep(14.0, 10.0, warm)
	out[HUMID] = smoothstep(0.50, 0.66, water) * smoothstep(16.0, 24.0, warm)
	out[BOREAL] = smoothstep(0.24, 0.40, water) * smoothstep(-6.0, -1.0, warm) * smoothstep(7.0, 2.0, warm)
	out[COLD] = smoothstep(1.0, -5.0, warm)
	out[ICE] = smoothstep(-9.0, -15.0, warm)
	out[MARSH] = biomes[9]
	# Le souffle d'un volcan porte plus loin que sa roche.
	out[ASH] = smoothstep(0.02, 0.60, biomes[11])
	out[SALT] = smoothstep(700.0, 60.0, told.sea)
	out[HIGH] = smoothstep(80.0, 340.0, told.altitude)
	return out


## La brume que le lieu porte au lever : il faut un pays humide, puis un creux, une rivière ou un marais.
static func damp_of(warm: float, water: float, told: Dictionary) -> float:
	var marsh: float = told.biomes[9]
	var moist := maxf(marsh, smoothstep(0.30, 0.70, water) * smoothstep(-6.0, 6.0, warm))
	var low := maxf(smoothstep(260.0, 30.0, told.river), smoothstep(0.65, 0.30, told.ridge))
	low = maxf(low, maxf(marsh, 0.8 * smoothstep(0.50, 0.66, water) * smoothstep(16.0, 24.0, warm)))
	return moist * lerpf(0.25, 1.0, low) * lerpf(1.0, MARSH_THICK, marsh) * smoothstep(340.0, 80.0, told.altitude)


## Les effets des causes réunies : produit des facteurs, somme des degrés.
static func mixed(shares: PackedFloat32Array) -> PackedFloat32Array:
	if _logs.is_empty():
		for cause: Array in CAUSES:
			for value: Variant in cause:
				if value is Vector3:
					_logs.append_array([log(value.x), log(value.y), log(value.z)])
				else:
					_logs.append(log(value) if _logs.size() % WIDTH != NOON else value)
	var out := PackedFloat32Array()
	out.resize(WIDTH)
	for k in COUNT:
		if shares[k] == 0.0:
			continue
		for i in WIDTH:
			out[i] += shares[k] * _logs[k * WIDTH + i]
	for i in NOON:
		out[i] = exp(out[i])
	out[THICK] = clampf(out[THICK], THIN, MURKY)
	for i in 3:
		out[DUST + i] = minf(out[DUST + i], VEILED)
	return out


## Part de la brume du matin à cette heure (0 départ, 1 soir, 2 nuit, 3 aube).
static func morning(hour: float) -> float:
	return smoothstep(MIST_RISES.x, MIST_RISES.y, hour) if hour > 1.5 else 1.0 - smoothstep(MIST_LIFTS.x, MIST_LIFTS.y, hour)


## Après la lumière du jour, avant le ciel de nuit (`sky`, s'il existe). `high` : hauteur du soleil (degrés).
## Chaque réglage est réécrit à chaque image : `under_water.gd` reconnaît ainsi ce qui n'est pas à lui.
func apply(hour: float, high: float, night: float, sky: Node) -> void:
	var air: Environment = _land._environment
	var sun: DirectionalLight3D = _land._sun
	var fair := 1.0 - smoothstep(0.0, CLOSED, _land._grade.cloud)
	var day := smoothstep(DAY.x, DAY.y, high) * fair
	var up: float = _land.walker.camera.global_position.y - _ground
	var level := smoothstep(MIST_TOP.y, MIST_TOP.x, up) * fair
	var lit := smoothstep(DARK.y, DARK.x, night)
	var mist := damp * morning(hour) * level * lit
	var steam := causes[HUMID] * (STEAM + STEAM_UNDER * cover) * level * lit
	var thick := 1.0 + (_mix[THICK] * (1.0 + MIST_FAR * mist) - 1.0) * lerpf(WASHED, 1.0, fair) * lit
	air.fog_density = _density + AIR * (thick - 1.0)
	air.volumetric_fog_density = _mist + maxf(MIST * mist, steam)
	_light_mist(air, sun, causes[MARSH] * mist, causes[HUMID] * cover * level * lit * (1.0 - mist))
	air.adjustment_contrast = _punch * pow(_mix[PUNCH], day)
	air.adjustment_saturation *= pow(_mix[RICH], day)
	air.fog_aerial_perspective = _share * pow(_mix[SHARE], day)
	if sky != null:
		sky._haze_sky = air.fog_aerial_perspective
	var haze := _tint(HAZE, day)
	var plain := _haze.srgb_to_linear()
	air.fog_light_color = _haze if haze == Vector3.ONE else Color(plain.r * haze.x, plain.g * haze.y, plain.b * haze.z).linear_to_srgb()
	var tone := _tint(SUN, day)
	sun.light_energy *= pow(_mix[POWER], day)
	sun.light_color = Color(sun.light_color.r * tone.x, sun.light_color.g * tone.y, sun.light_color.b * tone.z)
	_paint(&"site_dust", _tint(DUST, day))
	_paint(&"site_ray", _tint(RAY, day))


## Ce que la brume en volume prend de lumière : au marais le matin, sous les arbres d'un pays moite le jour.
func _light_mist(air: Environment, sun: DirectionalLight3D, marsh: float, under: float) -> void:
	sun.light_volumetric_fog_energy = _lamp * pow(MARSH_LAMP, marsh)
	air.volumetric_fog_ambient_inject *= pow(MARSH_SKY, marsh)
	var tone := Vector3.ONE.lerp(MARSH_TINT, marsh) * Vector3.ONE.lerp(STEAM_TINT, under)
	var plain := _albedo.srgb_to_linear()
	air.volumetric_fog_albedo = _albedo if tone == Vector3.ONE else Color(plain.r * tone.x, plain.g * tone.y, plain.b * tone.z).linear_to_srgb()


## La voûte se recalcule quand on l'écrit : par pas qu'on ne voit pas.
func _paint(key: StringName, tone: Vector3) -> void:
	var gap: Vector3 = (tone - _sent[key]).abs()
	if gap[gap.max_axis_index()] > 0.004 or (tone == Vector3.ONE and _sent[key] != tone):
		_sent[key] = tone
		_land._dome.set_shader_parameter(key, tone)


func _tint(first: int, part: float) -> Vector3:
	return Vector3(pow(_mix[first], part), pow(_mix[first + 1], part), pow(_mix[first + 2], part))
