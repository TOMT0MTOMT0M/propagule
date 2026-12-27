extends RefCounted
## Les nuages du monde ouvert avancent (spec 036, étape 2). Tient l'heure des voûtes, leur glissement et leur
## lumière ; le ciel et l'eau les lisent par `open_clouds.gdshaderinc`. Le calendrier est dans
## `open_clouds_plan.gd`, le calcul dans `open_clouds_bake.gd`.
##
## Le vent emporte le champ : la dérive est une distance, fonction de la seule heure du monde. Même graine,
## même heure, même lieu : même ciel. Rien n'est à sauvegarder.
##
## Sans affichage, ou tant que `warm` n'a pas fini, les matières gardent la voûte fixe du chargement. Elles y reviennent
## si un envoi dure trop sur la carte (`open_clouds_bake.gd`, `STOP`).

## Les nuages du monde ouvert avancent-ils sans qu'on le demande ? **Le seul endroit à changer** pour basculer. Faux : la
## voûte fixe, et rien n'est créé ni envoyé sur la carte ; `--clouds=move` les met en marche. Vrai : `--clouds=still` les fige.
const MOVES := false
const Bake := preload("open_clouds_bake.gd")
const Plan := preload("open_clouds_plan.gd")
const OpenSky := preload("open_sky.gd")
const DayLight := preload("res://shore/day_light.gd")
## L'heure de la règle (0 à 3) en millisecondes : le jour, le soir, la nuit (`vitals.rs`).
const PARTS: Array[int] = [390_000, 60_000, 150_000]
const DAY_MS := 600_000
## En deçà de cette hauteur du soleil (degrés), les nuages prennent leur relief de la lune.
const SUN_GONE := -6.0
## La lumière qui sculpte ne rase pas plus que cela : plus bas, chaque nuage serait dans l'ombre du voisin.
const LOWEST := 3.0
## Hauteur dont la couleur est cuite, au moins. Plus bas, `open_sky.gd` la teinte et l'éteint d'heure en heure,
## d'après ses tables, établies pour cette hauteur.
const TONE_LOW := 14.0

## Images dessinées entre le retour à la voûte fixe et la fin des textures en marche : la carte a fini de les lire, et
## l'eau a recopié les réglages du ciel.
const LINGER := 8

## Recopiés du ciel sur l'eau : ce que `open_sky.gd` laisse de lumière aux nuages, d'heure en heure.
const HOURLY: Array[StringName] = [&"cloud_day", &"cloud_shade", &"cloud_dusk"]

var plan := Plan.new(drift)

var _seed := 1
## La lumière du monde (`world/open_light.gd`) : `runs`, et `height_at(heure)` en degrés.
var _lamp: Object
var _offset := Vector2i.ZERO
var _bake := Bake.new()
var _matters: Array[ShaderMaterial] = []
## La voûte fixe que chacune lisait avant nous.
var _fixed: Array[Variant] = []
var _shown: Plan.Dome
## Images à attendre encore avant de rendre les textures ; 0 : rien à rendre.
var _lingers := 0


func _init(world_seed: int, lamp: Object) -> void:
	_seed = world_seed
	_lamp = lamp
	var first := rand_from_seed(world_seed)
	# `first[1]` rend la graine reçue : le second tirage serait le même que le premier.
	var second := rand_from_seed(first[0])
	_offset = Vector2i(posmod(first[0], Plan.LOOP), posmod(second[0], Plan.LOOP))


## Ce que demande `--clouds=` : vrai, le monde crée cet objet ; faux, il ne crée rien.
static func wanted(option: String) -> bool:
	return option == "move" or (MOVES and option not in ["still", "off"])


## Millisecondes écoulées depuis le premier matin.
static func clock_ms(day: int, hour: float) -> int:
	var at := (day - 1) * DAY_MS
	for i in PARTS.size():
		at += int(PARTS[i] * clampf(hour - i, 0.0, 1.0))
	return at


## Le jour (à partir de 1) et l'heure de la règle, à l'envers de `clock_ms`.
static func day_hour(at_ms: int) -> Array:
	var left := posmod(at_ms, DAY_MS)
	var day := floori(float(at_ms) / DAY_MS) + 1
	for i in PARTS.size():
		if left < PARTS[i]:
			return [day, i + float(left) / PARTS[i]]
		left -= PARTS[i]
	return [day, 3.0]


## Au chargement, derrière le rideau : les deux voûtes de cette heure. `eye` : mètres du monde, non repliés.
func warm(at_ms: int, eye: Vector2) -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	if _bake == null or not _bake.is_ready():
		return
	plan.begin(at_ms, _mm(eye))
	var jobs: Array[Dictionary] = [_job(plan.front), _job(plan.back)]
	if not await _bake.whole(jobs):
		plan = Plan.new(drift)
		_lingers = LINGER
		return
	_shown = null
	_tell()


## Une image, après la lumière et la caméra. `speed` : m/s, est et sud ; `delta` : secondes réelles.
func follow(at_ms: int, eye: Vector2, speed: Vector2, delta: float) -> void:
	if not plan.is_begun():
		_let_go(DisplayServer.window_can_draw())
		return
	if not plan.opens(DisplayServer.window_can_draw(), Engine.get_frames_drawn()):
		return
	if _bake.halts():
		_give_up()
		return
	var run := plan.advance(at_ms, _mm(eye), speed, delta)
	_bake.run(_job(plan.next), run.x, run.y)
	_tell()


## Une matière qui inclut `open_clouds.gdshaderinc` : le ciel d'abord, l'eau ensuite.
func bind(matter: ShaderMaterial) -> void:
	_matters.append(matter)
	_fixed.append(matter.get_shader_parameter(&"dome"))
	_shown = null
	if plan.is_begun():
		_tell()


## Vers l'astre qui éclaire les nuages à cette heure, puis vers celui dont ils prennent la couleur.
func light(at_ms: int) -> Array[Vector3]:
	var told := day_hour(at_ms)
	var hour: float = told[1]
	var high: float = _lamp.height_at(hour)
	if not _lamp.runs:
		# L'heure figée des pilotes : le soleil de la voûte fixe.
		var fixed := _toward(TONE_LOW, DayLight.DUSK_TURN)
		return [fixed, fixed]
	var course := lerpf(DayLight.DAWN_TURN, DayLight.DUSK_TURN, clampf(hour, 0.0, 1.0))
	var way := _toward(high, course if hour < 2.3 else DayLight.DAWN_TURN)
	if high < SUN_GONE:
		var moon: Vector3 = OpenSky.moon_way(OpenSky.moon_age(_seed, told[0]), hour)
		if moon.y > 0.0:
			way = moon
	return [_raised(way, LOWEST), _raised(way, TONE_LOW)]


## La dérive à cette heure du monde (mm, est et sud), repliée. Le vent du temps clair (`wx_wind`, 2,6 et -1,5)
## fois 2,5, celui des ombres : 6,5 m/s vers l'est, 3,75 vers le nord.
func drift(at_ms: int) -> Vector2i:
	return Vector2i(posmod(at_ms * 13 / 2, Plan.LOOP), posmod(-at_ms * 15 / 4, Plan.LOOP))


## Ce que le calcul d'une voûte demande : la place de l'œil dans le champ, et sa lumière.
func _job(dome: Plan.Dome) -> Dictionary:
	var way := light(dome.at_ms)
	var place := Plan.fold(dome.eye - dome.drift + _offset)
	return {"slot": dome.slot, "place": Vector2(place) / 1_000_000.0, "way": way[0], "tone": way[1]}


func _tell() -> void:
	var turned := _shown != plan.front
	_shown = plan.front
	var first := plan.slide(plan.front)
	var second := plan.slide(plan.back)
	var blown := Vector2(drift(int(plan.shown))) / 1_000_000.0
	for matter in _matters:
		if turned:
			matter.set_shader_parameter(&"dome", _bake.domes[plan.front.slot])
			matter.set_shader_parameter(&"dome_reach_map", _bake.reaches[plan.front.slot])
			matter.set_shader_parameter(&"dome_next", _bake.domes[plan.back.slot])
			matter.set_shader_parameter(&"dome_next_reach_map", _bake.reaches[plan.back.slot])
			matter.set_shader_parameter(&"dome_moves", 1.0)
		matter.set_shader_parameter(&"dome_slide", Vector4(first.x, first.y, second.x, second.y))
		matter.set_shader_parameter(&"dome_mix", plan.mix())
		matter.set_shader_parameter(&"dome_drift", blown)
		if matter != _matters[0]:
			for key in HOURLY:
				var told: Variant = _matters[0].get_shader_parameter(key)
				if told != null:
					matter.set_shader_parameter(key, told)


## Un envoi a trop duré : la voûte fixe revient, plus rien ne part.
func _give_up() -> void:
	print("CLOUDS: stopped, a send took %.1f ms on the card, back to the fixed dome" % _bake.halted)
	for i in _matters.size():
		var fixed: Variant = _fixed[i] if _fixed[i] != null else _fixed[0]
		_matters[i].set_shader_parameter(&"dome_moves", 0.0)
		# La voûte fixe partout, et non rien : les lacs et la mer ne recopient pas un réglage vide, ils garderaient les
		# textures qu'on va rendre.
		for key: StringName in [&"dome", &"dome_reach_map", &"dome_next", &"dome_next_reach_map"]:
			_matters[i].set_shader_parameter(key, fixed)
	plan = Plan.new(drift)
	_shown = null
	_lingers = LINGER


## Les nuages en marche sont abandonnés : quelques images plus tard, leurs 72 Mo sont rendus.
func _let_go(drawn: bool) -> void:
	if _lingers == 0 or not drawn:
		return
	_lingers -= 1
	if _lingers == 0:
		_bake = null


static func _mm(at: Vector2) -> Vector2i:
	var wide := Plan.LOOP / 1000.0
	return Plan.fold(Vector2i(roundi(fposmod(at.x, wide) * 1000.0), roundi(fposmod(at.y, wide) * 1000.0)))


static func _toward(high: float, turn: float) -> Vector3:
	return Basis.from_euler(Vector3(deg_to_rad(-high), PI + deg_to_rad(turn), 0.0)).z


## La même, relevée à `least` degrés si elle est plus basse.
static func _raised(way: Vector3, least: float) -> Vector3:
	var low := deg_to_rad(least)
	if way.y >= sin(low):
		return way
	var flat := Vector2(way.x, way.z).normalized() * cos(low)
	return Vector3(flat.x, sin(low), flat.y)
