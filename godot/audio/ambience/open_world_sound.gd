extends Node
## Le son du monde ouvert (spec 024). Il possède le nœud de la rive (`world_ambience`) pour
## le vent, la pluie, le tonnerre, la faune, la vie proche et les pas, et y ajoute ceux d'ici : le
## vent dans ce qui pousse, la mer, l'eau douce, la glissade. Aucune règle : on lui dit où l'on est.
##   setup(weather, world_seed)        une fois, après `add_child`
##   hear(around)                      `WorldGround.heard`, deux fois par seconde au plus
##   trees(aiguilles, larges, dures)   densités 0..1 des arbres autour du joueur
##   follow(delta, yaw, corps)         à chaque image : `speed`, `sliding`, `slide_speed`, `matter`,
##                                     `mass`, `night`
##   step(matière, masse, impact, patte, place)   un pas
##   danger(level)                     0 calme, 0,5 une bête annonce sa charge, 1 elle charge ;
##                                     à rappeler à chaque image, oublié après 1 s
##   sleep                             dormir dehors ou au gîte (`night_out.gd`)
##   moved(by) au recentrage ; quiet() au voyage (le silence tient jusqu'au prochain `follow`)
##   dive(entering, speed)             la tête du joueur passe la surface
##   water                             les corps dans l'eau (`water_touch.gd`), si `water_heard`
##   bites                             les morsures (`bite_sound.gd`), suivies depuis la caméra

const World := preload("res://audio/ambience/world_ambience.tscn")
const Mix := preload("res://audio/ambience/ambience_mix.gd")
const Bank := preload("res://audio/ambience/ambience_bank.gd")
const FineSize := preload("res://audio/ambience/fine_size.gd")
const Biomes := preload("res://audio/ambience/open_biomes.gd")
const Voices := preload("res://audio/ambience/ambience_voices.gd")
const NightOut := preload("res://audio/ambience/night_out.gd")
const Conductor := preload("res://audio/music/conductor.gd")
const WaterTouch := preload("res://audio/ambience/water_touch.gd")
const BiteSound := preload("res://audio/ambience/bite_sound.gd")
const BiteVoices := preload("res://audio/ambience/bite_voices.gd")

## Les rivières sonnent quand on les verra : le ruban ne les dessine pas encore.
const RIVERS_SHOWN := false
## Gain (linéaire) de chaque couche à son plein.
const GAIN := {
	"aiguilles": 0.45,
	"feuilles": 0.75,
	"dures": 0.85,
	"herbe": 0.9,
	"cigales": 0.06,
	"sauterelles": 0.14,
	"roche": 0.55,
	"houle": 0.14,
	"sable": 0.45,
	"filet": 0.3,
	"ruisseau": 0.32,
	"riviere": 0.32,
	"glisse_terre": 0.21,
	"glisse_herbe": 0.16,
	"glisse_pierre": 0.22,
	"glisse_neige": 0.18,
}
const PLANTS: Array[String] = ["aiguilles", "feuilles", "dures", "herbe", "roche", "sable"]
## Hors du plafond des couches : elles ne prennent la place de rien.
const INSECTS: Array[String] = ["cigales", "sauterelles"]
const RIVERS: Array[String] = ["filet", "ruisseau", "riviere"]
const GLIDES: Array[String] = ["glisse_terre", "glisse_herbe", "glisse_pierre", "glisse_neige"]
## Rang de chaque couche dans `_levels` : `PLANTS`, la houle, `INSECTS`, `RIVERS`, puis `GLIDES`.
const NAMES: Array[String] = [
	"aiguilles",
	"feuilles",
	"dures",
	"herbe",
	"roche",
	"sable",
	"houle",
	"cigales",
	"sauterelles",
	"filet",
	"ruisseau",
	"riviere",
	"glisse_terre",
	"glisse_herbe",
	"glisse_pierre",
	"glisse_neige",
]
const GRASS := 3
const ROCK := 4
const SAND := 5
const SWELL := 6
const CICADAS := 7
const HOPPERS := 8
const RIVER := 9
const GLIDE := 12
## Couches tenues hors le vent et le corps : trois au plus, deux quand les vagues jouent.
const LAYERS := 3
## Fondu d'un milieu à l'autre (constante de temps : 95 % en trois fois autant).
const BLEND_S := 1.8
const SEA := &"WorldSea"
const STREAM := &"WorldStream"
## Distance tenue pour « pas de mer », « pas de rivière » (m).
const NONE_M := 2000.0
## La mer : un souffle lointain jusqu'à `SEA_REACH` m, à plein sous `SEA_FULL` m et deux fois
## moins fort à chaque doublement de la distance. Une vague ne se distingue que sous `WAVE_REACH`
## m et ne se détaille que sous `SURF_NEAR` m : plus loin, on la croirait tout contre l'oreille.
const SEA_REACH := 500.0
const SEA_FULL := 60.0
const WAVE_REACH := 180.0
const SURF_NEAR := 55.0
## Le plus sourd que la distance rend la mer (Hz) : plus bas, on se croit sous l'eau.
const SEA_FAR_HZ := 2600.0
const WAVE_EVERY := Vector2(6.0, 14.0)
const WAVES := 8
## Aucune vague calculée : on revient voir après tant de secondes.
const WAVE_RETRY := 1.0
## Les vagues viennent par séries : quelques grosses (dB ajoutés), puis des petites.
const BIG_DB := Vector2(-2.0, 1.0)
const SMALL_DB := Vector2(-10.0, -5.0)
## Une seconde vague, plus loin sur le rivage, chevauche souvent la première.
const ECHO_ODDS := 0.6
const ECHO_DB := -9.0
const SURFS := 4
const PEBBLES := 4
## La force d'une eau douce (`ecoute-du-monde.md`) qui sonne à plein, et la courbe qui y mène.
const RIVER_FULL := 2.0
const RIVER_CURVE := 0.6
## Sous `x` m le ressac et la mer entourent ; au-delà de `y` m ils viennent d'un côté.
const SEA_PLACED := Vector2(12.0, 40.0)
## Glissade : montée et retombée (1/s). La retombée perd 40 dB en 0,3 s.
const GLIDE_IN := 10.0
const GLIDE_OUT := 16.0
# --- Le silence qui trahit (`docs/son/danger-et-taille.md`) ---
## Dès qu'il y a danger, la vie se tait. Le vent et l'eau ne reculent qu'à partir de ce niveau.
const HUSH_FROM := 0.25
## Leur retrait pendant une annonce, en part de celui d'une charge ; sa durée, de rien à tout (s).
const HUSH_WARNED := 0.8
const HUSH_S := 0.35
## Retrait entier (dB) : le vent et ce qui pousse, en plus des 6 dB de `set_tension`, qui viennent
## trop tard pour l'annonce ; la mer et l'eau douce.
const HUSH_BED_DB := -16.0
const HUSH_WATER_DB := -7.0
## La tension qui suffit à taire la vie proche (`LIFE_TENSE`) : elle ne prend que 2 dB au vent.
const LIFE_TENSION := 0.32
## Le retour, en secondes de calme : le fond remonte entre `x` et `y`, les appels, la vie proche et
## l'insecte près de l'oreille reviennent ensuite. Un calme plus court ne rend rien.
const BED_BACK := Vector2(1.5, 10.0)
const LIFE_BACK_S := 7.0
## Remontée du retrait au plus vite (s, de tout à rien) : un voyage le lève d'un coup.
const HUSH_BACK_S := 0.5
## La plus forte rafale jusqu'à la fin du retour : la première vague d'herbe reste sage.
const GUST_AFTER := 1.0
## Sans appel depuis tant de secondes, le danger est oublié.
const DANGER_FORGET_S := 1.0
## Les insectes s'essaient : [seconde, part de leur niveau], puis plus rien ne les retient.
const CHORUS_BACK := [
	[0.0, 0.0],
	[5.0, 0.3],
	[6.4, 0.0],
	[8.0, 0.55],
	[10.5, 0.12],
	[12.0, 0.5],
	[14.5, 0.75],
	[17.0, 1.0]
]
## Les sauterelles repartent après les cigales (s).
const CHORUS_LATE := {"cigales": 0.0, "sauterelles": 2.5}
## Aucun retour ne ressemble au précédent : son temps s'étire d'autant.
const CHORUS_PACE := Vector2(0.8, 1.25)
## Le retour le plus lent est fini (17 / 0,8 + 2,5 s) : les insectes reprennent leurs fondus lents.
const CALM_DONE_S := 24.0
## Vitesse (1/s) à laquelle un insecte se tait, puis reprend.
const CHORUS_OUT := 14.0
const CHORUS_IN := 4.0
const EXTRA_STEPS := {"litiere": "ouvert-litiere", "cailloutis": "ouvert-cailloutis"}
## Ce que le monde ouvert prend à la rive, avec les pas de `Voices.SURFACES`. **Un geste de la rive
## branché ici (atterrir, voler, plonger, creuser, annoncer…) s'ajoute à ces listes** : sinon il
## reste muet, et la banque le dit au journal.
const CALLERS: Array[String] = ["echassier", "sac", "siffleur", "stridulant", "nocturne"]
const LIFE: Array[String] = ["life_peep", "life_buzz", "life_rustle", "life_plop", "fly_by"]
const MEALS: Array[String] = [
	"bite_tendre",
	"chew_tendre",
	"bite_chair",
	"chew_chair",
	"lap",
	"swallow",
	"mouth_drip",
	"drink",
]
## Le vol et la plongée (`world/open_moves.gd`) : voix, plané et sourdine de l'eau compris.
const TRAVELS: Array[String] = [
	"land",
	"dive_in",
	"dive_out",
	"underwater",
	"wing_beat",
	"wing_snap",
	"wing_glide",
]
const WEATHER: Array[String] = [
	"drizzle",
	"downpour",
	"snowfall",
	"gust",
	"drip",
	"neige_mouillee",
	"ice_crack",
	"thunder",
]

## Les trois se posent avant `setup` : ils décident des sons à préparer. Une météo branchée vaut
## `weather_heard` ; seul, il sert à qui règle pluie et neige à la main. `water_heard` : quelqu'un
## reliera `landscape/water_stir.gd` à `water`.
var rivers_shown := RIVERS_SHOWN
var weather_heard := false
var water_heard := false

## Nul sans `water_heard` : l'eau sonne alors comme avant la spec 032.
var water: WaterTouch
var bites: BiteSound
## Dormir loin du gîte, ou au gîte (`night_out.gd`).
var sleep: NightOut

## Le danger reçu ; la musique le lit aussi.
var danger_level := 0.0

var _ambience: Node
var _bank := Bank.new()
## Ce que le fond retient (0 à 1), secondes de calme pour lui, puis pour la vie, allure de ce
## retour-ci, ouverture des appels lointains.
var _hush := 0.0
var _bed_calm := INF
var _calm := INF
## Secondes depuis le dernier appel de `danger`.
var _untold := 0.0
var _chorus_pace := 1.0
var _far_calls := 1.0
var _players := {}
## Les mêmes lecteurs par rang, nuls quand la couche se tait ; le gain et le niveau visé de chaque
## rang ; les places que `_cap` compare.
var _loops: Array[AudioStreamPlayer] = []
var _gains := PackedFloat64Array()
var _aims := PackedFloat64Array()
var _ranks := PackedFloat64Array()
## Ce que les parts des biomes donnent à l'herbe, à la pierre et au sable ; refait quand la carte
## bouge.
var _stirred := true
var _grass := 0.0
var _bare := 0.0
var _sand := 0.0
## Ce que la masse `_fine_kg` laisse entendre des feuilles et des insectes (gain linéaire).
var _fine_kg := NAN
var _leaf_gain := 1.0
var _insect_gain := 1.0
## Numéros des bus que le danger fait reculer, justes tant qu'il y a `_bus_count` bus.
var _bus_count := -1
var _far_buses := PackedInt32Array()
var _bed_bus := -1
var _water_buses := PackedInt32Array()
var _heard := false
var _counted := false
## La carte, lissée, et ce qu'elle vise.
var _shares := PackedFloat32Array()
var _shares_goal := PackedFloat32Array()
var _sea := NONE_M
var _sea_goal := NONE_M
var _sea_way := Vector2.ZERO
var _sea_way_goal := Vector2.ZERO
var _river := NONE_M
var _river_goal := NONE_M
var _river_way := Vector2.ZERO
var _river_way_goal := Vector2.ZERO
var _flow := 0.0
var _flow_goal := 0.0
var _force := 0.0
var _force_goal := 0.0
var _altitude := 0.0
var _altitude_goal := 0.0
var _ridge := 0.0
var _ridge_goal := 0.0
## Aiguilles, feuilles larges, feuilles dures.
var _plants := Vector3.ZERO
var _plants_goal := Vector3.ZERO
var _body := {}
var _yaw := 0.0
var _held := false
var _settle := 0.0
var _next_wave := 2.0
var _recent: Array[int] = []
var _set_left := 3
var _big := true
## Sons de mer en route : [attente (s), nom, gain (dB), hauteur].
var _pending: Array[Array] = []
var _shots: Array[AudioStreamPlayer] = []
var _next_pebble := 0.3
var _sea_filter: AudioEffectLowPassFilter
var _sea_pan: AudioEffectPanner
var _stream_filter: AudioEffectLowPassFilter
var _stream_pan: AudioEffectPanner


func _init() -> void:
	_shares.resize(Biomes.NAMES.size())
	_shares[5] = 1.0
	_shares_goal = _shares.duplicate()
	_loops.resize(NAMES.size())
	_aims.resize(NAMES.size())
	_ranks.resize(SWELL + 2)
	for layer in NAMES:
		_gains.append(GAIN[layer])


func setup(weather: Node, world_seed: int) -> void:
	_ambience = World.instantiate()
	_ambience.set_fauna_seed(world_seed)
	weather_heard = weather_heard or weather != null
	# Avant `add_child` : le nœud de la rive ne prépare que sa liste, et derrière la nôtre.
	_bank.start(_queue())
	add_child(_ambience)
	if water_heard:
		water = WaterTouch.new()
		add_child(water)
		water.setup(_ambience)
	bites = BiteSound.new()
	add_child(bites)
	bites.setup(_ambience)
	if weather != null:
		_ambience.connect_weather(weather)
	_ambience.extra_steps = EXTRA_STEPS
	_ambience.bed_scale = {"leaves": 0.0, "river": 0.0, "wind": 0.6}
	_sea_filter = _far_bus(SEA)
	_sea_pan = _panner(SEA)
	_stream_filter = _far_bus(STREAM)
	_stream_pan = _panner(STREAM)
	_apply_life()
	sleep = NightOut.new()
	add_child(sleep)
	sleep.setup(_ambience, world_seed)
	_ambience.rain_on_steps = true


## Tous les sons du monde ouvert, dans l'ordre où on risque de les entendre : à cache vide, ils se
## calculent peu à peu pendant qu'on joue. Donne au passage sa liste au nœud de la rive.
func _queue() -> Array[String]:
	var ground: Array = Voices.SURFACES + ["thud", "wind"]
	var life: Array = TRAVELS + MEALS + LIFE
	var names: Array[String] = _ambience.sounds_of(ground)
	for prefix: String in EXTRA_STEPS.values():
		names.append_array(_variants(prefix, _ambience.STEP_VARIANTS))
	names.append(_sound("houle"))
	names.append_array(_variants("ouvert-vague", WAVES))
	names.append_array(_variants("ouvert-ressac", SURFS))
	for layer: String in PLANTS:
		names.append(_sound(layer))
	names.append_array(_ambience.sounds_of(CALLERS))
	if water_heard:
		for family: String in WaterTouch.FAMILIES:
			names.append_array(_variants(family, WaterTouch.FAMILIES[family]))
	names.append_array(BiteVoices.names())
	for layer: String in GLIDES:
		names.append(_sound(layer))
	names.append_array(_variants("ouvert-caillou", PEBBLES))
	names.append_array(_ambience.sounds_of(life))
	for layer: String in INSECTS + (RIVERS if rivers_shown else []):
		names.append(_sound(layer))
	if weather_heard:
		life += WEATHER
		names.append_array(_ambience.sounds_of(WEATHER))
	_ambience.wanted.assign(ground + CALLERS + life)
	return names


static func _variants(family: String, count: int) -> Array[String]:
	var names: Array[String] = []
	for i in count:
		names.append("%s_%d" % [family, i])
	return names


## Personne d'autre ne ferme la banque dans le monde ouvert (la rive s'en remet à sa musique) : sans
## cela, les sons restent en mémoire à la fermeture. Un retour les relit sur le disque.
func _exit_tree() -> void:
	_bank.cancel()
	Bank.shutdown()
	Conductor.forget_calls()


func is_ready() -> bool:
	return _bank.is_complete() and _ambience.is_bank_ready()


## Le nœud de la rive, pour ce qu'il sait déjà faire (atterrir, plonger, manger…).
func ambience() -> Node:
	return _ambience


## La tête du joueur passe la surface : un seul son avec son entrée ou sa sortie.
func dive(entering: bool, speed: float) -> void:
	if water == null:
		_ambience.dive(entering, speed)
	else:
		water.dive(entering, speed)


## Le résultat de `WorldGround.heard`. Vide : on garde ce qu'on savait.
func hear(around: Dictionary) -> void:
	if around.is_empty():
		return
	var shares: PackedFloat32Array = around.get("biomes", PackedFloat32Array())
	if shares.size() == _shares.size():
		_shares_goal = shares
	_sea_goal = minf(float(around.get("sea", INF)), NONE_M)
	_sea_way_goal = around.get("sea_way", Vector2.ZERO)
	_river_goal = minf(float(around.get("river", INF)), NONE_M)
	# Distance et débit sautent ensemble quand une autre rivière l'emporte, à force égale : seule
	# la force se suit sans marche.
	_force_goal = river_force(float(around.get("river", INF)), float(around.get("river_flow", 0.0)))
	if _force_goal > 0.0:
		_river_way_goal = around.get("river_way", Vector2.ZERO)
		_flow_goal = float(around.get("river_flow", 0.0))
	_altitude_goal = float(around.get("altitude", 0.0))
	_ridge_goal = float(around.get("ridge", 0.0))
	if not _heard:
		_heard = true
		_blend(1.0)


func trees(needles: float, broad: float, dry: float) -> void:
	_plants_goal = Vector3(needles, broad, dry).clamp(Vector3.ZERO, Vector3.ONE)
	if not _counted:
		_counted = true
		_plants = _plants_goal


func follow(_delta: float, yaw: float, body: Dictionary) -> void:
	_yaw = yaw
	_body = body
	_held = false
	_ambience.set_night(float(body.get("night", 0.0)))
	_ambience.body_kg = float(body.get("mass", 0.0))


## Une bête nous a repérés (0,2) : la vie se tait. Elle annonce (0,5), charge (1) : le vent et l'eau
## s'effacent aussi, et la musique change. Puis tout revient lentement.
## Ni les voix, ni les pas, ni l'eau que l'on remue ne passent par ce qui baisse ici.
## **À appeler à chaque image** tant qu'il dure : après 1 s sans appel, il retombe à 0.
func danger(level: float) -> void:
	danger_level = clampf(level, 0.0, 1.0)
	_untold = 0.0


func step(matter: StringName, mass_kg: float, impact := -1.0, leg := -1, at := Vector3.INF) -> void:
	_ambience.footstep(surface_of(matter), mass_kg, impact, leg, at)


## La matière du sol, précisée par le lieu : ce sol rend « herbe » pour toute terre sans pierre.
func surface_of(matter: StringName) -> String:
	if matter != &"herbe":
		return String(matter)
	var found := "herbe"
	if _shares[Biomes.ICE] > 0.5:
		found = "neige"
	elif _plants.x + _plants.y > 0.3:
		found = "litiere"
	elif _altitude > 1700.0 or _shares[Biomes.VOLCANIC] > 0.5:
		found = "cailloutis"
	elif _shares[Biomes.DESERT] > 0.5:
		found = "sable"
	elif _shares[Biomes.MAQUIS] > 0.45 or _plants.z > 0.3:
		found = "cailloutis"
	return found


## L'origine de Godot s'est rapprochée de `by` : ce qui a une place suit, rien ne sonne.
func moved(by: Vector3) -> void:
	_ambience.shift_steps(by)
	if water != null:
		water.moved(by)
	bites.moved(by)


## Voyage : les couches s'effacent sans clic et le restent jusqu'au prochain `follow`.
func quiet() -> void:
	_held = true
	_heard = false
	_counted = false
	if sleep != null:
		sleep.quiet()
	_body = {}
	_pending.clear()
	_plants_goal = Vector3.ZERO
	danger_level = 0.0
	_bed_calm = INF
	_calm = INF
	Conductor.forget_calls()
	_sea_goal = NONE_M
	_river_goal = NONE_M
	_force_goal = 0.0
	_ambience.forget_places()
	if water != null:
		water.clear()
	bites.clear()


## Ce qui fait qu'une eau douce s'entend plus qu'une autre : `√débit × (1 − d/300)² / (d + 12)`.
static func river_force(metres: float, flow: float) -> float:
	if not is_finite(metres) or metres >= 300.0 or flow <= 0.0:
		return 0.0
	return sqrt(flow) * pow(1.0 - metres / 300.0, 2.0) / (maxf(metres, 0.0) + 12.0)


## Niveaux visés de chaque couche tenue, pour les preuves.
func goals() -> Dictionary:
	var out := {}
	var levels := _levels()
	for i in NAMES.size():
		out[NAMES[i]] = levels[i]
	return out


## Les mêmes, par rang. Une couche que rien ne nourrit ne coûte pas son calcul. Le tableau rendu est
## réécrit à l'appel suivant.
func _levels() -> PackedFloat64Array:
	var out := _aims
	out.fill(0.0)
	if _held:
		return out
	if _stirred:
		_stirred = false
		_grass = Biomes.mix(_shares, Biomes.GRASS)
		_bare = Biomes.mix(_shares, Biomes.BARE)
		_sand = Biomes.mix(_shares, Biomes.SAND)
	var mass := float(_body.get("mass", 0.0))
	if mass != _fine_kg:
		_fine_kg = mass
		_leaf_gain = db_to_linear(FineSize.of(mass, &"leaf").x)
		_insect_gain = db_to_linear(FineSize.of(mass, &"insect").x)
	var cover := clampf(_plants.x + _plants.y + _plants.z, 0.0, 1.0)
	var wind: float = _ambience.wind_now()
	var snow: float = _ambience._snow
	var hold: float = _ambience.bed_hold()
	var breeze := 0.07 + 0.93 * pow(wind, 1.3)
	for k in GRASS:
		if _plants[k] > 0.0:
			out[k] = pow(_plants[k], 0.6) * breeze * (1.0 - 0.5 * snow) * hold * _gains[k]
	var open := (1.0 - cover) * (1.0 - snow)
	# La pierre nue prend le dessus sur l'herbe : en montant, et sur les crêtes hautes.
	var high := smoothstep(300.0, 1400.0, _altitude)
	high += 0.6 * smoothstep(0.75, 0.95, _ridge) * smoothstep(150.0, 500.0, _altitude)
	var rock := clampf(_bare + high, 0.0, 1.0)
	var grass := _grass * open * (1.0 - 0.7 * rock)
	grass *= (0.03 + 0.97 * pow(wind, 1.4)) * hold
	out[GRASS] = grass * _leaf_gain * _gains[GRASS]
	if rock > 0.0:
		rock *= (1.0 - 0.7 * cover) * (0.65 + 0.6 * _ridge)
		out[ROCK] = rock * (0.08 + 0.92 * pow(wind, 1.6)) * hold * _gains[ROCK]
	if _sand > 0.0:
		out[SAND] = _sand * open * smoothstep(0.1, 0.8, wind) * hold * _gains[SAND]
	if _sea < SEA_REACH:
		var swell := SEA_FULL / maxf(_sea, SEA_FULL)
		swell *= 1.0 - smoothstep(0.6 * SEA_REACH, SEA_REACH, _sea)
		# Au bord, le souffle s'efface devant les vagues.
		swell *= lerpf(0.35, 1.0, smoothstep(10.0, 1.5 * SEA_FULL, _sea))
		out[SWELL] = swell * _gains[SWELL]
	_add_insects(out, cover, snow, hold)
	if rivers_shown and _force > 0.0:
		# Débits de la carte : 220 au moins, 677 au milieu, 22 800 au plus.
		var thread := 1.0 - smoothstep(150.0, 260.0, _flow)
		var river := smoothstep(log(500.0), log(2500.0), log(maxf(_flow, 1.0)))
		var loud := pow(clampf(_force / RIVER_FULL, 0.0, 1.0), RIVER_CURVE)
		out[RIVER] = thread * loud * _gains[RIVER]
		out[RIVER + 1] = (1.0 - thread) * (1.0 - river) * loud * _gains[RIVER + 1]
		out[RIVER + 2] = river * loud * _gains[RIVER + 2]
	_cap(out)
	var speed := float(_body.get("slide_speed", 0.0))
	if speed > 0.1 and bool(_body.get("sliding", false)):
		var glide := GLIDES.find(_glide_of(surface_of(_body.get("matter", &"herbe"))))
		if glide != -1:
			out[GLIDE + glide] = _gains[GLIDE + glide] * pow(smoothstep(0.1, 5.0, speed), 0.6)
	return out


## Les insectes chantent le jour, au sec, et pas en altitude.
func _add_insects(out: PackedFloat64Array, cover: float, snow: float, hold: float) -> void:
	var dry := _shares[Biomes.MAQUIS] + 0.4 * _shares[Biomes.SAVANNA]
	var meadow := _shares[Biomes.PRAIRIE] + 0.5 * _shares[Biomes.SAVANNA]
	meadow += 0.3 * _shares[Biomes.MARSH]
	if dry <= 0.0 and meadow <= 0.0:
		return
	var night := float(_body.get("night", 0.0))
	var warm := (1.0 - snow) * (1.0 - clampf(3.0 * float(_ambience._rain), 0.0, 1.0))
	warm *= (1.0 - smoothstep(Biomes.THIN_AIR.x, Biomes.THIN_AIR.y, _altitude)) * hold
	dry = dry * warm * (1.0 - night)
	out[CICADAS] = dry * (_insect_gain * _chorus("cigales")) * _gains[CICADAS]
	meadow = meadow * (1.0 - cover) * warm * (1.0 - 0.6 * night)
	out[HOPPERS] = meadow * (_insect_gain * _chorus("sauterelles")) * _gains[HOPPERS]


## Ne garde que les couches les plus fortes. Les trois eaux douces comptent pour une.
func _cap(out: PackedFloat64Array) -> void:
	var water := maxf(maxf(out[RIVER], out[RIVER + 1]), out[RIVER + 2])
	var room := LAYERS - (1 if _sea < WAVE_REACH else 0)
	var sounding := int(water > 0.0)
	for i in SWELL + 1:
		sounding += int(out[i] > 0.0)
	if sounding <= room:
		return
	for i in SWELL + 1:
		# Une couche déjà là garde l'avantage : pas de va-et-vient entre deux voisines.
		_ranks[i] = out[i] * (1.25 if _loops[i] != null else 1.0)
	var flowing := false
	for i in RIVERS.size():
		flowing = flowing or _loops[RIVER + i] != null
	_ranks[SWELL + 1] = water * (1.25 if flowing else 1.0)
	for turn in room:
		# À égalité, la première garde sa place.
		var best := 0
		for i in range(1, _ranks.size()):
			if _ranks[i] > _ranks[best]:
				best = i
		_ranks[best] = -1.0
	for i in SWELL + 1:
		if _ranks[i] >= 0.0:
			out[i] = 0.0
	if _ranks[SWELL + 1] >= 0.0:
		for i in RIVERS.size():
			out[RIVER + i] = 0.0


func _process(delta: float) -> void:
	if _ambience == null:
		return
	_blend(1.0 - exp(-delta / BLEND_S))
	_update_hush(delta)
	Conductor.duck_for_calls(delta)
	_settle -= delta
	if _settle <= 0.0:
		_settle = 0.5
		_apply_life()
	var wanted := _levels()
	for i in _loops.size():
		if wanted[i] >= 0.002 or _loops[i] != null:
			_hold(i, wanted[i], delta)
	_place(delta)
	_update_waves(delta)
	_update_pebbles(delta)
	var eye := get_viewport().get_camera_3d()
	if eye != null and not _held:
		bites.follow(delta, eye.global_transform)


func _blend(t: float) -> void:
	if _shares != _shares_goal:
		for i in _shares.size():
			_shares[i] = lerpf(_shares[i], _shares_goal[i], t)
		_stirred = true
	_sea = lerpf(_sea, _sea_goal, t)
	_sea_way = _sea_way.lerp(_sea_way_goal, t)
	_river = lerpf(_river, _river_goal, t)
	_river_way = _river_way.lerp(_river_way_goal, t)
	_flow = lerpf(_flow, _flow_goal, t)
	_force = lerpf(_force, _force_goal, t)
	_altitude = lerpf(_altitude, _altitude_goal, t)
	_ridge = lerpf(_ridge, _ridge_goal, t)
	_plants = _plants.lerp(_plants_goal, t)


## Le silence sous le danger. Le bus du fond ne porte ni les voix ni les pas : on y écrit sans rien
## leur ôter, et sans attendre les fondus des couches.
func _update_hush(delta: float) -> void:
	_untold += delta
	if _untold > DANGER_FORGET_S:
		danger_level = 0.0
	if danger_level > 0.0:
		if _calm > 0.0:
			_chorus_pace = randf_range(CHORUS_PACE.x, CHORUS_PACE.y)
		_calm = 0.0
	else:
		_calm += delta
		if _calm > CALM_DONE_S:
			_calm = INF
	if danger_level >= HUSH_FROM:
		_bed_calm = 0.0
		var goal := lerpf(HUSH_WARNED, 1.0, clampf(2.0 * danger_level - 1.0, 0.0, 1.0))
		_hush = move_toward(_hush, goal, delta / (HUSH_S if goal > _hush else BED_BACK.y))
	else:
		_bed_calm += delta
		if _bed_calm > CALM_DONE_S:
			_bed_calm = INF
		var left := 1.0 - smoothstep(BED_BACK.x, BED_BACK.y, _bed_calm)
		_hush = move_toward(_hush, minf(_hush, left), delta / HUSH_BACK_S)
	_ambience.gust_top = _ambience.GUST_TOP if _bed_calm == INF else GUST_AFTER
	var shut := _calm < LIFE_BACK_S
	_ambience.set_tension(maxf(_hush, LIFE_TENSION if shut else 0.0))
	_far_calls = move_toward(_far_calls, 0.0 if shut else 1.0, delta / HUSH_S)
	if AudioServer.bus_count != _bus_count:
		_find_buses()
	var far_db := linear_to_db(maxf(_far_calls, Mix.SILENT))
	for index in _far_buses:
		AudioServer.set_bus_volume_db(index, far_db)
	AudioServer.set_bus_volume_db(_bed_bus, HUSH_BED_DB * _hush)
	for index in _water_buses:
		AudioServer.set_bus_volume_db(index, HUSH_WATER_DB * _hush)


## Un bus né entre-temps a pu décaler les autres.
func _find_buses() -> void:
	_bus_count = AudioServer.bus_count
	_far_buses = [AudioServer.get_bus_index(_ambience.NEAR)]
	for i: int in _ambience.CALL_SLOTS:
		_far_buses.append(AudioServer.get_bus_index(StringName("WorldFauna%d" % i)))
	_bed_bus = AudioServer.get_bus_index(_ambience.BED)
	_water_buses = [AudioServer.get_bus_index(SEA), AudioServer.get_bus_index(STREAM)]


## Part de son niveau qu'un insecte ose, après un danger : deux essais, puis il reprend.
func _chorus(layer: String) -> float:
	if _calm == INF:
		return 1.0
	var since := (_calm - float(CHORUS_LATE[layer])) * _chorus_pace
	var part := 0.0
	for step: Array in CHORUS_BACK:
		if since >= float(step[0]):
			part = step[1]
	return part


## Les bêtes et les petits sons de l'endroit, et le fond de vent sous les arbres ou à nu.
func _apply_life() -> void:
	var thin := 1.0 - smoothstep(Biomes.THIN_AIR.x, Biomes.THIN_AIR.y, _altitude)
	var calls := Biomes.mix(_shares, Biomes.CALL_RATE) * thin
	var day := Biomes.callers(_shares, Biomes.DAY, Biomes.DAY_KINDS)
	var night := Biomes.callers(_shares, Biomes.NIGHT, Biomes.NIGHT_KINDS)
	var nobody: Array[String] = []
	_ambience.day_callers = day if calls > 0.05 else nobody
	_ambience.night_callers = night if calls > 0.05 else nobody
	_ambience.call_spacing = 1.0 / clampf(calls, 0.12, 1.6)
	var life := Biomes.mix(_shares, Biomes.LIFE_RATE) * thin
	var scale := Biomes.life_weights(_shares)
	if life <= 0.05:
		for family: String in scale:
			scale[family] = 0.0
	_ambience.life_scale = scale
	_ambience.life_spacing = 1.0 / clampf(life, 0.12, 1.6)
	_ambience.fly_rate = 0.0 if _calm < LIFE_BACK_S else Biomes.mix(_shares, Biomes.FLY) * thin
	var cover := clampf(_plants.x + _plants.y + _plants.z, 0.0, 1.0)
	var still: float = _shares[Biomes.DESERT] + _shares[Biomes.ICE]
	var wind := lerpf(0.55, 0.25, cover) * (1.0 - 0.5 * clampf(still, 0.0, 1.0))
	# Au désert, le vent de fond s'efface presque : les silences sont entre les levées de sable.
	wind *= 1.0 - 0.8 * _shares[Biomes.DESERT]
	wind *= 1.0 + 0.6 * _ridge * smoothstep(500.0, 1500.0, _altitude)
	_ambience.bed_scale["wind"] = wind
	# Les clapotis de la vie proche veulent de l'eau à deux pas : la mer, ou le marais.
	var water := _sea
	if _shares[Biomes.MARSH] > 0.5:
		water = minf(water, 10.0)
	_ambience.set_water_distance(water)


static func _sound(layer: String) -> String:
	return "ouvert-" + layer.replace("_", "-")


static func _glide_of(surface: String) -> String:
	match surface:
		"herbe", "mousse":
			return "glisse_herbe"
		"pierre", "galets", "cailloutis":
			return "glisse_pierre"
		"neige":
			return "glisse_neige"
		"eau":
			return ""
	return "glisse_terre"


## Mène une boucle à son niveau ; éteinte, son lecteur est rendu.
func _hold(rank: int, goal: float, delta: float) -> void:
	var player := _loops[rank]
	if player == null:
		if goal < 0.002:
			return
		var layer := NAMES[rank]
		var stream := _bank.fetch(_sound(layer))
		if stream == null:
			return
		var bus: StringName = _ambience.BED
		if rank >= GLIDE:
			bus = _ambience.MOVES
		elif rank >= RIVER:
			bus = STREAM
		elif rank == SWELL:
			bus = SEA
		player = Mix.loop(self, stream, bus)
		_players[layer] = player
		_loops[rank] = player
	var speed := 3.0 if _held else 1.6
	if rank >= GLIDE:
		speed = GLIDE_IN if goal > db_to_linear(player.volume_db) else GLIDE_OUT
	elif (rank == CICADAS or rank == HOPPERS) and _calm < INF:
		speed = CHORUS_IN if goal > db_to_linear(player.volume_db) else CHORUS_OUT
	Mix.glide(player, goal, delta, speed)
	if goal < 0.002 and db_to_linear(player.volume_db) < 0.001:
		player.stop()
		player.queue_free()
		_players.erase(NAMES[rank])
		_loops[rank] = null


## Chaque eau vient de son côté, et perd ses aigus avec la distance.
func _place(delta: float) -> void:
	var right := Vector2(cos(_yaw), -sin(_yaw))
	var t := 1.0 - exp(-delta * 4.0)
	var far := clampf(inverse_lerp(10.0, 600.0, _sea), 0.0, 1.0)
	# Le sens se retourne au trait de côte : tout près, la mer entoure au lieu d'être placée.
	var placed := smoothstep(SEA_PLACED.x, SEA_PLACED.y, _sea)
	var side := clampf(_sea_way.dot(right), -1.0, 1.0)
	_sea_pan.pan = lerpf(_sea_pan.pan, side * lerpf(0.3, 0.75, far) * placed, t)
	_sea_filter.cutoff_hz = 6500.0 * pow(SEA_FAR_HZ / 6500.0, far)
	side = clampf(_river_way.dot(right), -1.0, 1.0)
	_stream_pan.pan = lerpf(_stream_pan.pan, side * clampf(_river / 20.0, 0.1, 0.75), t)
	var near := clampf(_force / RIVER_FULL, 0.0, 1.0)
	_stream_filter.cutoff_hz = lerpf(1000.0, 7000.0, near)


func _update_waves(delta: float) -> void:
	for i in range(_shots.size() - 1, -1, -1):
		var player := _shots[i]
		if not is_instance_valid(player):
			_shots.remove_at(i)
		elif _held:
			player.volume_db -= 60.0 * delta
			if player.volume_db < -70.0:
				player.queue_free()
				_shots.remove_at(i)
	if _held:
		return
	for i in range(_pending.size() - 1, -1, -1):
		_pending[i][0] -= delta
		if _pending[i][0] <= 0.0:
			_shot(_pending[i][1], _pending[i][2], _pending[i][3])
			_pending.remove_at(i)
	_next_wave -= delta
	if _next_wave > 0.0 or _sea >= WAVE_REACH:
		return
	if _free_waves().is_empty():
		_next_wave = WAVE_RETRY
		return
	_next_wave = randf_range(WAVE_EVERY.x, WAVE_EVERY.y)
	if _set_left <= 0:
		_big = not _big
		_set_left = randi_range(2, 4) if _big else randi_range(1, 3)
	_set_left -= 1
	var height := BIG_DB if _big else SMALL_DB
	var far := clampf(inverse_lerp(10.0, WAVE_REACH, _sea), 0.0, 1.0)
	var db := lerpf(-12.0, -36.0, pow(far, 0.7))
	_shot("ouvert-vague_%d" % _draw_wave(), db + randf_range(height.x, height.y))
	if randf() < ECHO_ODDS and not _free_waves().is_empty():
		var other := "ouvert-vague_%d" % _draw_wave()
		_pending.append([randf_range(1.5, 4.5), other, db + ECHO_DB + randf_range(-3.0, 1.0), 0.88])
	# La distance n'est juste qu'à quelques mètres : le ressac entre en fondu, sans seuil net.
	var close := 1.0 - smoothstep(10.0, SURF_NEAR, _sea)
	if close > 0.05:
		var name := "ouvert-ressac_%d" % (randi() % SURFS)
		_pending.append([randf_range(4.0, 6.0), name, lerpf(-36.0, -15.0, sqrt(close)), 1.0])


## Les vagues prêtes, sauf les trois dernières entendues.
func _free_waves() -> Array:
	return range(WAVES).filter(
		func(i: int) -> bool: return i not in _recent and _bank.fetch("ouvert-vague_%d" % i) != null
	)


## À n'appeler que s'il reste une vague libre.
func _draw_wave() -> int:
	var drawn: int = _free_waves().pick_random()
	_recent.append(drawn)
	if _recent.size() > 3:
		_recent.pop_front()
	return drawn


func _shot(name: String, db: float, pitch := 1.0) -> void:
	var player := Mix.shot(self, _bank.fetch(name), SEA, db, pitch)
	if player != null:
		_shots.append(player)


## Des pierres qui partent sous le corps qui glisse.
func _update_pebbles(delta: float) -> void:
	var speed := float(_body.get("slide_speed", 0.0))
	if _held or not bool(_body.get("sliding", false)) or speed < 0.6:
		return
	var glide := _glide_of(surface_of(_body.get("matter", &"herbe")))
	if glide != "glisse_pierre" and glide != "glisse_terre":
		return
	_next_pebble -= delta
	if _next_pebble > 0.0:
		return
	_next_pebble = randf_range(0.35, 1.1) / clampf(speed / 3.0, 0.4, 1.5)
	var db := lerpf(-23.0, -15.0, clampf(speed / 6.0, 0.0, 1.0))
	var stream := _bank.fetch("ouvert-caillou_%d" % (randi() % PEBBLES))
	_ambience.move_sound(stream, db, randf_range(0.85, 1.15))


static func _far_bus(bus: StringName) -> AudioEffectLowPassFilter:
	var filter := Mix.bus(bus)
	var index := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_volume_db(index, 0.0)
	AudioServer.set_bus_send(index, &"World")
	return filter


static func _panner(bus: StringName) -> AudioEffectPanner:
	var index := AudioServer.get_bus_index(bus)
	if AudioServer.get_bus_effect_count(index) < 2:
		AudioServer.add_bus_effect(index, AudioEffectPanner.new())
	return AudioServer.get_bus_effect(index, 1)
