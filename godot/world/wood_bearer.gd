extends StaticBody3D
## Soulève le tronc d'un corps qui passe un bois couché, pour que son ventre reste au-dessus
## (`docs/systemes/collisions-du-decor.md`, « Le bois couché du sous-bois »).
##
## La pose tire la hauteur du bassin des pieds : un corps qui enjambe un tronc a les siens de part
## et d'autre, au sol, et son ventre traversait le bois. Mais elle garde toujours le bassin à
## `CLEAR` au moins du sol qu'un rayon trouve sous lui (`_clear_ground` de `rig.gd`,
## `clear_ground` du pont). Ce corps statique est ce sol-là : une planchette sous le bassin, plus
## étroite que l'écart des pattes, dont les rayons passent à côté. Elle n'existe qu'au passage d'un
## bois, et le temps de la pose : `_process`, après celui du monde, la range.

const Rule := preload("res://shore/obstacle_rule.gd")
const Obstacles := preload("res://landscape/obstacles.gd")
const Creature := preload("res://locomotion/creature.gd")
const WoodSolid := preload("res://world/wood_solid.gd")

## Part de la hanche que la pose garde entre le bassin et le sol : celle de `_clear_ground`.
const CLEAR := 0.1
## Jour laissé entre le ventre et le bois, en hanches : la pose peut encore redescendre d'autant.
const GAP := 0.08
## Le corps monte et redescend sur ce chemin : au moins tant de hanches, et tant de secondes.
const EASE_HIPS := 0.6
const EASE_S := 0.6
## Hauteur d'où la montée part et où elle finit, en hanches : sous tout bassin debout.
const LOW := 0.85
## En dessous, en hanches, aucun bassin debout ne touche la planchette : elle s'en va.
const IDLE := 0.9
## La moitié du bois que la règle donne à monter vient peu à peu entre ces hauteurs, en hanches : un
## bois sous le pied n'en donne rien.
const FAINT := 0.15
const FULL := 0.3
## Vitesse la plus grande de la montée et de la descente, en part de celle d'une chute d'une
## demi-hanche (`sqrt(g * hanche)`) : un petit corps bouge plus vite pour sa taille.
const SLEW := 0.95
## Largeur de la planchette, en part de l'écart des pattes au milieu ; longueur, en hanches.
const WIDE := 0.45
const LONG := 0.8
const THICK := 0.1
## Rangée, sous tout relief (m).
const AWAY := -2.0e4

## La planchette porte à cette image. Pour la preuve.
var is_up := false

var _box := BoxShape3D.new()
var _holder := CollisionShape3D.new()
var _plan: Creature.Plan
## Hauteur du bassin debout, et ce que la patte la plus courte peut encore s'étendre (m).
var _stood := 0.0
var _give := 0.0
## Le chemin de montée, lissé : un corps que le bois freine ne le raccourcit pas d'un coup.
var _ease := 0.0
## Hauteur du plancher au-dessus du sol à l'image d'avant (m). Négative : le corps vient d'être
## posé là, il la prend d'un coup.
var _up := -1.0
## Retombé ou sorti de l'eau : son bassin est encore plus bas que debout.
var _landed := false
var _body: Creature
var _at := Vector2.INF
var _near: Array[WoodSolid] = []
var _looked := Vector2.INF
var _reach := 0.0
var _revision := -1


func _init() -> void:
	_holder.shape = _box
	add_child(_holder)
	position.y = AWAY


func _process(_delta: float) -> void:
	stow()


## Oublie le corps : posé ailleurs, il ne monte plus sur rien.
func drop() -> void:
	_looked = Vector2.INF
	_ease = 0.0
	_up = -1.0
	_landed = false
	stow()


## La planchette s'en va, dès que le corps a avancé.
func stow() -> void:
	if is_up:
		is_up = false
		position.y = AWAY
		force_update_transform()


## Entre `guide` et `body.advance`. `walk` : le corps vu par la règle, `ground` : le relief.
func bear(body: Creature, walk: RefCounted, solids: Obstacles, ground: Node, delta: float) -> void:
	stow()
	var motor := body.motor
	# Là où le pas va le mener, freiné ou écarté (`guide`).
	var at: Vector2 = walk.clear
	var far := 1.0 + maxf(motor.speed, motor.airspeed) * delta * 4.0
	if body != _body or at.distance_to(_at) > far:
		drop()
	_body = body
	_at = at
	if motor.flying or motor.swimming or motor.under or body._carcass != null:
		# Il retombera ou ressortira : le bois le lève alors peu à peu.
		_ease = 0.0
		_up = 0.0
		_landed = true
		return
	var ahead := motor.forward()
	var hip: float = walk.hip
	var way := maxf(EASE_HIPS * hip, EASE_S * motor.speed)
	_ease = way if _ease == 0.0 else lerpf(_ease, way, 1.0 - exp(-4.0 * delta))
	_look(solids, at, walk.length + walk.girth + _ease)
	if _near.is_empty() and _up <= LOW * hip:
		_ease = 0.0
		return
	# Le bassin, vu du corps, comme à l'image d'avant ; dans une pente, son sol n'est pas le même.
	var hips: Vector3 = body.rig.root_at()
	var off := Vector2(hips.x, hips.z) - motor.position + at
	var level: float = ground.height(off.x, off.y)
	var want := _height(body, walk, at, ahead, ground, level) - level
	var pace := SLEW * sqrt(9.81 * hip) * delta
	var least := LOW * hip
	_landed = _landed and _up < IDLE * hip and hips.y - level < least
	if _landed:
		least = hips.y - level
	_up = want if _up < 0.0 else move_toward(maxf(_up, least), want, pace)
	if _up < IDLE * hip and (not _landed or want <= LOW * hip):
		return
	position = Vector3(off.x, level + _up - CLEAR * hip - _box.size.y * 0.5, off.y)
	rotation.y = motor.heading
	force_update_transform()
	is_up = true


## Les solides couchés d'alentour, cherchés de temps en temps.
func _look(solids: Obstacles, at: Vector2, reach: float) -> void:
	if _revision == solids.revision and at.distance_to(_looked) < 0.5 and reach + 0.5 <= _reach:
		return
	_revision = solids.revision
	_looked = at
	_reach = reach + 1.0
	_near.clear()
	for solid in solids.near(at, _reach):
		if solid is WoodSolid:
			_near.append(solid)


## La hauteur sous laquelle le bassin ne descend pas, à cette place. `level` : le sol sous lui.
func _height(
	body: Creature, walk: RefCounted, at: Vector2, ahead: Vector2, ground: Node, level: float
) -> float:
	var hip: float = walk.hip
	# Ce que le sol monte par mètre de marche.
	var slope := 0.0
	var low := level + LOW * hip
	var out := low
	var belly := PackedVector2Array()
	for solid in _near:
		var span := _span(solid, at, ahead, walk.girth * 0.5)
		if span.z <= solid.base:
			continue
		# Son dessus sur la ligne de marche, à la hauteur du corps, et ce qu'il monte par mètre.
		var level_by := span.z + solid.rise * (at - solid.at).dot(solid.axis)
		var climb := solid.rise * ahead.dot(solid.axis)
		var step := clampf(0.0, span.x, span.y)
		# Sa hauteur se prend du sol où il est : d'ici, la pente en déciderait.
		var edge := at + ahead * step
		var tip := level_by + climb * step
		var foot: float = ground.height(edge.x, edge.y)
		var case: int = walk.held.get(solid.id, -1)
		if case < 0:
			var high: float = solid.top_at(edge) - foot
			var across := Rule.across(solid, ahead)
			case = Rule.case_of(high, across, solid.flat, hip, walk.length, 0.0, walk.reach)
		if case == Rule.Case.STOPPED:
			continue
		if belly.is_empty():
			_fit(body)
			belly = _belly(body, ahead)
			var front := at + ahead * hip
			var back := at - ahead * hip
			slope = (ground.height(front.x, front.y) - ground.height(back.x, back.y)) / (2.0 * hip)
		for under in belly:
			# Du bois le plus proche de ce point du ventre, le long de la marche.
			var gap := clampf(0.0, span.x - under.x, span.y - under.x)
			var share := smoothstep(0.0, 1.0, 1.0 - absf(gap) / _ease)
			# Encore loin, il compte pour sa hauteur sur son sol : la pente, le corps la monte déjà.
			var over := level_by + climb * clampf(under.x, span.x, span.y) - slope * gap
			var need := over + under.y + GAP * hip
			if need > low:
				out = maxf(out, lerpf(low, need, share))
		# La règle le soulève aussi de la moitié du bois, tant que ses pattes tiennent le sol.
		var off := absf(clampf(0.0, span.x, span.y))
		var tall := level + _stood + minf(maxf(tip - foot, 0.0) * 0.5, _give)
		var part := smoothstep(0.0, 1.0, 1.0 - off / _ease)
		part *= smoothstep(FAINT * hip, FULL * hip, tip - foot)
		out = maxf(out, lerpf(low, tall, part))
	return out


## Où la ligne de marche entre dans ce bois et en sort (m, depuis `at`), et le plus haut qu'elle y
## trouve ; élargi de `side` pour les flancs. Sous le pied s'il est à côté.
func _span(solid: Obstacles.Solid, at: Vector2, ahead: Vector2, side: float) -> Vector3:
	var half := solid.half + Vector2.ONE * side
	var across := solid.axis.orthogonal()
	var off := at - solid.at
	var from := Vector2(off.dot(solid.axis), off.dot(across)) / half
	var step := Vector2(ahead.dot(solid.axis), ahead.dot(across)) / half
	var pace := step.length_squared()
	var middle := -from.dot(step) / pace
	var level := (from + step * middle).length()
	if level >= 1.0:
		return Vector3(0.0, 0.0, -INF)
	var reach := sqrt((1.0 - level * level) / pace)
	var edge := sqrt(clampf(solid.flat, 0.0, 0.98))
	var fall := maxf(level - edge, 0.0) / (1.0 - edge)
	var top := lerpf(solid.base, solid.top, sqrt(1.0 - fall * fall))
	return Vector3(middle - reach, middle + reach, top)


## Le dessous du tronc, tel qu'il est posé : place le long de la marche depuis le milieu du corps,
## et de combien il pend sous le bassin (m).
func _belly(body: Creature, ahead: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var pose: Array[Transform3D] = body.rig.pose
	if pose.is_empty():
		return out
	var plan := body.plan
	var at := body.motor.position
	var root: float = body.rig.root_at().y
	for i in plan.trunk:
		var bone := plan.bones[i]
		var head := pose[i].origin
		var tail := head + pose[i].basis.y * bone.head.distance_to(bone.tail)
		for end: Array in [[head, bone.radius_head], [tail, bone.radius_tail]]:
			var p: Vector3 = end[0]
			var along := (Vector2(p.x, p.z) - at).dot(ahead)
			out.append(Vector2(along, root - p.y + float(end[1])))
	return out


func _fit(body: Creature) -> void:
	if _plan == body.plan:
		return
	_plan = body.plan
	var plan := body.plan
	var hip: float = plan.hip_height
	var astride := hip
	_give = INF
	_stood = plan.bones[plan.trunk[0]].head.y
	for leg in plan.legs:
		astride = minf(astride, absf(leg.contact.x))
		_give = minf(_give, leg.safe_reach - leg.contact.distance_to(plan.bones[leg.upper].head))
	_give = maxf(_give, 0.0) if is_finite(_give) else 0.0
	_box.size = Vector3(maxf(astride * 2.0 * WIDE, 0.02 * hip), THICK * hip, LONG * hip)
	_box.margin = 0.001
