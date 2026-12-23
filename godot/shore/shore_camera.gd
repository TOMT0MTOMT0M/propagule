extends RefCounted
## Seul maître du cadrage sur la rive : marche, course, nage, plongée, vol, repos et portée.
## La vue suit une ancre lissée du corps (ni le pas ni les secousses de l'animation), ne roule
## jamais, et fond d'un état à l'autre.

const Controls := preload("res://shore/controls.gd")
const Creature := preload("res://locomotion/creature.gd")
const Den := preload("res://shore/den.gd")
const Land := preload("res://shore/landscape_stage.gd")
const Contact := preload("res://shore/shore_contact.gd")

## Distance de repos, en longueurs de patte.
const REACH := 3.7
## Bornes de la molette, en parts du recul de repos : elles suivent la taille du corps.
const NEAREST := 0.75
const FARTHEST := 3.5
const AIM_SPEED := 2.6
const MOUSE_SPEED := 0.0028
const PITCH_REST := -0.16
## En vol : un peu au-dessus, pour voir où l'on va et le sol survolé.
const PITCH_FLIGHT := -0.24
## Secondes sans toucher au regard avant le recalage, puis durée de sa reprise.
const LOOK_HOLD := 1.5
const LOOK_EASE := 1.2
## Vitesse de recalage la plus vive, en radians par seconde.
const TURN_MOST := 2.4
## Au-delà, l'ancre ne glisse plus : le corps a été déplacé d'un coup.
const LEAP := 6.0
## Coup d'œil vers un chasseur vu hors cadre : écart laissé avec l'axe, écart au-delà duquel
## on ne tourne pas (un demi-tour désoriente), et vitesse la plus vive.
const FRAMED := 0.6
const GLANCE_MOST := 2.0
const GLANCE_SPEED := 1.3
## Regard par-dessus l'épaule vers un chasseur qui avertit ou charge : la vue seule tourne et
## se resserre, les commandes gardent `yaw`. Écart laissé entre le chasseur et l'axe (le corps
## du joueur ne le cache pas), vitesse, durée pendant laquelle la souris ne l'annule pas, part
## du champ gardée au plus serré, et part de la hauteur d'image que le chasseur doit prendre.
const PEEK_SIDE := 0.3
const PEEK_SPEED := 4.5
const PEEK_HOLD := 1.0
const PEEK_TIGHT := 0.6
const PEEK_SHARE := 0.16
## Marge au-dessus de sa tête, et place des pattes du joueur : parts de la demi-hauteur d'image
## (0,7 : à 85 % de la hauteur, au-dessus de l'invite).
const PEEK_TOP := 0.82
const PEEK_FEET := 0.7
## Au sprint, le chemin passe avant elle : seuils de retour et de départ (parts de l'allure la
## plus vive), durée du passage, sol montré devant le corps, part de la demi-largeur.
const DASH_PACE := Vector2(0.4, 0.5)
const DASH_TIME := 0.4
const DASH_AHEAD := 3.0
const DASH_EDGE := 0.8
## Cachée malgré l'œil levé : secondes avant de revenir au chemin, puis avant de se retourner.
const BLIND := Vector2(0.3, 0.8)
## Au plus haut pour voir par-dessus une crête (hauteur sur recul), et marge sur elle, en mètres.
const PEEK_STEEP := 0.7
const PEEK_CREST := 0.15
## Garde de l'œil au-dessus du sol (ou de la neige), à sec et sous l'eau, en mètres.
const FLOOR_DRY := 0.25
const FLOOR_SUNK := 0.15
## Les congères dépassent l'épaisseur moyenne de neige ; le manteau reste borné à 0,5 m.
const SNOW_DRIFT := 1.3
## Obstacles (pierres, ruines, troncs) : hauteur supposée et rayon de l'œil.
const SOLID_HIGH := 1.5
const EYE_GIRTH := 0.2
## Pente la plus raide de l'œil vers le corps quand un obstacle le lève (hauteur sur recul) :
## au-delà, l'image devient un plan où l'horizon et la créature se perdent.
const STEEPEST := 0.75
## Obstacle collé derrière le corps : l'œil passe à côté. Écarts essayés, puis part du bras libre
## sous laquelle on préfère tourner que se rapprocher.
const BESIDE := [0.35, 0.7, 1.05, 1.5]
const SNUG := 0.6
## Mottes à creuser et plantes : rayon et hauteur de ce qui bouche la vue, en mètres.
const HEAP := Vector2(0.5, 0.5)
const PLANT_LEAST := 0.22
const PLANT_CASE := 2.0
## Hanche au-delà de laquelle un corps se voit toujours par-dessus elles.
const PLANT_HIP := 0.3
## Marge de l'œil sur les pointes des brins.
const OVER_GRASS := 0.1
## Gîte, en mètres autour de `den.place` : demi-largeur de l'entrée, garde entre l'œil et les
## parois ou le plafond (lus par `den_room.gd`), recul essayé au plus ; puis où doit être le
## corps pour qu'on resserre.
const DEN_DOOR := 1.0
const DEN_GIRTH := 0.24
const DEN_FAR := 3.0
const DEN_BESIDE := 0.14
## Vitesse du rapprochement : assez douce pour qu'une racine franchie ne fasse pas un saut.
const DEN_PULL := 6.0
const DEN_BODY := 1.9
const DEN_STEP := 2.6
## Marge entre l'œil et le bout du corps au gîte, en mètres.
const DEN_SKIN := 0.3
## Champ gagné au gîte en mouvement, en degrés : l'œil y est près du corps.
const DEN_WIDER := 10.0
## Champ gagné quand l'œil est posé au fond du gîte : le corps, les parois et l'entrée ensemble.
const DEN_INSIDE := 20.0
## Immobile au gîte : attente avant le cadrage posé, main sur la caméra trop récente pour le
## prendre, puis seuils de départ et de reprise (distincts : pas d'aller-retour).
const REST_AFTER := 0.6
const REST_LOOK := 2.0
const REST_STILL := 0.2
const REST_LEAVE := 0.45
## Au gîte : vitesse à laquelle l'œil rejoint sa place (par seconde), tour du corps au plus
## (radians par seconde), prise du cadrage posé et retour derrière le corps.
const DEN_GLIDE := 8.0
const DEN_TURN := 2.4
const DEN_SETTLE := 0.32
const DEN_LEAVE := 0.7

var yaw := 0.0
var pitch := PITCH_REST
## Recul au sol, en mètres ; la molette le règle.
var reach := 5.0

var _land: Land
var _den: Den
var _fov := 0.0
var _span := 0.0
var _looked := 99.0
## Ce qu'il reste à tourner, en radians, positif à droite.
var _glance := 0.0
## Regard vers le chasseur : angle ajouté à la vue, secondes restantes, âge, poids (0 à 1),
## place et hauteur du chasseur, champ voulu.
var _peek := 0.0
var _peek_left := 0.0
var _peek_age := 0.0
var _peek_in := 0.0
var _peek_at := Vector3.ZERO
var _peek_tall := 1.0
var _peek_fov := 0.0
var _peek_side := 0.0
var _peek_over := 0.0
## Sprint en cours, menace hors de portée du cadre, menace cachée ; passage de l'une à l'autre vue.
var _dashing := false
var _fits := true
var _blind := false
var _masked := 0.0
var _yield := 0.0
## La main a repris la vue : ce regard-là ne revient pas avant le prochain `peek`.
var _peek_dropped := false
## Ancre lissée et vitesse estimée du corps.
var _anchor := Vector3.INF
var _last := Vector3.ZERO
var _pace := Vector3.ZERO
var _lead := Vector3.ZERO
## Parts fondues : vol, vitesse, sous l'eau, recalage, cadrage fixe.
var _soar := 0.0
var _rush := 0.0
var _sunk := 0.0
var _borne := 0.0
var _still := 0.0
var _rise := 0.0
## Corrections d'obstacle, lissées.
var _pull := 0.0
var _lift := 0.0
## Détour à côté d'un obstacle collé au corps, en radians, et hauteur gagnée sur l'herbe.
var _veer := 0.0
var _tiptoe := 0.0
## Recul de repos de ce corps, et plantes basses rangées par case : Vector4(x, z, rayon, dessus).
var _base := 5.0
var _girth := EYE_GIRTH
var _low := false
var _plants := {}
var _dip := Vector3.ZERO
## Part du cadrage de gîte (0 à 1) et rapprochement lissé entre ses parois.
var _nest := 0.0
var _tuck := 0.0
## Détour de l'œil autour du corps quand la paroi est trop proche derrière lui, en radians.
var _swing := 0.0
## Place de l'œil au gîte autour du corps, dans le repère du regard, lissée.
var _cradle := Vector3.INF
## D'où l'œil est parti vers le cadrage posé, autour du corps, et la vue qu'il avait.
var _left := Vector3.INF
var _left_view := Basis.IDENTITY
## Plus petite distance entre l'œil et la cible au gîte, tirée de la longueur du corps.
var _clearance := 0.6
## Durée d'immobilité au gîte, et cadrage posé pris.
var _idle := 0.0
var _settled := false
var _still_eye := Vector3.ZERO
var _still_at := Vector3.ZERO


func _init(land: Land, den: Den) -> void:
	_land = land
	_den = den
	_fov = land.walker.camera.fov


## Règle les distances sur la taille de ce corps.
func fit(body: Creature) -> void:
	reach = float(body.body.capabilities()["leg_length"]) * REACH
	_base = reach
	_girth = clampf(reach * 0.1, 0.08, EYE_GIRTH)
	_low = body.plan.hip_height < PLANT_HIP
	_span = body.span()
	var half := 0.0
	for bone in body.plan.bones:
		half = maxf(half, absf(bone.head.z) + bone.radius_head)
		half = maxf(half, absf(bone.tail.z) + bone.radius_tail)
	_clearance = half + DEN_SKIN


## La prochaine image se pose d'un coup, sans glisser depuis l'ancienne place.
func snap() -> void:
	_anchor = Vector3.INF


func face(heading: float) -> void:
	yaw = heading + PI
	pitch = PITCH_REST
	snap()


func zoom(step: float) -> void:
	reach = clampf(reach * step, _base * NEAREST, _base * FARTHEST)
	_idle = -REST_LOOK
	_settled = false


## `angle` : côté du chasseur, 0 devant, positif à droite. La main sur le regard l'emporte.
func glance(angle: float) -> void:
	var off := absf(angle)
	if off > FRAMED + 0.2 and off <= GLANCE_MOST and _looked > LOOK_HOLD:
		_glance = signf(angle) * (off - FRAMED)


## Tourne la vue vers le chasseur pendant `seconds` ; `peek_at` dit où il est, à chaque image.
func peek(seconds: float) -> void:
	_peek_left = seconds
	_peek_age = 0.0
	_peek_dropped = false


## `hunting` : elle avertit ou charge encore, le regard dure autant qu'elle.
func peek_at(at: Vector2, tall: float, hunting := false) -> void:
	_peek_at = Vector3(at.x, _land.ground.height(at.x, at.y) + tall * 0.5, at.y)
	_peek_tall = tall
	if hunting and not _peek_dropped and _peek_age > 0.0:
		_peek_left = maxf(_peek_left, 0.3)


## Souris ou stick : la main reprend la vue, passé le temps de voir la menace.
func _drop_peek() -> void:
	_looked = 0.0
	if _peek_age > PEEK_HOLD:
		_peek_left = 0.0
		_peek_dropped = true


## Lacet de ce que l'image montre (regard vers le chasseur compris) ; `yaw` reste celui des
## commandes.
func seen_yaw() -> float:
	return yaw + _peek


func look_mouse(move: Vector2) -> void:
	_drop_peek()
	var turn := MOUSE_SPEED * float(Controls.option("look_mouse_x", 1.0))
	var tilt := MOUSE_SPEED * 0.8 * float(Controls.option("look_mouse_y", 1.0))
	if Controls.option("invert_y_mouse", false):
		tilt = -tilt
	yaw -= move.x * turn
	_tilt(-move.y * tilt)


func look_pad(delta: float) -> void:
	var look := Controls.stick("look_left", "look_right", "look_up", "look_down", "dead_look", 2.0)
	if look == Vector2.ZERO:
		return
	_drop_peek()
	var turn := AIM_SPEED * float(Controls.option("look_pad_x", 1.0))
	var tilt := AIM_SPEED * 0.7 * float(Controls.option("look_pad_y", 1.0))
	if Controls.option("invert_x_pad", false):
		turn = -turn
	if Controls.option("invert_y_pad", false):
		tilt = -tilt
	yaw -= look.x * turn * delta
	_tilt(-look.y * tilt * delta)


## Une image. `brooding` : les trois petits devant le gîte ; `jolt` : secousse, de 0 à 1.
func follow(
	delta: float,
	player: Creature,
	resting: bool,
	brooding: bool,
	autopilot: bool,
	clock: float,
	jolt: float
) -> void:
	var camera: Camera3D = _land.walker.camera
	var able := player.motor
	var body := _stance(player)
	_land.walker.global_position = Vector3(body.x, _land.ground.height(body.x, body.z), body.z)
	var fresh := not _anchor.is_finite() or _anchor.distance_to(body) > LEAP
	_rest_at_den(delta, player, fresh)
	_blend(delta, player, resting or brooding or _settled, fresh)
	_track(delta, body, fresh)
	_recentre(delta, player, autopilot)
	_turn_to_glance(delta, player)
	_turn_to_peek(delta, player, fresh)
	_settle_in(delta, player, body, fresh)
	# La main commandera depuis le côté que l'image montre : rien ne s'inverse à la reprise.
	if (resting or _settled) and _looked > REST_LOOK and _still > 0.0:
		var side := Vector2(_still_eye.x - body.x, _still_eye.z - body.z)
		# Sans à-coup : le regard ne tourne qu'à mesure que le cadrage posé s'installe.
		var pace := 3.0 * smoothstep(0.0, 0.8, _still)
		yaw = lerp_angle(yaw, atan2(side.x, side.y), _ease(pace, delta))
		pitch = lerpf(pitch, PITCH_REST, _ease(pace, delta))

	var hip := player.plan.hip_height
	var soar := smoothstep(0.0, 1.0, _soar)
	var sunk := smoothstep(0.0, 1.0, _sunk)
	var ahead := Vector3(sin(able.heading), 0.0, cos(able.heading))
	_lead = ahead if fresh else _lead.lerp(ahead, _ease(3.0, delta))
	# En virage, le regard ne devance plus le corps : sinon il glisse vers un coin de l'image.
	var lined := clampf(cos(angle_difference(yaw, able.heading + PI)), 0.0, 1.0)
	var target := (
		_anchor + Vector3.UP * hip * 0.75 + _lead * soar * lined * lined * (0.8 + 1.2 * _rush)
	)
	var turn := Basis.from_euler(Vector3(pitch, yaw + _peek, 0.0))
	# En vol, le recul suit l'envergure et la vitesse, sans dépasser une borne.
	var far := clampf(
		_span * 1.3 + _span * 0.45 * _rush, reach * 1.5, maxf(reach * 2.6, _span * 1.8)
	)
	var back := lerpf(reach, far, soar)
	back = lerpf(back, maxf(reach * 1.15, _span * 0.6), sunk)
	back = lerpf(back, minf(back, maxf(hip * 4.0, 2.2)), _nest)
	var watch := smoothstep(0.0, 1.0, _peek_in)
	# Champ resserré, œil reculé d'autant : elle grandit, le corps garde sa part de l'image.
	if watch > 0.0:
		var narrow := tan(deg_to_rad(_fov) * 0.5) / tan(deg_to_rad(_peek_fov) * 0.5)
		back *= lerpf(1.0, narrow * 1.1, watch * (1.0 - smoothstep(0.0, 1.0, _yield)))
	var aside := 0.25 * hip * (1.0 - soar)
	var eye := target + turn * Vector3(aside, 0.25 * hip + 0.05 * far * soar, back)
	var free := eye
	eye.y += _above_grass(eye, delta, (1.0 - soar) * (1.0 - sunk) * (1.0 - _nest), fresh)

	# Sous la surface : l'œil reste dans le lit, entre le fond et l'eau.
	var dip := _sunk_eye(eye, target) - eye if _sunk > 0.0 else Vector3.ZERO
	_dip = dip if fresh or _sunk <= 0.0 else _dip.lerp(dip, _ease(6.0, delta))
	eye += _dip * sunk
	eye = _clear(eye, target, delta, sunk, hip, fresh)
	eye = _over_crest(eye, target, delta, watch, fresh)
	eye = _tuck_in(eye, target, delta, fresh)
	eye = _keep_off(eye, target, delta, fresh)
	eye = _glide(eye, target, delta, fresh)

	# Ce que les obstacles ont déplacé, le regard le rattrape ; l'horizon reste droit.
	var meant := (target - free).normalized()
	var got := (target - eye).normalized()
	var view := turn
	if _nest > 0.0:
		# Le tour du corps d'abord, à plat : passé un demi-tour, l'axe le plus court bascule.
		var around := angle_difference(atan2(meant.x, meant.z), atan2(got.x, got.z))
		view = Basis(Vector3.UP, around) * view
		meant = meant.rotated(Vector3.UP, around)
		turn = view
	if meant.dot(got) < 0.9999:
		view = Basis(Quaternion(meant, got)) * turn
	view = Basis.looking_at(-view.z)

	_frame_still(delta, player, brooding, resting, fresh)
	var still := smoothstep(0.0, 1.0, _still)
	if still > 0.0 and not brooding and _nest > 0.0:
		# Le départ est figé : le regard qui tourne en même temps doublerait la vitesse.
		if not _settled and not resting:
			_left = Vector3.INF
		elif not _left.is_finite():
			_left = eye - target
			_left_view = view
		if _left.is_finite():
			eye = target + _left
			view = _left_view
		var bent := _go_round(eye, target, still)
		var aim := Basis.looking_at(target.lerp(_still_at, still) - bent)
		var lean := Basis.looking_at(target - eye).inverse() * view
		view = Basis.looking_at(-(aim * lean.slerp(Basis.IDENTITY, still)).z)
		eye = bent
	elif still > 0.0:
		var fixed := Basis.looking_at(_still_at - _still_eye)
		view = view.slerp(fixed, still)
		eye = eye.lerp(_still_eye, still)
		eye = _spare_body(eye, target)
	else:
		_left = Vector3.INF

	eye = _cross_surface(eye, able.under)
	var shake := Vector3(sin(clock * 71.0), sin(clock * 83.0), 0.0) * 0.05 * jolt * jolt
	camera.fov = _fov + soar * (1.0 - still) * (3.0 + 11.0 * _rush)
	camera.fov += lerpf(DEN_WIDER * _nest, 0.0 if brooding else DEN_INSIDE * _nest, still)
	if watch > 0.0:
		# Un petit corps vu de haut est loin sous elle : le champ s'ouvre assez pour les deux.
		var given := smoothstep(0.0, 1.0, _yield)
		var out := Vector3(eye.x - body.x, 0.0, eye.z - body.z).normalized()
		var low := _slope(body + (out + Vector3.DOWN) * hip - eye)
		var high := _slope(_peek_at + Vector3.UP * _peek_tall * 0.6 - eye)
		var both := rad_to_deg(high - low) / ((PEEK_TOP + PEEK_FEET) * 0.48)
		var held := clampf(both, _peek_fov, maxf(_fov, _peek_fov))
		camera.fov = lerpf(camera.fov, lerpf(held, _fov, given), watch)
		view = _hold_both(view, Vector2(high, low), camera.fov, watch, given)
	# Plancher final, après tout le reste : rien ne doit déplacer l'œil après lui.
	camera.global_transform = Transform3D(view, _above_ground(eye + view * shake, sunk))


## Vers le cadrage posé en tournant autour du corps, jamais au travers ni dans une paroi.
func _go_round(eye: Vector3, target: Vector3, still: float) -> Vector3:
	var from := eye - target
	var to := _still_eye - target
	var turn := lerp_angle(atan2(from.x, from.z), atan2(to.x, to.z), still)
	var far := lerpf(Vector2(from.x, from.z).length(), Vector2(to.x, to.z).length(), still)
	var arm := Vector3(sin(turn) * far, lerpf(from.y, to.y, still), cos(turn) * far)
	# Aux deux bouts, la place est déjà connue bonne : la retenue ne joue qu'entre les deux.
	var length := arm.length()
	var held := minf(length, maxf(_arm_free(target, arm, length), _need() * 0.7))
	var between := smoothstep(0.0, 0.3, still) * (1.0 - smoothstep(0.7, 1.0, still))
	return target + arm * lerpf(1.0, held / maxf(length, 0.001), between)


func _ease(rate: float, delta: float) -> float:
	return 1.0 - exp(-rate * delta)


func _tilt(by: float) -> void:
	pitch = clampf(pitch + by, -1.1, 0.4)


func _blend(delta: float, player: Creature, still: bool, fresh: bool) -> void:
	var able := player.motor
	var aloft := 1.0 if able.flying else (0.3 if able.air == Creature.Motor.Air.FLIGHT else 0.0)
	var under := 1.0 if able.under else 0.0
	var borne := 1.0 if able.flying or able.under else 0.0
	var pace := clampf((maxf(able.airspeed, 0.0) - 6.0) / 8.0, 0.0, 1.0) if able.flying else 0.0
	if fresh:
		_soar = aloft
		_sunk = under
		_borne = borne
		_still = 1.0 if still else 0.0
		_rush = pace
		_rise = able.rise
		return
	_soar = move_toward(_soar, aloft, delta * 1.4)
	_sunk = move_toward(_sunk, under, delta * 2.2)
	_borne = move_toward(_borne, borne, delta * 1.5)
	var pull := 1.3 if _nest <= 0.0 else (DEN_SETTLE if still else DEN_LEAVE)
	_still = move_toward(_still, 1.0 if still else 0.0, delta * pull)
	_rush = lerpf(_rush, pace, _ease(1.2, delta))
	_rise = lerpf(_rise, able.rise, _ease(3.0, delta))


## L'ancre suit sans retard une allure régulière, et avale les à-coups.
func _track(delta: float, body: Vector3, fresh: bool) -> void:
	if fresh or delta <= 0.0:
		_anchor = body
		_last = body
		_pace = Vector3.ZERO
		return
	_pace = _pace.lerp((body - _last) / delta, _ease(5.0, delta))
	_last = body
	# Au sol, la vitesse verticale n'est que le pas : on ne la prolonge pas.
	_anchor += Vector3(_pace.x, _pace.y * _soar, _pace.z) * delta
	var flat := _ease(10.0, delta)
	_anchor.x = lerpf(_anchor.x, body.x, flat)
	_anchor.z = lerpf(_anchor.z, body.z, flat)
	_anchor.y = lerpf(_anchor.y, body.y, _ease(7.0, delta))


## En vol et en plongée, la vue revient derrière le corps quand la main a lâché le regard.
func _recentre(delta: float, player: Creature, autopilot: bool) -> void:
	_looked += delta
	var able := player.motor
	var idle := 1.0 if autopilot else clampf((_looked - LOOK_HOLD) / LOOK_EASE, 0.0, 1.0)
	var behind := able.heading + PI
	var wish := player.wish
	# Pousser vers soi fait faire demi-tour au corps : la vue ne le poursuit pas en rond.
	var toward := wish.length() > 0.2 and wish.dot(Vector2(-sin(yaw), -cos(yaw))) < -0.5
	if _borne > 0.0:
		var hold := idle * _borne
		if not toward:
			var gap := angle_difference(yaw, behind)
			yaw += clampf(gap * 3.0, -TURN_MOST, TURN_MOST) * delta * hold
		var slope := PITCH_FLIGHT + clampf(_rise * 0.04, -0.5, 0.1)
		if able.under:
			slope = -0.05 + able.pitch * 0.4
		pitch = lerpf(pitch, slope, _ease(1.6, delta) * hold)
		return
	if _soar > 0.0:
		pitch = lerpf(pitch, PITCH_REST, _ease(2.0, delta) * idle)
	if autopilot and wish != Vector2.ZERO:
		yaw = lerp_angle(yaw, behind, _ease(1.6, delta))


## Regard vers le chasseur qui avertit ou charge, puis retour ; jamais en vol ni en plongée.
func _turn_to_peek(delta: float, player: Creature, fresh: bool) -> void:
	var able := player.motor
	var grounded := _borne <= 0.0 and able.air != Creature.Motor.Air.FLIGHT
	if fresh or _still > 0.0 or not grounded:
		_peek_left = 0.0
	var goal := 0.0
	var way := Vector2(_peek_at.x - _anchor.x, _peek_at.z - _anchor.z)
	if _peek_left > 0.0 and way.length() > 0.5:
		var first := _peek_in <= 0.0
		_peek_left -= delta
		_peek_age += delta
		var gap := angle_difference(yaw, atan2(-way.x, -way.y))
		var half := atan(_peek_tall / PEEK_SHARE * 0.5 / way.length())
		var wide := clampf(rad_to_deg(half * 2.0), _fov * PEEK_TIGHT, _fov)
		# Le champ pris de loin tient : c'est en approchant qu'elle grandit.
		_peek_fov = wide if first else minf(_peek_fov, wide)
		# Le côté pris au départ tient : la vue ne passe pas d'une épaule à l'autre en route.
		if first:
			_peek_side = signf(gap) if gap != 0.0 else 1.0
			_blind = false
			_yield = 0.0
		goal = _yield_to_path(delta, able, gap, gap - _peek_side * PEEK_SIDE)
		_peek_in = minf(_peek_in + delta * 2.5, 1.0)
	else:
		_peek_left = 0.0
		_peek_in = maxf(_peek_in - delta * 2.0, 0.0)
	if fresh:
		_peek = 0.0
		_peek_in = 0.0
	var step := angle_difference(_peek, goal)
	_peek += clampf(step * _ease(7.0, delta), -PEEK_SPEED * delta, PEEK_SPEED * delta)
	_peek = wrapf(_peek, -PI, PI)


## Au sprint, ou si une crête la cache, la vue revient au chemin ; elle reste à l'image si les deux
## y tiennent. `gap` : elle, `goal` : le regard vers elle, en écarts à `yaw`.
func _yield_to_path(delta: float, able: Creature.Motor, gap: float, goal: float) -> float:
	var pace := able.speed / maxf(able.top_speed, 0.1)
	_dashing = pace > (DASH_PACE.x if _dashing else DASH_PACE.y)
	var most := _path_most()
	var along := angle_difference(yaw, able.heading + PI)
	var room := most + (0.7 if _fits else 0.55)
	_fits = absf(angle_difference(along, gap)) < room
	_yield = move_toward(_yield, 1.0 if _dashing or _blind else 0.0, delta / DASH_TIME)
	var other := goal if _fits and not _blind else 0.0
	if _dashing or not _blind:
		other = along + clampf(angle_difference(along, other), -most, most)
	return lerp_angle(goal, other, smoothstep(0.0, 1.0, _yield))


## Écart le plus grand entre la vue et la course qui laisse à l'image le sol où l'on va.
func _path_most() -> float:
	var arm := reach * (1.0 - _pull)
	var size: Vector2 = _land.walker.camera.get_viewport().get_visible_rect().size
	var side := tan(deg_to_rad(_fov) * 0.5) * size.aspect() * DASH_EDGE
	var most := 1.45
	while most > 0.0 and DASH_AHEAD * sin(most) > side * (arm + DASH_AHEAD * cos(most)):
		most -= 0.05
	return maxf(most, 0.0)


## Une crête ou un bloc cache la menace : l'œil monte juste assez pour voir par-dessus.
func _over_crest(eye: Vector3, target: Vector3, delta: float, watch: float, fresh: bool) -> Vector3:
	var need := 0.0
	if watch > 0.0:
		var flat := Vector2(eye.x - target.x, eye.z - target.z).length()
		var most := maxf(target.y + flat * PEEK_STEEP - eye.y, 0.0)
		if _blind:
			# Jugé du dessus du corps, pas de l'œil : la vue rendue ne décide pas de son retour.
			var clear := _crest(target + Vector3.UP * flat * PEEK_STEEP) <= 0.0
			_masked = _masked + delta if clear else 0.0
			_blind = _masked < BLIND.y
		else:
			need = _crest(eye)
			_masked = _masked + delta if need > most + 0.05 and _yield <= 0.0 else 0.0
			_blind = _masked > BLIND.x
		need = minf(need, most) * (1.0 - smoothstep(0.0, 1.0, _yield))
	_peek_over = (
		need if fresh else lerpf(_peek_over, need, _ease(9.0 if need > _peek_over else 1.5, delta))
	)
	return eye + Vector3.UP * _peek_over * watch


## Hauteur qui manque à cet œil pour voir la tête de la menace.
func _crest(eye: Vector3) -> float:
	var need := 0.0
	var head := _peek_at + Vector3.UP * _peek_tall * 0.2
	for k in range(1, 23):
		var part := k / 25.0
		var spot := eye.lerp(head, part)
		var top := maxf(_land.ground.height(spot.x, spot.z), _cap(spot)) + PEEK_CREST
		need = maxf(need, (top - spot.y) / (1.0 - part))
	return need


func _slope(way: Vector3) -> float:
	return atan2(way.y, Vector2(way.x, way.z).length())


## Hausse et baisse le regard : sa tête à l'image tant que la vue est à elle, et d'abord les
## pattes du joueur, toujours au-dessus de l'invite.
func _hold_both(view: Basis, ends: Vector2, fov: float, watch: float, given: float) -> Basis:
	var tall := tan(deg_to_rad(fov) * 0.5)
	var now := asin(clampf(-view.z.y, -1.0, 1.0))
	var goal := lerpf(maxf(now, ends.x - atan(tall * PEEK_TOP)), now, given)
	goal = minf(goal, ends.y + atan(tall * PEEK_FEET))
	return Basis(view.x, (goal - now) * watch) * view


## Glisse vers le chasseur aperçu ; jamais en vol ni en plongée.
func _turn_to_glance(delta: float, player: Creature) -> void:
	var able := player.motor
	var grounded := _borne <= 0.0 and able.air != Creature.Motor.Air.FLIGHT
	if _looked <= LOOK_HOLD or _still > 0.0 or not grounded:
		_glance = 0.0
	if _glance == 0.0:
		return
	var step := clampf(_glance * _ease(2.5, delta), -GLANCE_SPEED * delta, GLANCE_SPEED * delta)
	yaw -= step
	_glance = 0.0 if absf(_glance) < 0.02 else _glance - step


## Où est le corps. Jamais plus bas que le relief à sec : pris sous le sol, il enverrait l'œil à la
## verticale, des mètres plus haut.
func _stance(player: Creature) -> Vector3:
	var able := player.motor
	var at := Vector3(able.position.x, player.rig.pose[0].origin.y, able.position.y)
	if not (able.under or able.swimming):
		at.y = maxf(at.y, _land.ground.height(at.x, at.z) + player.plan.hip_height * 0.3)
	return at


## De combien monter pour que l'œil passe les pointes de l'herbe où il se trouve ; un grand corps
## y est déjà.
func _above_grass(eye: Vector3, delta: float, share: float, fresh: bool) -> float:
	var goal := 0.0
	if share > 0.0:
		var tall := Contact.grass_height(_land, Vector2(eye.x, eye.z))
		if tall > 0.0:
			var tips: float = _land.ground.height(eye.x, eye.z) + tall + OVER_GRASS
			goal = clampf(tips - eye.y, 0.0, _base * 0.3) * share
	_tiptoe = goal if fresh else lerpf(_tiptoe, goal, _ease(2.0, delta))
	return _tiptoe


## Obstacles, talus et houppiers : on se rapproche, on passe à côté ou un peu au-dessus, vite ; on
## revient doucement.
func _clear(
	eye: Vector3, target: Vector3, delta: float, sunk: float, hip: float, fresh: bool
) -> Vector3:
	# Dans le gîte, les parois sont l'affaire de `_tuck_in` : monter par-dessus percerait le toit.
	var solids := sunk < 1.0 and _nest < 0.5
	# Jamais plus près que le corps lui-même.
	var closest := minf(maxf(hip * 1.6, 0.6) / maxf(target.distance_to(eye), 0.001), 1.0)
	var near := 1.0
	var veer := 0.0
	if solids:
		near = _open_part(target, eye)
		if near < SNUG or _veer != 0.0:
			veer = _way_beside(target, eye, near)
	_veer = veer if fresh else lerpf(_veer, veer, _ease(5.0 if veer != 0.0 else 2.0, delta))
	if veer == 0.0 and absf(_veer) < 0.01:
		_veer = 0.0
	if _veer != 0.0:
		eye = target + (eye - target).rotated(Vector3.UP, _veer)
		near = _open_part(target, eye)
	near = maxf(near, closest)
	for k in 6:
		var spot := target.lerp(eye, near)
		# Au milieu d'un houppier, ou derrière un talus trop haut pour le survoler.
		var steep := _rise_over(target, spot) > 0.3 * spot.distance_to(target)
		if not steep and _land.crown_push(spot, 0.2) == Vector2.ZERO:
			break
		near = maxf(near * 0.82, closest)
	var pull := (1.0 - near) * (1.0 - sunk)
	_pull = pull if fresh else lerpf(_pull, pull, _ease(14.0 if pull > _pull else 1.8, delta))
	eye = eye.lerp(target, _pull)
	var lift := _rise_over(target, eye)
	if solids:
		# Encore dedans : par-dessus, si c'est assez bas.
		lift = maxf(lift, _cap(eye) + _girth - eye.y)
	var flat := Vector2(eye.x - target.x, eye.z - target.z).length()
	lift = clampf(lift, 0.0, maxf(target.y + flat * STEEPEST - eye.y, 0.0)) * (1.0 - sunk)
	_lift = lift if fresh else lerpf(_lift, lift, _ease(10.0 if lift > _lift else 2.0, delta))
	eye.y += _lift
	# Planchers fermes : jamais dans le sol, ni sous l'eau hors d'une plongée.
	eye = _above_ground(eye, sunk)
	var dry: float = _land.water_level(eye.z) + 0.2
	if sunk <= 0.0:
		eye.y = maxf(eye.y, dry)
	return eye


## Part du bras libre depuis le corps, 1 si rien ne le coupe.
func _open_part(target: Vector3, eye: Vector3) -> float:
	# Pas tout contre le corps : ce qu'il frôle ne le cache pas.
	for k in range(2, 9):
		var spot := target.lerp(eye, k / 8.0)
		if spot.y < _cap(spot):
			return (k - 1) / 8.0
	return 1.0


## Le plus petit détour dont le bras est libre, du côté déjà pris d'abord ; 0 : tout droit.
func _way_beside(target: Vector3, eye: Vector3, ahead: float) -> float:
	# Revenir tout droit demande plus de place que d'en partir.
	if ahead >= (1.0 if _veer != 0.0 else SNUG):
		return 0.0
	var side := 1.0 if _veer >= 0.0 else -1.0
	var best := 0.0
	var most := maxf(ahead, SNUG)
	for turn: float in BESIDE:
		for way: float in [side * turn, -side * turn]:
			var free := _open_part(target, target + (eye - target).rotated(Vector3.UP, way))
			if free >= 1.0:
				return way
			if free > most:
				most = free
				best = way
	return best


## Le dessus de ce qui bouche la vue en ce point du plan ; -INF s'il n'y a rien.
func _cap(spot: Vector3) -> float:
	var flat := Vector2(spot.x, spot.z)
	var top := _cap_soft(flat) if _low else -INF
	if _land.clear_of(flat, _girth) == flat:
		return top
	var known := -INF
	for solid: RefCounted in _land.solids_by(flat, _girth):
		known = maxf(known, solid.top)
	# Une emprise du gîte n'a pas de hauteur connue.
	if known == -INF:
		known = _land.ground.height(flat.x, flat.y) + SOLID_HIGH
	return maxf(top, known)


## Mottes et plantes : rien n'y arrête un corps, mais un petit corps disparaît derrière.
func _cap_soft(flat: Vector2) -> float:
	var top := -INF
	var stage := _land.get_parent()
	var mounds: Variant = stage.get("_mounds") if stage != null else null
	if mounds is Node3D:
		var places: PackedVector2Array = mounds.places
		for i in places.size():
			if places[i].distance_to(flat) < HEAP.x + 0.05 and not mounds.done.has(i):
				top = maxf(top, _land.ground.height(flat.x, flat.y) + HEAP.y)
	if _plants.is_empty():
		_file_plants()
	for plant: Vector4 in _plants.get(Vector2i((flat / PLANT_CASE).floor()), []):
		if Vector2(plant.x, plant.y).distance_to(flat) < plant.z:
			top = maxf(top, plant.w)
	return top


## Les touffes du sous-bois assez hautes pour cacher un petit corps, rangées une fois.
func _file_plants() -> void:
	_plants[Vector2i(1 << 20, 0)] = []
	for node in _land.undergrowth.get_children():
		var plant := node as MeshInstance3D
		if plant == null or not plant.visible or plant.mesh == null:
			continue
		var box := plant.transform * plant.mesh.get_aabb()
		var wide := minf(box.size.x, box.size.z) * 0.3
		if box.size.y < PLANT_LEAST or wide < 0.06 or wide > 0.6:
			continue
		var mid := box.get_center()
		var kept := Vector4(mid.x, mid.z, wide, box.position.y + box.size.y * 0.7)
		var reach := Vector2.ONE * wide
		var low := Vector2i(((Vector2(mid.x, mid.z) - reach) / PLANT_CASE).floor())
		var high := Vector2i(((Vector2(mid.x, mid.z) + reach) / PLANT_CASE).floor())
		for x in range(low.x, high.x + 1):
			for y in range(low.y, high.y + 1):
				_plants.get_or_add(Vector2i(x, y), []).append(kept)


## Remonte l'œil au-dessus du sol, ou de la neige qui le couvre.
func _above_ground(eye: Vector3, sunk: float) -> Vector3:
	var floor_y: float = _land.ground.height(eye.x, eye.z)
	if sunk <= 0.0 and _land.weather != null and _land.weather.sky != null:
		var depth: float = _land.weather.sky.director.state.snow_depth
		var dry := smoothstep(0.02, 0.2, floor_y - float(_land.water_level(eye.z)))
		floor_y += minf(depth * SNOW_DRIFT, 0.5) * dry
	eye.y = maxf(eye.y, floor_y + lerpf(FLOOR_DRY, FLOOR_SUNK, sunk))
	return eye


## Le cadrage serré s'installe quand le corps est entre les parois ou sur le seuil.
func _settle_in(delta: float, player: Creature, body: Vector3, fresh: bool) -> void:
	var home := (
		not player.motor.flying
		and body.y - _den.position.y < 2.0
		and _in_den(body, DEN_BODY, DEN_STEP)
	)
	var goal := 1.0 if home else 0.0
	_nest = goal if fresh else move_toward(_nest, goal, delta * 2.5)


## Dans le disque intérieur du gîte, ou dans le couloir de son entrée.
func _in_den(at: Vector3, room: float, front: float) -> bool:
	var local := Vector2(at.x, at.z) - _den.place
	if local.length() <= room:
		return true
	var along := local.dot(_den.mouth)
	return along > 0.0 and along <= front and absf(local.dot(_den.mouth.orthogonal())) <= DEN_DOOR


## Immobile au gîte, la main loin de la caméra : on prend le cadrage posé du sommeil. Le
## moindre pas ou regard le rend.
func _rest_at_den(delta: float, player: Creature, fresh: bool) -> void:
	var able := player.motor
	var limit := REST_LEAVE if _settled else REST_STILL
	var quiet := (
		not fresh
		and _nest >= 1.0
		and _peek_left <= 0.0
		and _looked > (0.1 if _settled else REST_LOOK)
		and player.wish.length() < limit
		and able.speed < limit
	)
	_idle = minf(_idle + delta, REST_AFTER) if quiet else minf(_idle, 0.0)
	# La place de l'œil se cherche pendant l'attente, quelques-unes par image.
	var found := quiet and _find_inside()
	_settled = quiet and _idle >= REST_AFTER and found


## Cherche le cadrage de l'intérieur ; vrai quand il est trouvé.
func _find_inside(whole := false) -> bool:
	var heart := _anchor + Vector3.UP * 0.25 - _den.position
	return _den.room.seek(heart, _clearance, _fov + DEN_INSIDE, whole)


## Au gîte, l'œil ne passe ni les parois ni le toit : il se rapproche du corps.
func _tuck_in(eye: Vector3, target: Vector3, delta: float, fresh: bool) -> Vector3:
	if _nest <= 0.0:
		_tuck = 0.0
		return eye
	var held := eye
	held.y = minf(held.y, target.y + _roof(target))
	var arm := target.distance_to(held)
	# Trois rayons : une grosse racine de travers ne doit pas passer entre l'œil et le corps.
	var beside := (held - target).cross(Vector3.UP).normalized() * DEN_BESIDE
	var free := arm
	for off: Vector3 in [Vector3.ZERO, beside, -beside]:
		free = minf(free, _arm_free(target, held + off - target, arm))
	var pull := 1.0 - free / maxf(arm, 0.001)
	_tuck = pull if fresh else lerpf(_tuck, pull, _ease(DEN_PULL if pull > _tuck else 1.8, delta))
	held = held.lerp(target, _tuck)
	return eye.lerp(held, smoothstep(0.0, 1.0, _nest))


## Mètres libres pour l'œil depuis le corps, garde comprise.
func _arm_free(target: Vector3, way: Vector3, most: float) -> float:
	if way.length_squared() < 0.0001:
		return most
	var far := _den.room.open_along(target - _den.position, way.normalized(), most + DEN_GIRTH)
	return maxf(far - DEN_GIRTH, 0.0)


## Hauteur libre au-dessus du corps.
func _roof(target: Vector3) -> float:
	return _arm_free(target, Vector3.UP, DEN_FAR)


## Jamais dans la chair : trop près, l'œil monte sous le toit ; si cela ne suffit pas, il
## contourne le corps vers le côté où la place existe (au pire, l'entrée).
func _keep_off(eye: Vector3, target: Vector3, delta: float, fresh: bool) -> Vector3:
	if _nest <= 0.0:
		_swing = 0.0
		return eye
	var need := _need()
	var flat := Vector2(eye.x - target.x, eye.z - target.z)
	var back := Vector2(sin(yaw + _peek), cos(yaw + _peek))
	var way := flat.normalized() if flat.length() > 0.05 else back
	var up := eye.y - target.y
	if flat.length_squared() + up * up < need * need:
		var most := minf(_roof(target), need * 0.5)
		up = maxf(up, minf(sqrt(maxf(need * need - flat.length_squared(), 0.0)), most))
	var wide := sqrt(maxf(need * need - up * up, 0.0))
	var goal := 0.0
	# Revenir droit derrière demande un peu plus de place que d'en partir.
	if _room_along(target, way, up) < wide * (1.15 if _swing != 0.0 else 1.0):
		goal = _way_round(target, way, up, wide)
	if fresh:
		_swing = goal
	else:
		_swing = lerp_angle(_swing, goal, _ease(5.0, delta))
		if goal == 0.0 and absf(_swing) < 0.02:
			_swing = 0.0
	way = way.rotated(_swing)
	var far := maxf(flat.length(), wide)
	return target + Vector3(way.x * far, up, way.y * far)


## Entre les racines, la place de l'œil change d'un coup ; l'image, elle, y glisse. La main sur le
## regard n'est pas freinée : on lisse dans le repère qu'elle tourne.
func _glide(eye: Vector3, target: Vector3, delta: float, fresh: bool) -> Vector3:
	if _nest <= 0.0:
		_cradle = Vector3.INF
		return eye
	var turn := Basis(Vector3.UP, yaw + _peek)
	var goal := turn.inverse() * (eye - target)
	if fresh or not _cradle.is_finite():
		_cradle = goal
	var from := atan2(_cradle.x, _cradle.z)
	var far := Vector2(_cradle.x, _cradle.z).length()
	var rate := _ease(DEN_GLIDE, delta)
	var step := angle_difference(from, atan2(goal.x, goal.z)) * rate
	from += clampf(step, -DEN_TURN * delta, DEN_TURN * delta)
	far = lerpf(far, Vector2(goal.x, goal.z).length(), rate)
	_cradle = Vector3(sin(from) * far, lerpf(_cradle.y, goal.y, rate), cos(from) * far)
	return target + turn * _cradle


## Le plus petit détour qui laisse `wide` mètres à l'œil, en gardant le côté déjà pris.
func _way_round(target: Vector3, way: Vector2, up: float, wide: float) -> float:
	var side := 1.0 if _swing >= 0.0 else -1.0
	var best := 0.0
	var most := -1.0
	for k in range(1, 13):
		for turn: float in [side * k * PI / 12.0, -side * k * PI / 12.0]:
			var free := _room_along(target, way.rotated(turn), up)
			if free >= wide:
				return turn
			if free > most:
				most = free
				best = turn
	return best


## Recul à plat possible de ce côté, l'œil finissant `up` mètres plus haut que le corps.
func _room_along(target: Vector3, way: Vector2, up: float) -> float:
	var arm := Vector3(way.x * _clearance, up, way.y * _clearance)
	var free := _arm_free(target, arm, DEN_FAR)
	return free * _clearance / arm.length()


func _need() -> float:
	return _clearance * smoothstep(0.0, 0.5, _nest)


## Dernier rempart pendant un fondu de cadrage : écarter l'œil, sans détour.
func _spare_body(eye: Vector3, target: Vector3) -> Vector3:
	var off := eye - target
	var need := _need()
	if off.length() >= need or off.length() < 0.001:
		return eye
	return target + off.normalized() * need


## De combien lever l'œil pour voir le corps par-dessus le relief.
func _rise_over(target: Vector3, eye: Vector3) -> float:
	var lift := 0.0
	for part: float in [0.2, 0.4, 0.6, 0.8, 1.0]:
		var spot := target.lerp(eye, part)
		var over: float = _land.ground.height(spot.x, spot.z) + 0.15 - spot.y
		lift = maxf(lift, over / part)
	return lift


func _sunk_eye(eye: Vector3, target: Vector3) -> Vector3:
	for k in 10:
		if _land.depth_at(Vector2(eye.x, eye.z)) > 0.55:
			break
		eye = eye.lerp(Vector3(_land.ground.river_x(eye.z), eye.y, eye.z), 0.35)
	var top: float = _land.water_level(eye.z) - 0.2
	var bed: float = _land.ground.height(eye.x, eye.z) + 0.18
	eye.y = clampf(minf(eye.y, target.y + 0.35), minf(bed, top), top)
	return eye


## Les cadrages posés : la portée du matin, et le sommeil devant le gîte.
func _frame_still(
	delta: float, player: Creature, brooding: bool, resting: bool, fresh: bool
) -> void:
	if not (brooding or resting or _settled):
		return
	var eye: Vector3
	var at: Vector3
	if brooding:
		var mid := _den.place + _den.mouth * 4.2
		var out := mid + _den.mouth * maxf(player.plan.hip_height * 4.6, 4.6)
		var floor_y: float = _land.ground.height(mid.x, mid.y)
		eye = Vector3(out.x, floor_y + 1.25, out.y)
		# Les cartes tiennent le bas de l'image : la portée se tient au-dessus.
		at = Vector3(mid.x, floor_y - 0.55, mid.y)
	else:
		# Du fond de l'abri : le corps devant l'entrée, entre les parois.
		_find_inside(true)
		eye = _den.position + _den.room.eye()
		at = _den.position + _den.room.look()
	# Entré d'un coup dans le fondu, ou déjà posé : on glisse alors d'un cadrage à l'autre.
	var rate := 1.0 if fresh or _still < 0.05 else _ease(3.0, delta)
	_still_eye = _still_eye.lerp(eye, rate)
	_still_at = _still_at.lerp(at, rate)


## La surface ne coupe jamais l'image : l'œil la franchit d'un coup.
func _cross_surface(eye: Vector3, under: bool) -> Vector3:
	if _land.depth_at(Vector2(eye.x, eye.z)) <= 0.0:
		return eye
	var level: float = _land.water_level(eye.z)
	if absf(eye.y - level) < 0.13:
		eye.y = level + (-0.13 if under else 0.13)
	return eye
