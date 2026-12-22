# gdlint: disable=max-public-methods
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
##   lie_down(45.0) ; shake(45.0)      se coucher ; s'ébrouer (masse en kg)
##   land(45.0, 4.0) ; brush(2.0)      atterrir (masse, m/s) ; frôler l'herbe haute (m/s)
##   set_breath(0.25, 0.15, 0.0)       souffle propre : cycles/s, profondeur, froid
##   set_night(1.0)                    le fond baisse, la faune s'espace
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

const Mix := preload("res://audio/ambience/ambience_mix.gd")
const Bank := preload("res://audio/ambience/ambience_bank.gd")
const Voices := preload("res://audio/ambience/ambience_voices.gd")

const AIR := &"World"
const RIVER := &"WorldRiver"
## Le corps dans l'eau : hors des filtres de l'air, sinon la plongée s'étoufferait elle-même.
const BODY := &"WorldBody"
const LOOPS := {
	"wind": AIR,
	"leaves": AIR,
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
}
const NEAR_THUNDER: Array[int] = [0, 1, 4, 5]
const OPEN_HZ := 16000.0
const SUNK_HZ := 650.0
## nom : [variantes, volume (dB)]
const ANIMALS := {
	"bellwader": [3, -17.0], "sacgrunt": [2, -16.0], "raspwing": [2, -20.0], "clickmoth": [2, -19.0]
}
const STEP_VARIANTS := 4
## Le monde reste sous le limiteur, orage compris.
const BUS_GAIN := -7.0
const SOUND_SPEED := 343.0
## Durée maximale de l'égouttement après une longue pluie (s).
const DRIP_SPAN := 180.0
const ICE_BELOW := -6.0

var animals := true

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
var _temperature := 12.0
var _brush_wait := 0.0
var _breath_rate := 0.25
var _breath_depth := 0.0
var _cold := 0.0
var _breath_left := 0.0
var _breath_inward := true
var _breath_db := 0.0
var _breather: AudioStreamPlayer
var _shiver_time := 0.0
var _soaked := 0.0
var _drip_age := 0.0
var _next_drip := 1.0
var _next_ice := randf_range(30.0, 90.0)
var _next_fly := randf_range(40.0, 120.0)


func _ready() -> void:
	_air = Mix.bus(AIR, BUS_GAIN)
	_river = Mix.bus(RIVER, BUS_GAIN)
	Mix.bus(BODY, BUS_GAIN)
	var names: Array[String] = []
	for surface in Voices.SURFACES:
		for i in STEP_VARIANTS:
			names.append("%s_%d" % [surface, i])
	names.append("thud")
	names.append_array(LOOPS.keys())
	for animal: String in ANIMALS:
		for i in ANIMALS[animal][0]:
			names.append("%s_%d" % [animal, i])
	for i in 6:
		names.append("thunder_%d" % i)
	for family: String in SHOTS:
		for i in SHOTS[family]:
			names.append("%s_%d" % [family, i])
	_bank.start(names)


func _exit_tree() -> void:
	_bank.cancel()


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


func footstep(surface: String, mass_kg: float) -> void:
	if not Voices.SURFACES.has(surface):
		surface = "herbe"
	_last_step = (_last_step + 1 + randi() % (STEP_VARIANTS - 1)) % STEP_VARIANTS
	var mass := maxf(mass_kg, 0.05)
	# Plus lourd : plus grave et plus fort.
	var pitch := clampf(pow(mass / 30.0, -0.16), 0.6, 1.7)
	var db := clampf(-14.0 + 5.0 * log(mass / 30.0) / log(10.0), -28.0, -5.0)
	var family := "neige_mouillee" if surface == "neige" and _snow_wet > 0.5 else surface
	Mix.shot(self, _bank.fetch("%s_%d" % [family, _last_step]), AIR, db, pitch)
	if mass > 80.0:
		var weight := clampf(-18.0 + 10.0 * log(mass / 80.0) / log(10.0), -18.0, -4.0)
		Mix.shot(self, _bank.fetch("thud"), AIR, weight, pitch)


## Neige sèche (0) qui crisse ou lourde (1) qui s'écrase.
func set_snow_wetness(level: float) -> void:
	_snow_wet = clampf(level, 0.0, 1.0)


## Neige raclée ou creusée, un appel par coup de patte.
func snow_dig(force: float) -> void:
	_play("snow_dig", AIR, lerpf(-23.0, -13.0, clampf(force, 0.0, 1.0)))


## Neige projetée : la gerbe et sa retombée.
func snow_throw(force: float) -> void:
	_play("snow_throw", AIR, lerpf(-22.0, -11.0, clampf(force, 0.0, 1.0)))


## Voilure : `&"beat"` (un par battement) ou `&"snap"` (la toile se tend).
func wing(kind: StringName, force: float) -> void:
	if kind != &"beat" and kind != &"snap":
		push_warning("WorldAmbience: unknown wing sound '%s'" % kind)
		return
	var hit := clampf(force, 0.0, 1.0)
	var db := lerpf(-23.0, -12.0, hit) if kind == &"beat" else lerpf(-20.0, -11.0, hit)
	# Les battements ne se ressemblent jamais : hauteur tirée large.
	_play("wing_%s" % kind, AIR, db, randf_range(0.88, 1.12))


## Niveau du plané, 0..1 ; reste jusqu'au prochain appel.
func set_glide(level: float) -> void:
	_glide = clampf(level, 0.0, 1.0)


## Passage de la surface : `entering` vrai en entrant, `speed` en m/s.
func dive(entering: bool, speed: float) -> void:
	var hit := clampf(speed / 8.0, 0.0, 1.0)
	var family := "dive_in" if entering else "dive_out"
	_play(family, BODY, lerpf(-19.0, -7.0, hit), lerpf(1.12, 0.9, hit))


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


## 0 (silence) à 1 : part d'un bruit de pas couverte par la pluie, le vent et le tonnerre.
func masking() -> float:
	var rain := 0.75 * smoothstep(0.0, 1.0, _rain)
	var wind := 0.55 * pow(_wind, 1.4)
	var clear := (1.0 - rain) * (1.0 - wind) * (1.0 - 0.9 * _boom)
	return clampf(1.0 - clear, 0.0, 1.0)


## Une variante différente de la précédente. Faux si le son n'est pas encore prêt.
func _play(family: String, bus: StringName, db: float, pitch := 1.0) -> bool:
	var count: int = SHOTS[family]
	var variant: int = (int(_last.get(family, -1)) + 1 + randi() % (count - 1)) % count
	var stream := _bank.fetch("%s_%d" % [family, variant])
	if stream == null:
		return false
	_last[family] = variant
	Mix.shot(self, stream, bus, db, pitch)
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
		_gust_goal = randf_range(0.5, 1.4)
		_gust_left = randf_range(1.5, 5.0)
		# Par vent soutenu, les fortes poussées s'entendent passer.
		if _gust_goal > 1.05 and _wind > 0.45 and randf() < 0.7:
			_play("gust", AIR, lerpf(-22.0, -13.0, _wind) - 4.0 * _night)
	_gust = lerpf(_gust, _gust_goal, 1.0 - exp(-delta * 0.8))
	var wind := clampf(_wind * _gust, 0.0, 1.2)
	var near := 0.0 if is_inf(_water) else clampf(1.0 - _water / 60.0, 0.0, 1.0)
	var goals := {
		"wind": 0.04 + 0.34 * pow(wind, 1.4),
		# La neige couvre l'herbe.
		"leaves": (0.02 + 0.4 * wind) * (1.0 - 0.85 * _snow),
		"river": 0.5 * near * near,
		"drizzle": 0.6 * smoothstep(0.0, 0.3, _rain),
		"downpour": 0.45 * smoothstep(0.25, 1.0, _rain),
		"snowfall": 0.35 * smoothstep(0.0, 0.4, _snow),
		"wing_glide": 0.13 * _glide * (1.0 - _submerged),
		"aurora": 0.022 * _aurora * (1.0 - _submerged),
		"underwater": 0.4 * _submerged,
	}
	# La nuit retire au fond : moins fort, plus grave. De jour, rien ne change.
	_night = lerpf(_night, _night_goal, 1.0 - exp(-delta * 0.4))
	goals["wind"] *= db_to_linear(-4.5 * _night)
	goals["leaves"] *= db_to_linear(-5.0 * _night)
	goals["river"] *= db_to_linear(-3.0 * _night)
	for layer: String in LOOPS:
		if not _players.has(layer):
			if goals[layer] <= 0.0:
				continue
			var stream := _bank.fetch(layer)
			if stream == null:
				continue
			_players[layer] = Mix.loop(self, stream, LOOPS[layer])
		var quick: bool = layer == "underwater" or layer == "wing_glide"
		Mix.glide(_players[layer], goals[layer], delta, 5.0 if quick else 1.2)
		if layer in ["wind", "leaves", "river"]:
			_players[layer].pitch_scale = 1.0 - (0.08 if layer == "leaves" else 0.15) * _night
	# La neige feutre tout ; la distance ôte les aigus de la rivière.
	_snow_hz = lerpf(_snow_hz, lerpf(OPEN_HZ, 2200.0, _snow), 1.0 - exp(-delta))
	# L'immersion se fait vite, et se compte en octaves.
	var sunk := OPEN_HZ * pow(SUNK_HZ / OPEN_HZ, _submerged)
	_sunk_hz = lerpf(_sunk_hz, sunk, 1.0 - exp(-delta * 9.0))
	_air.cutoff_hz = minf(_snow_hz, _sunk_hz)
	_river.cutoff_hz = minf(lerpf(900.0, 12000.0, near * near), _sunk_hz)
	_update_animals(delta)
	_update_breath(delta)
	_update_details(delta)


func _update_strikes(delta: float) -> void:
	for i in range(_strikes.size() - 1, -1, -1):
		_strikes[i][0] -= delta
		if _strikes[i][0] <= 0.0:
			thunder(_strikes[i][1], _strikes[i][2])
			_strikes.remove_at(i)


## Rares, et muets sous la pluie forte, la neige ou le grand vent.
func _update_animals(delta: float) -> void:
	_next_animal -= delta
	if _next_animal > 0.0:
		return
	_next_animal = randf_range(7.0, 22.0) * (1.0 + 1.5 * _night)
	if not animals or _rain > 0.35 or _snow > 0.3 or _wind > 0.75:
		return
	var names := ANIMALS.keys()
	var name: String = names[randi() % names.size()]
	var variant := "%s_%d" % [name, randi() % int(ANIMALS[name][0])]
	var db: float = ANIMALS[name][1] - randf_range(0.0, 8.0) - 4.0 * _night
	Mix.shot(self, _bank.fetch(variant), AIR, db, randf_range(0.9, 1.1))


## Une gorgée ; à appeler à chaque gorgée de l'animation.
func drink() -> void:
	_play("drink", BODY, -22.0)


## Un coup de mâchoire : `&"tendre"` (plante), `&"dur"` (graine, coque) ou `&"chair"`.
func chew(kind: StringName) -> void:
	var family := "chew_%s" % kind
	_play(family if SHOTS.has(family) else "chew_tendre", BODY, -23.0)


## Le corps se couche : le poids se pose, le souffle se relâche ; la masse (kg) règle la gravité.
func lie_down(mass_kg: float) -> void:
	var heft := log(maxf(mass_kg, 0.05) / 30.0) / log(10.0)
	_play("lie_down", BODY, clampf(-21.0 + 4.0 * heft, -30.0, -15.0), _heft_pitch(mass_kg))


## S'ébrouer en sortant de l'eau.
func shake(mass_kg: float) -> void:
	var heft := log(maxf(mass_kg, 0.05) / 30.0) / log(10.0)
	_play("shake", BODY, clampf(-21.0 + 4.0 * heft, -30.0, -15.0), _heft_pitch(mass_kg))


## Atterrissage : masse (kg) et vitesse verticale au contact (m/s). Sous 0,3 m/s : rien.
func land(mass_kg: float, speed: float) -> void:
	if speed < 0.3:
		return
	var heft := log(maxf(mass_kg, 0.05) / 30.0) / log(10.0)
	var db := lerpf(-22.0, -10.0, clampf(speed / 7.0, 0.0, 1.0)) + 4.0 * heft
	_play("land", BODY, clampf(db, -30.0, -5.0), _heft_pitch(mass_kg))


## Frôlement d'herbe haute ou de feuillage ; peut être appelé à chaque image, il s'espace seul.
func brush(speed: float) -> void:
	if speed < 0.2 or _brush_wait > 0.0:
		return
	if _play("brush", AIR, lerpf(-29.0, -21.0, clampf(speed / 5.0, 0.0, 1.0))):
		_brush_wait = randf_range(0.25, 0.45)


## Souffle propre : cycles par seconde, profondeur 0..1 (0 : muet), froid 0..1 ; reste en l'état.
func set_breath(rate: float, depth: float, cold: float) -> void:
	_breath_rate = clampf(rate, 0.1, 2.5)
	_breath_depth = clampf(depth, 0.0, 1.0)
	_cold = clampf(cold, 0.0, 1.0)


## Nuit 0..1 : le fond baisse et s'assombrit, la faune s'espace et s'éloigne.
func set_night(level: float) -> void:
	_night_goal = clampf(level, 0.0, 1.0)


func _heft_pitch(mass_kg: float) -> float:
	return clampf(pow(maxf(mass_kg, 0.05) / 30.0, -0.14), 0.7, 1.45)


func _update_breath(delta: float) -> void:
	# Tête sous l'eau : on retient son souffle.
	if _breath_depth <= 0.001 or _submerged > 0.5:
		_breath_left = 0.0
		_breath_inward = true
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
	_breath_db = lerpf(-28.0, -17.0, _breath_depth) - (3.0 if _breath_inward else 0.0)
	_breath_db += randf_range(-1.5, 1.0)
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = BODY
	player.volume_db = _breath_db
	var fit := clampf(stream.get_length() / slot, 0.85, 1.5)
	player.pitch_scale = fit * (1.0 + 0.22 * _cold) * randf_range(0.95, 1.05)
	player.finished.connect(player.queue_free)
	add_child(player)
	player.play()
	_breather = player
	_breath_left = slot * randf_range(0.9, 1.12)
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
				_play("drip", AIR, randf_range(-33.0, -26.0))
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
		_next_fly -= delta
		if _next_fly <= 0.0:
			_next_fly = randf_range(70.0, 200.0)
			_play("fly_by", AIR, randf_range(-31.0, -26.0))
