extends Node
## Chef d'orchestre du temps : fait évoluer `state` selon le climat du site et un tirage à graine,
## publie les paramètres globaux `wx_*` et émet des signaux. Aucun rendu ici.

signal weather_changed(kind: String)
signal storm_started(kind: String)
signal storm_ended
signal lightning_struck(at: Vector3, distance: float, thunder_delay: float)
signal thunder(distance: float, loudness: float)
signal puddle_formed(at: Vector3, liters: float)
signal puddle_dried(at: Vector3)
signal rare_event(id: StringName, data: Dictionary)
## Niveaux 0..1 pour le son, émis quand ils bougent d'au moins 0,01.
signal rain_level(level: float)
signal wind_level(level: float)

const Globals := preload("globals.gd")
const State := preload("state.gd")
const Climate := preload("climate.gd")

## Temps visé par genre : couverture, précipitation, vent (m/s), brouillard, écart de température.
const TARGETS := {
	"clear": [0.12, 0.0, 2.0, 0.0, 0.5], "cloudy": [0.5, 0.0, 3.5, 0.0, 0.0],
	"overcast": [0.92, 0.0, 3.0, 0.08, -1.5], "precip": [0.95, 0.6, 4.5, 0.12, -3.0],
	"storm": [1.0, 0.9, 16.0, 0.15, -4.0], "thunder": [1.0, 1.0, 9.0, 0.05, -5.0],
	"fog": [0.45, 0.0, 0.6, 1.0, -2.0],
}

var state := State.new()
var site := "rues_basses"
var kind := "clear"
var day := 100.0  # jour de l'année, 0..365
var hour := 16.0
var minutes_per_second := 1.0  # minutes de jeu par seconde réelle
var automatic := true
var basins: Array[Dictionary] = []  # {position: Vector3, radius, depth, wet: bool}
var listener := Vector3.ZERO
var flash := 0.0

var _rng := RandomNumberGenerator.new()
var _left := 120.0  # minutes avant le prochain changement
var _strike := 4.0
var _pending: Array = []  # [secondes restantes, distance]
var _raining := 0.0  # minutes de pluie récentes (arc-en-ciel)
var _clock := 0.0
var _night_rolled := -1
var _sent_rain := -1.0
var _sent_wind := -1.0


func setup(seed_value: int, site_name: String, day_of_year := 100.0, hour_of_day := 16.0) -> void:
	Globals.ensure()
	_rng.seed = seed_value
	site = site_name
	day = day_of_year
	hour = hour_of_day
	state.temperature = base_temperature()
	state.wind_angle = _rng.randf() * TAU


func latitude() -> float:
	return Climate.SITES[site].lat


func season() -> int:
	var shifted := day - 80.0 + (182.0 if latitude() < 0.0 else 0.0)
	return int(fposmod(shifted, 365.0) / 91.3) % 4


func base_temperature() -> float:
	var data: Dictionary = Climate.SITES[site]
	return float(data.temp[season()]) + float(data.amp) * cos((hour - 15.0) / 24.0 * TAU)


## Direction du soleil (x est, y haut, z sud), heure solaire.
func sun_direction() -> Vector3:
	var lat := deg_to_rad(latitude())
	var tilt := deg_to_rad(23.44) * sin((day - 81.0) / 365.0 * TAU)
	var angle := (hour - 12.0) / 24.0 * TAU
	var east := -cos(tilt) * sin(angle)
	var up := sin(lat) * sin(tilt) + cos(lat) * cos(tilt) * cos(angle)
	var south := sin(lat) * cos(tilt) * cos(angle) - cos(lat) * sin(tilt)
	return Vector3(east, up, south).normalized()


## Change de temps. `instant` saute la transition et remplit le sol comme si le temps durait depuis des heures.
func force(wanted: String, instant := false) -> void:
	var was_storm := kind in ["storm", "thunder"]
	kind = wanted
	_left = _rng.randf_range(60.0, 240.0)
	_strike = 3.0
	weather_changed.emit(kind)
	if kind in ["storm", "thunder"] and not was_storm:
		storm_started.emit(kind)
	elif was_storm and not kind in ["storm", "thunder"]:
		storm_ended.emit()
	if not instant:
		return
	var target: Array = TARGETS[kind]
	state.cloud = target[0]
	state.wind_speed = target[2]
	state.fog = target[3]
	state.temperature = base_temperature() + float(target[4])
	var snowing := state.temperature < 1.0
	state.rain = 0.0 if snowing else float(target[1])
	state.snowfall = float(target[1]) if snowing else 0.0
	if state.rain > 0.0:
		state.wetness = 1.0
		state.puddle = maxf(state.puddle, 0.75)
		state.river_rise = 0.12 * state.rain
		state.snow_depth = 0.0
		_raining = 40.0
	if state.snowfall > 0.0:
		state.snow_depth = maxf(state.snow_depth, 0.14)
		state.ice = 1.0


func _process(delta: float) -> void:
	var minutes := delta * minutes_per_second
	_clock += delta
	hour += minutes / 60.0
	if hour >= 24.0:
		hour -= 24.0
		day = fposmod(day + 1.0, 365.0)
	if automatic:
		_left -= minutes
		if _left <= 0.0:
			force(Climate.pick(site, season(), _rng))
	_step(delta, minutes)
	_lightning(delta)
	_puddles()
	if automatic:
		_nightly()
	_publish()


func _step(delta: float, minutes: float) -> void:
	var s := state
	var target: Array = TARGETS[kind]
	var ease_in := 1.0 - exp(-minutes / 12.0)
	s.temperature = lerpf(s.temperature, base_temperature() + float(target[4]), ease_in)
	s.cloud = move_toward(s.cloud, target[0], minutes / 40.0)
	# Il ne pleut que sous un ciel assez chargé.
	var fall := float(target[1]) * smoothstep(0.6, 0.9, s.cloud)
	var snowing := s.temperature < 1.0
	s.rain = move_toward(s.rain, 0.0 if snowing else fall, minutes / 15.0)
	s.snowfall = move_toward(s.snowfall, fall if snowing else 0.0, minutes / 15.0)
	s.wind_speed = move_toward(s.wind_speed, target[2], minutes / 3.0)
	s.wind_angle += _rng.randf_range(-0.004, 0.004) * minutes
	s.fog = move_toward(s.fog, target[3], minutes / 45.0)
	var sun := maxf(sun_direction().y, 0.0) * (1.0 - s.cloud * 0.8)
	var drying := (0.2 + sun * 2.0 + s.wind_speed * 0.05) * clampf(s.temperature / 20.0, 0.1, 2.0)
	var melt := maxf(s.temperature, 0.0) * 0.00012 * (1.0 + sun * 2.0 + s.rain * 3.0)
	var melted := minf(melt * minutes, s.snow_depth)
	s.snow_depth = clampf(s.snow_depth + s.snowfall * 0.0015 * minutes - melted, 0.0, 0.45)
	s.wetness = clampf(s.wetness + (s.rain * 0.12 + melted * 30.0 - drying * 0.004 * (1.0 - s.rain)) * minutes, 0.0, 1.0)
	s.puddle = clampf(s.puddle + (s.rain * 0.02 + melted * 3.0 - drying * 0.0012 * (1.0 - s.rain)) * minutes, 0.0, 1.0)
	s.ice = move_toward(s.ice, 1.0 if s.temperature < -0.5 else 0.0, minutes / 90.0)
	s.river_rise = move_toward(s.river_rise, s.rain * 0.45 + clampf(melted / maxf(minutes, 0.001) * 100.0, 0.0, 0.3), minutes / 600.0)
	_raining = clampf(_raining + (minutes if s.rain > 0.15 else -minutes), 0.0, 60.0)
	flash = maxf(flash - delta * 5.0, 0.0)


func _lightning(delta: float) -> void:
	for entry: Array in _pending.duplicate():
		entry[0] -= delta
		if entry[0] <= 0.0:
			_pending.erase(entry)
			thunder.emit(entry[1], clampf(1.0 - float(entry[1]) / 6000.0, 0.1, 1.0))
	if kind != "thunder" or state.cloud < 0.8:
		return
	_strike -= delta
	if _strike <= 0.0:
		_strike = _rng.randf_range(3.0, 11.0)
		var distance := _rng.randf_range(150.0, 4500.0)
		var angle := _rng.randf() * TAU
		strike(listener + Vector3(cos(angle), 0.0, sin(angle)) * distance)


func strike(at: Vector3) -> void:
	var distance := Vector2(at.x - listener.x, at.z - listener.z).length()
	var delay := distance / 343.0
	flash = 1.0
	_pending.append([delay, distance])
	lightning_struck.emit(at, distance, delay)


func _puddles() -> void:
	for basin: Dictionary in basins:
		var wet: bool = state.puddle * float(basin.depth) > 0.015
		if wet == basin.wet:
			continue
		basin.wet = wet
		if wet:
			puddle_formed.emit(basin.position, _liters(basin))
		else:
			puddle_dried.emit(basin.position)


func _liters(basin: Dictionary) -> float:
	return PI * float(basin.radius) ** 2 * float(basin.depth) * state.puddle ** 2 * 500.0


func can_rainbow() -> bool:
	var up := sun_direction().y
	return _raining > 8.0 and state.rain < 0.25 and state.cloud < 0.75 and up > 0.03 and up < sin(deg_to_rad(42.0))


## Tirage des événements rares, une fois par nuit ou par jour de jeu.
func _nightly() -> void:
	var up := sun_direction().y
	var night := up < -0.14
	var stamp := int(day) * 2 + (1 if night else 0)
	if stamp == _night_rolled:
		return
	_night_rolled = stamp
	var open := state.cloud < 0.4
	if night and open and absf(latitude()) >= 55.0 and _rng.randf() < 0.2:
		rare_event.emit(&"aurora", {"strength": _rng.randf_range(0.5, 1.0)})
	if night and open and _rng.randf() < 0.6:
		rare_event.emit(&"shooting_star", {})
	if night and open and (_rng.randf() < 0.02 or int(day) in [3, 224, 347]):
		rare_event.emit(&"meteor_shower", {})
	if _rng.randf() < 0.012:
		var angle := _rng.randf() * TAU
		rare_event.emit(&"meteorite", {"at": listener + Vector3(cos(angle), 0.0, sin(angle)) * _rng.randf_range(20.0, 300.0)})
	if not night and up < 0.65 and state.temperature < 6.0 and state.cloud > 0.15 and state.cloud < 0.6 and _rng.randf() < 0.3:
		rare_event.emit(&"halo", {})
	if not night and can_rainbow():
		rare_event.emit(&"rainbow", {})


## Conséquences de jeu, en données : les règles (Rust) décideront quoi en faire.
func gameplay() -> Dictionary:
	var water: Array[Dictionary] = []
	for basin: Dictionary in basins:
		if basin.wet:
			water.append({"position": basin.position, "liters": _liters(basin), "frozen": state.ice > 0.6})
	var rain_loss := 1.0 + state.rain * 1.5 + state.snowfall * 4.0
	return {
		"drinkable": water,
		"slippery": clampf(maxf(state.wetness * 0.35, state.ice * 0.9), 0.0, 1.0),
		"visibility_m": 2000.0 / (rain_loss + state.fog * 45.0),
		"energy_cost": 1.0 + maxf(10.0 - state.temperature, 0.0) * 0.02 * (1.0 + state.wetness + state.wind_speed / 10.0),
		"track_depth_m": minf(state.snow_depth, 0.12) + state.wetness * 0.02,
		"river_rise_m": state.river_rise,
	}


func _publish() -> void:
	var s := state
	var gust := 0.5 + 0.3 * sin(_clock * 0.9) + 0.2 * sin(_clock * 2.3 + 1.0)
	Globals.put(&"wx_wind", s.wind())
	Globals.put(&"wx_gust", gust)
	Globals.put(&"wx_wetness", s.wetness)
	Globals.put(&"wx_rain", s.rain)
	Globals.put(&"wx_snowfall", s.snowfall)
	Globals.put(&"wx_snow", clampf(s.snow_depth / 0.09, 0.0, 1.0))
	Globals.put(&"wx_snow_depth", s.snow_depth)
	Globals.put(&"wx_puddle", s.puddle)
	Globals.put(&"wx_ice", s.ice)
	Globals.put(&"wx_cloud", s.cloud)
	Globals.put(&"wx_fog", s.fog)
	Globals.put(&"wx_temp", s.temperature)
	Globals.put(&"wx_flash", flash * (0.6 + 0.4 * sin(_clock * 60.0)))
	Globals.put(&"wx_river", s.river_rise)
	if absf(s.rain - _sent_rain) >= 0.01 or (s.rain == 0.0 and _sent_rain != 0.0):
		_sent_rain = s.rain
		rain_level.emit(s.rain)
	var wind := clampf(s.wind_speed * (0.7 + 0.6 * gust) / 20.0, 0.0, 1.0)
	if absf(wind - _sent_wind) >= 0.01:
		_sent_wind = wind
		wind_level.emit(wind)
