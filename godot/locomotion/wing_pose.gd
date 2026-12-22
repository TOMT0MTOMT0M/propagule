extends RefCounted
## Geste des ailes : où vont l'épaule, le coude, le poignet et chaque rayon, ouverts ou repliés.
## Le repli : l'éventail se ferme et le bras se plie en Z contre l'épaule, comme l'aile d'un
## oiseau ; les rayons pointent ensemble vers la queue. La forme du paquet est dans `veil_cloth.gd`.
## La souplesse (rayons qui ploient, membrane) vient ensuite, dans `veil_cloth.gd`.

const Plan := preload("body_plan.gd")
const Motor := preload("motor.gd")
const Flesh := preload("flesh.gd")
## Rang du joint le long d'un rayon, sur ROWS - 1 tronçons.
const HINGE := 5
## Plané, en radians, paire avant puis paires arrière : dièdre au-dessus de l'horizontale, flèche,
## et relèvement en plus du bout des rayons. Les deux paires ne se superposent ainsi jamais.
const GLIDE_RAISE := [0.34, 0.06]
const GLIDE_SWEEP := [0.11, 0.30]
const GLIDE_TIP := [0.13, 0.08]
## Respiration du plané : amplitude, battements par seconde, et correction en virage.
const BREATH := 0.05
const BREATH_RATE := 0.33
const TRIM := 0.5


class Fold:
	var wing: Plan.Wing
	## 1 grande ouverte, 0 pliée, et vitesse du geste.
	var open := 0.0
	var rate := 0.0
	## Épaule, coude(s), poignet dans le monde.
	var spar := PackedVector3Array()
	## Sens de chaque rayon avant et après le pli transversal.
	var inner := PackedVector3Array()
	var outer := PackedVector3Array()
	var length := PackedFloat32Array()
	## Avancement du repli de l'éventail et du bras, de 0 à 1.
	var fan := 1.0
	var arm := 1.0
	var frame := Basis.IDENTITY


var folds: Array[Fold] = []
var _plan: Plan
## Au toucher, les ailes restent un instant mi-ouvertes avant de se ranger.
var _held := 0.0
var _flew := false
## De 0 à 1 : les ailes se tiennent à l'horizontale plutôt que dans le roulis du corps.
var _level := 0.0
## De 0 à 1 : part du plané dans la pose, et horloge de sa respiration.
var _glide := 0.0
var _clock := 0.0


func setup(plan: Plan) -> void:
	_plan = plan
	folds.clear()
	for pair in 4:
		for wing in plan.wings:
			if wing.pair != pair:
				continue
			var fold := Fold.new()
			fold.wing = wing
			fold.spar.resize(wing.spar.size() + 1)
			fold.inner.resize(wing.rays.size())
			fold.outer.resize(wing.rays.size())
			for ray in wing.rays:
				var length := 0.0
				for i in ray:
					length += plan.bones[i].length()
				fold.length.append(length)
			folds.append(fold)


## Ouverture moyenne, de 0 à 1.
func opened() -> float:
	return folds[0].open if not folds.is_empty() else 0.0


func pose(
	motor: Motor, turned: Array[Basis], placed: Array[Transform3D], flesh: Flesh, delta: float
) -> void:
	var goal := 0.0
	if motor.flying:
		goal = 1.0 - 0.34 * motor.tuck
	elif _flew:
		_held = 0.18
	_flew = motor.flying
	var landing := false
	if _held > 0.0 and not motor.flying:
		_held -= delta
		goal = 0.62
		landing = true
	# Au frein comme au sol : le roulis du virage ne tombe pas d'un coup au toucher.
	var level := smoothstep(0.15, 0.8, motor.brake) if motor.flying else 1.0
	_level = move_toward(_level, level, delta * 4.0)
	# Le plané s'efface devant le battement, le piqué et le frein ; au sol il tombe vite, pour
	# que les ailes touchent à plat.
	var soar := 0.0
	if motor.flying:
		soar = (1.0 - clampf(motor.flap, 0.0, 1.0)) * (1.0 - smoothstep(0.1, 0.7, motor.brake))
		soar *= 1.0 - smoothstep(0.0, 0.6, motor.tuck)
	_glide = move_toward(_glide, soar, delta * (2.2 if motor.flying else 8.0))
	_clock += delta
	for fold in folds:
		# L'aile arrière se range la première et s'ouvre la dernière : elle passe dessous.
		var w := 6.5 if goal > fold.open else (12.0 if landing else 9.5)
		w *= 1.0 if fold.wing.pair == 0 else (0.85 if goal > fold.open else 1.2)
		fold.rate += (w * w * (goal - fold.open) - 2.0 * w * fold.rate) * delta
		fold.open = clampf(fold.open + fold.rate * delta, 0.0, 1.0)
		var shut := 1.0 - fold.open
		fold.fan = smoothstep(0.0, 0.72, shut)
		fold.arm = smoothstep(0.10, 0.88, shut)
		_place(fold, motor, turned, placed, flesh)


func _place(
	fold: Fold, motor: Motor, turned: Array[Basis], placed: Array[Transform3D], flesh: Flesh
) -> void:
	var wing := fold.wing
	var base := turned[wing.trunk]
	fold.frame = _along_back(placed, turned, base).slerp(base, 0.25)
	var ceiling := INF
	if wing.pair > 0:
		ceiling = _under(fold, base)
	var side := float(wing.side)
	# Le bout des rayons remonte un peu plus que leur base.
	var tip := _glide * (GLIDE_TIP[mini(wing.pair, 1)] as float)
	var at := placed[wing.trunk].origin
	at += base * (_plan.bones[wing.spar[0]].head - _plan.bones[wing.trunk].head)
	fold.spar[0] = at
	for k in wing.spar.size():
		var index := wing.spar[k]
		var free := _beaten(wing, index, base, motor, k * 0.35, 0.5, fold.open, ceiling)
		var laid := Vector3(0.31 * side, 0.27, -0.90)
		if wing.spar.size() == 1:
			# Un seul os : il se couche vers l'arrière, contre la hanche.
			laid = Vector3(0.42 * side, 0.34, -0.84)
		elif k % 2 == 1:
			laid = Vector3(-0.05 * side, -0.06, 1.0)
		var way := _between(free * _plan.bones[index].direction(), fold.frame * laid, fold.arm)
		var length := _plan.bones[index].length()
		var reach_end := at + way * length
		if k > 0 or wing.spar.size() == 1:
			var clear := _clear(reach_end, 0.014, wing, flesh)
			way = (clear - at).normalized()
			reach_end = at + way * length
		_turn(index, free, way, at, turned, placed)
		at = reach_end
		fold.spar[k + 1] = at
	var last := maxi(wing.rays.size() - 1, 1)
	for r in wing.rays.size():
		var rank := float(r) / last
		var first := wing.rays[r][0]
		var late := 0.75 + 0.35 * rank
		var free := _beaten(wing, first, base, motor, late, 1.0, fold.open, ceiling)
		# Repliés, les rayons s'empilent en toit : le bord d'attaque en bas, l'arrière contre
		# l'échine.
		var laid := Vector3(-0.055 * side, lerpf(-0.07, 0.0, rank), -1.0)
		if wing.pair > 0:
			laid = Vector3(-0.06 * side, lerpf(-0.10, 0.02, rank), -1.0)
		laid = fold.frame * laid.normalized()
		var way := _between(free * _plan.bones[first].direction(), laid, fold.fan)
		way = _ray_clear(at, way, fold.length[r] * 0.55, wing, flesh)
		fold.inner[r] = way
		var bent := way
		if wing.rays[r].size() > 1:
			var second := wing.rays[r][1]
			var tail := _beaten(
				wing, second, base, motor, late + 0.45, 1.0, fold.open, ceiling, tip
			)
			bent = _between(tail * _plan.bones[second].direction(), way, fold.fan)
		fold.outer[r] = bent
		_turn(first, free, way, at, turned, placed)
		if wing.rays[r].size() > 1:
			var knee := at + way * _plan.bones[first].length()
			_turn(wing.rays[r][1], free, fold.outer[r], knee, turned, placed)


## Pose battue ou planée d'un os d'aile, membrane tendue, depuis le tronc et non l'os précédent.
func _beaten(
	wing: Plan.Wing,
	index: int,
	base: Basis,
	motor: Motor,
	late: float,
	reach: float,
	open: float,
	ceiling: float,
	tip := 0.0
) -> Basis:
	var phase := TAU * (motor.beat - 0.10 * wing.pair) - late
	var beat := cos(phase)
	# La voile se rétracte un peu en remontant.
	var tuck := 0.16 * motor.flap * maxf(sin(phase + PI), 0.0) * open
	# En piqué, les ailes se ramènent vers l'arrière, le long du corps.
	var sweep := (1.5 - _plan.sweep_of(index)) * tuck + 1.15 * motor.tuck * open
	# En frein, elles se tiennent à l'horizontale, même si le corps sort d'un virage.
	var right := base.x
	var roll := asin(clampf(right.y, -1.0, 1.0)) * _level
	# L'aile arrière, petite, suit davantage le corps : mise à plat, elle y entrerait.
	roll *= 1.0 if wing.pair == 0 else 0.35
	base = Basis(base.z.normalized(), -roll) * base
	var size := 0.72 if wing.pair == 0 else 0.5
	# Sans battement ni plané, les ailes sont à plat.
	var carried := 0.10 + 0.05 * late * clampf(motor.load, 0.0, 2.0)
	var raised := lerpf(-0.02, carried, motor.flap) + 0.22 * motor.brake
	raised += motor.flap * size * beat * lerpf(0.65, 1.0, reach)
	raised += _soaring(wing, right.y, late, reach) + tip
	sweep += _glide * (GLIDE_SWEEP[mini(wing.pair, 1)] as float)
	raised = minf(raised, ceiling)
	var feather := -0.20 * motor.brake + 0.20 * motor.flap * sin(phase)
	return (
		base
		* Basis(Vector3.BACK, wing.side * raised)
		* Basis(Vector3.RIGHT, feather)
		* Basis(Vector3.UP, wing.side * sweep)
	)


## Dièdre du plané, jamais figé : une respiration lente, qui monte de la base vers le bout, et
## l'aile basse d'un virage qui se relève pour corriger le roulis (`lean` : roulis du corps).
func _soaring(wing: Plan.Wing, lean: float, late: float, reach: float) -> float:
	var phase := TAU * BREATH_RATE * _clock - late - 0.9 * wing.pair
	var breath := BREATH * reach * (sin(phase) + 0.4 * sin(2.3 * phase + 1.7 * wing.side))
	var trim := TRIM * maxf(-wing.side * lean, 0.0)
	return _glide * ((GLIDE_RAISE[mini(wing.pair, 1)] as float) + breath + trim)


## L'aile arrière passe toujours sous celle de devant : angle le plus haut qui lui est permis.
func _under(fold: Fold, base: Basis) -> float:
	for other in folds:
		if other.wing.side == fold.wing.side and other.wing.pair == fold.wing.pair - 1:
			var last := other.inner.size() - 1
			var tip := other.spar[-1] + other.inner[last] * other.length[last]
			var most := INF
			for point: Vector3 in [other.spar[-1], tip]:
				var local := base.transposed() * (point - other.spar[0])
				most = minf(most, atan2(local.y, maxf(local.x * fold.wing.side, 0.05)))
			return most - 0.16
	return INF


## Repère du dos : de la croupe au garrot, pour coucher les voiles sur un corps qui se courbe.
func _along_back(placed: Array[Transform3D], turned: Array[Basis], base: Basis) -> Basis:
	var first := _plan.trunk[0]
	var last := _plan.trunk[-1]
	var way := (placed[last].origin - placed[first].origin).normalized()
	if _plan.trunk.size() < 2:
		return base
	var up := (turned[first].y + turned[last].y).normalized()
	var across := up.cross(way).normalized()
	return Basis(across, way.cross(across), way)


func _between(free: Vector3, laid: Vector3, amount: float) -> Vector3:
	if amount <= 0.0:
		return free.normalized()
	return free.normalized().slerp(laid.normalized(), amount)


func _clear(point: Vector3, margin: float, wing: Plan.Wing, flesh: Flesh) -> Vector3:
	point = flesh.push(point, margin, flesh.rear)
	point = flesh.push(point, margin, flesh.front)
	return flesh.push(point, margin, flesh.legs[1 if wing.side > 0 else 0])


## Rayon écarté du corps par rotation autour du poignet, sans changer de longueur.
func _ray_clear(
	root: Vector3, way: Vector3, length: float, wing: Plan.Wing, flesh: Flesh
) -> Vector3:
	for pass_index in 2:
		for s: float in [1.0, 0.7, 0.4]:
			var point := root + way * length * s
			var clear := _clear(point, 0.012, wing, flesh)
			if clear != point:
				way = (clear - root).normalized()
	return way


func _turn(
	index: int,
	free: Basis,
	way: Vector3,
	at: Vector3,
	turned: Array[Basis],
	placed: Array[Transform3D]
) -> void:
	var bone := _plan.bones[index]
	turned[index] = Basis(Quaternion((free * bone.direction()).normalized(), way)) * free
	placed[index] = Transform3D(turned[index] * bone.rest.basis, at)
