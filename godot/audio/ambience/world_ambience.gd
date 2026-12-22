extends Node
## Ambiance d'un monde 3D. Ajouter `world_ambience.tscn` à la scène, puis :
##   connect_weather(weather)          pluie, vent, neige et tonnerre de `weather_director.tscn`
##   set_water_distance(12.0)          mètres jusqu'à la rivière (INF : aucune)
##   set_rain_level(0.6)               0..1, sans météo branchée ; idem wind et snow
##   set_wind_level(0.4) ; set_snow_level(1.0)
##   thunder(800.0, 0.9)               le grondement arrive maintenant (signal météo, déjà retardé)
##   strike(800.0)                     éclair à 800 m : le grondement suit à 343 m/s
##   footstep("boue", 45.0)            "herbe", "boue", "neige", "pierre" ou "eau" ; masse en kg
##   animals = false                   fait taire la faune

const Mix := preload("res://audio/ambience/ambience_mix.gd")
const Bank := preload("res://audio/ambience/ambience_bank.gd")
const Voices := preload("res://audio/ambience/ambience_voices.gd")

const AIR := &"World"
const RIVER := &"WorldRiver"
const LOOPS := {
	"wind": AIR, "leaves": AIR, "river": RIVER, "drizzle": AIR, "downpour": AIR, "snowfall": AIR
}
## nom : [variantes, volume (dB)]
const ANIMALS := {
	"bellwader": [3, -17.0], "sacgrunt": [2, -16.0], "raspwing": [2, -20.0], "clickmoth": [2, -19.0]
}
const STEP_VARIANTS := 4
## Le monde reste sous le limiteur, orage compris.
const BUS_GAIN := -7.0
const SOUND_SPEED := 343.0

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


func _ready() -> void:
	_air = Mix.bus(AIR, BUS_GAIN)
	_river = Mix.bus(RIVER, BUS_GAIN)
	var names: Array[String] = []
	for surface in Voices.SURFACES:
		for i in STEP_VARIANTS:
			names.append("%s_%d" % [surface, i])
	names.append("thud")
	names.append_array(LOOPS.keys())
	for animal: String in ANIMALS:
		for i in ANIMALS[animal][0]:
			names.append("%s_%d" % [animal, i])
	for i in 4:
		names.append("thunder_%d" % i)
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
	var first := 0 if distance < 1200.0 else 2
	var name := "thunder_%d" % (first + randi() % 2)
	var db := linear_to_db(clampf(loudness, 0.1, 1.0)) - 3.0
	Mix.shot(self, _bank.fetch(name), AIR, db, randf_range(0.85, 1.1))


func footstep(surface: String, mass_kg: float) -> void:
	if not Voices.SURFACES.has(surface):
		push_warning("WorldAmbience: unknown surface '%s'" % surface)
		return
	_last_step = (_last_step + 1 + randi() % (STEP_VARIANTS - 1)) % STEP_VARIANTS
	var mass := maxf(mass_kg, 0.05)
	# Plus lourd : plus grave et plus fort.
	var pitch := clampf(pow(mass / 30.0, -0.16), 0.6, 1.7)
	var db := clampf(-14.0 + 5.0 * log(mass / 30.0) / log(10.0), -28.0, -5.0)
	Mix.shot(self, _bank.fetch("%s_%d" % [surface, _last_step]), AIR, db, pitch)
	if mass > 80.0:
		var weight := clampf(-18.0 + 10.0 * log(mass / 80.0) / log(10.0), -18.0, -4.0)
		Mix.shot(self, _bank.fetch("thud"), AIR, weight, pitch)


func _process(delta: float) -> void:
	_update_strikes(delta)
	if _weather != null and _weather.get("director") != null:
		set_snow_level(_weather.director.state.snow_depth / 0.09)
	_gust_left -= delta
	if _gust_left <= 0.0:
		_gust_goal = randf_range(0.5, 1.4)
		_gust_left = randf_range(1.5, 5.0)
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
	}
	for layer: String in LOOPS:
		if not _players.has(layer):
			var stream := _bank.fetch(layer)
			if stream == null:
				continue
			_players[layer] = Mix.loop(self, stream, LOOPS[layer])
		Mix.glide(_players[layer], goals[layer], delta, 1.2)
	# La neige feutre tout ; la distance ôte les aigus de la rivière.
	_air.cutoff_hz = lerpf(_air.cutoff_hz, lerpf(16000.0, 2200.0, _snow), 1.0 - exp(-delta))
	_river.cutoff_hz = lerpf(900.0, 12000.0, near * near)
	_update_animals(delta)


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
	_next_animal = randf_range(7.0, 22.0)
	if not animals or _rain > 0.35 or _snow > 0.3 or _wind > 0.75:
		return
	var names := ANIMALS.keys()
	var name: String = names[randi() % names.size()]
	var variant := "%s_%d" % [name, randi() % int(ANIMALS[name][0])]
	var db: float = ANIMALS[name][1] - randf_range(0.0, 8.0)
	Mix.shot(self, _bank.fetch(variant), AIR, db, randf_range(0.9, 1.1))
