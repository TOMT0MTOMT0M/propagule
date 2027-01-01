extends "res://shore/shore_camera.gd"
## La caméra de la rive sur un sol nu : aucune herbe par-dessus laquelle lever l'œil, et l'eau des
## lacs à leur niveau. Ce que la morsure et le repas y ajoutent est dans `open_bite_view.gd`.

const OpenBiteView := preload("res://world/open_bite_view.gd")
const OpenLakes := preload("res://world/open_lakes.gd")
const OpenDive := preload("res://world/open_dive.gd")

## Aux yeux, sous l'eau, le regard monte jusque-là (radians) ; revenu derrière le corps, il redescend à la borne
## de la rive, à cette vitesse (par seconde).
const LOOK_UP := 1.3
const LOOK_BACK := 6.0
## L'œil qui tourne autour du corps, au gîte : secondes d'avance avec lesquelles il voit une racine
## arriver, puis vitesses auxquelles son bras se raccourcit et se rallonge (par seconde).
const ROUND_AHEAD := 0.2
const ROUND_IN := 12.0
const ROUND_OUT := 3.0
## Recherches de `den_room.gd` par image quand on s'endort sans avoir attendu.
const SEEKS := 3
## Secondes d'avance avec lesquelles l'œil cherche sa place autour d'un corps qui marche au gîte.
const DEN_AHEAD := 0.3

var lakes: OpenLakes
## La vue aux yeux, sous l'eau ; nulle quand la caméra est bâtie seule.
var dive: OpenDive
var bite_view := OpenBiteView.new()
## Durée de l'image, bras lissé de `_go_round` (négatif : rien à suivre), et s'il a servi.
var _step := 0.0
var _round_arm := -1.0
var _went_round := false
## Au départ du gîte : où l'œil posé était autour du corps, à plat, et de combien on l'a mené.
var _parted := Vector2.ZERO
var _led := 0.0
## On dort, et la place de l'œil est trouvée.
var _found := false
## Où le corps sera dans `DEN_AHEAD` secondes, depuis là où il est, sans passer les parois.
var _ahead := Vector3.ZERO


func follow(
	delta: float,
	player: Creature,
	resting: bool,
	brooding: bool,
	autopilot: bool,
	clock: float,
	jolt: float
) -> void:
	_step = delta
	_went_round = false
	var asleep := resting and _find_bed(player.motor.speed)
	_found = asleep
	bite_view.yields = dive_share() > 0.0
	bite_view.hand_over(self)
	if pitch > 0.4 and not _is_at_eyes():
		pitch = maxf(lerpf(pitch, 0.35, _ease(LOOK_BACK, delta)), 0.35)
	super(delta, player, asleep, brooding, autopilot, clock, jolt)
	if not _went_round:
		_round_arm = -1.0
	bite_view.follow(self, player, delta)
	# En dernier : la vue de derrière est prête, morsure et repas compris ; la plongée part d'elle et y revient.
	if dive != null:
		dive.follow(delta, player, _land.walker.camera, yaw, pitch)


func snap() -> void:
	super()
	bite_view.reset()


func look_mouse(move: Vector2) -> void:
	var was := Vector2(yaw, pitch)
	super(move)
	bite_view.turned(was.distance_to(Vector2(yaw, pitch)))


func look_pad(delta: float) -> void:
	var was := Vector2(yaw, pitch)
	super(delta)
	bite_view.turned(was.distance_to(Vector2(yaw, pitch)))


## Part de la vue que tient la plongée, de 0 (derrière le corps) à 1 (aux yeux). Au-dessus de 0, la morsure et le
## repas ne prennent plus la caméra.
func dive_share() -> float:
	return dive._near if dive != null else 0.0


func _is_at_eyes() -> bool:
	return dive != null and dive.at_eyes


## Aux yeux, on lève la tête vers la surface. Le regard trop haut qu'on ramène ne saute pas à la borne.
func _tilt(by: float) -> void:
	if _is_at_eyes():
		pitch = clampf(pitch + by, -1.1, LOOK_UP)
	elif pitch > 0.4:
		pitch = clampf(pitch + by, -1.1, pitch)
	else:
		super(by)


## Aux yeux, c'est la main qui regarde : rien ne ramène la vue dans l'axe du corps.
func _recentre(delta: float, player: Creature, autopilot: bool) -> void:
	if _is_at_eyes() and not autopilot:
		_looked += delta
		return
	super(delta, player, autopilot)


## S'endormir : les places de l'œil se jugent sur une dizaine d'images, pas en une seule. Jusque-là,
## la vue reste celle d'avant.
func _find_bed(speed: float) -> bool:
	# Corps qu'on vient de poser là : le cadrage est dû tout de suite, comme sur la rive.
	if _found or not _anchor.is_finite():
		return true
	# Tant qu'il glisse encore, la recherche serait à refaire.
	if speed < REST_LEAVE:
		for i in SEEKS:
			if _find_inside():
				return true
	return false


## Le corps qui part vers l'œil posé le mène devant lui : s'il le dépassait, la vue se
## retournerait.
func _frame_still(
	delta: float, player: Creature, brooding: bool, resting: bool, fresh: bool
) -> void:
	super(delta, player, brooding, resting, fresh)
	var gap := Vector2(_still_eye.x - _anchor.x, _still_eye.z - _anchor.z)
	if fresh or brooding or resting or _settled or _still <= 0.0:
		_parted = gap
		_led = 0.0
		return
	var way := _parted.normalized()
	var by := _parted.length() - gap.dot(way)
	if by > 0.0:
		var shift := Vector3(way.x, 0.0, way.y) * by
		_still_eye += shift
		_still_at += shift
		_led += by


## Une racine franchie en tournant autour d'un grand corps ne fait pas bondir l'œil d'un mètre : il
## la voit venir, se rapproche avant elle, et ne reprend du champ que doucement.
func _go_round(eye: Vector3, target: Vector3, still: float) -> Vector3:
	var arm := super(eye, target, still) - target
	var length := arm.length()
	var goal := length
	# `_left` n'est posé que tant que le corps se repose.
	var pace := DEN_SETTLE if _left.is_finite() else -DEN_LEAVE
	for part: float in [0.5, 1.0]:
		# 1,5 : la pente la plus raide de `smoothstep`.
		var then := clampf(still + pace * 1.5 * ROUND_AHEAD * part, 0.0, 1.0)
		goal = minf(goal, (super(eye, target, then) - target).length())
	# Mené par le corps, l'œil a quitté la place qu'on savait bonne.
	var led := smoothstep(0.0, 0.3, _led)
	if led > 0.0:
		var held := minf(length, maxf(_arm_free(target, arm, length), _need() * 0.7))
		goal = minf(goal, lerpf(length, held, led))
	_went_round = true
	if _round_arm < 0.0:
		_round_arm = goal
	else:
		var rate := ROUND_IN if goal < _round_arm else ROUND_OUT
		_round_arm = lerpf(_round_arm, goal, _ease(rate, _step))
	var between := maxf(1.0 - smoothstep(0.7, 1.0, still), led) * smoothstep(0.0, 0.3, still)
	return target + arm * lerpf(1.0, _round_arm / maxf(length, 0.001), between)


## Corps posé d'un coup là où l'œil n'a pas de place derrière lui : la main commande du côté que
## l'image montre. Sinon l'œil, devant, ferait le tour du corps dès qu'il sort.
func _keep_off(eye: Vector3, target: Vector3, delta: float, fresh: bool) -> Vector3:
	_ahead = Vector3(_pace.x, 0.0, _pace.z) * DEN_AHEAD
	_ahead = _ahead.limit_length(_arm_free(target, _ahead, _ahead.length()))
	eye = super(eye, target, delta, fresh)
	if fresh and _swing != 0.0:
		yaw -= _swing
		_swing = 0.0
	return eye


## La place autour d'un corps qui marche se juge aussi là où il va : l'œil met du temps à tourner.
func _room_along(target: Vector3, way: Vector2, up: float) -> float:
	var free := super(target, way, up)
	if _ahead.length_squared() < 0.0025:
		return free
	return minf(free, super(target + _ahead, way, up))


## En quittant le gîte, l'œil rend peu à peu la place où il glissait : la rive la lâche d'un coup,
## et la vue d'un grand corps y saute d'un demi-mètre.
func _glide(eye: Vector3, target: Vector3, delta: float, fresh: bool) -> Vector3:
	# Parti avant la fin du fondu : la vue repart d'où il l'avait prise. Le regard a tourné depuis,
	# et la rive reprend l'œil derrière lui, d'un bond.
	if _left.is_finite() and not _settled and not _found and not fresh:
		_cradle = Basis(Vector3.UP, yaw + _peek).inverse() * _left
	return eye.lerp(super(eye, target, delta, fresh), smoothstep(0.0, 1.0, _nest))


func _above_grass(_eye: Vector3, _delta: float, _share: float, _fresh: bool) -> float:
	return 0.0


## Jamais sous l'eau d'un lac non plus, hors d'une plongée.
func _above_ground(eye: Vector3, sunk: float) -> Vector3:
	eye = super(eye, sunk)
	if lakes != null and sunk <= 0.0:
		eye.y = maxf(eye.y, lakes.level_at(Vector2(eye.x, eye.z)) + 0.2)
	return eye


## Entre le fond et la surface de cette eau-là, mer ou lac ; trop près du bord, l'œil revient vers
## le corps.
func _sunk_eye(eye: Vector3, target: Vector3) -> Vector3:
	for k in 10:
		if _level(eye) - _land.ground.height(eye.x, eye.z) > 0.55:
			break
		eye = eye.lerp(Vector3(target.x, eye.y, target.z), 0.35)
	var top := _level(eye) - 0.2
	var bed: float = _land.ground.height(eye.x, eye.z) + FLOOR_SUNK
	eye.y = clampf(minf(eye.y, target.y + 0.35), minf(bed, top), top)
	return eye


## L'œil ne reste pas à cheval sur la surface.
func _cross_surface(eye: Vector3, under: bool) -> Vector3:
	var level := _level(eye)
	if absf(eye.y - level) < 0.13 and level > _land.ground.height(eye.x, eye.z):
		eye.y = level + (-0.13 if under else 0.13)
	return eye


func _level(eye: Vector3) -> float:
	var sea: float = _land.water_level(eye.z)
	return sea if lakes == null else maxf(sea, lakes.level_at(Vector2(eye.x, eye.z)))
