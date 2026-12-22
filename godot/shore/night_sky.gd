extends Node
## Le ciel de la rive la nuit (spec 010) : dit au ciel du paysage l'heure et la place de la lune, et
## lui montre les événements rares que la météo tire. Image et son seulement.
##
## `--event=aurora|shooting_star|meteor_shower|meteorite` force un événement dès la nuit.

const DayLight := preload("res://shore/day_light.gd")
const SECONDS := {&"aurora": 150.0, &"meteor_shower": 60.0}
## Une étoile filante de temps en temps, par nuit claire : secondes entre deux.
const STAR_GAP := Vector2(14.0, 38.0)
const STAR_SECONDS := 1.3
## Comme la chute en trois dimensions (`weather/renderer.gd`).
const BOLIDE_SECONDS := 2.6
## L'événement forcé attend que la scène soit à l'écran.
const FORCE_WAIT := 4.0

var _shore: Node
var _random := RandomNumberGenerator.new()
var _left := {&"aurora": 0.0, &"meteor_shower": 0.0}
var _fade := {&"aurora": 0.0, &"meteor_shower": 0.0}
var _strength := 1.0
var _star := -1.0
var _star_seconds := STAR_SECONDS
var _wait := 6.0
var _drawn := false
var _forced := ""
var _force_in := 0.0
## L'événement à montrer ce soir : celui de `--event`, sinon celui de la Donne.
var _promised := ""
var _sent := {}


func _init(shore: Node) -> void:
	_shore = shore


func _ready() -> void:
	_random.seed = int(_shore.state.get("seed", "1")) * 31 + _shore._day
	_forced = str(_shore.options.get("event", ""))
	var sky: Node3D = _shore.land.weather.sky
	sky.director.rare_event.connect(_on_rare)
	sky.renderer.meteor_impact.connect(_on_impact)
	var moon := Basis.from_euler(
		Vector3(deg_to_rad(-DayLight.MOON.x), PI + deg_to_rad(DayLight.MOON.y), 0.0)
	)
	_put("moon_dir", moon.z)


func _process(delta: float) -> void:
	if _shore.now.is_empty():
		return
	var night: float = _shore._light.night
	var energy: float = _shore.land._environment.background_energy_multiplier
	_put("night", night)
	_put("night_gain", 1.0 / maxf(energy, 0.01))
	if night > 0.8 and not _drawn:
		_drawn = true
		_draw_night()
	elif night > 0.8 and _force_in > 0.0:
		_force_in -= delta
		if _force_in <= 0.0:
			_force()
	elif night < 0.1:
		_drawn = false
	for key: StringName in _left:
		_left[key] = maxf(_left[key] - delta, 0.0)
		var wanted := _strength if _left[key] > 0.0 and night > 0.5 else 0.0
		_fade[key] = move_toward(_fade[key], wanted, delta * 0.4)
	_put("aurora", _fade[&"aurora"])
	_shore._ambience.aurora(_fade[&"aurora"])
	_shore._light.aurora = _fade[&"aurora"]
	_put("shower", _fade[&"meteor_shower"])
	var clear: bool = _shore.land.weather.sky.director.state.cloud < 0.6
	if night > 0.8 and clear:
		_wait -= delta
		if _wait <= 0.0:
			var gap := Vector2(1.6, 2.4) if _forced == "shooting_star" else STAR_GAP
			_wait = _random.randf_range(gap.x, gap.y)
			_shoot_star()
	if _star >= 0.0:
		_star += delta / _star_seconds
		if _star > 1.0:
			_star = -1.0
		_put("star_age", _star)


## La nuit du jeu n'est pas toujours la nuit astronomique où la météo tire : on tire alors ici,
## avec ses chances. Puis l'événement forcé, s'il y en a un.
func _draw_night() -> void:
	var director: Node = _shore.land.weather.sky.director
	_promised = _forced if not _forced.is_empty() else str(_shore._omens.sky_event())
	if not _promised.is_empty():
		_force_in = FORCE_WAIT
		return
	if director.sun_direction().y < -0.14 or director.state.cloud >= 0.4:
		return
	if absf(director.latitude()) >= 55.0 and _random.randf() < 0.2:
		director.rare_event.emit(&"aurora", {"strength": _random.randf_range(0.5, 1.0)})
	if _random.randf() < 0.02:
		director.rare_event.emit(&"meteor_shower", {})
	if _random.randf() < 0.012:
		director.rare_event.emit(&"meteorite", {"at": _ahead(_random.randf_range(60.0, 250.0))})


func _force() -> void:
	var data := {}
	if _promised == "meteorite":
		data = {"at": _ahead(70.0)}
	_shore.land.weather.sky.director.rare_event.emit(StringName(_promised), data)


func _on_rare(id: StringName, data: Dictionary) -> void:
	if _left.has(id):
		_left[id] = data.get("seconds", SECONDS[id])
		_strength = data.get("strength", 1.0)
		if id == &"meteor_shower":
			var way := _heading()
			_put("radiant", Vector3(way.x * 0.75, 0.55, way.z * 0.75).normalized())
	elif id == &"shooting_star":
		_shoot_star()
	elif id == &"meteorite" and data.has("at"):
		_bolide(data["at"])


## La chute est lente et basse : on la double d'un bolide dans le ciel, visible par-dessus les
## crêtes, qui plonge vers le point d'impact.
func _bolide(at: Vector3) -> void:
	var toward: Vector3 = at - _shore.land.walker.camera.global_position
	var way := Vector3(toward.x, 0.0, toward.z).normalized()
	var side := way.cross(Vector3.UP)
	_put("star_from", (way + side * 0.35 + Vector3.UP * 0.42).normalized())
	_put("star_to", (way - side * 0.05 + Vector3.UP * 0.02).normalized())
	_star = 0.0
	_star_seconds = BOLIDE_SECONDS


## Devant l'œil, assez bas pour entrer dans le cadre sans lever la tête.
func _shoot_star() -> void:
	var way := _heading().rotated(Vector3.UP, _random.randf_range(-0.5, 0.5))
	var from := Vector3(way.x, _random.randf_range(0.14, 0.28), way.z).normalized()
	var side := way.cross(Vector3.UP) * (1.0 if _random.randf() < 0.5 else -1.0)
	var to := (from + (side + Vector3.DOWN * 0.35) * 0.32).normalized()
	_put("star_from", from)
	_put("star_to", to)
	_star = 0.0
	_star_seconds = STAR_SECONDS
	_shore._ambience.meteor()


func _heading() -> Vector3:
	var ahead: Vector3 = -_shore.land.walker.camera.global_basis.z
	return Vector3(ahead.x, 0.0, ahead.z).normalized()


func _ahead(far: float) -> Vector3:
	var at: Vector3 = _shore.land.walker.camera.global_position + _heading() * far
	at.y = _shore.land.ground.height(at.x, at.z)
	return at


## Le choc s'entend après coup, comme un tonnerre.
func _on_impact(at: Vector3) -> void:
	var far: float = _shore.land.walker.camera.global_position.distance_to(at)
	get_tree().create_timer(far / 343.0, false).timeout.connect(
		func() -> void: _shore._ambience.thunder(far, 1.0)
	)


## Un réglage ne part que s'il change : chaque envoi refait la cuvette du ciel.
func _put(key: String, value: Variant) -> void:
	if _sent.get(key) != value:
		_sent[key] = value
		_shore.land._dome.set_shader_parameter(key, value)
