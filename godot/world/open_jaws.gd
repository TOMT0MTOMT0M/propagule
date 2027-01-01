extends RefCounted
## Le geste de morsure du joueur (spec 026, règles 19 et 26) : le corps recule et la tête se replie,
## elle part d'un trait gueule ouverte, et cherche sa prise jusqu'à ce que l'issue tombe (`close`),
## claque, puis revient plus lentement. Aucune règle ici : le contact et ce qu'il fait sont à la
## simulation. La tête et le cou passent par la bouche portée vers un point, comme au repas et comme
## les bêtes (`herd_stance.gd`).
##
## À chaque image : `follow(delta)`, puis `Creature.advance`, puis `show()`. Hors d'une morsure, les
## deux appels ne touchent à rien.

## Les mâchoires viennent de se toucher : `SNAP` après la fermeture, à l'image près. Une fois par
## morsure. `at` : la bouche dans le monde.
signal snapped(at: Vector3)

const Creature := preload("res://locomotion/creature.gd")
const LivingSkin := preload("res://creature/scripts/living_skin.gd")

## Fin du recul (s) ; tête au bout de sa course et gueule grande ouverte, quand la règle commence à
## chercher un contact ; fermeture d'elle-même, quand la règle dit « manqué » (`core_sim::hunt`).
const DRAWN := 0.05
const OUT := 0.10
const MISSED := 0.30
## La gueule est grande ouverte un peu avant `OUT` : jamais une image en retard.
const GAPING := 0.09
## Durée du claquement, trois images à 60 par seconde ; puis du retour de la tête, et du corps, qui
## reprend ses appuis avant elle : ses pattes amortissent encore un instant.
const SNAP := 0.04
const HOME := 0.17
const SEATED := 0.095
## Élan du corps sur ses pattes, en hauteurs de hanche : en avant, et d'abord en arrière.
const LUNGE := 0.18
## Le même, pour un corps à couronne, qui part d'un bloc : plus loin, une patte reste à côté.
const LUNGE_WHOLE := 0.14
const RECOIL := 0.14
## Part de ce recul que la tête suit, à l'arrêt et en pleine course. Toute, un corps sans cou la
## rentrerait dans ses épaules ; rien, à 30 images par seconde on ne la verrait pas reculer.
const FOLLOWED := Vector2(0.65, 0.15)
## Ce qu'il gagne encore, sans s'arrêter, tant que la gueule cherche sa prise.
const SEARCH := 0.04
## Lancé à pleine allure, le corps ne prend que cette part de l'élan : plus casserait sa foulée.
const STRIDING := 0.7
## Tête repliée : recul, en part du cou, et hauteur gagnée (hanches). Un cou d'un seul os ou absent
## ne se replie pas, la tête entrerait dans le poitrail : elle se lève seulement.
const FOLD := 0.35
const RAISE := 0.08
## Tête lancée : point visé devant la bouche au repos, et plus bas (hanches). Hors de portée
## exprès : le cou se tend et le garrot suit.
const REACH := 0.6
const DIP := 0.10
## Une gueule qui pend au repos (pente de la fente, radians : de, à) vise au contraire plus haut
## (hanches) : la tête se relève et elle s'ouvre devant, pas vers le sol.
const DROOP := Vector2(0.3, 1.0)
const LIFT := 0.25
## Vers une cible : écart au cap (radians) et hauteur (hanches), au plus. Moins que les 50° de la
## règle : au-delà, un cou court cogne la tête contre l'épaule.
const ASIDE := 0.5
const TALL := 0.5
## Écart des mâchoires au bout du museau (hanches), et ouverture au plus, en parts de celle du
## repas : une petite gueule sur un grand corps s'ouvre plus en mordant qu'en mangeant.
const WIDE := 0.22
const WIDEST := 2.1

var _hero: Creature
var _time := INF
## Instant où la gueule se ferme ; `INF` : pas encore dit.
var _shut := INF
var _told := true
## La bouche au départ, et le but de la tête, dans le repère du corps : l'origine du monde peut
## changer pendant le geste.
var _rest := Vector3.ZERO
var _yaw := 0.0
var _rise := 0.0
var _neck := 0.0
## Sans cou, des organes en couronne autour de la bouche. Une bouche qui vise les rabat en arrière
## (`rig.gd`, `_flared`), et ils y restent une seconde : bon au repas, mais ici ils disparaissent
## dans le poitrail. Cette tête-là ne gagne rien à viser ; l'élan du corps la porte seul.
var _crowned := false
## Ouverture de cette gueule, en parts de celle du repas.
var _gape := 1.0
## Élan prêté au corps, le temps de sa pose seulement.
var _lent := Vector2.ZERO


## Le corps qui mord ; à rappeler s'il change.
func open(hero: Creature) -> void:
	_hero = hero
	_time = INF
	_told = true
	_lent = Vector2.ZERO
	_neck = 0.0
	if hero.plan.neck.size() > 1:
		for i in hero.plan.neck:
			_neck += hero.plan.bones[i].length()
	_crowned = (
		hero.plan.neck.is_empty()
		and Array(hero.plan.carried).any(func(i: int) -> bool: return hero.plan.bones[i].petal)
	)
	var mouth := hero._skin.mouth_shape()
	var slit := maxf(mouth.z * sqrt(1.0 + mouth.w * mouth.w), 0.001)
	var turn := 2.0 * asin(minf(WIDE * hero.plan.hip_height * 0.5 / slit, 1.0))
	_gape = clampf(turn / LivingSkin.GAPE, 1.0, WIDEST)


func is_biting() -> bool:
	return _time < minf(_shut, MISSED) + SNAP + HOME


## Lance le geste, tout droit ou vers `toward` (point du monde). Faux si une morsure est en cours ou
## si aucun corps n'est posé. Ce que la bouche mangeait attendra : l'appelant arrête le repas.
func bite(toward := Vector3.INF) -> bool:
	if _hero == null or is_biting() or _hero.rig.pose.is_empty():
		return false
	var motor := _hero.motor
	var hip: float = _hero.plan.hip_height
	_hush()
	_time = 0.0
	_shut = INF
	_told = false
	_rest = _inward(_hero.rig.mouth_at)
	_yaw = 0.0
	var droop := atan(_hero._skin.mouth_shape().w)
	_rise = lerpf(-DIP, LIFT, smoothstep(DROOP.x, DROOP.y, droop)) * hip
	if toward.is_finite():
		# Depuis le museau, comme la règle.
		var to := _inward(toward) - _rest
		_yaw = clampf(atan2(to.x, to.z), -ASIDE, ASIDE)
		_rise = clampf(to.y, -TALL * hip, TALL * hip)
	# Le sol reste sous la bouche.
	_rise = maxf(_rise, motor.floor_height - motor.height - _rest.y + 0.05 * hip)
	return true


## L'issue est tombée, touché ou manqué : la gueule claque dès l'image suivante, la tête revient.
## Une fois par morsure ; sans effet ensuite, ni hors d'une morsure. Avant `OUT`, elle attend `OUT`.
func close() -> void:
	if is_biting() and _shut == INF:
		_shut = clampf(_time, OUT, MISSED)


## Avant `Creature.advance`.
func follow(delta: float) -> void:
	if not is_biting():
		return
	_give_back()
	_time += delta
	# Personne n'a rien dit : manqué.
	if _shut == INF and _time >= MISSED:
		_shut = MISSED
	var rig := _hero.rig
	if not is_biting():
		rig.mouth_target = Vector3.INF
		rig.mouth_weight = 0.0
		return
	_hush()
	var motor := _hero.motor
	var hip: float = _hero.plan.hip_height
	var out := smoothstep(DRAWN, OUT, _time)
	var back := _shut + SNAP
	var home := 1.0 - smoothstep(0.0, HOME, _time - back)
	var way := Basis(Vector3.UP, _yaw)
	var quick := clampf(motor.speed / motor.top_speed, 0.0, 1.0)
	var recoil := lerpf(FOLLOWED.x, FOLLOWED.y, quick) * RECOIL * hip
	var folded := _rest + way * Vector3(0.0, RAISE * hip, -FOLD * _neck - recoil)
	var thrown := _rest + way * Vector3(0.0, 0.0, REACH * hip) + Vector3.UP * _rise
	# Où le corps sera à cette image : lancé, la bouche traînerait sinon d'un pas.
	var gone := motor.forward() * motor.speed * delta
	# Un cou : la bouche est toute au geste, et c'est le but qui part du repos ; prise à moitié, la
	# tête partait d'abord en avant. Sans cou, c'est le poids qui monte, sinon elle rentre dans le dos.
	var drawn := smoothstep(0.0, DRAWN, _time)
	var held := 1.0
	if _neck > 0.0:
		folded = _rest.lerp(folded, drawn)
	else:
		held = drawn
	if not _crowned:
		rig.mouth_target = _outward(folded.lerp(thrown, out)) + Vector3(gone.x, 0.0, gone.y)
		rig.mouth_weight = held * home
	var search := SEARCH * clampf((minf(_time, back) - OUT) / (MISSED - OUT), 0.0, 1.0)
	var lunge := LUNGE_WHOLE if _crowned else LUNGE
	var push := lerpf(-RECOIL * smoothstep(0.0, DRAWN, _time), lunge, out) + search
	# Sans la tête pour l'aider, le corps garde tout son élan.
	if not _crowned:
		push *= lerpf(1.0, STRIDING, quick)
	push *= hip * (1.0 - smoothstep(0.0, SEATED, _time - back))
	# Les pattes suivent mal un élan de côté : le corps n'en prend que la moitié.
	var course := motor.heading + _yaw * 0.5
	_lend(Vector2(sin(course), cos(course)) * push)


## Après `Creature.advance` : le corps retrouve sa vraie place, la mâchoire suit la tête posée.
func show() -> void:
	if _told and not is_biting() and _lent == Vector2.ZERO:
		return
	_give_back()
	var closed := clampf((_time - _shut) / SNAP, 0.0, 1.0)
	_hero._skin.jaw(_gape * smoothstep(0.01, GAPING, _time) * (1.0 - closed), 0.0)
	if not _told and closed >= 1.0:
		_told = true
		snapped.emit(_hero.rig.mouth_at)


## La simulation garde sa place : seule la pose de cette image est décalée. Les pieds restent posés,
## sauf une à trois pattes que le pont replace puis ramène, à l'arrêt, en une seconde environ.
func _lend(off: Vector2) -> void:
	_lent = off
	_shift(off)


func _give_back() -> void:
	if _lent != Vector2.ZERO:
		_shift(-_lent)
		_lent = Vector2.ZERO


func _shift(off: Vector2) -> void:
	var motor := _hero.motor
	motor.position += off
	_hero.body.shift_to(motor.position)


## On ne mord pas en mâchant.
func _hush() -> void:
	if _hero._feeding != null:
		_hero._feeding = null
		_hero._skin.gulp(0.0, 0.0)
		_hero.rig.mouth_brace = false


func _inward(at: Vector3) -> Vector3:
	var motor := _hero.motor
	var from := Vector3(motor.position.x, motor.height, motor.position.y)
	return Basis(Vector3.UP, -motor.heading) * (at - from)


func _outward(at: Vector3) -> Vector3:
	var motor := _hero.motor
	var from := Vector3(motor.position.x, motor.height, motor.position.y)
	return from + Basis(Vector3.UP, motor.heading) * at
