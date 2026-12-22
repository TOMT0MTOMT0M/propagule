extends RefCounted
## Du mouvement donné par la simulation (position, vitesse, cap) à la pose de tous les os.
## Aucune animation : pieds posés par lancer de rayon, corps porté par des ressorts au-dessus de
## ses appuis, colonne qui suit les ceintures, queue et cou qui traînent leur inertie.
## Purement visuel : rien d'ici n'est synchronisé, deux clients peuvent différer d'un pas.

signal footfall(at: Vector3, normal: Vector3, yaw: float, radius: float)

const Plan := preload("body_plan.gd")
const Gait := preload("gait.gd")
const Motor := preload("motor.gd")
const JointDrive := preload("joint_drive.gd")
const Flesh := preload("flesh.gd")
const WingPose := preload("wing_pose.gd")
## Au-dessus, en vol, les pattes ne cherchent plus le sol (voir `_high_above`).
const AIRBORNE_HIPS := 3.0
const LANDING_S := 0.6
const HEAD_YAW := 1.25
## Une patte réelle ne se tend jamais tout à fait et ne se replie pas à plat. Entre le début de la
## zone et sa borne, la distance hanche-cheville est amortie : le genou n'a ni butée ni claquement.
const TAUT_FROM := 0.84
const TAUT := 0.955
const FOLD_FROM := 0.74
const FOLD := 0.58


class Foot:
	var planted := true
	## Point d'appui sous l'articulation des doigts, fixe dans le monde tant que la patte porte.
	var spot := Vector3.ZERO
	var normal := Vector3.UP
	var yaw := 0.0
	var from := Vector3.ZERO
	var goal := Vector3.ZERO
	var goal_normal := Vector3.UP
	var progress := 0.0
	var clearance := 0.0
	var load := 1.0
	var heel := 0.0
	var curl := 0.0
	var heel_rate := 0.0
	var curl_rate := 0.0
	var excess := 0.0
	var contact := Vector3.ZERO
	## Vitesse du pied au départ du pas, puis sol survolé, lissé : une pierre ne le fait pas sauter.
	var launch := Vector3.ZERO
	var level := 0.0
	## Durée imposée du pas de réception ; 0 pour un pas ordinaire.
	var brief := 0.0
	## Sans appui : place du pied depuis la hanche, sa vitesse, inclinaison du pied avec le corps.
	var loose := false
	var hang := Vector3.ZERO
	var hang_rate := Vector3.ZERO
	var tilt := Vector2.ZERO


class Support:
	## Une ceinture : hauteur portée par ressort, bascule, rotation et report du poids.
	var height := 0.0
	var velocity := 0.0
	## Élan des pas posés, rendu en quelques images et non d'un coup.
	var shock := 0.0
	var ground := 0.0
	var ground_velocity := 0.0
	var yaw := 0.0
	var roll := 0.0
	var sway := 0.0


var plan: Plan
var gait := Gait.new()
var feet: Array[Foot] = []
## Pose monde voulue pour chaque os, puis pose affichée une fois passée par `drive`.
var pose: Array[Transform3D] = []
var shown: Array[Transform3D] = []
## Source du mouvement des articulations, remplaçable (modèle musculaire à venir).
var drive := JointDrive.new()
## Volumes du corps, donnés avant `setup` par la créature : les voiles s'y appuient.
var flesh := Flesh.new()
var wings := WingPose.new()
var look_target := Vector3.INF
var space: PhysicsDirectSpaceState3D

## Mesures : glissement d'un pied posé, sauts d'angle, pour juger sans voir bouger.
var worst_slip := 0.0
var worst_knee_step := 0.0
var overreach_frames := 0
## Images où une cuisse tourne à plus de 1500 degrés par seconde.
var knee_spikes := 0
var frames := 0
var steps := 0
## Poses de patte où le genou, le bas du membre ou le pied entre dans le tronc.
var clip_poses := 0
var worst_clip := 0.0
## Écartement du genou ou du coude hors du tronc, par patte.
var _swivel := PackedFloat32Array()

var _supports: Array[Support] = []
var _turned: Array[Basis] = []
var _tail_at := PackedVector3Array()
var _tail_velocity := PackedVector3Array()
var _pitch := 0.0
var _pitch_velocity := 0.0
var _roll := 0.0
var _roll_velocity := 0.0
var _bend := 0.0
var _gaze := Vector2.ZERO
var _gaze_velocity := Vector2.ZERO
var _gaze_goal := Vector2.ZERO
var _steady_height := 0.0
var _neck_lift := 0.0
var _gasp := 0.0
var _time := 0.0
var _moving := 0.0
var _velocity := Vector3.ZERO
var _ground_pitch := 0.0
var _ground_roll := 0.0
var _knees := PackedVector3Array()
var _load := PackedFloat32Array()
## En l'air ou dans l'eau : aucun pied ne porte.
var _flying := false
## Part de nage et de vol porté, de 0 à 1, puis phase des gestes de nage, en tours.
var _wet := 0.0
var _soaring := 0.0
var _stroke := 0.0
## Part de la colonne dans la nage : faible chez qui rame.
var _sinuous := 0.3
var _tail_root := Vector3.ZERO
## Affaissement de chaque ceinture pour qu'aucune patte portante ne soit tendue à bout.
var _sink := PackedFloat32Array()
## Sortie des pattes avant le sol, de 0 à 1 ; ballant dû aux accélérations du corps.
var _reach_out := 0.0
var _dangle := Vector3.ZERO
var _dangle_rate := Vector3.ZERO
var _last_velocity := Vector3.ZERO
## Réception : force de l'arrivée, puis temps écoulé depuis.
var _brace := 0.0
var _since_landing := INF
var _aloft := false
var _fall := 0.0
## Repos : côté qui porte (-1 à 1), puis coups d'œil.
var _lean := 0.0
var _glance := Vector2.ZERO
var _glance_left := 0.0
var _whim := RandomNumberGenerator.new()
## Un seul rayon, réutilisé par toutes les pattes.
var _ray := PhysicsRayQueryParameters3D.new()


func setup(body: Plan, motor: Motor, world: PhysicsDirectSpaceState3D) -> void:
	plan = body
	space = world
	_whim.seed = body.bones.size() * 7919 + body.legs.size()
	var reach := INF
	var spread := 0.0
	for leg in plan.legs:
		reach = minf(reach, leg.reach)
		spread = maxf(spread, absf(leg.contact.x - plan.bones[leg.upper].head.x))
	gait.setup(plan.girdles.size(), plan.hip_height, reach, spread)
	gait.gallop_from = motor.gallop_from
	_sinuous = 0.3 if motor.swim_mode == "Paddle" else 1.0
	gait.cycle = 0.55
	pose.resize(plan.bones.size())
	_turned.resize(plan.bones.size())
	_turned.fill(Basis.IDENTITY)
	for girdle in plan.girdles:
		_supports.append(Support.new())
	_sink.resize(plan.girdles.size())
	for leg in plan.legs:
		var foot := Foot.new()
		foot.yaw = motor.heading
		_cast(foot, _home(leg, motor, 0.0, 0.0))
		foot.spot = foot.goal
		foot.normal = foot.goal_normal
		foot.contact = foot.spot
		feet.append(foot)
	_knees.resize(feet.size())
	_swivel.resize(feet.size())
	_load.resize(plan.bones.size())
	drive.setup(plan)
	if flesh.count == 0:
		flesh.setup(plan, {})
	wings.setup(plan)
	for i in _supports.size():
		var support := _supports[i]
		support.ground = _ground_under(i)
		support.height = support.ground + plan.girdles[i].stand
	_steady_height = _mean_height()
	_pose_spine(motor)
	for i in plan.tail:
		_tail_at.append(motor_point(motor, plan.bones[i].tail))
		_tail_velocity.append(Vector3.ZERO)
	_tail_root = pose[plan.trunk[0]].origin
	shown = pose


## Part de vol porté, de 0 à 1, en fondu : pour une caméra qui prend du champ.
func soaring() -> float:
	return _soaring


## Point de la pose de repos, porté par la position et le cap de la simulation.
func motor_point(motor: Motor, rest: Vector3) -> Vector3:
	var local := rest - Vector3(0, plan.center.y, plan.center.z)
	var flat := Vector3(motor.position.x, _mean_height(), motor.position.y)
	return flat + Basis(Vector3.UP, motor.heading) * local


func advance(motor: Motor, delta: float) -> void:
	_time += delta
	frames += 1
	var flat := motor.forward() * motor.speed
	_velocity = Vector3(flat.x, _velocity.y, flat.y)
	var afloat := motor.swimming or motor.under
	_flying = motor.air == Motor.Air.FLIGHT or afloat
	_wet = move_toward(_wet, 1.0 if afloat else 0.0, delta * 2.5)
	_soaring = move_toward(_soaring, 1.0 if motor.flying else 0.0, delta * 2.5)
	_stroke += delta * (0.35 + 1.5 * motor.speed / motor.dive_speed) / pow(plan.hip_height, 0.4)
	# Tourner sur place demande aussi des pas : la vitesse des pieds compte, pas celle du corps.
	var pace := maxf(motor.speed, absf(motor.turn_rate) * plan.hip_height * 0.55)
	var walking := pace > 0.12 and not motor.flying and not afloat
	_moving = move_toward(_moving, 1.0 if walking else 0.0, delta * 4.0)
	if not _flying:
		gait.advance(pace, delta)
	_feel_landing(motor, delta)
	_advance_feet(motor, walking, delta)
	_advance_supports(motor, delta)
	_pose_spine(motor)
	_relieve(delta)
	_pose_legs(delta)
	_pose_arms()
	_pose_tail(motor, delta)
	_pose_head(motor, delta)
	if not wings.folds.is_empty():
		flesh.follow(pose)
		wings.pose(motor, _turned, pose, flesh, delta)
	for i in feet.size():
		for bone in plan.legs[i].bones:
			_load[bone] = feet[i].load
	shown = drive.resolve(plan, pose, _load, delta)


## Retour vers `goal` sans dépassement ni cassure de vitesse (ressort critique, solution exacte).
## Rend la valeur puis sa vitesse.
static func _settle(value: float, rate: float, goal: float, w: float, delta: float) -> Vector2:
	var off := value - goal
	var pull := (rate + w * off) * delta
	var fade := exp(-w * delta)
	return Vector2(goal + (off + pull) * fade, (rate - w * pull) * fade)


## Plafonne en douceur : inchangé sous `from`, jamais au-dessus de `most`.
static func _soft_cap(value: float, from: float, most: float) -> float:
	if value <= from:
		return value
	return from + (most - from) * (1.0 - exp((from - value) / (most - from)))


## Le corps quitte le sol ou le retrouve : la réception fléchit selon la vitesse de chute.
func _feel_landing(motor: Motor, delta: float) -> void:
	_since_landing += delta
	var air := motor.air == Motor.Air.FLIGHT
	if air:
		_fall = maxf(-motor.rise, 0.0)
	elif _aloft and not _flying:
		_brace = clampf(0.10 + 0.075 * _fall / sqrt(plan.hip_height), 0.12, 0.30)
		_since_landing = 0.0
		for foot in feet:
			foot.brief = 0.11 * sqrt(plan.hip_height)
	_aloft = air


## Enfoncement du tronc après la réception, en part de la hauteur : il descend, puis remonte.
func _bracing() -> float:
	if _since_landing > 2.0:
		return 0.0
	var t := _since_landing / (0.13 * sqrt(plan.hip_height))
	return _brace * t * exp(1.0 - t)


# --- Pieds ---


## Où la patte voudrait se poser, `ahead` secondes plus tard, pour un appui de durée `stance`.
func _home(leg: Plan.Leg, motor: Motor, ahead: float, stance: float) -> Vector3:
	var time := ahead + stance * 0.5
	var local := leg.contact - plan.center
	# Lancé, un corps haut sur pattes ramène ses appuis sous lui.
	if leg.metapod >= 0:
		# Les antérieurs se rapprochent plus que les postérieurs : les pieds d'un même flanc
		# se suivent sur deux voies et ne se heurtent pas sous le ventre.
		local.x *= lerpf(1.0, 0.78, gait.run)
	# Au galop, les postérieurs se posent loin sous le ventre, les antérieurs loin devant.
	local.z += gait.gallop * plan.hip_height * (0.28 if leg.girdle == 0 else 0.12)
	var yaw := motor.heading + motor.turn_rate * time
	var middle := motor.heading + motor.turn_rate * time * 0.5
	var travel := Vector3(sin(middle), 0, cos(middle)) * motor.speed * time
	var base := Vector3(motor.position.x, 0.0, motor.position.y)
	return base + travel + Basis(Vector3.UP, yaw) * Vector3(local.x, 0, local.z)


func _advance_feet(motor: Motor, walking: bool, delta: float) -> void:
	var airborne := 0
	for foot in feet:
		airborne += 0 if foot.planted else 1
	var swing := gait.swing_time()
	if _flying:
		_fly_feet(motor, delta)
		return
	for i in feet.size():
		var foot := feet[i]
		var leg := plan.legs[i]
		var phase := gait.phase(leg.girdle, leg.side)
		if foot.planted:
			var lift := false
			if walking:
				var into := (phase - gait.duty) / (1.0 - gait.duty)
				lift = into > 0.0 and into < 0.6
				# Patte tendue à bout : elle part en avance plutôt que de déraper.
				# Sauf si le pied est devant : le corps s'en rapproche.
				var back := foot.spot - pose[leg.upper].origin
				var behind := back.x * _velocity.x + back.z * _velocity.z <= 0.02
				var late := foot.excess > 0.05 and phase > gait.duty * 0.4
				lift = lift or (foot.excess > 0.015 and behind) or late
			elif airborne == 0:
				var off := _home(leg, motor, 0.0, 0.0) - foot.spot
				lift = Vector2(off.x, off.z).length() > 0.10 * plan.hip_height or foot.excess > 0.03
			if lift:
				_lift(foot, Vector3.ZERO)
				airborne += 1
		elif foot.loose:
			# Retour du vol ou de l'eau : le pied file vers son appui avec sa vitesse acquise.
			_lift(foot, foot.hang_rate + _velocity)
		if not foot.planted:
			_swing(foot, leg, motor, swing if walking else 0.42 * sqrt(plan.hip_height), delta)
		_shape_foot(foot, leg, phase, walking, delta)


func _lift(foot: Foot, launch: Vector3) -> void:
	foot.planted = false
	foot.loose = false
	foot.from = foot.spot
	foot.launch = launch
	foot.level = foot.spot.y
	foot.progress = 0.0
	foot.clearance = -INF
	foot.excess = 0.0


func _swing(foot: Foot, leg: Plan.Leg, motor: Motor, duration: float, delta: float) -> void:
	if foot.brief > 0.0:
		# Les postérieurs touchent d'abord, les antérieurs juste après.
		duration = foot.brief * (1.0 + 0.5 * leg.girdle)
	foot.progress = minf(foot.progress + delta / duration, 1.0)
	var t := foot.progress
	if t < 0.62 or foot.clearance == -INF:
		# Au-delà, l'appui est choisi : le pied n'en change plus à la dernière image.
		var left := (1.0 - t) * duration
		var stance := gait.stance_time() if motor.speed > 0.1 else 0.0
		_cast(foot, _within_reach(foot, leg, motor, left, minf(stance, 2.0)))
		foot.yaw = lerp_angle(
			foot.yaw, motor.heading + motor.turn_rate * left, 1.0 - exp(-13.0 * delta)
		)
	if foot.clearance == -INF:
		# Obstacle entre le départ et l'arrivée : le pied passe par-dessus.
		var probe := Foot.new()
		_cast(probe, foot.from.lerp(foot.goal, 0.55))
		foot.clearance = maxf(probe.goal.y - maxf(foot.from.y, foot.goal.y), 0.0)
	# Le pied part de l'arrêt et y revient : aucune cassure de vitesse au lever ni à la pose, donc
	# aucun à-coup dans le genou.
	var along := smoothstep(0.0, 1.0, pow(t, 0.94))
	var arc := pow(sin(PI * pow(t, 0.86)), 2.0)
	var lift := plan.hip_height * lerpf(0.11, 0.18, clampf(gait.froude, 0.0, 1.0))
	if leg.metapod < 0:
		# Arthropode : pas rasants au ralenti, hautes enjambées lancé.
		lift = plan.hip_height * lerpf(0.14, 0.42, smoothstep(0.05, 1.0, gait.froude))
	if foot.brief > 0.0:
		lift = 0.0
	foot.spot = foot.from.lerp(foot.goal, along)
	foot.level = lerpf(foot.level, foot.goal.y, 1.0 - exp(-4.0 * delta / duration))
	var over := lerpf(foot.level, foot.goal.y, smoothstep(0.6, 1.0, t))
	foot.spot.y = lerpf(foot.from.y, over, along)
	foot.spot.y += arc * (lift * (1.0 + 0.5 * gait.gallop) + foot.clearance)
	# Vitesse acquise au départ, éteinte à l'arrivée (terme de Hermite).
	foot.spot += foot.launch * duration * t * (1.0 - t) * (1.0 - t)
	if gait.gallop > 0.01:
		# Les postérieurs finissent leur ruade derrière, les antérieurs se lancent loin devant.
		var ahead := Vector3(sin(motor.heading), 0, cos(motor.heading))
		var throw := -0.24 * pow(sin(PI * minf(t / 0.7, 1.0)), 2.0) if leg.girdle == 0 else 0.0
		if leg.girdle > 0:
			throw = 0.34 * pow(sin(PI * clampf((t - 0.3) / 0.7, 0.0, 1.0)), 2.0)
		foot.spot += ahead * throw * gait.gallop * plan.hip_height
		# En plein vol, les pieds quittent franchement le sol avec le corps.
		foot.spot.y += gait.flight() * 0.20 * plan.hip_height * pow(sin(PI * t), 2.0)
	foot.normal = foot.normal.lerp(foot.goal_normal, 1.0 - exp(-12.0 * delta)).normalized()
	if t >= 1.0:
		foot.planted = true
		foot.brief = 0.0
		foot.launch = Vector3.ZERO
		foot.spot = foot.goal
		foot.normal = foot.goal_normal
		foot.contact = foot.spot
		steps += 1
		# Le poids arrive : la ceinture encaisse.
		var support := _supports[leg.girdle]
		support.shock += 0.12 * sqrt(plan.hip_height) * (0.6 + minf(gait.froude, 2.0))
		footfall.emit(foot.spot, foot.normal, foot.yaw, plan.bones[leg.paw].radius_head)


## Même point, ramené à ce que la patte pourra toucher en arrivant (descente, virage serré).
func _within_reach(foot: Foot, leg: Plan.Leg, motor: Motor, ahead: float, stance: float) -> Vector3:
	var at := _home(leg, motor, ahead, stance)
	var hip := pose[leg.upper].origin + _velocity * ahead
	var drop := pose[leg.upper].origin.y - foot.level
	var span := Vector2(at.x - hip.x, at.z - hip.z)
	var most := sqrt(maxf(pow(leg.safe_reach * 0.985, 2.0) - drop * drop, 0.01))
	span = span.limit_length(most)
	return Vector3(hip.x + span.x, at.y, hip.z + span.y)


## Sans appui, le pied se place depuis la hanche : il suit le corps sans traîner derrière lui.
## Saut : la patte pousse jusqu'à l'extension, se replie, puis cherche le sol. Vol porté : elle
## traîne le long du ventre et ne sort que dans la dernière demi-seconde.
func _fly_feet(motor: Motor, delta: float) -> void:
	var fall := motor.height - motor.floor_height
	var left := (motor.rise + sqrt(maxf(motor.rise * motor.rise + 19.62 * fall, 0.0))) / 9.81
	var open := 1.0 - smoothstep(0.06, 0.26, left)
	var afloat := motor.swimming or motor.under
	if motor.flying:
		left = motor.altitude / maxf(-motor.rise, 0.05)
		open = 1.0 - smoothstep(0.16, 0.55, left)
		_reach_out = lerpf(_reach_out, open, 1.0 - exp(-14.0 * delta))
		open = _reach_out
	elif afloat:
		open = 0.0
	if not motor.flying:
		_reach_out = 0.0
	_swing_loose(motor, delta)
	var trail := motor.flying or afloat
	var w := (15.0 if trail else 21.0) / pow(plan.hip_height, 0.4)
	for i in feet.size():
		var foot := feet[i]
		var leg := plan.legs[i]
		var hip := pose[leg.upper].origin
		if foot.planted and foot.excess <= 0.0 and motor.rise > motor.jump_speed * 0.55:
			_bend_foot(foot, 0.9, foot.curl, delta)
			continue
		if not foot.loose:
			foot.planted = false
			foot.excess = 0.0
			foot.loose = true
			foot.hang = foot.spot - hip
			foot.hang_rate = -_velocity
		var goal := _home(leg, motor, lerpf(-0.05, 0.06, open), 0.0) - hip
		goal.y = -plan.girdles[leg.girdle].stand * lerpf(0.60, 0.94, open)
		if trail:
			goal = _loose_leg(leg, motor, afloat, open)
			goal += _dangle * leg.reach * (1.0 - open) * (1.0 if leg.girdle == 0 else 0.6)
		for axis in 3:
			var eased := _settle(foot.hang[axis], foot.hang_rate[axis], goal[axis], w, delta)
			foot.hang[axis] = eased.x
			foot.hang_rate[axis] = eased.y
		foot.spot = hip + foot.hang
		if afloat or _high_above(motor):
			foot.goal = foot.spot
			foot.goal_normal = Vector3.UP
		else:
			_cast(foot, foot.spot)
			if foot.spot.y < foot.goal.y:
				foot.spot.y = foot.goal.y
				foot.hang.y = foot.spot.y - hip.y
		var tucked := 1.0 - open
		var settle := 1.0 - exp(-9.0 * delta)
		foot.normal = foot.normal.lerp(Vector3.UP, settle).normalized()
		foot.yaw = lerp_angle(foot.yaw, motor.heading, 1.0 - exp(-13.0 * delta))
		foot.tilt = foot.tilt.lerp(Vector2(_pitch, _roll) * (tucked if trail else 0.0), settle)
		if motor.flying:
			# Pied allongé vers l'arrière, dans le prolongement de la jambe.
			_bend_foot(foot, lerpf(0.0, 1.25, tucked), lerpf(-0.25, 1.75, tucked), delta)
		else:
			_bend_foot(foot, lerpf(0.0, 0.8, tucked), lerpf(0.0, 0.9, tucked), delta)
		foot.load = lerpf(foot.load, 0.0, 1.0 - exp(-14.0 * delta))


## En vol, le sol est hors de portée des pattes : plus de `AIRBORNE_HIPS` hauteurs de hanche, et
## encore plus de `LANDING_S` secondes avant de le toucher.
func _high_above(motor: Motor) -> bool:
	if not motor.flying or motor.altitude <= AIRBORNE_HIPS * plan.hip_height:
		return false
	return motor.altitude > LANDING_S * -motor.rise


## Ce que les à-coups du corps donnent aux pattes libres, en part de leur longueur : elles
## restent en arrière quand il accélère, descendent quand il monte.
func _swing_loose(motor: Motor, delta: float) -> void:
	var whole := Vector3(_velocity.x, motor.rise, _velocity.z)
	var push := ((whole - _last_velocity) / delta).limit_length(14.0)
	_last_velocity = whole
	# Chaque battement secoue aussi le tronc.
	push.y += 5.0 * wings.opened() * motor.flap * cos(TAU * motor.beat)
	var w := 8.0 / sqrt(plan.hip_height)
	_dangle_rate += (-push * 0.55 - w * w * _dangle - 0.7 * w * _dangle_rate) * delta
	_dangle = (_dangle + _dangle_rate * delta).limit_length(0.12)


## Patte sans appui, depuis la hanche : traînée sous le ventre en vol, elle rame dans l'eau.
func _loose_leg(leg: Plan.Leg, motor: Motor, afloat: bool, open: float) -> Vector3:
	var stand := plan.girdles[leg.girdle].stand
	var out := leg.contact.x - plan.bones[leg.upper].head.x
	# Postérieurs presque allongés sous la queue, antérieurs couchés contre la poitrine.
	var local := Vector3(out * 0.35, -0.15 * leg.reach, -0.88 * leg.reach)
	if leg.girdle > 0:
		local = Vector3(out * 0.60, -0.30 * leg.reach, -0.64 * leg.reach)
	if afloat:
		# Qui nage de la queue traîne ses pattes et ne s'en sert que pour se diriger.
		var paddle := 1.0 if motor.swim_mode == "Paddle" else 0.35
		var phase := TAU * (_stroke * 1.2 + (0.5 if leg.side > 0 else 0.0) + 0.25 * leg.girdle)
		var kicks := motor.swim_mode == "Paddle"
		local = Vector3(out * 0.8, -0.62 * stand, -0.05 * stand)
		if not kicks:
			local = Vector3(out * 0.75, -0.22 * stand, -0.62 * leg.reach)
		local.z += 0.34 * paddle * cos(phase) * stand
		local.y += 0.16 * paddle * maxf(sin(phase), 0.0) * stand
	var body := Basis(Vector3.RIGHT, _pitch) * Basis(Vector3.BACK, _roll)
	var reaching := Vector3(out, -0.92 * stand, 0.20 * stand)
	var turned := (body * local).lerp(reaching, open)
	# Du ventre vers l'avant, le pied passe par le bas, en arc.
	turned.y -= 0.10 * stand * sin(PI * open)
	return Basis(Vector3.UP, motor.heading) * turned


func _bend_foot(foot: Foot, heel: float, curl: float, delta: float) -> void:
	var w := 34.0 / pow(plan.hip_height, 0.4)
	var eased := _settle(foot.heel, foot.heel_rate, heel, w, delta)
	foot.heel = eased.x
	foot.heel_rate = eased.y
	eased = _settle(foot.curl, foot.curl_rate, curl, w, delta)
	foot.curl = eased.x
	foot.curl_rate = eased.y


func _shape_foot(foot: Foot, leg: Plan.Leg, phase: float, walking: bool, delta: float) -> void:
	var heel := 0.0
	var curl := 0.0
	var load := 1.0
	if not foot.planted:
		var t := foot.progress
		heel = lerpf(0.72, 1.05, smoothstep(0.0, 0.35, t)) * (1.0 - smoothstep(0.42, 0.92, t))
		curl = lerpf(0.5, 1.15, smoothstep(0.0, 0.25, t)) * (1.0 - smoothstep(0.35, 0.8, t))
		curl -= 0.22 * smoothstep(0.6, 0.85, t) * (1.0 - smoothstep(0.93, 1.0, t))
		load = 0.0
	elif walking:
		var s := clampf(phase / gait.duty, 0.0, 1.0) if phase < gait.duty else 1.0
		# Le talon se lève avant le départ : le genou commence à plier pied encore au sol.
		heel = 0.72 * smoothstep(0.45, 1.0, s) - 0.10 * (1.0 - smoothstep(0.0, 0.25, s))
		load = sin(PI * clampf(s, 0.04, 0.96))
	else:
		# Au repos, la patte déchargée se détend : talon levé, bout du pied au sol.
		var spare := smoothstep(0.35, 0.9, -_lean * leg.side) * (1.0 - _moving)
		load = 1.0 - 0.8 * spare
		heel = 0.34 * spare if leg.girdle == 0 and plan.legs.size() == 4 else 0.0
	var small := 0.35 if leg.metapod < 0 else 1.0
	# Le poignet plie moins que le jarret : la patte avant reste une colonne sous l'épaule.
	if leg.girdle > 0 and leg.metapod >= 0:
		heel *= 0.65
	if foot.brief > 0.0:
		heel = 0.0
		curl = -0.15
	_bend_foot(foot, heel * small, curl * small, delta)
	foot.tilt *= exp(-14.0 * delta)
	foot.load = lerpf(foot.load, load, 1.0 - exp(-14.0 * delta))


func _cast(foot: Foot, at: Vector3) -> void:
	var top := _mean_height() if not _supports.is_empty() and _supports[0].height != 0.0 else 40.0
	_ray.from = Vector3(at.x, top + plan.hip_height, at.z)
	_ray.to = Vector3(at.x, top - 4.0 * plan.hip_height - (80.0 if top == 40.0 else 0.0), at.z)
	var hit := space.intersect_ray(_ray)
	foot.goal = hit.position if hit else Vector3(at.x, top - plan.hip_height, at.z)
	# Un rayon parti de l'intérieur d'un volume rend une normale nulle : on la remplace.
	var sound := hit and (hit.normal as Vector3).length_squared() > 0.5
	foot.goal_normal = hit.normal if sound else Vector3.UP


# --- Corps ---


func _mean_height() -> float:
	var sum := 0.0
	for support in _supports:
		sum += support.height
	return sum / maxi(_supports.size(), 1)


func _ground_under(index: int) -> float:
	var sum := 0.0
	var legs := plan.girdles[index].legs
	for i in legs:
		sum += (feet[i].spot.y if feet[i].planted else feet[i].goal.y) / legs.size()
	return sum


func _advance_supports(motor: Motor, delta: float) -> void:
	var stiffness := 13.0 / pow(plan.hip_height, 0.4)
	if motor.air == Motor.Air.COIL:
		stiffness *= 1.7
	var blend := 1.0 - exp(-10.0 * delta)
	if _flying:
		_fly_supports(motor, delta)
		return
	var coil := smoothstep(0.0, 0.7, motor.coil) if motor.air == Motor.Air.COIL else 0.0
	_shift_weight(delta)
	for i in _supports.size():
		var support := _supports[i]
		var girdle := plan.girdles[i]
		var before := support.ground
		support.ground = lerpf(support.ground, _ground_under(i), 1.0 - exp(-9.0 * delta))
		support.ground_velocity = lerpf(
			support.ground_velocity, (support.ground - before) / delta, blend
		)
		var carried := 0.0
		var vault := 0.0
		var excess := 0.0
		var lean := 0.0
		var twist := 0.0
		var height := girdle.stand
		var ceiling := INF
		for k in girdle.legs:
			var foot := feet[k]
			var side := plan.legs[k].side
			var phase := gait.phase(i, side)
			carried += foot.load
			lean += side * foot.load
			twist -= side * cos(TAU * phase) * _moving
			excess = maxf(excess, foot.excess)
			# Pendule inversé : au pas, le corps culmine quand la patte est verticale.
			var hip := motor_point(motor, plan.bones[plan.legs[k].upper].head)
			var out := Vector2(hip.x - foot.spot.x, hip.z - foot.spot.z).length()
			out = maxf(out - _rest_offset(plan.legs[k]), 0.0)
			if foot.planted:
				# Hauteur au-delà de laquelle cette patte serait tendue à bout.
				var limit := plan.legs[k].safe_reach
				# Un peu en avance : le corps descend avant que la patte arrière ne se tende, mais
				# pas pour une patte vers laquelle il avance.
				var soon := Vector2(_velocity.x, _velocity.z) * 0.07
				var flat := (Vector2(hip.x - foot.spot.x, hip.z - foot.spot.z) + soon).length()
				ceiling = minf(ceiling, foot.spot.y + sqrt(maxf(limit * limit - flat * flat, 0.01)))
			vault += foot.load * (sqrt(maxf(height * height - out * out, 0.01)) - height)
		vault *= 0.55 / maxf(carried, 0.6)
		# À la course, c'est l'inverse : la patte se comprime, le corps est au plus bas à l'appui.
		var bounce := 0.075 * height * (0.55 - minf(carried, 1.2))
		var breath := sin(_time * 1.7) * 0.004 * height
		var crouch := lerpf(0.985, 0.95, clampf(gait.froude * 0.6, 0.0, 1.0))
		if plan.legs[girdle.legs[0]].metapod < 0:
			# Arthropode : haut sur ses pattes, sinon les coudes dépassent du dos en boules.
			crouch = lerpf(0.96, 1.08, smoothstep(0.05, 0.9, gait.froude))
		var goal := support.ground + height * crouch + breath - excess * 1.2
		goal += lerpf(vault, bounce, gait.run)
		goal -= (coil * 0.38 + _bracing()) * height
		goal = maxf(minf(goal, ceiling), support.ground + height * 0.55)
		var force := stiffness * stiffness * (goal - support.height)
		force -= 2.0 * 0.62 * stiffness * (support.velocity - support.ground_velocity)
		var blow := support.shock * (1.0 - exp(-26.0 * delta))
		support.shock -= blow
		support.velocity += force * delta - blow
		support.height += support.velocity * delta
		var width := absf(plan.legs[girdle.legs[0]].contact.x)
		support.yaw = lerpf(support.yaw, twist * 0.5 * 0.20, blend)
		support.roll = lerpf(support.roll, clampf(lean, -1.0, 1.0) * 0.085, blend)
		# Au repos, le poids passe lentement d'un côté à l'autre.
		var idle := _lean * width * 0.30 * (1.0 - _moving) * (1.0 if i == 0 else 0.6)
		support.sway = lerpf(
			support.sway, lean * width * 0.16 * (1.0 - 0.6 * gait.run) + idle, blend
		)
	_advance_attitude(motor, delta)
	_steady_height = lerpf(_steady_height, _mean_height(), 1.0 - exp(-4.0 * delta))


## Au repos, le poids passe d'un côté à l'autre et y reste un moment, comme un animal debout.
func _shift_weight(delta: float) -> void:
	var goal := tanh(3.0 * sin(_time * 0.55 + 0.8 * sin(_time * 0.23))) * (1.0 - _moving)
	_lean = lerpf(_lean, goal, 1.0 - exp(-2.2 * delta))


## Le corps suit la parabole de la simulation ; les ceintures finissent de s'étendre.
func _fly_supports(motor: Motor, delta: float) -> void:
	for i in _supports.size():
		var support := _supports[i]
		var goal := motor.height + plan.girdles[i].stand
		support.velocity += (170.0 * (goal - support.height)) * delta
		support.velocity += 20.0 * (motor.rise - support.velocity) * delta
		support.height += support.velocity * delta
		support.ground = motor.height
		support.ground_velocity = 0.0
		support.yaw = lerpf(support.yaw, 0.0, 1.0 - exp(-6.0 * delta))
		support.roll = lerpf(support.roll, 0.0, 1.0 - exp(-6.0 * delta))
	var w := 8.0 / sqrt(plan.hip_height)
	var goal_pitch := clampf(-motor.rise * 0.085, -0.34, 0.26)
	var goal_roll := 0.0
	if motor.flying:
		goal_pitch = -motor.pitch
		goal_roll = -motor.bank
	elif motor.swimming or motor.under:
		goal_pitch = -motor.pitch + 0.03 * sin(TAU * _stroke)
		goal_roll = clampf(-motor.turn_rate * 0.4, -0.7, 0.7)
	_bend = lerpf(_bend, clampf(motor.turn_rate * 0.45, -0.6, 0.6) * _wet, 1.0 - exp(-5.0 * delta))
	_pitch_velocity += (w * w * (goal_pitch - _pitch) - 1.6 * w * _pitch_velocity) * delta
	_pitch += _pitch_velocity * delta
	_roll = lerpf(_roll, goal_roll, 1.0 - exp(-(9.0 if motor.flying else 4.0) * delta))
	_steady_height = lerpf(_steady_height, _mean_height(), 1.0 - exp(-9.0 * delta))


func _rest_offset(leg: Plan.Leg) -> float:
	var hip := plan.bones[leg.upper].head
	return Vector2(hip.x - leg.contact.x, hip.z - leg.contact.z).length()


func _advance_attitude(motor: Motor, delta: float) -> void:
	# Pente et dévers lus sur les pieds, jamais sur le terrain directement.
	var right := 0.0
	var left := 0.0
	var width := 0.0
	for i in feet.size():
		var height := feet[i].spot.y if feet[i].planted else feet[i].goal.y
		if plan.legs[i].side > 0:
			left += height
		else:
			right += height
		width += absf(plan.legs[i].contact.x) * 2.0
	var tilt := atan2((left - right) * 2.0, width) if width > 0.0 else 0.0
	_ground_roll = lerpf(_ground_roll, clampf(tilt, -0.5, 0.5), 1.0 - exp(-5.0 * delta))
	var bank := atan(motor.speed * motor.turn_rate / Gait.GRAVITY)
	var goal_roll := _ground_roll * 0.42 - bank * 0.85
	var goal_pitch := clampf(-motor.acceleration * 0.022, -0.09, 0.13)
	if _supports.size() > 1:
		var last := _supports.size() - 1
		var span := plan.girdles[last].point.z - plan.girdles[0].point.z
		var rest := plan.girdles[last].stand - plan.girdles[0].stand
		var rise := _supports[last].height - _supports[0].height - rest
		goal_pitch -= atan2(rise, span)
	else:
		# Un bipède se penche dans l'effort et hoche à chaque pas.
		goal_pitch += 0.10 * gait.run + 0.03 * sin(2.0 * TAU * gait.cycle) * _moving
	var w := 11.0 / sqrt(plan.hip_height)
	_pitch_velocity += (w * w * (goal_pitch - _pitch) - 1.4 * w * _pitch_velocity) * delta
	_pitch += _pitch_velocity * delta
	_roll_velocity += (w * w * (goal_roll - _roll) - 1.4 * w * _roll_velocity) * delta
	_roll += _roll_velocity * delta
	# Le corps se courbe dans le virage, comme un quadrupède qui tourne.
	var length := plan.bones[plan.trunk[-1]].tail.z - plan.bones[plan.trunk[0]].head.z
	var curve := motor.turn_rate / maxf(motor.speed, 0.9) * length
	_bend = lerpf(_bend, clampf(curve, -0.6, 0.6) * 0.6, 1.0 - exp(-5.0 * delta))


## Orientation du corps à la cote `z` du repos : les ceintures imposent, la colonne interpole.
func _twist_at(z: float) -> Vector3:
	var first := plan.girdles[0].point.z
	var last := plan.girdles[-1].point.z
	var yaw := _supports[0].yaw
	var roll := _supports[0].roll
	var along := 0.0
	if _supports.size() > 1:
		var at := clampf((z - first) / (last - first), 0.0, 1.0) * (_supports.size() - 1)
		var i := mini(int(at), _supports.size() - 2)
		var t := smoothstep(0.0, 1.0, at - i)
		yaw = lerpf(_supports[i].yaw, _supports[i + 1].yaw, t)
		roll = lerpf(_supports[i].roll, _supports[i + 1].roll, t)
		along = clampf((z - first) / (last - first), -0.4, 1.4) - 0.5
	# Au galop la colonne se ferme quand les postérieurs passent sous le corps, puis se détend.
	var flex := gait.gallop * 0.80 * cos(TAU * (gait.cycle - 0.93)) * _moving
	# Au pas, le dos ondule aussi de haut en bas : une vague par appui, de la croupe au garrot.
	var wave := sin(2.0 * TAU * gait.cycle - along * 3.4) * 0.055 * _moving * (1.0 - gait.gallop)
	flex += wave * (0.0 if _supports.size() < 2 else 2.0)
	yaw += sin(TAU * gait.cycle - along * 3.0) * 0.05 * _moving * (1.0 - gait.gallop)
	# Dans l'eau, une onde de côté descend la colonne et grandit vers la queue.
	yaw += _wet * _sinuous * 0.24 * (0.55 - 0.6 * along) * sin(TAU * _stroke + along * 2.4)
	return Vector3(along * flex, yaw + along * _bend, roll)


func _pose_spine(motor: Motor) -> void:
	var middle := Vector3.ZERO
	# Galop : le corps bascule d'un train sur l'autre et s'élève quand plus aucun pied ne porte.
	var rock := 0.0 if _flying else -0.13 * gait.gallop * cos(TAU * (gait.cycle - 0.20)) * _moving
	var soar := 0.0 if _flying else gait.flight() * 0.17 * plan.hip_height * _moving
	# Le corps monte quand les voiles descendent.
	soar -= 0.10 * plan.hip_height * wings.opened() * motor.flap * cos(TAU * motor.beat)
	for i in plan.trunk:
		var bone := plan.bones[i]
		var twist := _twist_at((bone.head.z + bone.tail.z) * 0.5)
		_turned[i] = (
			Basis(Vector3.UP, motor.heading + twist.y)
			* Basis(Vector3.RIGHT, _pitch + rock + twist.x)
			* Basis(Vector3.BACK, _roll + twist.z)
		)
		var at := Vector3.ZERO
		if i != plan.trunk[0]:
			at = _carried(bone.parent, bone.head)
		pose[i] = Transform3D(_turned[i] * bone.rest.basis, at)
	var sway := 0.0
	for g in plan.girdles.size():
		middle += _carried(plan.girdles[g].bone, plan.girdles[g].point) / plan.girdles.size()
		sway += _supports[g].sway / plan.girdles.size()
	var goal := Vector3(motor.position.x, _mean_height() + soar, motor.position.y)
	goal += Basis(Vector3.UP, motor.heading) * Vector3(sway, 0, 0)
	for i in plan.trunk:
		pose[i].origin += goal - middle


## Point du repos `rest`, porté par l'os `bone` déjà posé.
func _carried(bone: int, rest: Vector3) -> Vector3:
	return pose[bone].origin + _turned[bone] * (rest - plan.bones[bone].head)


# --- Membres ---


## Hanche ou épaule d'une patte, bassin ou omoplate posé au passage.
func _hip(leg: Plan.Leg, foot: Foot) -> Vector3:
	var base := _turned[leg.trunk]
	var hip := _carried(leg.trunk, plan.bones[leg.upper].head) + base * _shoulder_slide(leg, foot)
	if leg.root >= 0:
		# Le bassin suit la colonne ; l'omoplate pivote pour suivre l'épaule qui glisse.
		var hinge := plan.bones[leg.root]
		var socket := _carried(leg.trunk, hinge.head)
		var rest_way := base * hinge.direction()
		var swing := Basis(Quaternion(rest_way, (hip - socket).normalized()))
		_turned[leg.root] = swing * base
		pose[leg.root] = Transform3D(_turned[leg.root] * hinge.rest.basis, socket)
		hip = _carried(leg.root, hinge.tail)
	return hip


## Cheville voulue pour un pied dont les doigts s'articulent en `ball`.
func _ankle(leg: Plan.Leg, foot: Foot, hip: Vector3, ball: Vector3) -> Vector3:
	if leg.metapod < 0:
		return ball
	var whole := plan.bones[leg.upper].length() + plan.bones[leg.lower].length()
	var shank := plan.bones[leg.metapod]
	var up := shank.head - shank.tail
	var ankle := ball + _foot_frame(foot) * Basis(Vector3.RIGHT, foot.heel) * up
	var far_off := ankle.distance_to(hip)
	var wanted := _soft_cap(far_off, whole * TAUT_FROM, whole * TAUT)
	if far_off > wanted:
		# Près de l'extension, le métapode se redresse vers la hanche, juste ce qu'il faut : le
		# talon se lève, le genou garde sa réserve. L'appui, lui, ne bouge pas.
		var leaned := (ankle - ball).normalized()
		var straight := (hip - ball).normalized()
		var near := 0.0
		var far := 1.0
		for k in 13:
			var half := (near + far) * 0.5
			ankle = ball + leaned.slerp(straight, half) * up.length()
			if ankle.distance_to(hip) > wanted:
				near = half
			else:
				far = half
	return ankle


## Orientation du pied : son cap, et l'inclinaison du corps quand rien ne porte.
func _foot_frame(foot: Foot) -> Basis:
	return (
		Basis(Vector3.UP, foot.yaw)
		* Basis(Vector3.RIGHT, foot.tilt.x)
		* Basis(Vector3.BACK, foot.tilt.y)
	)


func _ball(leg: Plan.Leg, foot: Foot) -> Vector3:
	return foot.spot + foot.normal * plan.bones[leg.paw].radius_head * 0.85


## Une patte portante ne s'étire pas et ne glisse pas : la ceinture descend un peu vers elle. Si
## cela ne suffit pas, le pied se lève tout de suite.
func _relieve(delta: float) -> void:
	var need := PackedFloat32Array()
	need.resize(_supports.size())
	var cap := 0.11 * plan.hip_height
	if not _flying:
		for i in feet.size():
			var foot := feet[i]
			var leg := plan.legs[i]
			if not foot.planted:
				continue
			var hip := _hip(leg, foot)
			var ankle := _ankle(leg, foot, hip, _ball(leg, foot))
			var most := (plan.bones[leg.upper].length() + plan.bones[leg.lower].length()) * 0.965
			if ankle.distance_to(hip) <= most:
				continue
			var flat := Vector2(hip.x - ankle.x, hip.z - ankle.z).length()
			var drop := hip.y - ankle.y - sqrt(maxf(most * most - flat * flat, 0.0))
			if flat >= most or drop > cap:
				_lift(foot, Vector3.ZERO)
			else:
				need[leg.girdle] = maxf(need[leg.girdle], drop)
	# Descente immédiate (le besoin grandit de lui-même sans à-coup), remontée douce.
	for g in _sink.size():
		_sink[g] = maxf(need[g], _sink[g] * exp(-9.0 * delta))
	_lower(_sink)


## Abaisse le tronc, d'une ceinture à l'autre en interpolant.
func _lower(sink: PackedFloat32Array) -> void:
	var first := plan.girdles[0].point.z
	var span := plan.girdles[-1].point.z - first
	for i in plan.trunk:
		var bone := plan.bones[i]
		var drop := sink[0]
		if sink.size() > 1:
			var at := clampf((bone.head.z - first) / span, 0.0, 1.0) * (sink.size() - 1)
			var k := mini(int(at), sink.size() - 2)
			drop = lerpf(sink[k], sink[k + 1], at - k)
		pose[i].origin.y -= drop


func _pose_legs(delta: float) -> void:
	for i in feet.size():
		var foot := feet[i]
		var leg := plan.legs[i]
		var upper := plan.bones[leg.upper]
		var lower := plan.bones[leg.lower]
		var paw := plan.bones[leg.paw]
		var base := _turned[leg.trunk]
		var hip := _hip(leg, foot)
		var yaw := _foot_frame(foot)
		var ball := _ball(leg, foot)
		# Part des corrections du pied levé : nulle au lever et à la pose, sinon la patte saute.
		var free := 0.0 if foot.planted else 1.0
		if not foot.planted and not foot.loose:
			free = (
				smoothstep(0.0, 0.25, foot.progress) * (1.0 - smoothstep(0.65, 1.0, foot.progress))
			)
		if free > 0.0:
			# Un pied ramené sous le corps passe sous le ventre ou à côté, jamais au travers.
			ball += _out_of_trunk(ball, paw.radius_head * 2.0) * free
		var a := upper.length()
		var b := lower.length()
		var most := (a + b) * 0.985
		var ankle := _ankle(leg, foot, hip, ball)
		if free > 0.0:
			# Le membre ne se replie pas au point de sortir le coude par-dessus le dos : la
			# cheville passe plus bas. Abaissée et non repoussée, sinon la cuisse fouette.
			var fold := FOLD * (a + b)
			var from := FOLD_FROM * (a + b)
			var near := ankle.distance_to(hip)
			if near < from:
				var wanted_far := fold + (from - fold) * exp((near - from) / (from - fold))
				var flat := Vector2(hip.x - ankle.x, hip.z - ankle.z).length_squared()
				var lowest := hip.y - sqrt(maxf(wanted_far * wanted_far - flat, 0.0))
				if ankle.y > lowest:
					var down := (ankle.y - lowest) * free
					ball.y -= down
					ankle.y -= down
		var span := ankle - hip
		var excess := maxf(span.length() - most, 0.0)
		foot.excess = excess if foot.planted else 0.0
		var line := span.normalized()
		var least := absf(a - b) + 0.01
		var d := clampf(span.length(), least, most)
		var pole := base * leg.pole
		pole = (pole - line * pole.dot(line)).normalized()
		var x := (a * a - b * b + d * d) / (2.0 * d)
		var bow := sqrt(maxf(a * a - x * x, 0.0))
		var reached := hip + line * d
		# Le genou ou le coude tourne autour de la ligne hanche-cheville, vers l'extérieur, juste
		# ce qu'il faut pour que le membre reste hors du tronc. Longueurs et appui inchangés.
		var out := base.x * leg.side
		out = (out - line * out.dot(line)).normalized()
		var wanted := 0.0
		while wanted < 1.4:
			var tried := pole.slerp(out, wanted / 1.4)
			var at := hip + line * x + tried * bow
			if _limb_depth(at, reached, lower.radius_head) <= 0.0:
				break
			wanted += 0.05
		_swivel[i] = lerpf(
			_swivel[i], wanted, 1.0 - exp((-18.0 if wanted > _swivel[i] else -6.0) * delta)
		)
		pole = pole.slerp(out, clampf(_swivel[i] / 1.4, 0.0, 1.0))
		pole = (pole - line * pole.dot(line)).normalized()
		var knee := hip + line * x + pole * bow
		var depth := _limb_depth(knee, reached, lower.radius_head)
		depth = maxf(depth, _out_of_trunk(ball, paw.radius_head * 0.5).length())
		if frames > 10:
			worst_clip = maxf(worst_clip, depth)
			if depth > 0.02 * plan.hip_height:
				clip_poses += 1
		_measure(i, foot, excess, (knee - hip).normalized(), delta)
		_aim(leg.upper, hip, knee, pole, leg.pole)
		_aim(leg.lower, knee, reached, pole, leg.pole)
		var shift := reached - ankle
		if leg.metapod >= 0:
			_aim(leg.metapod, reached, ball + shift, yaw * Vector3.BACK, Vector3.BACK)
		var level := Basis(Quaternion(Vector3.UP, foot.normal)) * yaw
		_turned[leg.paw] = level * Basis(Vector3.RIGHT, foot.curl)
		pose[leg.paw] = Transform3D(_turned[leg.paw] * paw.rest.basis, ball + shift)


## De combien déplacer un point pour qu'il sorte du tronc, `margin` compris. Le tronc est pris
## comme une suite de tubes à section ovale, les mêmes que ceux de la peau.
func _out_of_trunk(point: Vector3, margin: float) -> Vector3:
	var push := Vector3.ZERO
	for i in plan.trunk:
		var bone := plan.bones[i]
		var from := pose[i].origin
		var axis := _turned[i] * (bone.tail - bone.head)
		var t := (point - from).dot(axis) / axis.length_squared()
		if t < -0.05 or t > 1.05:
			continue
		t = clampf(t, 0.0, 1.0)
		var away := point - (from + axis * t)
		var radius := lerpf(bone.radius_head, bone.radius_tail, t)
		var side := _turned[i].x
		var x := away.dot(side)
		var rest := away - side * x
		var oval := Vector2(x / (radius * 0.86 + margin), rest.length() / (radius * 1.05 + margin))
		var inside := 1.0 - oval.length()
		if inside > 0.0:
			var out := away / maxf(oval.length(), 0.05) - away
			if out.length() > push.length():
				push = out
	return push


## Pénétration la plus forte du bas du membre (genou, tibia, cheville) dans le tronc.
func _limb_depth(knee: Vector3, ankle: Vector3, radius: float) -> float:
	var depth := 0.0
	for t: float in [0.0, 0.35, 0.7, 1.0]:
		depth = maxf(depth, _out_of_trunk(knee.lerp(ankle, t), radius * 0.5).length())
	return depth


## L'épaule n'est pas soudée au tronc : elle glisse vers l'avant avec la patte et remonte sous
## la charge. Le bassin, lui, ne bouge qu'avec la colonne.
func _shoulder_slide(leg: Plan.Leg, foot: Foot) -> Vector3:
	var wide := Vector3(leg.widen * leg.side, 0, 0)
	if leg.girdle == 0 or leg.metapod < 0:
		return wide
	var swing := cos(TAU * gait.phase(leg.girdle, leg.side)) * _moving
	if _flying:
		swing = 0.0
	return wide + Vector3(0, 0.030 * (foot.load - 0.4), 0.045 * swing) * plan.hip_height


func _measure(i: int, foot: Foot, excess: float, thigh: Vector3, delta: float) -> void:
	if foot.planted and not _flying:
		worst_slip = maxf(worst_slip, foot.spot.distance_to(foot.contact) + excess)
		if excess > 0.005:
			overreach_frames += 1
	if frames > 10:
		var rate := _knees[i].angle_to(thigh) / delta
		worst_knee_step = maxf(worst_knee_step, rate)
		if rate > deg_to_rad(1500.0):
			knee_spikes += 1
	_knees[i] = thigh


## Oriente un os d'un point à l'autre en gardant sa charnière : pas de vrille parasite.
func _aim(index: int, from: Vector3, to: Vector3, pole: Vector3, rest_pole: Vector3) -> void:
	var bone := plan.bones[index]
	var turned := _frame((to - from).normalized(), pole)
	_turned[index] = turned * _frame(bone.direction(), rest_pole).transposed()
	pose[index] = Transform3D(_turned[index] * bone.rest.basis, from)


func _frame(along: Vector3, hint: Vector3) -> Basis:
	var side := along.cross(hint)
	if side.length_squared() < 0.0001:
		side = along.cross(Vector3.RIGHT if absf(along.x) < 0.9 else Vector3.BACK)
	side = side.normalized()
	return Basis(side, along, side.cross(along))


func _pose_arms() -> void:
	for chain in plan.arms:
		var side := plan.bones[chain[0]].side
		var beat := sin(TAU * gait.phase(0, -side)) * _moving
		for k in chain.size():
			var i := chain[k]
			var bone := plan.bones[i]
			var joint := k - (1 if plan.bones[chain[0]].fused else 0)
			var angle := (
				beat * (0.16 - 0.05 * joint) - 0.35 * gait.run * (1.0 if joint == 1 else 0.0)
			)
			angle += sin(_time * 0.9 + joint + side) * 0.03
			if bone.fused:
				angle = 0.0
			_turned[i] = _turned[bone.parent] * Basis(Vector3.RIGHT, angle)
			var at := _carried(bone.parent, bone.head)
			pose[i] = Transform3D(_turned[i] * bone.rest.basis, at)


# --- Queue et tête ---


func _pose_tail(motor: Motor, delta: float) -> void:
	var floor_height := _supports[0].ground
	if motor.flying or motor.swimming or motor.under:
		floor_height = motor.floor_height if motor.flying else -INF
	var borne := maxf(_wet, _soaring)
	var root := pose[plan.trunk[0]].origin
	_velocity.y = lerpf(_velocity.y, (root.y - _tail_root.y) / delta, 1.0 - exp(-20.0 * delta))
	_tail_root = root
	# La queue vise un port propre au corps, et non la suite de chaque vertèbre précédente : les
	# écarts ne se cumulent pas (ni crochet ni plongeon). Elle fait balancier : la croupe bascule,
	# elle ne suit que d'un cinquième.
	var beat := cos(TAU * (gait.cycle - 0.55)) * gait.gallop + 0.25 * sin(2.0 * TAU * gait.cycle)
	var carry := (
		Basis(Vector3.UP, atan2(_turned[plan.trunk[0]].z.x, _turned[plan.trunk[0]].z.z))
		* Basis(Vector3.RIGHT, lerpf(0.2, 0.9, borne) * _pitch + 0.10 * beat * _moving)
	)
	var before := Vector3.ZERO
	for k in plan.tail.size():
		var bone := plan.bones[plan.tail[k]]
		var along := float(k + 1) / plan.tail.size()
		var from := _carried(bone.parent, bone.head)
		var sway := -_supports[0].yaw * 0.55 * sin(PI * along)
		sway += sin(_time * 0.8 - k * 0.55) * 0.05 * along - _bend * 0.5 * along
		var lazy := sin(_time * 0.61) + 0.6 * sin(_time * 1.37 - k * 0.4)
		sway += lazy * 0.10 * along * (1.0 - _moving) * (1.0 - borne)
		# Au repos, la queue fouette par moments.
		var flick := pow(maxf(sin(_time * 0.53), 0.0), 14.0) * (1.0 - _moving)
		sway += sin(_time * 9.0 - k * 0.8) * 0.22 * along * flick
		sway += _wet * _sinuous * 0.62 * along * sin(TAU * _stroke - 1.5 - k * 0.7)
		var aim := (carry * Basis(Vector3.UP, sway) * bone.direction()).normalized()
		var goal := from + aim * bone.length()
		var w := lerpf(18.0, 9.0, along) / pow(plan.hip_height, 0.4)
		var drift := _tail_velocity[k] - _velocity
		_tail_velocity[k] += (w * w * (goal - _tail_at[k]) - 2.0 * w * drift) * delta
		var at := _tail_at[k] + _tail_velocity[k] * delta
		at.y = maxf(at.y, floor_height + bone.radius_tail * 1.2)
		var free := (at - from).normalized()
		# Limites d'angle : autour du port voulu, puis d'une vertèbre à la suivante.
		var most := lerpf(0.10, 0.34, along)
		var fold := aim.angle_to(free)
		if fold > most:
			free = aim.slerp(free, most / fold)
		if k > 0:
			var bend := before.angle_to(free)
			var supple := lerpf(0.14, 0.34, _wet)
			if bend > supple:
				free = before.slerp(free, supple / bend)
		else:
			# La base part de la croupe, sans coude.
			var rump := (_turned[bone.parent] * bone.direction()).normalized()
			free = rump.slerp(free, 0.6)
		before = free
		at = from + free * bone.length()
		_tail_velocity[k] = (at - _tail_at[k]) / delta
		_tail_at[k] = at
		var i := plan.tail[k]
		_turned[i] = (
			Basis(Quaternion((_turned[bone.parent] * bone.direction()).normalized(), free))
			* _turned[bone.parent]
		)
		pose[i] = Transform3D(_turned[i] * bone.rest.basis, from)


func _advance_gaze(motor: Motor, from: Vector3, delta: float) -> void:
	var goal := Vector2(clampf(motor.turn_rate * 0.45, -0.7, 0.7), 0.0)
	if look_target != Vector3.INF:
		var to := look_target - from
		var yaw := wrapf(atan2(to.x, to.z) - motor.heading, -PI, PI)
		if absf(yaw) < 2.2:
			var up := atan2(to.y, Vector2(to.x, to.z).length())
			var focus := 1.0 - 0.6 * gait.run
			goal = goal.lerp(
				Vector2(clampf(yaw, -HEAD_YAW, HEAD_YAW), clampf(up, -0.6, 0.5)), focus
			)
	# Au calme, la tête va d'un point à un autre par petites saccades, avec des pauses.
	_glance_left -= delta
	if _glance_left < 0.0:
		_glance_left = _whim.randf_range(0.7, 3.2)
		var wide := 0.55 if _whim.randf() < 0.3 else 0.22
		_glance = Vector2(_whim.randf_range(-wide, wide), _whim.randf_range(-0.16, 0.12))
	goal += _glance * (1.0 - _moving) * (1.0 - maxf(_wet, _soaring))
	goal.x = clampf(goal.x, -HEAD_YAW, HEAD_YAW)
	# Le regard tient sa cible puis saute : la tête ne suit pas les petits écarts.
	if goal.distance_to(_gaze_goal) > 0.14:
		_gaze_goal = goal
	_gaze_goal = _gaze_goal.lerp(goal, 1.0 - exp(-0.8 * delta))
	var w := lerpf(12.5, 7.5, _moving) / sqrt(plan.hip_height)
	_gaze_velocity += (w * w * (_gaze_goal - _gaze) - 1.7 * w * _gaze_velocity) * delta
	_gaze += _gaze_velocity * delta


func _pose_head(motor: Motor, delta: float) -> void:
	var skull := plan.bones[plan.head]
	var chest := plan.trunk[-1]
	var root := _carried(chest, plan.bones[chest].tail)
	_advance_gaze(motor, root, delta)
	# À bout de souffle, le cou tombe et la tête hoche au rythme du halètement.
	_gasp = lerpf(_gasp, clampf((0.85 - motor.breath) / 0.6, 0.0, 1.0), 1.0 - exp(-3.0 * delta))
	if not plan.neck.is_empty():
		_pose_neck(motor, root, chest, skull)
	var at := _carried(skull.parent, skull.head)
	# La tête garde son assiette dans le monde : ni le tangage ni le roulis du corps n'y arrivent.
	var steady := (
		Basis(Vector3.UP, motor.heading + _gaze.x)
		* Basis(
			Vector3.RIGHT,
			(
				-_gaze.y
				+ _pitch * lerpf(0.15, 0.6, maxf(_wet, _soaring))
				+ _gasp * (0.16 + 0.09 * sin(_time * 9.0))
			)
		)
		# Au calme, la tête se penche de temps en temps, comme pour écouter.
		* Basis(
			Vector3.BACK,
			_roll * 0.25 - _gaze.x * 0.10 + pow(sin(_time * 0.29), 7.0) * 0.30 * (1.0 - _moving)
		)
	)
	_turned[plan.head] = steady
	pose[plan.head] = Transform3D(steady * skull.rest.basis, at)


func _pose_neck(motor: Motor, root: Vector3, chest: int, skull: Plan.Bone) -> void:
	var rest_root := plan.bones[chest].tail
	var arm := skull.head - rest_root
	# Position voulue de la nuque : celle du corps sans ses secousses, un peu tournée vers la cible.
	var calm := Vector3(motor.position.x, _steady_height, motor.position.y)
	var ahead := rest_root - plan.center
	calm += Basis(Vector3.UP, motor.heading) * Vector3(0, ahead.y, ahead.z)
	var swing := Basis(Vector3.UP, motor.heading + _gaze.x * 0.45)
	var lowered := Basis(Vector3.RIGHT, 0.28 * gait.run - _gaze.y * 0.35 + 0.22 * _gasp)
	var stable := calm + swing * lowered * arm
	var rigid := root + _turned[chest] * arm
	# La nuque reste à portée du garrot : au saut, la tête part avec le corps.
	var goal := rigid + ((stable - rigid) * 0.78).limit_length(arm.length() * 0.30)
	# Un cou se tend ou s'incline, il ne se tasse pas.
	var line := goal - root
	goal = root + line.normalized() * clampf(line.length(), arm.length() * 0.94, arm.length())
	# FABRIK sur la chaîne du cou, reparti de la pose rigide à chaque image : déterministe.
	var points := PackedVector3Array([root])
	for i in plan.neck:
		points.append(root + swing * lowered * (plan.bones[i].tail - rest_root))
	for pass_index in 4:
		points[-1] = goal
		for k in range(points.size() - 2, -1, -1):
			var length := plan.bones[plan.neck[k]].length()
			points[k] = points[k + 1] + (points[k] - points[k + 1]).normalized() * length
		points[0] = root
		for k in range(1, points.size()):
			var length := plan.bones[plan.neck[k - 1]].length()
			points[k] = points[k - 1] + (points[k] - points[k - 1]).normalized() * length
	for k in plan.neck.size():
		var i := plan.neck[k]
		var frame := swing * lowered
		_aim(i, points[k], points[k + 1], frame * Vector3.UP, Vector3.UP)
