extends SubViewport
## La planète du film. Le globe lui confie la sienne (`hand`), le film la reprend (`take`) :
## une seule est calculée du choix du lieu à la cellule. Lancé seul, le film en calcule une.
## Une planète confiée que personne ne reprend se libère au bout de `KEEP` secondes.

const PlanetView := preload("res://satellite/planet_view.gd")
const Orbit := preload("res://satellite/orbit.gd")
const Weather := preload("res://globe/weather.gd")
const Place := preload("res://landscape/place.gd")

const KEEP := 120.0
## Passé ce délai, le film part sans planète (s) : le même que celui du globe.
const PATIENCE := 240.0
## Nuages, étoiles, exposition de nuit : ceux du globe, pour en sortir sans rien voir changer.
const CLOUDS := 0.45
const CLOUD_HIGH := 260.0
const STARS := 2.6
## Exposition de nuit, du jour levant, puis à la brume, où elle rejoint celle du bord de l'eau.
const FILM := Vector3(1.75, 2.6, 3.0)
const GLOW := 70.0
const DRIFT := 9.0
## Le regard quitte la dernière vue du globe pour le lieu choisi en ce temps (s).
const TURNING := 13.0
## Distances où le sol est jugé pour choisir le cap d'arrivée (m).
const BEHIND: Array[float] = [250.0, 500.0, 800.0, 1200.0, 1700.0, 2400.0, 3200.0, 4200.0]
const BESIDE: Array[float] = [150.0, 300.0, 500.0, 800.0, 1200.0, 1800.0]

static var _kept: Node

var view: PlanetView
var world_seed := 1
## La planète peut se montrer.
var there := false
## L'attente est finie, avec ou sans planète.
var done := false
## Dernière vue du globe : `high` et `aside` en mètres. Vide si le film est lancé seul.
var last_look := {}

var _age := 0.0
var _taken := false
var _since := Time.get_ticks_msec()
var _weather: Weather
## Lieu d'arrivée (m, monde), altitude de son eau, cap d'arrivée (rad).
var _home := Vector2.ZERO
var _level := 0.0
var _bearing := 0.0
var _look_gap := Vector2.ZERO
var _drift := 0.0
var _hidden := false


func _init() -> void:
	own_world_3d = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	msaa_3d = Viewport.MSAA_4X
	screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
	use_debanding = true
	handle_input_locally = false


## Le globe s'en va : sa planète attend le film sous la racine `under`.
static func hand(planet: PlanetView, planet_seed: int, under: Node) -> void:
	drop()
	var stage := new()
	stage.view = planet
	stage.world_seed = planet_seed
	stage.there = true
	stage.done = true
	stage.last_look = {"high": planet.orbit.high, "aside": planet.aside}
	stage.add_child(planet)
	_kept = stage
	under.add_child.call_deferred(stage)
	print("OPENING: planet of seed %d handed over by the globe" % planet_seed)


## La planète confiée, si elle a la bonne graine ; sinon une neuve, dont le calcul commence.
static func take(planet_seed: int) -> Node:
	var stage := _kept
	if is_instance_valid(stage) and stage.world_seed == planet_seed and stage.is_inside_tree():
		_kept = null
		stage._taken = true
		stage.get_parent().remove_child(stage)
		return stage
	drop()
	stage = new()
	stage.world_seed = planet_seed
	stage._taken = true
	stage._begin()
	return stage


## Libère la planète que personne n'a reprise.
static func drop() -> void:
	if is_instance_valid(_kept):
		_kept.queue_free()
		print("OPENING: kept planet freed")
	_kept = null


func _process(delta: float) -> void:
	if _taken:
		return
	_age += delta
	if _age > KEEP:
		drop()


func _exit_tree() -> void:
	if _weather != null:
		_weather.stop()


func _begin() -> void:
	print("OPENING: planet of seed %d computed by the film" % world_seed)
	view = PlanetView.new()
	view.clouds = CLOUDS
	view.cloud_high = CLOUD_HIGH
	view.star_gain = STARS
	view.glow_size = GLOW
	_weather = Weather.new()


## Pour une planète neuve, une fois dans l'arbre : ouvre la carte, puis la lit image par image.
func advance(delta: float) -> void:
	if done:
		return
	if view.get_parent() == null:
		add_child(view)
		if not view.open(world_seed):
			_give_up()
			return
	view.show_stars(delta)
	var read := view.read()
	if not _weather.started() and view.data.has_climate():
		var homes := PackedVector2Array()
		for home: Dictionary in view.data.map.call("birthplaces"):
			homes.append(home["lonlat"])
		_weather.start(world_seed, view.data.climate, view.data.ground_kind, homes)
	if read and _weather.done():
		view.cloud_map = _weather.picture
		there = true
		done = true
		print("OPENING: planet ready in %.1f s" % ((Time.get_ticks_msec() - _since) / 1000.0))
	elif Time.get_ticks_msec() - _since > PATIENCE * 1000.0:
		_give_up()


func _give_up() -> void:
	push_error("OPENING: the planet of seed %d never came" % world_seed)
	done = true


## Le lieu où l'on descend. Sa place vient de la carte ; le cap, du sol autour.
func settle_on(site: StringName) -> void:
	for home: Dictionary in view.data.map.call("birthplaces"):
		if home["id"] == site or _home == Vector2.ZERO:
			_home = Vector2(home["at"]) / 1000.0
			view.glow_spot = _home
	_hidden = site == Place.HIDDEN
	var orbit := view.orbit
	if not last_look.is_empty():
		_look_gap = Vector2(
			wrapf(orbit.x - _home.x, -Orbit.WIDTH * 0.5, Orbit.WIDTH * 0.5), orbit.y - _home.y
		)
	_drift = view.cloud_drift
	_level = view.data.surface(_home.x, _home.y)
	_bearing = _best_bearing()
	view.free_eye = true
	print(
		"OPENING: site %s at %d, %d m, water at %.0f m, bearing %d"
		% [site, _home.x, _home.y, _level, roundi(rad_to_deg(_bearing))]
	)


## Du ciel libre derrière soi, de l'eau devant : comme le bord de l'eau du film.
func _best_bearing() -> float:
	var best := 0.0
	var most := -INF
	for k in 36:
		var bearing := TAU * k / 36.0
		var ahead := Vector2(sin(bearing), -cos(bearing))
		var right := Vector2(cos(bearing), sin(bearing))
		var score := 0.0
		for far in BEHIND:
			# Le sol ne doit pas monter jusqu'au chemin de l'œil.
			score -= maxf(_height(_home - ahead * far) - _level - 0.12 * far - 40.0, 0.0) * 0.05
		for far in BESIDE:
			score += _wet(_home + ahead * far)
			score += 0.5 * _wet(_home + ahead * far * 0.4 - right * far)
			score -= 0.25 * _wet(_home + ahead * far * 0.4 + right * far)
		if score > most:
			most = score
			best = bearing
	return best


func _height(at: Vector2) -> float:
	return view.data.surface(at.x, clampf(at.y, 0.0, Orbit.DEPTH - 1.0))


func _wet(at: Vector2) -> float:
	var y := clampf(at.y, 0.0, Orbit.DEPTH - 1.0)
	return 1.0 if view.data.water_level(at.x, y) > -9000.0 else 0.0


## Pose l'œil du film. `at` : place dans le repère du film (km ; droite, altitude, arrière) ;
## `look` : sa base ; `sun` : vers le soleil ; `day` : 0 nuit, 1 jour levé.
func show_film(
	at: Vector3, look: Basis, sun: Vector3, day: float, fov: float, time: float, delta: float
) -> void:
	if not there:
		view.show_stars(delta)
		return
	var orbit := view.orbit
	var away := 1.0 - smoothstep(0.0, TURNING, time)
	orbit.x = fposmod(_home.x + _look_gap.x * away, Orbit.WIDTH)
	orbit.y = clampf(_home.y + _look_gap.y * away, Orbit.DEPTH * 0.004, Orbit.DEPTH * 0.996)
	orbit.high = at.y * 1000.0
	# Le globe a le nord en haut : on tourne vers le cap d'arrivée en descendant.
	var bearing := lerp_angle(0.0, _bearing, smoothstep(1.0, 19.0, time))
	var ahead := Vector2(sin(bearing), -cos(bearing))
	var right := Vector2(cos(bearing), sin(bearing))
	var foot := (right * at.x - ahead * at.z) * 1000.0
	var curve := orbit.curve()
	var base := deg_to_rad(orbit.latitude()) * orbit.unroll()
	var up := orbit.up_at(orbit.x + foot.x, orbit.y + foot.y)
	var turn := foot.x * curve
	var east := Vector3(cos(turn), -cos(base) * sin(turn), -sin(base) * sin(turn))
	var frame := Basis(east, up, east.cross(up))
	var tall := _level * orbit.height_keep() + orbit.high
	var spot := orbit.place(orbit.x + foot.x, orbit.y + foot.y, tall)
	var turned := Basis(Vector3.UP, -bearing)
	view.eye = Transform3D(frame * turned * look, spot)
	# Le soleil reste à sa place dans le ciel du lieu : c'est nous qui tournons.
	view.sun_from_eye = view.eye.basis.inverse() * (Basis(Vector3.UP, -_bearing) * sun)
	view.aside = last_look.get("aside", 0.0) * (1.0 - smoothstep(0.0, 9.0, time))
	view.moon = 1.0 - day
	view.film_gain = lerpf(lerpf(FILM.x, FILM.y, day), FILM.z, smoothstep(24.0, 33.0, time))
	view.star_gain = STARS * (1.0 - 0.7 * day)
	view.glow_power = 0.65 * (1.0 - day) if _hidden else 0.0
	view.cloud_drift = _drift + DRIFT * time
	view.fov = fov
	view.camera.fov = fov
	view.show_planet(delta)


## Plus rien en attente : l'image ne changera plus (captures).
func settled() -> bool:
	return done and (not there or view.data.settled())


## L'œil tel que la planète l'a posé, dans le repère du film (km) : pour mesurer le raccord.
func eye_in_film() -> Transform3D:
	var back := Basis(Vector3.UP, _bearing)
	var here := view.camera.global_transform
	var spot := back * (here.origin - Vector3.UP * _level) / 1000.0
	return Transform3D(back * here.basis, spot)
