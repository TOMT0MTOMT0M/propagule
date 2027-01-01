extends RefCounted
## Ce qu'une bête montre quand elle presse le joueur : elle se ramasse, baisse la tête vers lui,
## ouvre la bouche, puis donne son coup. La règle (`HerdSim.step`) dit la posture ; ici, seulement
## le corps. Rien de neuf dans le squelette : l'armement d'un saut (comme l'Affût de la rive) et la
## bouche portée vers un point (comme au repas).

const Creature := preload("res://locomotion/creature.gd")

## Postures de `HerdSim.step`.
const THREATEN := 4
const CHARGE := 5
const HUNT := 6
## Morte : `open_herds.gd` la couche, rien ici ne la mène.
const DOWN := 7
## Celles qui nous menacent. Leur numéro ne suffit pas : la morte et la mangeuse viennent après.
const DANGERS: Array[int] = [THREATEN, CHARGE, HUNT]
## La chute telle que la calcule `creature_mesh/src/rig/fall.rs` (`length`, `SHORTEST`, `LONGEST`,
## `spans`) : sa durée (s) et ses bornes, la part où le tronc touche ; l'épaule, tant avant lui.
const FALL_TIME := Vector2(0.75, 0.65)
const FALL_SPAN := Vector2(0.8, 2.0)
const TRUNK_DOWN := 0.6
const SHOULDER := 0.09
## `temperament` de `HerdSim.body`.
const HUNTING := 2

## Secondes pour prendre l'air menaçant, et pour le quitter. L'annonce de la règle dure 1,6 s.
const TAKE := 0.3
const EASE := 0.7
## Le coup : la bouche part, touche à `HIT`, puis revient.
const BLOW := 0.6
const HIT := 0.1
## Armement du saut au plus bas (`Motor.coil`).
const DEEP := 0.7
## Une territoriale se soulève et se tasse sur ses pattes, tant de fois par seconde ; une chasseuse
## ne bouge plus du tout.
const HEAVE := 1.3
## Après une lancée, secondes où elle s'arrête en freinant au lieu de finir sur son élan.
const SKID := 1.5
## Lancée, elle ouvre grand la bouche à tant de hauteurs de hanche du joueur.
const GAPE := 5.0


## Air voulu : ramassée, tête portée vers le joueur, hauteur de la bouche (hanches), mâchoire.
class Air:
	var gather := 0.0
	var reach := 0.0
	var height := 0.5
	var jaw := 0.0

	func _init(gathered := 0.0, reached := 0.0, high := 0.5, open := 0.0) -> void:
		gather = gathered
		reach = reached
		height = high
		jaw = open


## Le mouvement ordinaire, que l'on peut ramasser sur place comme avant un saut, et que le corps du
## joueur arrête : lancée, une bête de plus d'une tonne finirait sa course dedans.
class Crouching:
	extends "res://locomotion/motor.gd"
	var gather := 0.0
	var prey := Vector2.INF
	## Plus près du joueur que cette distance, elle n'avance plus vers lui.
	var keep := 0.0

	func advance(toward: Vector2, wish_speed: float, delta: float) -> void:
		var before := position.distance_to(prey)
		super(toward, wish_speed, delta)
		var off := position - prey
		if off.length() < minf(keep, before) and off != Vector2.ZERO:
			position = prey + off.normalized() * minf(keep, before)
			_body.shift_to(position)
		if gather > 0.0 and air == Air.GROUND:
			air = Air.COIL
			coil = gather * DEEP


var _hunts := false
var _now := Air.new()
var _was := -1
var _blow := INF
var _since := INF
var _clock := 0.0
var _spot := Vector3.INF


func _init(hunts: bool) -> void:
	_hunts = hunts


## Après `Creature.setup` ou `move_to`, qui posent un mouvement ordinaire.
func fit(body: Creature) -> void:
	var from := body.motor
	var motor := Crouching.new()
	motor.draft = from.draft
	# Sans eux, `setup` remet le corps à plat : il nagerait cou baissé.
	motor.trim = from.trim
	motor.neck = from.neck
	motor.setup(body.body, from.position, from.heading)
	motor.height = from.height
	motor.floor_height = from.floor_height
	body.motor = motor


func strike() -> void:
	_blow = 0.0


## Avant `Creature.advance`.
func take(body: Creature, posture: int, hero: Creature, delta: float) -> void:
	var danger := posture in DANGERS
	if danger and not _was in DANGERS:
		# La peau et les organes s'alarment ; ce qu'elle mâchait attendra.
		body._skin.call_out()
		body._feeding = null
		_clock = 0.0
	_was = posture
	_blow += delta
	_since = 0.0 if danger else _since + delta
	_clock += delta
	body.brake = body.wish_speed == 0.0 and _since < SKID
	var hip: float = body.plan.hip_height
	var at := body.motor.position
	var to := hero.motor.position - at
	var motor := body.motor as Crouching
	motor.prey = hero.motor.position
	motor.keep = _room(body, hero, to)
	var prey := Vector3(motor.prey.x, hero.rig.pose[0].origin.y, motor.prey.y)
	var goal := _air_of(posture, to.length() / hip)
	var rate := delta / (TAKE if goal.reach > 0.0 else EASE)
	_now.gather = move_toward(_now.gather, goal.gather, rate if goal.gather > 0.0 else delta * 6.0)
	_now.reach = move_toward(_now.reach, goal.reach, rate)
	_now.jaw = move_toward(_now.jaw, goal.jaw, rate * 1.5)
	if goal.reach > 0.0:
		_now.height = lerpf(_now.height, goal.height, 1.0 - exp(-8.0 * delta))
	motor.gather = _now.gather
	if posture == THREATEN and not _hunts:
		motor.gather *= 0.65 + 0.35 * cos(TAU * HEAVE * _clock)
	if _blow < BLOW:
		# Vers le joueur, d'un trait ; elle se retire plus lentement.
		var out := smoothstep(0.0, HIT, _blow) * (1.0 - smoothstep(HIT * 1.5, BLOW, _blow))
		body.rig.mouth_target = prey if _spot == Vector3.INF else _spot.lerp(prey, out)
		body.rig.mouth_weight = maxf(out, _now.reach)
		return
	if _now.reach <= 0.0:
		if _spot != Vector3.INF:
			_spot = Vector3.INF
			body.rig.mouth_target = Vector3.INF
			body.rig.mouth_weight = 0.0
		return
	# Un point bas devant elle, du côté du joueur, au bout du cou tendu.
	var far: float = 1.35 * (body.rig.mouth_rest.z - body.plan.center.z)
	var ahead := at + to.normalized() * far
	var floor_y: float = body.motor.floor_height
	_spot = Vector3(ahead.x, floor_y + _now.height * hip, ahead.y)
	body.rig.mouth_target = _spot
	body.rig.mouth_weight = _now.reach


## Après `Creature.advance` : la mâchoire, que le repas seul mène d'ordinaire.
func show(body: Creature) -> void:
	if _blow < BLOW:
		body._skin.jaw(1.0 - smoothstep(HIT * 0.8, HIT * 1.6, _blow), 0.0)
	elif _now.jaw > 0.0 or _blow < BLOW + 0.1:
		body._skin.jaw(_now.jaw, 0.0)


## Du milieu de la bête à celui du joueur quand son museau le touche, de face ou de flanc.
func _room(body: Creature, hero: Creature, to: Vector2) -> float:
	# Sans cou, c'est le poitrail qui touche le premier.
	var snout := maxf(body.rig.mouth_rest.z - body.plan.center.z, 0.6 * body._length())
	var facing := absf(hero.motor.forward().dot(to.normalized()))
	return snout + lerpf(0.6 * hero.plan.hip_height, 0.4 * hero._length(), facing)


## Une chasseuse s'aplatit, bouche close ; une territoriale baisse la tête, bouche ouverte.
func _air_of(posture: int, away: float) -> Air:
	var near := clampf(2.0 - away / GAPE, 0.0, 1.0)
	match posture:
		THREATEN:
			return Air.new(1.0, 0.8, 0.55, 0.0) if _hunts else Air.new(1.0, 0.9, 0.35, 0.6)
		CHARGE:
			return Air.new(0.0, 0.6, 0.65, lerpf(0.5, 1.0, near))
		HUNT:
			return Air.new(0.0, 0.5, 0.75, near)
	return Air.new()


## Secondes entre le coup qui tue et l'épaule au sol, quand le bruit de la chute commence.
static func lands_in(body: Creature) -> float:
	var hip: float = maxf(body.plan.hip_height, 0.0)
	var lasts := clampf(FALL_TIME.x + FALL_TIME.y * sqrt(hip), FALL_SPAN.x, FALL_SPAN.y)
	return TRUNK_DOWN * lasts - SHOULDER


## Un corps, le joueur ou une bête mordue, encaisse un coup venu de `from` : il plie, bascule
## du côté opposé, et ses chairs tremblent. Il ne change pas de place : le recul et la blessure sont à la
## règle (spec 026).
static func flinch(hero: Creature, from: Vector2) -> void:
	var hip: float = hero.plan.hip_height
	var push := (hero.motor.position - from).normalized().rotated(hero.motor.heading)
	var kick := 5.0 / sqrt(hip)
	if hero.rig.rust != null:
		hero.rig.rust.call("take_blow", push.y * kick, -push.x * kick)
	else:
		hero.rig._pitch_velocity += push.y * kick
		hero.rig._roll_velocity -= push.x * kick
		hero.rig._brace = 0.2
		hero.rig._since_landing = 0.0
	hero._jolt_pace -= hip * 2.8
	hero._jolt_force = 1.0
	hero._skin.startle(1.0)
