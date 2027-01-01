extends RefCounted
## Le repas d'une bête sur une carcasse, à l'écran (spec 054, règles 12 à 12 quater) : sa gueule
## descend sur le corps couché, et l'on dit quand ses dents le touchent ou qu'elle n'y arrive pas.
## Le geste est celui de `Creature.feed`, sorte `&"chair"`. Aucune règle ici : qui mange, quand et
## combien se décident en Rust ; l'appelant porte la demande ici, et la réponse là-bas.
##
## À chaque image d'une bête à table, entre `HerdStance.take` et `Creature.advance` : `follow`.
## À toute autre image, au même endroit : `rest`, qui relève la tête d'une bête dérangée.

## Ses dents touchent ; sa gueule n'atteint pas la carcasse ; le morceau descend. `at` : la gueule.
signal touched(at: Vector3)
signal missed(at: Vector3)
signal swallowed(at: Vector3)

const Creature := preload("res://locomotion/creature.gd")
const Feeding := preload("res://locomotion/feeding.gd")

## Dérangée, elle relève la tête en tant de secondes, fois sa masse (kg) à cette puissance : un
## corps lourd ne fouette pas de la tête. À retirer avec le détour de `_let_go`.
const RAISE := 0.25
const HEAVY := 0.17

var _body: Creature
## Le geste en cours sur une carcasse ; nul : aucun. Il garde où était la gueule, même lâché.
var _gesture: Feeding
## Où sa gueule va mordre, choisi une fois par bouchée ; `INF` : rien à prendre.
var _at := Vector3.INF
## Tête qui se relève : d'où, de combien elle était tendue, mâchoire, et ce qui est fait (0 à 1).
var _from := Vector3.INF
var _weight := 0.0
var _jaw := 0.0
var _raised := 1.0
## Ce qu'on a demandé à la gueule en dernier : autre chose vient de la menace.
var _asked := Vector3.INF


func _init(body: Creature) -> void:
	_body = body
	body.fed.connect(_on_fed)


## Une image à table. `dead` : le corps couché ; `asks` : la règle attend une place pour sa gueule.
func follow(dead: Creature, asks: bool, delta: float) -> void:
	_raise(delta)
	if _gesture != null and not _gesture.active():
		_gesture = null
	if _gesture == null:
		if not asks or _raised < 1.0:
			return
		if _body._feeding != null and _body._feeding.active():
			# Elle finit l'herbe qu'elle mâchait : l'avaler n'est pas avaler de la chair.
			return
		_at = dead.feeding_point(_muzzle())
		if not _at.is_finite():
			return
	# Le corps fait seul les petits pas de la prise : aucun ordre de marche pendant ce temps.
	_body.wish = Vector2.ZERO
	_body.wish_speed = 0.0
	if _at.is_finite():
		_body.feed(&"chair", _at)
		_gesture = _body._feeding


## Une image ailleurs qu'à table. Ce qu'elle avait en gueule est lâché tout de suite.
func rest(delta: float) -> void:
	if _gesture != null:
		if _gesture.active():
			_let_go()
		_gesture = null
		_at = Vector3.INF
	_raise(delta)


## `Feeding.stop` finirait d'abord de tirer, puis de mâcher. Vider `_feeding` est un détour jusqu'à
## `Creature.drop_feeding()` (spec 054, morceau E) : `RAISE`, `HEAVY` et `_raise` partiront alors.
func _let_go() -> void:
	_from = _gesture.mouth_target
	_weight = _gesture.mouth_weight
	_jaw = _gesture.jaw.x
	_asked = _from
	_raised = 0.0 if _from.is_finite() and _weight > 0.0 else 1.0
	if _body._feeding == _gesture:
		_body._feeding = null
	_body.rig.mouth_brace = false
	_body._skin.gulp(0.0, 0.0)
	if _raised >= 1.0:
		_settle()


## La tête remonte, vers rien ou vers ce que la menace lui demande déjà.
func _raise(delta: float) -> void:
	if _raised >= 1.0:
		return
	_raised = minf(_raised + delta / (RAISE * pow(_body.motor.mass, HEAVY)), 1.0)
	if _raised >= 1.0:
		_settle()
		return
	var rig := _body.rig
	var left := 1.0 - smoothstep(0.0, 1.0, _raised)
	var free := rig.mouth_target == _asked or not rig.mouth_target.is_finite()
	rig.mouth_weight = _weight * left if free else maxf(_weight * left, rig.mouth_weight)
	rig.mouth_target = _from if free else _from.lerp(rig.mouth_target, 1.0 - left)
	_asked = rig.mouth_target
	_body._skin.jaw(_jaw * left, 0.0)


## Plus rien à relever : la gueule est à la pose, sauf si la menace s'en sert.
func _settle() -> void:
	if _body.rig.mouth_target == _asked:
		_body.rig.mouth_target = Vector3.INF
		_body.rig.mouth_weight = 0.0
	_asked = Vector3.INF
	_body._skin.jaw(0.0, 0.0)


## Son museau au repos, d'où se choisit la place : de la gueule déjà baissée, elle changerait.
func _muzzle() -> Vector3:
	var motor := _body.motor
	var ahead: float = _body.rig.mouth_rest.z - _body.plan.center.z
	var at := motor.position + motor.forward() * ahead
	return Vector3(at.x, motor.floor_height + _body.rig.mouth_rest.y, at.y)


func _on_fed(step: StringName, at: Vector3) -> void:
	if not _at.is_finite():
		# De l'herbe, ou la fin d'une bouchée déjà dite.
		return
	match step:
		&"bite":
			touched.emit(at)
		&"miss":
			_finish()
			missed.emit(at)
		&"swallow":
			_finish()
			swallowed.emit(at)


## Sans cela, le geste regarderait autour et recommencerait sans qu'on le demande.
func _finish() -> void:
	_at = Vector3.INF
	_body.stop_feeding()
