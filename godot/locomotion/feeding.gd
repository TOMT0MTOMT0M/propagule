extends RefCounted
## Le geste de manger et de boire (spec 015, lot 3) : où va la bouche et quand elle prend. Aucune
## règle de jeu. Une instance par corps, créée à la première prise. Le temps avance à pas fixe :
## la durée et les signaux ne dépendent pas de la cadence des images. Voir
## `docs/systemes/creatures-manger-et-boire.md` et `docs/references/manger-et-boire.md`.

signal fed(step: StringName, at: Vector3)

enum State {
	LOOK, PLACE, BRACE, DOWN, TOUCH, GRAB, PULL, RISE, CHEW, LAP, SIP, SWALLOW, WATCH, RELEASE, DONE
}

const TICK := 1.0 / 120.0
## En buvant, la bouche passe sous la surface (m) ; à chaque coup de langue elle remonte puis
## revient, en part de la hauteur de hanche : le rythme se lit de loin.
const SINK := 0.01
const NOD := 0.05
## Contact : sous 3 cm, ou 2 % de la hauteur de hanche si c'est plus grand.
const TOUCH_MIN := 0.03
const TOUCH_HIP := 0.02
## Secondes sans que l'écart diminue (de plus de `NEARER` hauteurs de hanche) avant de renoncer.
const GIVE_UP := 1.2
const NEARER := 0.004
## Secondes laissées aux pattes avant pour s'écarter.
const BRACE_MOST := 4.0
## La bouche s'ouvre quand sa cible est entre ces deux distances, en hauteurs de hanche.
const OPEN_FROM := 0.25
const OPEN_FULL := 0.10
const DIET_GRAZER := 1
## La règle tire à chaque image : sans elle depuis ce temps (s), la gueule lâche.
const LOST := 0.5
## Lâcher sur-le-champ : secondes pour relever une tête d'un kilo, et l'exposant de la masse (0,44 s à 27 kg).
const DROP := 0.25
const HEAVY := 0.17
## Gueule qui lâche : ouverte d'autant dans l'image, de 0 à 1.
const SPIT := 0.35
## Une prise de la règle : secondes de la chair qui cède à la dernière gorgée, un peu moins que son repos
## (`core_sim::hunt::grip::SWALLOW`, 3 s) ; puis ce qu'il attend qu'on lui montre une autre place.
const MEAL := 2.7
## La gueule qui tient la peau ou le morceau reste entrouverte dessus, de 0 à 1.
const BITTEN := 0.22
const NEXT := 0.2
## Un mangeur pas plus haut que sa prise lève la tête pour mâcher, d'autant (radians) : penchée, elle resterait
## derrière la carcasse.
const LIFT := 0.45

## Sorties, lues après `advance`.
var mouth_target := Vector3.INF
var mouth_weight := 0.0
var look := Vector3.INF
## x : ouverture de 0 à 1 ; y : décalage de côté, de -1 à 1.
var jaw := Vector2.ZERO
## x : place le long de la gorge, de 0 (sous la tête) à 1 (poitrail) ; y : force de 0 à 1.
var gulp := Vector2.ZERO
var state := State.DONE
## Le corps se prépare à descendre : `rig.mouth_brace`.
var brace := false
## À quel point le corps tire en arrière, de 0 à 1 : la place qu'il y gagne est à `creature.gd`.
var haul := 0.0
## La prise est presque à la hauteur de sa tête (`creature.gd` le dit).
var lifted := false
## Le dernier raté : où il a renoncé (`place`, `contact`), et ce qui lui manquait alors (m).
var lost_at: StringName = &""
var lost_by := 0.0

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
## Plus petit écart de l'attente en cours, secondes depuis qu'il ne diminue plus, prise renoncée.
var _best := INF
var _stuck := 0.0
var _missed := false
var _open := 0.0
var _glance := Vector3.ZERO
## Une prise de la règle (`hold`) : elle tient, où est la peau pincée, à quel point on tire, et depuis quand
## plus rien n'est dit.
var _held := false
## La règle mène ce repas (`feed`) : sans elle la gueule touche et attend, elle ne mime rien. Et s'il y a une
## place où descendre, pas encore prise.
var _ruled := false
var _asked := false
var _rose := 0.0
var _tip := Vector3.ZERO
var _part := 0.0
var _silence := 0.0
## Dérangé : il lâche sans finir ; la mâchoire partait de ce côté.
var _dropped := false
var _slew := 0.0
## Chemin de la bouche à la dernière descente (m).
var _travel := 0.0

var _mouth_at := Vector3.ZERO
var _gap := INF
var _center := Vector3.ZERO
var _heading := 0.0
var _ready := false
var _away := 0.0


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


## La prise continue : `kind` parmi `&"tendre"`, `&"dur"`, `&"chair"`, `&"eau"`. `ruled` : une seule prise, que la
## règle tient (`hold`), cède (`give`) ou refuse (`refuse`) ; les dents qui touchent disent `touch`, pas `bite`.
func feed(kind: StringName, at: Vector3, ruled := false) -> void:
	var restart := state == State.DONE or state == State.RELEASE
	restart = restart or (kind == &"eau") != (_kind == &"eau")
	_kind = kind
	_at = at - Vector3.UP * SINK if kind == &"eau" else at
	_stopping = false
	_ruled = ruled
	_asked = true
	if restart:
		_enter(State.LOOK)


## La règle tient et tire : à chaque image, dès le signal `touch`. `tip` : la peau pincée, dans le monde ; `part` :
## à quel point on tire, de 0 à 1.
func hold(tip: Vector3, part: float) -> void:
	if state != State.PULL and state != State.GRAB:
		return
	_held = true
	_tip = tip
	_part = clampf(part, 0.0, 1.0)
	_silence = 0.0


## La chair a cédé : la tête part avec le morceau, puis mâche.
func give() -> void:
	if _held or on_skin():
		_held = false
		_enter(State.RISE)


## La règle n'a pas voulu de cette prise : la tête se relève, sans rien d'autre.
func refuse() -> void:
	if on_skin() and not _held:
		_open = jaw.x
		_enter(State.RELEASE)


## Les dents touchent ou tiennent la peau.
func on_skin() -> bool:
	return _ruled and state == State.PULL


## La chair est en bouche, jusqu'à la dernière gorgée.
func full() -> bool:
	return not _missed and state in [State.RISE, State.CHEW, State.SWALLOW]


## Il regarde encore ce qu'il va prendre, ou le tient.
func aims() -> bool:
	return state <= State.PULL


func chews() -> bool:
	return state == State.CHEW


## On peut lui montrer une place : la tête est libre et n'en a pas d'autre en vue.
func idle() -> bool:
	if state == State.DONE:
		return true
	return state in [State.WATCH, State.RELEASE] and not _asked and mouth_weight < 0.05


## Lâcher sur-le-champ, sans finir de tirer ni de mâcher : la tête remonte d'où elle est. Une fois.
func drop() -> void:
	if state == State.DONE or state == State.RELEASE:
		return
	var bites: bool = state in [State.PULL, State.RISE, State.CHEW]
	_stopping = true
	_asked = false
	_dropped = true
	_held = false
	_slew = jaw.y
	_open = maxf(jaw.x, SPIT if bites else 0.0)
	jaw.x = _open
	gulp = Vector2.ZERO
	_enter(State.RELEASE)
	_long = DROP * pow(_mass, HEAVY)


## Finir ce qui est en bouche, puis relever la tête. Ce qu'on tirait encore n'est pas en bouche : il lâche.
func stop() -> void:
	if state == State.DONE or _stopping:
		return
	_stopping = true
	_asked = false
	if _held or on_skin():
		_held = false
		_open = SPIT
		_enter(State.RELEASE)
	if state in [State.LOOK, State.PLACE, State.BRACE, State.DOWN, State.TOUCH, State.WATCH]:
		_enter(State.RELEASE)


func active() -> bool:
	return state != State.DONE


## Le corps peut bouger ses pieds : il cherche sa place, la bouche haute.
func placing() -> bool:
	return state == State.PLACE and not _stopping


func contact_range() -> float:
	return contact_of(_hip)


static func contact_of(hip: float) -> float:
	return maxf(TOUCH_MIN, TOUCH_HIP * hip)


## `mouth_at` et `mouth_gap` viennent de la pose, `ready` dit que le corps est prêt à descendre ;
## `center` et `heading` le situent ; `away` : ce qu'il lui reste à parcourir ou à tourner (m) avant
## d'être en place, 0 s'il y est.
func advance(
	delta: float,
	mouth_at: Vector3,
	mouth_gap: float,
	ready: bool,
	center: Vector3,
	heading: float,
	away: float
) -> void:
	_mouth_at = mouth_at
	_gap = mouth_gap
	_ready = ready
	_center = center
	_heading = heading
	_away = away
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
			_dropped = false
			# Le grand cou hésite, surtout devant l'eau.
			var wait := 0.3 + 0.3 * sqrt(_neck)
			_long = wait * jitter * (1.6 if _kind == &"eau" else 1.0)
		State.PLACE:
			# Pas encore cherchée : elle l'est à l'image suivante.
			_away = INF
			_wait_from(INF)
		State.BRACE:
			brace = true
			_long = 0.05
		State.DOWN:
			_missed = false
			_wait_from(INF)
			_travel = _mouth_at.distance_to(_at)
			_long = clampf(1.0 * sqrt(_travel), 0.45, 1.8) * jitter
		State.GRAB:
			_held = false
			_long = 0.14 * jitter
		State.PULL:
			_long = (0.9 if _kind == &"chair" else 0.32) * jitter
		State.RISE:
			# Le chemin de la descente, un peu plus lent ; un corps lourd ne fouette pas de la tête.
			var least := 0.31 * pow(_mass, 0.17)
			_long = maxf(clampf(1.05 * sqrt(_travel), 0.4, 1.8), least) * jitter
			if _ruled and not _missed:
				# Ça cède d'un coup : la tête part avec.
				_long = maxf(least, 0.3)
			_rose = _long
			fed.emit(&"miss" if _missed else &"lift", _at if _missed else _mouth_at)
		State.CHEW:
			_cycles = _chew_count()
			if _random.randf() < 0.5:
				_chew_side = -_chew_side
			_long = _chew_time()
			if _ruled:
				_cycles = clampi(roundi((MEAL - _rose - clampf(_neck / 0.4, 0.4, 1.2)) / _long), 1, 8)
		State.LAP:
			_cycles = _random.randi_range(3, 12)
			_long = _lap_time()
			_wait_from(INF)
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
			_long = NEXT if _ruled else _random.randf_range(0.6, 1.5)
			var yaw := _heading + _random.randf_range(-1.1, 1.1)
			var far := Vector3(sin(yaw), _random.randf_range(-0.1, 0.15), cos(yaw)) * 6.0
			_glance = _center + Vector3.UP * _hip * 0.5 + far
		State.RELEASE:
			brace = false
			_long = 0.55
		State.DONE:
			brace = false
			_open = 0.0
			mouth_target = Vector3.INF
			mouth_weight = 0.0
			look = Vector3.INF
			jaw = Vector2.ZERO
			gulp = Vector2.ZERO
			haul = 0.0


## Une attente commence : elle dure tant que l'écart diminue.
func _wait_from(gap: float) -> void:
	_best = gap
	_stuck = 0.0


## Vrai quand `gap` ne diminue plus depuis `GIVE_UP` secondes.
func _hopeless(gap: float) -> bool:
	_stuck += TICK
	if gap < _best - NEARER * _hip:
		_wait_from(gap)
	return _stuck >= GIVE_UP


## Ouverture de la bouche à l'approche : elle reste fermée loin de sa cible.
func _opening() -> float:
	return 1.0 - smoothstep(OPEN_FULL, OPEN_FROM, _gap / _hip)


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
	# Un corps se cale et se relâche, il ne saute pas à chaque à-coup.
	var back := _part if _held else 0.0
	if _lifts() and state in [State.RISE, State.CHEW, State.SWALLOW]:
		back = 1.0
	haul += (back - haul) * minf(TICK * 9.0, 1.0)
	match state:
		State.LOOK:
			mouth_target = _at
			mouth_weight = move_toward(mouth_weight, 0.0, TICK * 3.0)
			look = _at
			if done:
				_enter(State.PLACE)
		State.PLACE:
			# Le corps gagne la place d'où sa bouche atteint la cible.
			mouth_target = _at
			mouth_weight = 0.0
			look = _at
			if _away <= 0.0:
				_enter(State.BRACE)
			elif _hopeless(_away):
				_missed = true
				_asked = false
				lost_at = &"place"
				lost_by = _away
				fed.emit(&"miss", _at)
				_enter(State.WATCH)
		State.BRACE:
			mouth_target = _at
			mouth_weight = 0.0
			look = _at
			if done and (_ready or _time > BRACE_MOST):
				_enter(State.DOWN)
		State.DOWN:
			mouth_target = _at
			# En cloche : départ doux, ralentie avant le contact.
			mouth_weight = lerpf(_from_weight, 1.0, t * t * t * (t * (6.0 * t - 15.0) + 10.0))
			look = _at
			if not drinking:
				_open = minf(smoothstep(0.6, 1.0, t), _opening())
				jaw.x = _open
			if done:
				_enter(State.TOUCH)
		State.TOUCH:
			_wait_contact(drinking)
		State.GRAB:
			jaw.x = lerpf(BITTEN if _ruled else 0.0, 1.0, 1.0 - t * t)
			if done:
				if _touching():
					_wait_from(INF)
					_open = 0.0
					_asked = false
					_silence = 0.0
					fed.emit(&"touch" if _ruled else &"bite", _at)
					_enter(State.PULL)
				else:
					_enter(State.TOUCH)
		State.PULL:
			if _held or _ruled:
				_hold_on()
			else:
				_pull(t)
				if done:
					_enter(State.RISE)
		State.RISE:
			mouth_weight = lerpf(_from_weight, 0.0, smoothstep(0.0, 1.0, t))
			var after := _glance if _glance != Vector3.ZERO else _at
			look = _at.lerp(_high() if _lifts() else after, t)
			_open = move_toward(_open, 0.0, TICK * 3.0)
			if _missed:
				jaw.x = _open
			elif _ruled:
				jaw.x = BITTEN
			if done:
				_enter(State.WATCH if drinking or _missed else State.CHEW)
		State.CHEW:
			_chew(t)
			if _ruled:
				jaw.x = maxf(jaw.x, BITTEN * 0.6)
			if done:
				fed.emit(&"chew", _mouth_at)
				_cycles -= 1
				if _cycles > 0:
					_time = 0.0
					_long = _chew_time()
				else:
					_enter(State.SWALLOW)
		State.LAP:
			mouth_target = _at + Vector3.UP * NOD * _hip * 0.5 * (1.0 - cos(TAU * t))
			mouth_weight = 1.0
			# La langue touche au début du coup, la gueule se ferme sur la colonne d'eau.
			jaw.x = 0.6 * sin(PI * t)
			gulp = Vector2(t, sin(PI * t) * 0.8)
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
			gulp = Vector2(t, sin(PI * t))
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
			if drinking and not _missed and _time < 0.36:
				jaw.x = 0.35 * absf(sin(PI * _time / 0.18))
			if done and _ruled and not _asked and not _stopping:
				_enter(State.DONE)
			elif done:
				_enter(State.RELEASE if _stopping else State.LOOK)
		State.RELEASE:
			mouth_weight = lerpf(_from_weight, 0.0, smoothstep(0.0, 1.0, t))
			# Dérangé, il regarde ce qui le dérange : le regard est à l'appelant.
			look = Vector3.INF if _dropped else _at
			_open = move_toward(_open, 0.0, TICK * 3.0)
			jaw = Vector2(_open, _slew * (1.0 - t) if _dropped else 0.0)
			if done:
				_enter(State.DONE)


## La bouche est descendue : elle prend dès qu'elle touche, et renonce si l'écart ne diminue plus.
func _wait_contact(drinking: bool) -> void:
	mouth_target = _at
	mouth_weight = 1.0
	look = _at
	if not drinking:
		_open = move_toward(_open, _opening(), TICK * 5.0)
		jaw.x = _open
	if _touching():
		# Contact léger, micro-arrêt, puis prise.
		if _time < 0.16:
			return
		if not drinking:
			_enter(State.GRAB)
		else:
			_enter(State.SIP if _siphon else State.LAP)
		return
	_time = 0.0
	if _hopeless(_gap):
		lost_at = &"contact"
		lost_by = _gap
		_missed = true
		_asked = false
		_enter(State.RISE)


## La gueule reste à la peau qu'elle pince : c'est le ressort de la carcasse qui la laisse venir. Sans réponse de la
## règle, ou si elle se tait, la tête se relève.
func _hold_on() -> void:
	mouth_target = _tip if _held else _at
	mouth_weight = 1.0
	look = _at
	jaw.x = BITTEN
	_silence += TICK
	if _silence > LOST:
		_held = false
		_open = jaw.x
		_enter(State.RELEASE)


## Sans règle : un à-coup vers soi et vers le haut ; la chair résiste, se tire plus loin et se secoue.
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


func _lifts() -> bool:
	return lifted and _ruled and not _missed


## Droit devant et vers le haut, par-dessus la carcasse.
func _high() -> Vector3:
	return _center + Vector3(sin(_heading), tan(LIFT), cos(_heading)) * 6.0


## Le brouteur broie de côté, d'un seul côté par série ; les autres mâchent de haut en bas.
func _chew(t: float) -> void:
	mouth_weight = 0.0
	look = _glance if _glance != Vector3.ZERO else Vector3.INF
	if _lifts():
		look = _high()
	var bell := sin(PI * t)
	jaw.x = bell * (0.65 if _kind == &"dur" else 0.5)
	# La tête accompagne la mâchoire.
	if look != Vector3.INF:
		look += Vector3.UP * 0.6 * sin(TAU * t)
	if _diet == DIET_GRAZER and _kind != &"chair":
		jaw = Vector2(jaw.x * 0.7, sin(TAU * t) * 0.3 * _chew_side + bell * 0.7 * _chew_side)
