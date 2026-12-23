extends RefCounted
## Le geste de manger et de boire (spec 015, lot 3) : où va la bouche et quand elle prend. Aucune
## règle de jeu. Une instance par corps, créée à la première prise. Le temps avance à pas fixe :
## la durée et les signaux ne dépendent pas de la cadence des images. Voir
## `docs/systemes/creatures-manger-et-boire.md` et `docs/references/manger-et-boire.md`.

signal fed(step: StringName, at: Vector3)

enum State { LOOK, DOWN, TOUCH, GRAB, PULL, RISE, CHEW, LAP, SIP, SWALLOW, WATCH, RELEASE, DONE }

const TICK := 1.0 / 120.0
## Contact : sous 3 cm, ou 2 % de la hauteur de hanche si c'est plus grand.
const TOUCH_MIN := 0.03
const TOUCH_HIP := 0.02
## Secondes sans contact avant de demander un pas.
const STEP_AFTER := 0.35
const DIET_GRAZER := 1

## Sorties, lues après `advance`.
var mouth_target := Vector3.INF
var mouth_weight := 0.0
var look := Vector3.INF
## x : ouverture de 0 à 1 ; y : décalage de côté, de -1 à 1.
var jaw := Vector2.ZERO
## x : place le long de la gorge, de 0 (sous la tête) à 1 (poitrail) ; y : force de 0 à 1.
var gulp := Vector2.ZERO
var state := State.DONE

var _mass := 1.0
var _hip := 1.0
var _neck := 0.0
var _diet := 0
var _siphon := false
var _random := RandomNumberGenerator.new()

var _kind: StringName = &"tendre"
var _at := Vector3.ZERO
var _stopping := false
var _owed := 0.0
var _time := 0.0
var _long := 1.0
var _from_weight := 0.0
var _cycles := 0
var _chew_side := 1.0
var _missed := 0.0
var _stepping := false
var _step := Vector2.ZERO
var _glance := Vector3.ZERO

var _mouth_at := Vector3.ZERO
var _gap := INF
var _center := Vector3.ZERO
var _heading := 0.0


## `mass` en kg, `hip` et `neck` en mètres ; `diet` de `capabilities()["senses"]` ; `siphon` :
## la bouche aspire au lieu de laper.
func setup(
	mass: float, hip: float, neck: float, diet: int, siphon: bool, body_seed: int
) -> RefCounted:
	_mass = maxf(mass, 0.05)
	_hip = hip
	_neck = neck
	_diet = diet
	_siphon = siphon
	_random.seed = body_seed
	return self


## La prise continue : `kind` parmi `&"tendre"`, `&"dur"`, `&"chair"`, `&"eau"`.
func feed(kind: StringName, at: Vector3) -> void:
	var restart := state == State.DONE or state == State.RELEASE
	restart = restart or (kind == &"eau") != (_kind == &"eau")
	_kind = kind
	_at = at
	_stopping = false
	if restart:
		_enter(State.LOOK)


## Finir ce qui est en bouche, puis relever la tête.
func stop() -> void:
	if state == State.DONE or _stopping:
		return
	_stopping = true
	if state in [State.LOOK, State.DOWN, State.TOUCH, State.WATCH]:
		_enter(State.RELEASE)


func active() -> bool:
	return state != State.DONE


## Direction (x, z du monde) du pas à faire pour toucher ; nulle quand la bouche y est.
func step_wish() -> Vector2:
	return _step


func contact_range() -> float:
	return maxf(TOUCH_MIN, TOUCH_HIP * _hip)


## `mouth_at` et `mouth_gap` viennent de la pose ; `center` et `heading` situent le corps.
func advance(
	delta: float, mouth_at: Vector3, mouth_gap: float, center: Vector3, heading: float
) -> void:
	_mouth_at = mouth_at
	_gap = mouth_gap
	_center = center
	_heading = heading
	_owed += delta
	while _owed >= TICK and state != State.DONE:
		_owed -= TICK
		_tick()


func _enter(next: State) -> void:
	state = next
	_time = 0.0
	_from_weight = mouth_weight
	var jitter := _random.randf_range(0.9, 1.1)
	match next:
		State.LOOK:
			# Le grand cou hésite, surtout devant l'eau.
			var wait := 0.3 + 0.3 * sqrt(_neck)
			_long = wait * jitter * (1.6 if _kind == &"eau" else 1.0)
		State.DOWN:
			var travel := _mouth_at.distance_to(_at)
			_long = clampf(1.0 * sqrt(travel), 0.45, 1.8) * jitter
		State.GRAB:
			_long = 0.14 * jitter
		State.PULL:
			_long = (0.9 if _kind == &"chair" else 0.32) * jitter
		State.RISE:
			_long = clampf(0.75 * sqrt(_mouth_at.distance_to(_center) * 0.5), 0.4, 1.3) * jitter
			fed.emit(&"lift", _mouth_at)
		State.CHEW:
			_cycles = _chew_count()
			if _random.randf() < 0.5:
				_chew_side = -_chew_side
			_long = _chew_time()
		State.LAP:
			_cycles = _random.randi_range(3, 12)
			_long = _lap_time()
			fed.emit(&"lap", _at)
		State.SIP:
			_cycles = _random.randi_range(2, 4)
			_long = _sip_time()
			fed.emit(&"swallow", _mouth_at)
		State.SWALLOW:
			# Environ 0,4 m/s le long du cou.
			_long = clampf(_neck / 0.4, 0.4, 1.2) * jitter
			fed.emit(&"swallow", _mouth_at)
		State.WATCH:
			_long = _random.randf_range(0.6, 1.5)
			var yaw := _heading + _random.randf_range(-1.1, 1.1)
			var far := Vector3(sin(yaw), _random.randf_range(-0.1, 0.15), cos(yaw)) * 6.0
			_glance = _center + Vector3.UP * _hip * 0.5 + far
		State.RELEASE:
			_long = 0.55
		State.DONE:
			mouth_target = Vector3.INF
			mouth_weight = 0.0
			look = Vector3.INF
			jaw = Vector2.ZERO
			gulp = Vector2.ZERO
			_step = Vector2.ZERO


func _chew_count() -> int:
	if _kind == &"dur":
		return _random.randi_range(5, 8)
	if _kind == &"chair":
		return _random.randi_range(2, 3)
	return _random.randi_range(2, 4)


func _chew_time() -> float:
	var rate := clampf(1.2 * pow(_mass / 500.0, -0.2), 0.7, 5.0)
	return _random.randf_range(0.9, 1.1) / rate


func _lap_time() -> float:
	var rate := clampf(4.6 * pow(_mass, -0.18), 1.5, 5.0)
	return _random.randf_range(0.9, 1.1) / rate


func _sip_time() -> float:
	return 1.0 / _random.randf_range(1.1, 1.5)


func _touching() -> bool:
	return _gap <= contact_range()


func _tick() -> void:
	_time += TICK
	var t := clampf(_time / _long, 0.0, 1.0)
	var done := _time >= _long
	var drinking := _kind == &"eau"
	jaw = Vector2.ZERO
	gulp = Vector2.ZERO
	_step = Vector2.ZERO
	match state:
		State.LOOK:
			mouth_target = _at
			mouth_weight = move_toward(mouth_weight, 0.0, TICK * 3.0)
			look = _at
			if done:
				_enter(State.DOWN)
		State.DOWN:
			mouth_target = _at
			# En cloche : départ doux, ralentie avant le contact.
			mouth_weight = lerpf(_from_weight, 1.0, t * t * t * (t * (6.0 * t - 15.0) + 10.0))
			look = _at
			if not drinking:
				jaw.x = smoothstep(0.6, 1.0, t)
			if done:
				_missed = 0.0
				_stepping = false
				_enter(State.TOUCH)
		State.TOUCH:
			_wait_contact(drinking)
		State.GRAB:
			jaw.x = 1.0 - t * t
			if done:
				if _touching():
					fed.emit(&"bite", _at)
					_enter(State.PULL)
				else:
					_enter(State.TOUCH)
		State.PULL:
			_pull(t)
			if done:
				_enter(State.RISE)
		State.RISE:
			mouth_weight = lerpf(_from_weight, 0.0, smoothstep(0.0, 1.0, t))
			look = _at.lerp(_glance if _glance != Vector3.ZERO else _at, t)
			if done:
				_enter(State.WATCH if drinking else State.CHEW)
		State.CHEW:
			_chew(t)
			if done:
				fed.emit(&"chew", _mouth_at)
				_cycles -= 1
				if _cycles > 0:
					_time = 0.0
					_long = _chew_time()
				else:
					_enter(State.SWALLOW)
		State.LAP:
			mouth_target = _at
			mouth_weight = 1.0
			# La langue touche au début du coup, la gueule se ferme sur la colonne d'eau.
			jaw.x = 0.4 * sin(PI * t)
			if done:
				_cycles -= 1
				if not _touching() and not _stopping:
					_enter(State.TOUCH)
				elif _cycles > 0 and not _stopping:
					_time = 0.0
					_long = _lap_time()
					fed.emit(&"lap", _at)
				else:
					_enter(State.SWALLOW)
		State.SIP:
			mouth_target = _at
			mouth_weight = 1.0
			gulp = Vector2(t, sin(PI * t) * 0.8)
			if done:
				_cycles -= 1
				if _cycles > 0 and not _stopping:
					_time = 0.0
					_long = _sip_time()
					fed.emit(&"swallow", _mouth_at)
				else:
					_enter(State.RISE)
		State.SWALLOW:
			gulp = Vector2(t, sin(PI * t))
			if done:
				if drinking:
					_enter(State.RISE)
				else:
					_enter(State.RELEASE if _stopping else State.WATCH)
		State.WATCH:
			mouth_weight = 0.0
			look = _glance
			# Après avoir bu, la mâchoire claque deux fois.
			if drinking and _time < 0.36:
				jaw.x = 0.35 * absf(sin(PI * _time / 0.18))
			if done:
				_enter(State.RELEASE if _stopping else State.LOOK)
		State.RELEASE:
			mouth_weight = lerpf(_from_weight, 0.0, smoothstep(0.0, 1.0, t))
			look = _at
			if done:
				_enter(State.DONE)


## La bouche est descendue : elle prend dès qu'elle touche, sinon elle attend et demande un pas.
func _wait_contact(drinking: bool) -> void:
	mouth_target = _at
	mouth_weight = 1.0
	look = _at
	if not drinking:
		jaw.x = 1.0
	if _touching():
		_missed = 0.0
		_stepping = false
		# Contact léger, micro-arrêt, puis prise.
		if _time < 0.16:
			return
		if not drinking:
			_enter(State.GRAB)
		else:
			_enter(State.SIP if _siphon else State.LAP)
		return
	_time = 0.0
	_missed += TICK
	_stepping = _stepping or _missed >= STEP_AFTER
	if _stepping and is_finite(_gap):
		var away := Vector2(_at.x - _mouth_at.x, _at.z - _mouth_at.z)
		# Un pas ne corrige pas plus fin : au-dessus de la cible, on attend la pose.
		if away.length() > contact_range() * 0.8:
			_step = away.normalized()


## Un à-coup vers soi et vers le haut ; la chair résiste, se tire plus loin et se secoue.
func _pull(t: float) -> void:
	var flesh := _kind == &"chair"
	var far := _hip * (0.14 if flesh else 0.07)
	var back := Vector3(_center.x - _at.x, 0.0, _center.z - _at.z).normalized()
	var eased := 1.0 - pow(1.0 - t, 3.0)
	mouth_target = _at + (back + Vector3.UP * 0.8) * far * eased
	if flesh:
		var side := Vector3(cos(_heading), 0.0, -sin(_heading))
		# Secousse amortie, deux fois plus lente qu'un ébrouement.
		var rate := 2.0 * pow(_mass, -0.22) * 2.0
		mouth_target += side * sin(TAU * rate * _time) * exp(-2.5 * _time) * far * 0.7
	mouth_weight = 1.0
	look = _at


## Le brouteur broie de côté, d'un seul côté par série ; les autres mâchent de haut en bas.
func _chew(t: float) -> void:
	mouth_weight = 0.0
	look = _glance if _glance != Vector3.ZERO else Vector3.INF
	var bell := sin(PI * t)
	jaw.x = bell * (0.65 if _kind == &"dur" else 0.5)
	if _diet == DIET_GRAZER and _kind != &"chair":
		jaw = Vector2(jaw.x * 0.7, sin(TAU * t) * 0.3 * _chew_side + bell * 0.7 * _chew_side)
