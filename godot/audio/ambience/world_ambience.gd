# gdlint: disable=max-public-methods,max-file-lines
extends Node
## Ambiance d'un monde 3D. Ajouter `world_ambience.tscn` à la scène, puis :
##   connect_weather(weather)          pluie, vent, neige et tonnerre de `weather_director.tscn`
##   set_water_distance(12.0)          mètres jusqu'à la rivière (INF : aucune)
##   set_rain_level(0.6)               0..1, sans météo branchée ; idem wind et snow
##   set_wind_level(0.4) ; set_snow_level(1.0)
##   thunder(800.0, 0.9)               le grondement arrive maintenant (signal météo, déjà retardé)
##   strike(800.0)                     éclair à 800 m : le grondement suit à 343 m/s
##   footstep("boue", 45.0)            voir `Voices.SURFACES` (inconnue : herbe) ; kg
##   drink() ; chew(&"dur")            gorgée ; mâchoire : &"tendre", &"dur" ou &"chair"
##   lap() ; swallow() ; drip_from_mouth()   boire geste par geste (masse en kg facultative)
##   bite(&"dur")                      la prise de la bouchée, avant les `chew`
##   lie_down(45.0) ; shake(45.0)      se coucher ; s'ébrouer (masse en kg)
##   land(45.0, 4.0) ; brush(2.0)      atterrir (masse, m/s) ; frôler l'herbe haute (m/s)
##   set_breath(0.25, 0.15, 0.0)       souffle propre : cycles/s, profondeur, froid
##   set_night(1.0)                    le fond baisse et se creuse, la faune s'espace
##   set_tension(1.0)                  danger : vent et eau se retirent, les voix ressortent
##   set_snow_wetness(0.8)             neige lourde au-dessus de 0,5 (lue de la météo si branchée)
##   snow_dig(0.6) ; snow_throw(1.0)   neige raclée, neige projetée (force 0..1)
##   wing(&"beat", 0.7)                &"beat" au retournement du battement, &"snap" toile tendue
##   set_glide(0.8)                    air sur la voilure, à rappeler à 0 à la fin du plané
##   dive(true, 6.0)                   entrée (true) ou sortie de l'eau, vitesse en m/s
##   set_submerged(1.0)                tête sous l'eau 0..1 : étouffe tout, monte la boucle sourde
##   first_breath()                    une seule fois ; l'appelant retient d'une session à l'autre
##   aurora(0.8) ; meteor()            souffle très haut 0..1 ; une note de verre
##   masking()                         0..1 : ce que pluie, vent et tonnerre couvrent d'un pas
##   animals = false                   fait taire la faune
##   set_fauna_seed(graine)            les espèces entendues (même graine : mêmes espèces)
##   announce(&"crue", 0.5)            annonce d'un événement, 0..1 ; 0 éteint. Voir `EVENTS`
##   wanted = ["herbe", "wind"]        avant `add_child` : les seules familles à préparer

const Mix := preload("res://audio/ambience/ambience_mix.gd")
const Bank := preload("res://audio/ambience/ambience_bank.gd")
const RainCover := preload("res://audio/ambience/rain_cover.gd")
const Voices := preload("res://audio/ambience/ambience_voices.gd")
const FineSize := preload("res://audio/ambience/fine_size.gd")

const AIR := &"World"
const RIVER := &"WorldRiver"
## Le fond d'air : filtré à part pour que la nuit et le danger l'assombrissent sans les voix.
const BED := &"WorldBed"
## La bête tout près de l'oreille, à part de l'air pour que le danger du monde ouvert la coupe.
const NEAR := &"WorldNear"
## Le corps dans l'eau : hors des filtres de l'air, sinon la plongée s'étoufferait elle-même.
const BODY := &"WorldBody"
const LOOPS := {
	"wind": BED,
	"leaves": BED,
	"river": RIVER,
	"drizzle": AIR,
	"downpour": AIR,
	"snowfall": AIR,
	"wing_glide": AIR,
	"aurora": AIR,
	"underwater": BODY,
}
## Les gestes à un coup et leur nombre de variantes.
const SHOTS := {
	"first_breath": 3,
	"neige_mouillee": 4,
	"snow_dig": 4,
	"snow_throw": 4,
	"wing_beat": 4,
	"wing_snap": 3,
	"dive_in": 3,
	"dive_out": 3,
	"gust": 3,
	"meteor": 3,
	"drink": 4,
	"chew_tendre": 4,
	"chew_dur": 4,
	"chew_chair": 4,
	"lie_down": 3,
	"shake": 3,
	"land": 4,
	"brush": 4,
	"breath_in": 3,
	"breath_out": 3,
	"drip": 4,
	"ice_crack": 3,
	"fly_by": 3,
	"life_peep": 4,
	"life_buzz": 3,
	"life_rustle": 4,
	"life_plop": 4,
	"lap": 4,
	"swallow": 4,
	"mouth_drip": 4,
	"bite_tendre": 4,
	"bite_dur": 4,
	"bite_chair": 4,
	"dig_earth": 4,
	"unearth": 4,
	"scurry": 4,
	"scrape_pierre": 4,
	"scrape_bois": 4,
	"scrape_metal": 4,
	"bump": 4,
}
const NEAR_THUNDER: Array[int] = [0, 1, 4, 5]
const OPEN_HZ := 16000.0
const NIGHT_HZ := 3200.0
const TENSE_HZ := 6000.0
## Retrait de chaque couche du fond en pleine nuit (dB), et avec le danger.
const NIGHT_DB := {"wind": -6.0, "leaves": -6.5, "river": -5.5}
const TENSE_DB := -6.0
## La pluie recule moins que le vent sous le danger : elle reste présente.
const TENSE_RAIN_DB := -4.0
const GUST_TOP := 1.4
## Nuit : retraits (dB) entre deux accalmies, et creux d'une accalmie.
const SWELLS: Array[float] = [0.0, -1.0]
const LULL_DB := -15.0
## Accalmies : durée, et écart d'un début au suivant (s). Bornés : il en tombe une dans
## toute fenêtre de 30 s.
const LULL_SPAN := Vector2(5.0, 9.0)
const LULL_EVERY := Vector2(20.0, 26.0)
const SUNK_HZ := 650.0
## nom : [variantes, volume (dB)]
const ANIMALS := {
	"bellwader": [3, -17.0], "sacgrunt": [2, -16.0], "raspwing": [2, -20.0], "clickmoth": [2, -19.0]
}
## Faune à voix de corps (mesures dans `Voices.FAUNA`) : [volume (dB), distance mini et maxi
## (m), coupure (Hz) au plus loin].
const CALLERS := {
	"echassier": [-10.0, 40.0, 220.0, 1700.0],
	"sac": [-8.0, 80.0, 400.0, 900.0],
	"siffleur": [-13.0, 15.0, 90.0, 4200.0],
	"stridulant": [-12.0, 12.0, 80.0, 3600.0],
	"nocturne": [-8.0, 50.0, 260.0, 1300.0],
	"troupeau": [-11.0, 60.0, 250.0, 1200.0],
}
const DAY_CALLERS: Array[String] = ["echassier", "sac", "siffleur", "stridulant"]
const NIGHT_CALLERS: Array[String] = ["nocturne", "stridulant"]
const CALL_VARIANTS := 4
## Espèces possibles par corps type : borne aussi le cache disque d'une partie à l'autre.
const SPECIES_POOL := 8
## Appels simultanés : chacun a son bus (direction et air).
const CALL_SLOTS := 4
## Événement : [son, volume linéaire à 1].
const EVENTS := {
	&"crue": ["annonce_crue", 0.55],
	&"brume": ["annonce_brume", 0.14],
	&"floraison": ["annonce_floraison", 0.2],
	&"troupeau": ["annonce_troupeau", 0.5],
	&"carcasse": ["annonce_mouches", 0.2],
	&"eboulis": ["annonce_eboulis", 0.7],
}
const EVENT_LOOPS: Array[StringName] = [&"crue", &"brume", &"floraison", &"troupeau", &"carcasse"]
const ROCK_VARIANTS := 3
const THUNDERS := 6
const FOG_HZ := 1500.0
const STEP_VARIANTS := 4
## Autres noms admis pour une surface de pas.
const STEP_ALIASES := {"roche": "pierre", "rocher": "pierre", "gravier": "galets"}
# --- Garde-fous des sons de mouvement (pas, chocs, ailes, neige, frôlements) ---
## Leur bus : aigus plafonnés et limiteur, puis le bus de l'air.
const MOVES := &"WorldMoves"
const MOVE_TOP_HZ := 4500.0
const MOVE_CEILING_DB := -12.0
## Lecteurs de mouvement en même temps ; au-delà, le nouveau son est tu.
const MOVE_VOICES := 8
## Un pas ne dépasse jamais ce niveau ni cette hauteur, quelle que soit la masse.
const STEP_MAX_DB := -9.0
const STEP_MAX_PITCH := 1.2
## Délai minimal entre deux pas d'une même patte, et entre deux pas dont on ignore la patte.
const LEG_GAP_MS := 160
const STEP_GAP_MS := 70
## Vitesse d'impact (m/s) : rien en dessous de `x`, plein niveau à partir de `y`.
const STEP_IMPACT := Vector2(0.25, 1.0)
const STEP_SOFT_DB := -9.0
## Un pas reposé à moins de tant de mètres d'un pas récent (secondes) n'est pas un pas.
const STEP_SAME_SPOT := 0.08
const STEP_SPOT_MEMORY_S := 2.0
const STEP_SPOTS := 32
## Au-delà de tant de pas dans la seconde, chaque pas de plus baisse, jusqu'au plancher.
const STEP_CROWD := 8
const STEP_CROWD_DB := -1.5
const STEP_CROWD_FLOOR_DB := -9.0
const SOUND_SPEED := 343.0
## Durée maximale de l'égouttement après une longue pluie (s).
const DRIP_SPAN := 180.0
const ICE_BELOW := -6.0
# --- Vie de fond : de petits sons proches et clairsemés ---
## Attente (s) avant le premier son, entre deux sons, et long silence tiré de temps en temps.
const LIFE_FIRST := Vector2(3.0, 8.0)
const LIFE_WAIT := Vector2(4.0, 14.0)
const LIFE_LONG_CHANCE := 0.15
const LIFE_LONG_WAIT := Vector2(16.0, 32.0)
## Au-dessus, tout se tait ; puis tant de secondes de calme avant le premier retour.
const LIFE_TENSE := 0.3
const LIFE_RETURN := Vector2(4.0, 9.0)
## Vitesse à laquelle un son en cours s'efface, puis se rouvre.
const LIFE_HUSH_SPEED := 12.0
## Bornes du jour et de la nuit (`set_night`) ; entre les deux, le crépuscule.
const LIFE_DUSK := 0.25
const LIFE_DARK := 0.7
## La nuit, les attentes s'allongent d'autant.
const LIFE_DARK_SLOWER := 3.0
const LIFE_WATER_M := 20.0
const LIFE_WARM_C := 10.0
const LIFE_RAIN := 0.35
const LIFE_WIND := 0.75
const LIFE_SNOW := 0.3
## Poids du tirage : [jour, crépuscule, nuit].
const LIFE_WEIGHTS := {
	"life_peep": [4.0, 1.0, 0.0],
	"life_buzz": [3.0, 0.5, 0.0],
	"life_rustle": [2.0, 4.0, 1.0],
	"life_plop": [1.5, 4.0, 0.0],
}
## Tout près, puis au plus loin : niveau (dB) et coupure (Hz) ; écart panoramique maximal.
const LIFE_DB := Vector2(-15.0, -24.0)
const LIFE_HZ := Vector2(9000.0, 2800.0)
const LIFE_PAN := 0.75
## Ce que chaque famille est pour `fine_size.gd`.
const LIFE_KIND := {
	"life_peep": &"insect", "life_buzz": &"insect", "life_rustle": &"leaf", "life_plop": &"drop"
}
const LIFE_SLOTS := 2
# --- Manger et boire ---
## Déterrer : délai minimal entre deux coups de patte, niveaux (dB) à force 0 et 1, puis
## niveau de la sortie du tubercule pour un corps de 30 kg.
const DIG_GAP_MS := 200
const DIG_DB := Vector2(-16.0, -12.0)
const UNEARTH_DB := -15.5
## Petites bêtes qui détalent : distances (m) tout près et au plus loin, puis le niveau (dB) et la
## coupure (Hz) à ces deux bouts ; hauteur d'une bête minuscule (`x`) et d'un lapin (`y`).
const SCURRY_M := Vector2(1.0, 12.0)
const SCURRY_DB := Vector2(-8.0, -17.0)
const SCURRY_HZ := Vector2(7000.0, 1800.0)
const SCURRY_PITCH := Vector2(1.18, 0.78)
const SCURRY_HEAVY_DB := 2.0
const SCURRY_GAP_MS := 334
const SCURRY_SLOTS := 3
## Frottement : rien sous `SCRAPE_MIN` m/s, plafond à `SCRAPE_FULL`. Niveau (dB, corps de 30 kg) et
## attente (s) entre deux grains à ces deux bouts.
const SCRAPE_MIN := 0.15
const SCRAPE_FULL := 2.5
const SCRAPE_DB := Vector2(-22.0, -20.0)
const SCRAPE_EVERY := Vector2(0.18, 0.12)
## Un corps léger raccourcit les grains : hauteur bornée pour qu'ils se recouvrent toujours.
const SCRAPE_MAX_PITCH := 1.08
## Choc : vitesses (m/s) sous laquelle rien et au plein niveau, niveaux (dB), et couleur donnée
## par la matière (hauteur).
const BUMP_SPEED := Vector2(0.5, 4.0)
const BUMP_DB := Vector2(-16.0, -11.5)
const BUMP_PITCH := {&"pierre": 1.0, &"bois": 0.8, &"metal": 1.12}
const BUMP_GAP_MS := 200
## Niveau (dB) d'un geste pour un corps de 30 kg.
const FEED_DB := {"lap": -22.0, "swallow": -22.0, "mouth_drip": -25.0, "bite": -21.0, "chew": -22.0}

var animals := true
# --- Ouvertures pour un autre hôte (`open_world_sound.gd`). Leurs valeurs par défaut laissent la
# rive telle quelle. ---
## Gain (linéaire) par boucle de `LOOPS` ; absente : 1.
var bed_scale := {}
## Corps qui appellent de jour et de nuit (répétés : plus souvent tirés) ; vide : personne.
var day_callers: Array[String] = DAY_CALLERS
var night_callers: Array[String] = NIGHT_CALLERS
## Multiplient l'attente entre deux appels, entre deux sons de la vie proche.
var call_spacing := 1.0
var life_spacing := 1.0
## Multiplie le poids d'une famille de la vie proche ; absente : 1.
var life_scale := {}
## Vitesse à laquelle l'insecte près de l'oreille approche ; 0 : jamais.
var fly_rate := 1.0
## Hauteur du souffle, selon la masse (`night_out.gd`) ; 1 : comme avant.
var breath_pitch := 1.0
## La pluie couvre nos pas (`rain_cover.gd`) : le monde ouvert seul le demande.
var rain_on_steps := false
## Part des accalmies de nuit gardée (`night_out.gd` : 0,3 pendant le sommeil).
var lull_share := 1.0
## Masse (kg) de celui qui écoute : les bruits fins s'entendent selon elle ; 0 : sans effet.
var body_kg := 0.0
## La plus forte rafale tirée ; le monde ouvert la baisse après un danger.
var gust_top := GUST_TOP
## Sols de pas de plus : surface → préfixe des sons dans la banque (`<préfixe>_<variante>`).
var extra_steps := {}
## Les seules familles de sons à préparer, dans cet ordre (voir `sounds_of`) ; vide : toutes. À
## donner avant `add_child`. Un geste joué hors de cette liste reste muet et s'annonce au journal.
var wanted: Array[String] = []

var _bank := Bank.new()
var _air: AudioEffectLowPassFilter
var _river: AudioEffectLowPassFilter
var _players := {}
var _weather: Node
var _water := INF
var _rain := 0.0
var _wind := 0.25
var _snow := 0.0
var _gust := 1.0
var _gust_goal := 1.0
var _gust_left := 0.0
var _next_animal := 6.0
var _strikes: Array[Array] = []
var _last_step := -1
var _dig_at := 0
var _moves := 0
var _leg_at := {}
var _step_at := 0
## Derniers points de pose : [x, y, z, heure en ms].
var _step_spots: Array[Vector4] = []
var _step_times: Array[int] = []
var _last := {}
var _snow_wet := 0.0
var _glide := 0.0
var _aurora := 0.0
var _submerged := 0.0
var _sunk_hz := OPEN_HZ
var _snow_hz := OPEN_HZ
var _boom := 0.0
var _breathed := false
var _night := 0.0
var _night_goal := 0.0
var _tension := 0.0
var _tension_goal := 0.0
var _lull := 0.0
var _lull_left := 0.0
var _lull_due := randf_range(4.0, 12.0)
var _bed: AudioEffectLowPassFilter
## Numéros de bus, justes tant qu'il y a `_bus_count` bus.
var _bus_count := -1
var _bed_bus := -1
var _life_buses := PackedInt32Array()
var _temperature := 12.0
var _brush_wait := 0.0
var _earth_at := 0
var _scrape_at := 0
var _bump_at := -BUMP_GAP_MS
var _scurry_at := -SCURRY_GAP_MS
var _scurry_slot := 0
var _scurry_filters: Array[AudioEffectLowPassFilter] = []
var _scurry_panners: Array[AudioEffectPanner] = []
var _breath_rate := 0.25
var _breath_depth := 0.0
var _cold := 0.0
var _breath_left := 0.0
var _breath_inward := true
## Part de l'inspiration rendue à la pause d'après l'expiration (s).
var _breath_spare := 0.0
var _gasping := false
var _breath_db := 0.0
var _breather: AudioStreamPlayer
var _shiver_time := 0.0
var _soaked := 0.0
var _drip_age := 0.0
var _next_drip := 1.0
var _next_ice := randf_range(30.0, 90.0)
var _next_fly := randf_range(40.0, 120.0)
var _fauna_seed := 0
## Appels en route : [attente (s), corps, variante, direction, distance].
var _calls: Array[Array] = []
var _slot := 0
var _call_filters: Array[AudioEffectLowPassFilter] = []
var _call_panners: Array[AudioEffectPanner] = []
var _event_goal := {}
var _event_now := {}
var _event_players := {}
var _flood: AudioEffectLowPassFilter
var _spot: AudioEffectPanner
var _next_herd_call := 1.5
var _rocks := 0.0
var _rock_wait := 0.0
## Preuve seulement : dit chaque appel situé.
var _trace := false
var _next_life := randf_range(LIFE_FIRST.x, LIFE_FIRST.y)
var _life_open := 1.0
var _life_count := 0
var _life_slot := 0
var _life_filters: Array[AudioEffectLowPassFilter] = []
var _life_panners: Array[AudioEffectPanner] = []


func _ready() -> void:
	_air = Mix.bus(AIR)
	_river = Mix.bus(RIVER)
	Mix.bus(BODY)
	for i in CALL_SLOTS:
		var bus := StringName("WorldFauna%d" % i)
		_call_filters.append(_far_bus(bus))
		_call_panners.append(_panner(bus))
	for i in LIFE_SLOTS:
		var bus := StringName("WorldLife%d" % i)
		_life_filters.append(_far_bus(bus))
		_life_panners.append(_panner(bus))
	# À part des bus de la vie de fond : ceux-là se taisent sous le danger.
	for i in SCURRY_SLOTS:
		var bus := StringName("WorldScurry%d" % i)
		_scurry_filters.append(_far_bus(bus))
		_scurry_panners.append(_panner(bus))
	_bed = _far_bus(BED)
	_far_bus(NEAR).cutoff_hz = 20000.0
	_far_bus(MOVES).cutoff_hz = MOVE_TOP_HZ
	var index := AudioServer.get_bus_index(MOVES)
	if AudioServer.get_bus_effect_count(index) < 2:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = MOVE_CEILING_DB
		limiter.release = 0.1
		AudioServer.add_bus_effect(index, limiter)
	_flood = _far_bus(&"WorldFlood")
	_far_bus(&"WorldSpot")
	_spot = _panner(&"WorldSpot")
	if not wanted.is_empty():
		_bank.start(sounds_of(wanted))
		return
	var families: Array = Voices.SURFACES + ["thud"] + LOOPS.keys() + ANIMALS.keys()
	_bank.start(sounds_of(families + ["thunder"] + SHOTS.keys()))
	# Après coup : l'appelant peut donner la graine juste après avoir ajouté le nœud.
	_prepare_extras.call_deferred()


func _exit_tree() -> void:
	_bank.cancel()


## Les noms de sons d'une liste de familles : surface de pas, geste de `SHOTS`, bête d'`ANIMALS`,
## corps de `CALLERS` (selon la graine), `thunder`, `annonce_eboulis` ; tout autre nom est un son
## seul.
func sounds_of(families: Array) -> Array[String]:
	var names: Array[String] = []
	for family: String in families:
		var count := 0
		if CALLERS.has(family):
			for i in CALL_VARIANTS:
				names.append(Voices.fauna_name(family, _species(family), i))
			continue
		if Voices.SURFACES.has(family):
			count = STEP_VARIANTS
		elif ANIMALS.has(family):
			count = ANIMALS[family][0]
		elif family == "thunder":
			count = THUNDERS
		elif family == "annonce_eboulis":
			count = ROCK_VARIANTS
		else:
			count = SHOTS.get(family, 0)
		if count == 0:
			names.append(family)
		for i in count:
			names.append("%s_%d" % [family, i])
	return names


func is_bank_ready() -> bool:
	return _bank.is_complete()


func connect_weather(weather: Node) -> void:
	_weather = weather
	weather.rain_level.connect(set_rain_level)
	weather.wind_level.connect(set_wind_level)
	weather.thunder.connect(thunder)


func set_water_distance(metres: float) -> void:
	_water = maxf(metres, 0.0)


func set_rain_level(level: float) -> void:
	_rain = clampf(level, 0.0, 1.0)


func set_wind_level(level: float) -> void:
	_wind = clampf(level, 0.0, 1.0)


func set_snow_level(level: float) -> void:
	_snow = clampf(level, 0.0, 1.0)


func strike(distance: float) -> void:
	var loudness := clampf(1.0 - distance / 6000.0, 0.1, 1.0)
	_strikes.append([distance / SOUND_SPEED, distance, loudness])


func thunder(distance: float, loudness: float) -> void:
	var near := distance < 1200.0
	var variant: int = NEAR_THUNDER.pick_random() if near else 2 + randi() % 2
	var name := "thunder_%d" % variant
	_boom = maxf(_boom, clampf(loudness, 0.1, 1.0))
	var db := linear_to_db(clampf(loudness, 0.1, 1.0)) - 3.0
	Mix.shot(self, _bank.fetch(name), AIR, db, randf_range(0.85, 1.1))


## Un pas. Facultatifs : `impact_speed` (m/s au contact), `leg` (un entier propre à cette patte de
## ce corps) et `at` (point de pose, en mètres). Avec l'un d'eux, une patte qui tressaute sur place
## ne s'entend pas.
func footstep(
	surface: String, mass_kg: float, impact_speed := -1.0, leg := -1, at := Vector3.INF
) -> void:
	var now := Time.get_ticks_msec()
	if at.is_finite():
		var fresh := now - int(STEP_SPOT_MEMORY_S * 1000.0)
		for spot in _step_spots:
			if spot.w >= fresh and Vector3(spot.x, spot.y, spot.z).distance_to(at) < STEP_SAME_SPOT:
				return
		if _step_spots.size() >= STEP_SPOTS:
			_step_spots.pop_front()
		_step_spots.append(Vector4(at.x, at.y, at.z, now))
	var soft := 0.0
	if impact_speed >= 0.0:
		if impact_speed < STEP_IMPACT.x:
			return
		soft = STEP_SOFT_DB * (1.0 - smoothstep(STEP_IMPACT.x, STEP_IMPACT.y, impact_speed))
	if leg >= 0:
		if now - int(_leg_at.get(leg, -LEG_GAP_MS)) < LEG_GAP_MS:
			return
		if _leg_at.size() > 256:
			_leg_at.clear()
		_leg_at[leg] = now
	elif now - _step_at < STEP_GAP_MS:
		return
	_step_at = now
	# Trop de pas dans la seconde : les suivants reculent au lieu de s'empiler.
	while not _step_times.is_empty() and now - _step_times[0] > 1000:
		_step_times.pop_front()
	_step_times.append(now)
	var extra := maxi(_step_times.size() - STEP_CROWD, 0)
	soft += maxf(STEP_CROWD_DB * extra, STEP_CROWD_FLOOR_DB)
	surface = STEP_ALIASES.get(surface, surface)
	if not Voices.SURFACES.has(surface) and not extra_steps.has(surface):
		surface = "herbe"
	_last_step = (_last_step + 1 + randi() % (STEP_VARIANTS - 1)) % STEP_VARIANTS
	var law := step_law(mass_kg)
	if rain_on_steps:
		soft += RainCover.cover(_rain, 0.0, 1.0, RainCover.OWN).x
	var pitch := law[0]
	var family := "neige_mouillee" if surface == "neige" and _snow_wet > 0.5 else surface
	family = extra_steps.get(family, family)
	_move(
		_bank.fetch("%s_%d" % [family, _last_step]), MOVES, minf(law[1] + soft, STEP_MAX_DB), pitch
	)
	if is_finite(law[2]):
		_move(_bank.fetch("thud"), MOVES, minf(law[2] + soft, STEP_MAX_DB), pitch)


## La loi de masse d'un pas, joueur et bêtes : [hauteur, frottement (dB), coup sourd (dB)]. Plus
## lourd : plus grave et plus fort ; `-INF`, pas de coup sourd, jusqu'à 80 kg.
static func step_law(mass_kg: float) -> PackedFloat64Array:
	var mass := maxf(mass_kg, 0.05)
	var pitch := clampf(pow(mass / 30.0, -0.16), 0.6, STEP_MAX_PITCH)
	var scuff := clampf(-14.0 + 5.0 * log(mass / 30.0) / log(10.0), -28.0, STEP_MAX_DB)
	var thud := -INF
	if mass > 80.0:
		thud = minf(clampf(-18.0 + 10.0 * log(mass / 80.0) / log(10.0), -18.0, -4.0), STEP_MAX_DB)
	return PackedFloat64Array([pitch, scuff, thud])


## Un son de mouvement : jamais plus de `MOVE_VOICES` à la fois.
func _move(stream: AudioStreamWAV, bus: StringName, db: float, pitch := 1.0) -> bool:
	if stream == null or _moves >= MOVE_VOICES:
		return false
	_moves += 1
	Mix.shot(self, stream, bus, db, pitch).finished.connect(func() -> void: _moves -= 1)
	return true


## Neige sèche (0) qui crisse ou lourde (1) qui s'écrase.
func set_snow_wetness(level: float) -> void:
	_snow_wet = clampf(level, 0.0, 1.0)


## Neige raclée ou creusée, un appel par coup de patte.
func snow_dig(force: float) -> void:
	# Deux corps dans la neige en demandent une dizaine par seconde : on en garde six au plus.
	var now := Time.get_ticks_msec()
	if now - _dig_at < 160:
		return
	_dig_at = now
	_play("snow_dig", MOVES, lerpf(-23.0, -13.0, clampf(force, 0.0, 1.0)), 1.0, true)


## Neige projetée : la gerbe et sa retombée.
func snow_throw(force: float) -> void:
	_play("snow_throw", MOVES, lerpf(-22.0, -11.0, clampf(force, 0.0, 1.0)), 1.0, true)


## Voilure : `&"beat"` (un par battement) ou `&"snap"` (la toile se tend).
func wing(kind: StringName, force: float) -> void:
	if kind != &"beat" and kind != &"snap":
		push_warning("WorldAmbience: unknown wing sound '%s'" % kind)
		return
	var hit := clampf(force, 0.0, 1.0)
	var db := lerpf(-23.0, -12.0, hit) if kind == &"beat" else lerpf(-20.0, -11.0, hit)
	# Les battements ne se ressemblent jamais : hauteur tirée large.
	_play("wing_%s" % kind, MOVES, db, randf_range(0.88, 1.12), true)


## Niveau du plané, 0..1 ; reste jusqu'au prochain appel.
func set_glide(level: float) -> void:
	_glide = clampf(level, 0.0, 1.0)


## Passage de la surface : `entering` vrai en entrant, `speed` en m/s. `least_db` : le niveau d'une
## entrée sans vitesse, relevé par le monde ouvert (`water_touch.gd`).
func dive(entering: bool, speed: float, least_db := -19.0) -> void:
	var hit := clampf(speed / 8.0, 0.0, 1.0)
	var family := "dive_in" if entering else "dive_out"
	_play(family, BODY, lerpf(least_db, -7.0, hit), lerpf(1.12, 0.9, hit))


## Immersion de la tête, 0..1 : passe-bas sur l'air et la rivière, boucle sourde.
func set_submerged(level: float) -> void:
	_submerged = clampf(level, 0.0, 1.0)


## La première inspiration ; muet ensuite pour ce nœud.
func first_breath() -> void:
	if not _breathed:
		_breathed = _play("first_breath", BODY, -9.0)


## Force de l'aurore, 0..1 ; reste jusqu'au prochain appel.
func aurora(level: float) -> void:
	_aurora = clampf(level, 0.0, 1.0)


## Étoile filante : une note de verre lointaine.
func meteor() -> void:
	_play("meteor", AIR, -24.0)


## Graine de partie : d'autres espèces des mêmes corps. Déterministe.
func set_fauna_seed(value: int) -> void:
	if value == _fauna_seed:
		return
	_fauna_seed = value
	_calls.clear()
	if is_node_ready():
		Bank.prepare(_fauna_names())


## Annonce d'un événement du jour, avant l'image. `level` 0..1 : proximité ou intensité ; la
## valeur reste jusqu'au prochain appel, 0 éteint. Un événement inconnu est ignoré.
func announce(event: StringName, level: float) -> void:
	if not EVENTS.has(event):
		return
	var value := clampf(level, 0.0, 1.0)
	if event == &"eboulis":
		_rocks = value
		return
	# Un nuage de mouches vient d'un côté, qu'il garde tant qu'il dure.
	if event == &"carcasse" and value > 0.0 and float(_event_goal.get(event, 0.0)) <= 0.0:
		_spot.pan = randf_range(0.35, 0.75) * (1.0 if randf() < 0.5 else -1.0)
	_event_goal[event] = value


## 0 (silence) à 1 : part d'un bruit de pas couverte par la pluie, le vent et le tonnerre.
func masking() -> float:
	var rain := 0.75 * smoothstep(0.0, 1.0, _rain)
	var wind := 0.55 * pow(_wind, 1.4)
	var clear := (1.0 - rain) * (1.0 - wind) * (1.0 - 0.9 * _boom)
	clear *= 1.0 - 0.7 * float(_event_now.get(&"troupeau", 0.0))
	return clampf(1.0 - clear, 0.0, 1.0)


## Une variante différente de la précédente. Faux si le son n'est pas encore prêt.
func _play(family: String, bus: StringName, db: float, pitch := 1.0, move := false) -> bool:
	var count: int = SHOTS[family]
	var variant: int = (int(_last.get(family, -1)) + 1 + randi() % (count - 1)) % count
	var stream := _bank.fetch("%s_%d" % [family, variant])
	if stream == null:
		return false
	if move:
		if not _move(stream, bus, db, pitch):
			return false
	else:
		Mix.shot(self, stream, bus, db, pitch)
	_last[family] = variant
	return true


func _process(delta: float) -> void:
	_update_strikes(delta)
	if _weather != null and _weather.get("director") != null:
		set_snow_level(_weather.director.state.snow_depth / 0.09)
		var warmth: Variant = _weather.director.state.get("temperature")
		if warmth != null:
			set_snow_wetness(smoothstep(-2.5, 1.0, warmth))
			_temperature = warmth
	# Un grondement couvre quelques secondes.
	_boom = maxf(_boom - delta / 6.0, 0.0)
	_gust_left -= delta
	if _gust_left <= 0.0:
		_gust_goal = randf_range(0.5, gust_top)
		_gust_left = randf_range(1.5, 5.0)
		# Par vent soutenu, les fortes poussées s'entendent passer.
		if _gust_goal > 1.05 and _wind > 0.45 and randf() < 0.7:
			var hushed := 9.0 * _night - TENSE_DB * _tension
			# Pas de rafale dans une accalmie de nuit.
			if randf() >= 0.6 * _night and (_night < 0.5 or _lull > LULL_DB):
				_play("gust", BED, lerpf(-22.0, -13.0, _wind) - hushed)
	_gust = lerpf(_gust, _gust_goal, 1.0 - exp(-delta * 0.8))
	var wind := clampf(_wind * _gust, 0.0, 1.2)
	var near := 0.0 if is_inf(_water) else clampf(1.0 - _water / 60.0, 0.0, 1.0)
	var fog: float = _event_now.get(&"brume", 0.0)
	var veil := 1.0 - 0.6 * fog
	# La nuit et le danger retirent au fond. De jour et au calme, rien ne change.
	_night = lerpf(_night, _night_goal, 1.0 - exp(-delta * 0.4))
	_tension = lerpf(_tension, _tension_goal, 1.0 - exp(-delta * 2.0))
	_update_lull(delta)
	_hold_bed("wind", 0.04 + 0.34 * pow(wind, 1.4), veil, 0.15, delta)
	# La neige couvre l'herbe.
	_hold_bed("leaves", (0.02 + 0.4 * wind) * (1.0 - 0.85 * _snow), veil, 0.08, delta)
	_hold_bed("river", 0.5 * near * near, veil, 0.15, delta)
	var tense := TENSE_RAIN_DB * _tension
	_hold_loop("drizzle", 0.42 * smoothstep(0.0, 0.3, _rain), delta, tense)
	_hold_loop("downpour", 0.32 * smoothstep(0.25, 1.0, _rain), delta, tense)
	_hold_loop("snowfall", 0.35 * smoothstep(0.0, 0.4, _snow), delta)
	_hold_loop("wing_glide", 0.13 * _glide * (1.0 - _submerged), delta, 0.0, 5.0)
	_hold_loop("aurora", 0.022 * _aurora * (1.0 - _submerged), delta)
	_hold_loop("underwater", 0.4 * _submerged, delta, 0.0, 5.0)
	# La neige feutre tout ; la distance ôte les aigus de la rivière.
	_snow_hz = lerpf(_snow_hz, lerpf(OPEN_HZ, 2200.0, _snow), 1.0 - exp(-delta))
	# L'immersion se fait vite, et se compte en octaves.
	var sunk := OPEN_HZ * pow(SUNK_HZ / OPEN_HZ, _submerged)
	_sunk_hz = lerpf(_sunk_hz, sunk, 1.0 - exp(-delta * 9.0))
	# La brume fait tomber les aigus, comptés en octaves.
	_air.cutoff_hz = minf(minf(_snow_hz, _sunk_hz), OPEN_HZ * pow(FOG_HZ / OPEN_HZ, fog))
	var dark := OPEN_HZ * pow(NIGHT_HZ / OPEN_HZ, _night)
	dark = minf(dark, OPEN_HZ * pow(TENSE_HZ / OPEN_HZ, _tension))
	_river.cutoff_hz = minf(minf(lerpf(900.0, 12000.0, near * near), _sunk_hz), dark)
	_bed.cutoff_hz = dark
	# Grand ouvert, le filtre est coupé : le jour sonne comme avant.
	if AudioServer.bus_count != _bus_count:
		_find_buses()
	AudioServer.set_bus_effect_enabled(_bed_bus, 0, dark < OPEN_HZ - 100.0)
	_update_animals(delta)
	_update_events(delta)
	_update_breath(delta)
	_update_details(delta)
	_update_life(delta)


## Un bus né entre-temps a pu décaler les autres.
func _find_buses() -> void:
	_bus_count = AudioServer.bus_count
	_bed_bus = AudioServer.get_bus_index(BED)
	_life_buses.clear()
	for i in LIFE_SLOTS:
		_life_buses.append(AudioServer.get_bus_index(StringName("WorldLife%d" % i)))


## Une couche du fond, que la brume (`veil`), la nuit et le danger retirent ; `drop` : ce que
## la nuit ôte à sa hauteur.
func _hold_bed(layer: String, level: float, veil: float, drop: float, delta: float) -> void:
	# Ce que l'hôte a mis à zéro ne naît jamais.
	if not _players.has(layer) and (level <= 0.0 or float(bed_scale.get(layer, 1.0)) <= 0.0):
		return
	var held: float = (NIGHT_DB[layer] + _lull * lull_share) * _night + TENSE_DB * _tension
	var player := _hold_loop(layer, level, delta, held, 1.2, veil)
	if player == null:
		return
	var pitch := 1.0 - drop * _night
	if player.pitch_scale != pitch:
		player.pitch_scale = pitch


## Mène une boucle de `LOOPS` à son niveau, retenu de `held_db`. Elle naît quand il n'est plus
## nul.
func _hold_loop(
	layer: String, level: float, delta: float, held_db := 0.0, speed := 1.2, veil := 1.0
) -> AudioStreamPlayer:
	var player: AudioStreamPlayer = _players.get(layer)
	if player == null and level <= 0.0:
		return null
	level = level * float(bed_scale.get(layer, 1.0)) * veil * db_to_linear(held_db)
	if player == null:
		var stream := _bank.fetch(layer) if level > 0.0 else null
		if stream == null:
			return null
		player = Mix.loop(self, stream, LOOPS[layer])
		_players[layer] = player
	Mix.glide(player, level, delta, speed)
	return player


func _update_lull(delta: float) -> void:
	_lull_left -= delta
	_lull_due -= delta
	if _lull_due <= 0.0:
		_lull = LULL_DB
		_lull_left = randf_range(LULL_SPAN.x, LULL_SPAN.y)
		_lull_due = randf_range(LULL_EVERY.x, LULL_EVERY.y)
	elif _lull_left <= 0.0:
		_lull = SWELLS.pick_random()
		_lull_left = randf_range(2.5, 6.5)


func _update_strikes(delta: float) -> void:
	for i in range(_strikes.size() - 1, -1, -1):
		_strikes[i][0] -= delta
		if _strikes[i][0] <= 0.0:
			thunder(_strikes[i][1], _strikes[i][2])
			_strikes.remove_at(i)


## Rares, situés, et muets sous la pluie forte, la neige ou le grand vent.
func _update_animals(delta: float) -> void:
	var quiet := not animals or _rain > 0.35 or _snow > 0.3 or _wind > 0.75 or _tension > 0.5
	for i in range(_calls.size() - 1, -1, -1):
		_calls[i][0] -= delta
		if _calls[i][0] > 0.0:
			continue
		var due: Array = _calls[i]
		_calls.remove_at(i)
		if not quiet:
			_sound_call(due[1], due[2], due[3], due[4])
	_next_animal -= delta
	if _next_animal > 0.0:
		return
	# Irrégulier, et parfois un long silence.
	_next_animal = randf_range(8.0, 24.0) * (1.0 + 1.8 * _night) * call_spacing
	if randf() < 0.18:
		_next_animal += randf_range(25.0, 55.0)
	# La brume fait taire une bonne part des bêtes.
	if quiet or randf() < 0.7 * float(_event_now.get(&"brume", 0.0)):
		return
	_queue_call(night_callers if _night_goal >= 0.5 else day_callers)


## Place un appel (direction, distance, temps du trajet) et parfois la réponse d'un autre.
func _queue_call(kinds: Array[String]) -> void:
	if kinds.is_empty():
		return
	var kind: String = kinds[randi() % kinds.size()]
	var spec: Array = CALLERS[kind]
	var pan := randf_range(-0.85, 0.85)
	var distance := randf_range(spec[1], spec[2])
	var variant := randi() % CALL_VARIANTS
	_calls.append([distance / SOUND_SPEED, kind, variant, pan, distance])
	if randf() < 0.4:
		# L'autre individu : l'autre paire de variantes, ailleurs.
		var other := (variant ^ 2) ^ (randi() % 2)
		var side := -signf(pan) if pan != 0.0 else 1.0
		var away := randf_range(spec[1], spec[2])
		var wait := randf_range(2.5, 6.5) + (distance + away) / SOUND_SPEED
		_calls.append([wait, kind, other, side * randf_range(0.2, 0.85), away])


func _sound_call(kind: String, variant: int, pan: float, distance: float) -> void:
	var stream := _bank.fetch(Voices.fauna_name(kind, _species(kind), variant))
	if stream == null:
		_sound_fallback()
		return
	var spec: Array = CALLERS[kind]
	var far := clampf(log(distance / spec[1]) / log(spec[2] / spec[1]), 0.0, 1.0)
	var db: float = spec[0] - 9.0 * far - 1.0 * _night
	var hz: float = 9000.0 * pow(spec[3] / 9000.0, far)
	_slot = (_slot + 1) % CALL_SLOTS
	_call_filters[_slot].cutoff_hz = hz
	_call_panners[_slot].pan = pan
	Mix.shot(self, stream, StringName("WorldFauna%d" % _slot), db)
	if _trace:
		print(
			"APPEL: %s v%d pan %.2f %.0f m %.1f dB %.0f Hz" % [kind, variant, pan, distance, db, hz]
		)


## Secours tant que les voix ne sont pas calculées (premier lancement) : les anciennes recettes.
func _sound_fallback() -> void:
	var names := ["raspwing"] if _night_goal >= 0.5 else ANIMALS.keys()
	if not wanted.is_empty():
		names = names.filter(func(kind: String) -> bool: return wanted.has(kind))
	if names.is_empty():
		return
	var name: String = names[randi() % names.size()]
	var variant := "%s_%d" % [name, randi() % int(ANIMALS[name][0])]
	var db: float = ANIMALS[name][1] - randf_range(0.0, 8.0) - 4.0 * _night
	Mix.shot(self, _bank.fetch(variant), NEAR, db, randf_range(0.9, 1.1))


func _species(kind: String) -> int:
	return posmod(hash("faune %d %s" % [_fauna_seed, kind]), SPECIES_POOL)


func _fauna_names() -> Array[String]:
	var kinds := CALLERS.keys()
	if not wanted.is_empty():
		kinds = kinds.filter(func(kind: String) -> bool: return wanted.has(kind))
	return sounds_of(kinds)


func _prepare_extras() -> void:
	var names := _fauna_names()
	for event: StringName in EVENT_LOOPS:
		names.append(EVENTS[event][0])
	names.append_array(sounds_of(["annonce_eboulis"]))
	Bank.prepare(names)


func _update_events(delta: float) -> void:
	for event: StringName in _event_goal:
		var goal: float = _event_goal[event]
		# L'approche monte lentement, l'extinction aussi.
		var now := move_toward(float(_event_now.get(event, 0.0)), goal, delta / 4.0)
		_event_now[event] = now
		var player: AudioStreamPlayer = _event_players.get(event)
		if player == null:
			var stream := _bank.fetch(EVENTS[event][0]) if goal > 0.0 else null
			if stream == null:
				continue
			var bus := AIR
			if event == &"crue":
				bus = &"WorldFlood"
			elif event == &"carcasse":
				bus = &"WorldSpot"
			player = Mix.loop(self, stream, bus)
			_event_players[event] = player
		Mix.glide(player, float(EVENTS[event][1]) * pow(now, 1.3), delta, 3.0)
		if goal <= 0.0 and now <= 0.0 and db_to_linear(player.volume_db) < 0.002:
			player.queue_free()
			_event_players.erase(event)
	# La crue lointaine n'est qu'un grondement ; proche, l'eau gronde et crache.
	_flood.cutoff_hz = 220.0 * pow(16.0, float(_event_now.get(&"crue", 0.0)))
	var herd: float = _event_now.get(&"troupeau", 0.0)
	_next_herd_call -= delta
	if herd > 0.15 and _next_herd_call <= 0.0:
		_next_herd_call = randf_range(2.0, 7.0) / (0.5 + herd)
		var far: float = lerpf(250.0, 70.0, herd) * randf_range(0.8, 1.3)
		_calls.append(
			[0.0, "troupeau", randi() % CALL_VARIANTS, randf_range(-0.8, 0.8), maxf(far, 60.0)]
		)
	_rock_wait = maxf(_rock_wait - delta, 0.0)
	if _rocks > 0.0 and _rock_wait <= 0.0:
		var rocks := _bank.fetch("annonce_eboulis_%d" % (randi() % ROCK_VARIANTS))
		if rocks != null:
			var db := linear_to_db(float(EVENTS[&"eboulis"][1]) * lerpf(0.25, 1.0, _rocks))
			Mix.shot(self, rocks, AIR, db - 4.0)
			_rock_wait = randf_range(9.0, 16.0)


## Un bus de lointain : son passe-bas, puis le bus de l'air (neige, brume, immersion).
func _far_bus(bus: StringName) -> AudioEffectLowPassFilter:
	var filter := Mix.bus(bus)
	var index := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_volume_db(index, 0.0)
	AudioServer.set_bus_send(index, AIR)
	return filter


func _panner(bus: StringName) -> AudioEffectPanner:
	var index := AudioServer.get_bus_index(bus)
	if AudioServer.get_bus_effect_count(index) < 2:
		AudioServer.add_bus_effect(index, AudioEffectPanner.new())
	return AudioServer.get_bus_effect(index, 1)


## Vent du moment, rafales comprises (0 à 1,2).
func wind_now() -> float:
	return clampf(_wind * _gust, 0.0, 1.2)


## Ce que la nuit, ses accalmies et le danger laissent au fond (gain linéaire).
func bed_hold() -> float:
	return db_to_linear(
		(float(NIGHT_DB["leaves"]) + _lull * lull_share) * _night + TENSE_DB * _tension
	)


## Un son de mouvement d'un autre hôte, sous les mêmes garde-fous.
func move_sound(stream: AudioStreamWAV, db: float, pitch := 1.0) -> bool:
	return _move(stream, MOVES, db, pitch)


## L'origine du monde s'est déplacée : les points de pose retenus suivent.
func shift_steps(by: Vector3) -> void:
	for i in _step_spots.size():
		_step_spots[i] -= Vector4(by.x, by.y, by.z, 0.0)


## Voyage : plus de pas retenus ni d'appels en route.
func forget_places() -> void:
	_step_spots.clear()
	_leg_at.clear()
	_calls.clear()


## Une gorgée ; à appeler à chaque gorgée de l'animation.
func drink() -> void:
	_play("drink", BODY, -22.0)


## Un coup de mâchoire : `&"tendre"` (plante), `&"dur"` (graine, coque) ou `&"chair"`.
func chew(kind: StringName, mass_kg := 20.0) -> void:
	var family := "chew_%s" % kind
	_feed(family if SHOTS.has(family) else "chew_tendre", "chew", mass_kg)


## Un coup de langue dans l'eau.
func lap(mass_kg := 20.0) -> void:
	_feed("lap", "lap", mass_kg)


## Une déglutition, après avoir bu comme à la fin d'un repas.
func swallow(mass_kg := 20.0) -> void:
	_feed("swallow", "swallow", mass_kg)


## Les gouttes qui retombent du museau dans l'eau ; un seul appel les joue toutes.
func drip_from_mouth(mass_kg := 20.0) -> void:
	_feed("mouth_drip", "mouth_drip", mass_kg)


## La prise de la bouchée : `&"tendre"` arrache, `&"dur"` craque, `&"chair"` déchire.
func bite(kind: StringName, mass_kg := 20.0) -> void:
	var family := "bite_%s" % kind
	_feed(family if SHOTS.has(family) else "bite_tendre", "bite", mass_kg)


## Plus lourd : plus grave et plus fort.
func _feed(family: String, gesture: String, mass_kg: float) -> void:
	var heft := log(maxf(mass_kg, 0.05) / 30.0) / log(10.0)
	var db := clampf(FEED_DB[gesture] + 4.0 * heft, -34.0, -17.0)
	_play(family, BODY, db, _heft_pitch(mass_kg), true)


## Le corps se couche : le poids se pose, le souffle se relâche ; la masse (kg) règle la gravité.
func lie_down(mass_kg: float) -> void:
	var heft := log(maxf(mass_kg, 0.05) / 30.0) / log(10.0)
	_play("lie_down", BODY, clampf(-21.0 + 4.0 * heft, -30.0, -15.0), _heft_pitch(mass_kg), true)


## S'ébrouer en sortant de l'eau.
func shake(mass_kg: float) -> void:
	var heft := log(maxf(mass_kg, 0.05) / 30.0) / log(10.0)
	_play("shake", BODY, clampf(-21.0 + 4.0 * heft, -30.0, -15.0), _heft_pitch(mass_kg), true)


## Atterrissage : masse (kg) et vitesse verticale au contact (m/s). Sous 0,3 m/s : rien.
func land(mass_kg: float, speed: float) -> void:
	if speed < 0.3:
		return
	var heft := log(maxf(mass_kg, 0.05) / 30.0) / log(10.0)
	var db := lerpf(-22.0, -10.0, clampf(speed / 7.0, 0.0, 1.0)) + 4.0 * heft
	_play("land", BODY, clampf(db, -30.0, STEP_MAX_DB), _heft_pitch(mass_kg), true)


## Frôlement d'herbe haute ou de feuillage ; peut être appelé à chaque image, il s'espace seul.
func brush(speed: float) -> void:
	if speed < 0.2 or _brush_wait > 0.0:
		return
	var db := lerpf(-36.0, -28.0, clampf(speed / 5.0, 0.0, 1.0))
	if _play("brush", MOVES, db, FineSize.answer(body_kg), true):
		_brush_wait = randf_range(0.25, 0.45)


## Un coup de patte dans la terre meuble, `force` 0..1. Peut être appelé souvent : cinq par seconde.
func dig(force := 0.5, mass_kg := 20.0) -> void:
	var now := Time.get_ticks_msec()
	if now - _earth_at < DIG_GAP_MS:
		return
	var db := lerpf(DIG_DB.x, DIG_DB.y, clampf(force, 0.0, 1.0))
	if _play("dig_earth", MOVES, db, _heft_pitch(mass_kg), true):
		_earth_at = now


## Le tubercule sort de terre : radicelles arrachées, « pop » mouillé, terre qui retombe.
func unearth(mass_kg := 20.0) -> void:
	var heft := log(maxf(mass_kg, 0.05) / 30.0) / log(10.0)
	var db := clampf(UNEARTH_DB + 3.0 * heft, -24.0, -16.0)
	_play("unearth", MOVES, db, _heft_pitch(mass_kg), true)


## Une petite bête dérangée file se cacher : à `distance_m` mètres, à gauche (`pan` -1) ou à droite
## (1), `size` 0 (minuscule) à 1 (lapin). Trois par seconde au plus ; rien sous l'eau.
func scurry(distance_m := 3.0, pan := 0.0, size := 0.5) -> void:
	var now := Time.get_ticks_msec()
	if _submerged >= 0.5 or now - _scurry_at < SCURRY_GAP_MS:
		return
	var far := clampf(inverse_lerp(SCURRY_M.x, SCURRY_M.y, distance_m), 0.0, 1.0)
	var heavy := clampf(size, 0.0, 1.0)
	var slot := (_scurry_slot + 1) % SCURRY_SLOTS
	var fine := FineSize.of(body_kg, &"scratch")
	_scurry_filters[slot].cutoff_hz = minf(lerpf(SCURRY_HZ.x, SCURRY_HZ.y, far), fine.y)
	_scurry_panners[slot].pan = clampf(pan, -1.0, 1.0)
	var db := lerpf(SCURRY_DB.x, SCURRY_DB.y, far) + SCURRY_HEAVY_DB * heavy + fine.x
	var pitch := lerpf(SCURRY_PITCH.x, SCURRY_PITCH.y, heavy) * randf_range(0.95, 1.05)
	if _play("scurry", StringName("WorldScurry%d" % slot), db, pitch):
		_scurry_slot = slot
		_scurry_at = now


## Le corps glisse contre un obstacle (`&"pierre"`, `&"bois"` ou `&"metal"`) à `speed` m/s. Peut
## être appelé à chaque image : il s'espace seul et se tait sous 0,15 m/s.
func scrape(speed: float, material := &"pierre", mass_kg := 20.0) -> void:
	var now := Time.get_ticks_msec()
	if speed < SCRAPE_MIN or now < _scrape_at:
		return
	var kind := material if BUMP_PITCH.has(material) else &"pierre"
	var x := clampf(inverse_lerp(SCRAPE_MIN, SCRAPE_FULL, speed), 0.0, 1.0)
	# Comme le choc : le frottement continu reste au niveau du pas de la même masse.
	var heft := log(maxf(mass_kg, 0.05) / 30.0) / log(10.0)
	var db := clampf(lerpf(SCRAPE_DB.x, SCRAPE_DB.y, x) + 3.0 * heft, -28.0, STEP_MAX_DB)
	var pitch := minf(_heft_pitch(mass_kg), SCRAPE_MAX_PITCH)
	if _play("scrape_%s" % kind, MOVES, db, pitch, true):
		_scrape_at = now + int(1000.0 * lerpf(SCRAPE_EVERY.x, SCRAPE_EVERY.y, x))


## Le choc d'entrée en contact, une fois ; rien sous 0,5 m/s.
func bump(speed: float, material := &"pierre", mass_kg := 20.0) -> void:
	var now := Time.get_ticks_msec()
	if speed < BUMP_SPEED.x or now - _bump_at < BUMP_GAP_MS:
		return
	var x := clampf(inverse_lerp(BUMP_SPEED.x, BUMP_SPEED.y, speed), 0.0, 1.0)
	var heft := log(maxf(mass_kg, 0.05) / 30.0) / log(10.0)
	var db := clampf(lerpf(BUMP_DB.x, BUMP_DB.y, x) + 3.0 * heft, -26.0, STEP_MAX_DB)
	var colour: float = BUMP_PITCH.get(material, 1.0)
	if _play("bump", MOVES, db, _heft_pitch(mass_kg) * colour, true):
		_bump_at = now


## Souffle propre : cycles par seconde, profondeur 0..1 (0 : muet), froid 0..1 ; reste en l'état.
func set_breath(rate: float, depth: float, cold: float) -> void:
	_breath_rate = clampf(rate, 0.1, 2.5)
	_breath_depth = clampf(depth, 0.0, 1.0)
	_cold = clampf(cold, 0.0, 1.0)


## Danger 0..1 : vent et eau se retirent (-6 dB) et perdent leurs aigus, la pluie recule (-4 dB),
## pour laisser entendre les voix et le cœur. Reste jusqu'au prochain appel.
func set_tension(level: float) -> void:
	_tension_goal = clampf(level, 0.0, 1.0)


## Nuit 0..1 : le fond baisse, s'assombrit et se creuse, la faune s'espace et s'éloigne.
func set_night(level: float) -> void:
	_night_goal = clampf(level, 0.0, 1.0)


## Frappé : le cycle est coupé, une inspiration part aussitôt, déjà lancée et sans retrait.
func gasp() -> void:
	_breath_left = 0.0
	_breath_inward = true
	_gasping = true


func _heft_pitch(mass_kg: float) -> float:
	return clampf(pow(maxf(mass_kg, 0.05) / 30.0, -0.14), 0.7, STEP_MAX_PITCH)


func _update_breath(delta: float) -> void:
	# Tête sous l'eau : on retient son souffle.
	if _breath_depth <= 0.001 or _submerged > 0.5:
		_breath_left = 0.0
		_breath_inward = true
		_gasping = false
		return
	if is_instance_valid(_breather):
		# Le froid fait trembler l'air : deux battements qui ne tombent jamais ensemble.
		_shiver_time += delta
		var tremble := sin(_shiver_time * TAU * 9.3) + 0.6 * sin(_shiver_time * TAU * 6.1)
		_breather.volume_db = _breath_db + 4.0 * _cold * (tremble - 0.6)
	_breath_left -= delta
	if _breath_left > 0.0:
		return
	var slot := (0.4 if _breath_inward else 0.6) / _breath_rate
	var family := "breath_in" if _breath_inward else "breath_out"
	var variant := randi() % int(SHOTS[family])
	var stream := _bank.fetch("%s_%d" % [family, variant])
	if stream == null:
		return
	_breath_db = (
		lerpf(-28.0, -17.0, _breath_depth) - (3.0 if _breath_inward and not _gasping else 0.0)
	)
	_breath_db += randf_range(-1.5, 1.0)
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = BODY
	player.volume_db = _breath_db
	var fit := clampf(stream.get_length() / slot, 0.85, 1.5)
	player.pitch_scale = fit * breath_pitch * (1.0 + 0.22 * _cold) * randf_range(0.95, 1.05)
	player.finished.connect(player.queue_free)
	add_child(player)
	var from := 0.12 if _gasping else 0.0
	_gasping = false
	player.play(from)
	_breather = player
	slot *= randf_range(0.9, 1.12)
	_breath_left = slot
	if _breath_inward:
		# Poumons pleins, on n'attend pas : la longue pause vient après l'expiration.
		var lasts := (stream.get_length() - from) / player.pitch_scale
		_breath_left = minf(slot, lasts + randf_range(0.1, 0.15))
		_breath_spare = slot - _breath_left
	else:
		_breath_left += _breath_spare
	_breath_inward = not _breath_inward


## Gouttes après la pluie, glace par grand froid, insecte de jour : joués sans qu'on les demande.
func _update_details(delta: float) -> void:
	_brush_wait = maxf(_brush_wait - delta, 0.0)
	var heard := _submerged < 0.5
	if _rain > 0.15:
		# Plus il a plu, plus les feuilles s'égouttent longtemps.
		_soaked = minf(_soaked + delta * _rain / 20.0, 1.0)
		_drip_age = 0.0
	elif _rain < 0.05 and _soaked > 0.05:
		_drip_age += delta
		_next_drip -= delta
		if _next_drip <= 0.0:
			_next_drip = randf_range(0.25, 2.2) * (1.0 + _drip_age / 30.0)
			if heard and _snow < 0.3:
				var drop := FineSize.of(body_kg, &"drop").x
				_play("drip", AIR, randf_range(-33.0, -26.0) + drop)
		if _drip_age > DRIP_SPAN * _soaked:
			_soaked = 0.0
	if _temperature < ICE_BELOW and _water < 25.0:
		_next_ice -= delta
		if _next_ice <= 0.0:
			_next_ice = randf_range(40.0, 120.0)
			if heard:
				_play("ice_crack", AIR, randf_range(-27.0, -22.0), randf_range(0.85, 1.15))
	var calm := _wind < 0.35 and _rain < 0.05 and _snow < 0.1
	if calm and animals and _night < 0.25 and _temperature > 10.0 and heard:
		_next_fly -= delta * fly_rate
		if _next_fly <= 0.0:
			_next_fly = randf_range(70.0, 200.0)
			_play("fly_by", NEAR, randf_range(-31.0, -26.0) + FineSize.of(body_kg, &"insect").x)


## Petites bêtes proches et remous : un son de temps à autre, jamais pendant qu'un chasseur charge.
func _update_life(delta: float) -> void:
	var tense := maxf(_tension, _tension_goal) > LIFE_TENSE
	_life_open = lerpf(_life_open, 0.0 if tense else 1.0, 1.0 - exp(-delta * LIFE_HUSH_SPEED))
	if AudioServer.bus_count != _bus_count:
		_find_buses()
	for index in _life_buses:
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(_life_open, Mix.SILENT)))
	if tense:
		_next_life = randf_range(LIFE_RETURN.x, LIFE_RETURN.y)
		return
	_next_life -= delta
	if _next_life > 0.0:
		return
	var phase := 0
	if _night_goal >= LIFE_DARK:
		phase = 2
	elif _night_goal >= LIFE_DUSK:
		phase = 1
	_next_life = randf_range(LIFE_WAIT.x, LIFE_WAIT.y)
	if randf() < LIFE_LONG_CHANCE:
		_next_life = randf_range(LIFE_LONG_WAIT.x, LIFE_LONG_WAIT.y)
	if phase == 2:
		_next_life *= LIFE_DARK_SLOWER
	_next_life *= life_spacing
	var foul := _rain > LIFE_RAIN or _wind > LIFE_WIND or _snow > LIFE_SNOW
	if animals and not foul and _submerged < 0.5:
		_sound_life(_draw_life(phase))


## La famille tirée pour ce moment du jour, ou une chaîne vide si rien n'a de raison de sonner.
func _draw_life(phase: int) -> String:
	var weights := {}
	var total := 0.0
	for family: String in LIFE_WEIGHTS:
		var weight: float = LIFE_WEIGHTS[family][phase] * float(life_scale.get(family, 1.0))
		if family == "life_plop" and _water >= LIFE_WATER_M:
			weight = 0.0
		if family == "life_buzz" and _temperature <= LIFE_WARM_C:
			weight = 0.0
		weights[family] = weight
		total += weight
	var drawn := randf() * total
	for family: String in weights:
		drawn -= weights[family]
		if weights[family] > 0.0 and drawn <= 0.0:
			return family
	return ""


func _sound_life(family: String) -> void:
	if family == "":
		return
	var far := randf()
	_life_slot = (_life_slot + 1) % LIFE_SLOTS
	var fine := FineSize.of(body_kg, LIFE_KIND[family])
	_life_filters[_life_slot].cutoff_hz = minf(lerpf(LIFE_HZ.x, LIFE_HZ.y, far), fine.y)
	_life_panners[_life_slot].pan = randf_range(-LIFE_PAN, LIFE_PAN)
	var bus := StringName("WorldLife%d" % _life_slot)
	var db := lerpf(LIFE_DB.x, LIFE_DB.y, far) + fine.x
	if _play(family, bus, db, randf_range(0.92, 1.1)):
		_life_count += 1
		if _trace:
			print("VIE: %s %.1f dB pan %.2f" % [family, db, _life_panners[_life_slot].pan])
