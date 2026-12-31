extends RefCounted
# Deux chemins vivent ici : Rust par défaut, GDScript en repli. Changer un réglage dans les deux.
# gdlint: disable=max-file-lines
## Une aile en tissu : les rayons ploient et traînent, la membrane tendue entre eux est une nappe
## de points tenue par des liens qui ne résistent qu'à l'étirement (dynamique par positions).
## `wing_pose.gd` donne où vont les rayons ; ici on trouve où ils sont vraiment, contre le corps
## (`flesh.gd`), l'échine et le sol. Les plis fins naissent de l'étoffe en trop, dessinés par
## `wing.gdshader`. Tout est relatif à `origin`, un point qui suit le corps.
##
## `solve` ne lit que ses propres tableaux et ceux de l'aile du dessous (`below`), résolue avant
## elle. En GDScript, une aile après l'autre : `docs/technique/gdscript-et-fils.md`.
##
## Le même solveur existe en Rust (`VeilSolver`, `creature_mesh::veil_cloth`) : changer un réglage
## ici oblige à le changer là-bas. Le pont ne répond qu'au fil principal.

const Plan := preload("body_plan.gd")
const Flesh := preload("flesh.gd")
const WingPose := preload("wing_pose.gd")
const HINGE := WingPose.HINGE
const ROWS := 10
const COLS := 5
const PLEATS := 6.0
## Pas de toile par image ; un tour de liens chacun.
const SUBSTEPS := 2
## Attache à longue portée : un point ne s'éloigne pas de son ancrage au-delà de ce repos.
const REACH := 1.10
## Saut d'une attache en une image au-delà duquel la vitesse acquise est oubliée (mètres).
const JUMP := 0.12
## Mouvement des cibles en deçà duquel une aile fermée n'est résolue qu'une image sur deux.
const STILL := 0.004
## Écart gardé entre la membrane et la peau, en mètres pour une hanche à un mètre.
const SKIN := 0.026
## Relief de l'aile du dessous : mailles le long du dos et en travers, écart gardé au-dessus.
const RELIEF := Vector2i(26, 14)
const LAYER := 0.034

## Vrai : résoudre par `VeilSolver` si le pont le porte. `--veil=rust` ou `--veil=gdscript` (après
## `--`) l'emporte, pour comparer.
static var rust := true
static var _asked := false

var fold: WingPose.Fold
var panels := 0
## Position (xyz) puis pli (xyz sens, w ampleur) de chaque point : ce que lit le shader.
var sheet := PackedVector4Array()
## Rayons : `ROWS` points chacun, relatifs à `origin`.
var ray := PackedVector3Array()
var rays := 0
## Air relatif, humidité, poids du corps ressenti : donnés avant chaque pas.
var air := Vector3.ZERO
var push := Vector3.ZERO
var soak := 0.0
var load := 0.0
var speed := 0.0
## Sol sous le pli transversal puis sous le bout de chaque rayon.
var floors := PackedFloat32Array()
var origin := Vector3.ZERO
var pins := PackedVector3Array()
## Aile du même côté sur laquelle celle-ci se couche, si elle existe.
var below: RefCounted
## Où se trouvent les pires défauts de la dernière mesure (lu par le banc).
var where := {}

var _plan: Plan
var _flesh: Flesh
var _scale := 1.0
var _clock := 0.0
var _side := 1.0
var _closing := 0.0
var _aim := PackedVector3Array()
var _pull := PackedVector3Array()
var _speed := PackedVector3Array()
var _at := PackedVector3Array()
var _flow := PackedVector3Array()
var _width := PackedFloat32Array()
var _long := PackedFloat32Array()
## Bord extérieur du panneau du flanc : tronçon du bras (ou -1 pour le dernier rayon), fraction.
var _rim := PackedVector2Array()
var _pin_bone := PackedInt32Array()
var _pin_local := PackedVector3Array()
var _born := false
## Cumul du fil de toile depuis le poignet, au repos.
var _from_root := PackedFloat32Array()
## Capsules du corps à portée de ce qu'on est en train de poser.
var _by_rear := PackedInt32Array()
var _by_front := PackedInt32Array()
var _low_box := PackedVector3Array()
var _high_box := PackedVector3Array()
var _seen := PackedVector3Array()
var _owed := 0.0
## Longueur et hauteur du paquet fermé, et part fermée de chaque rang (la base s'ouvre la première).
var _reach := 0.0
var _deep := 0.0
var _stow := PackedFloat32Array()
var _near := PackedInt32Array()
var _relief := PackedFloat32Array()
var _relief_axes := Basis.IDENTITY
var _relief_low := Vector2.ZERO
var _relief_cell := Vector2.ONE
## Solveur Rust de cette aile ; `null` : le calcul reste en GDScript.
var _solver: Object
var _jump := Vector3.ZERO


func setup(plan: Plan, flesh: Flesh, state: WingPose.Fold, blocks: Array) -> void:
	_plan = plan
	_flesh = flesh
	fold = state
	rays = state.wing.rays.size()
	panels = blocks.size()
	_side = float(state.wing.side)
	_scale = plan.hip_height
	ray.resize(rays * ROWS)
	_aim.resize(rays * ROWS)
	_pull.resize(rays * ROWS)
	_speed.resize(rays * ROWS)
	floors.resize(rays * 2)
	floors.fill(-INF)
	_at.resize(panels * ROWS * COLS)
	_flow.resize(panels * ROWS * COLS)
	sheet.resize(panels * ROWS * COLS * 2)
	var fore: bool = state.wing.pair == 0
	_reach = state.length[-1] * (1.25 if fore else 0.95)
	_deep = _scale * (0.22 if fore else 0.09)
	_stow.resize(ROWS)
	_near = flesh.rear.duplicate()
	_near.append_array(flesh.legs[1 if _side > 0.0 else 0])
	for block: Dictionary in blocks:
		_measure(block)
	_from_root = _long.duplicate()
	for n in _from_root.size():
		if n % (ROWS * COLS) >= COLS:
			_from_root[n] += _from_root[n - COLS]
	_read_rim(blocks[-1])
	_hire()


static func wants_rust() -> bool:
	if not _asked:
		_asked = true
		for argument in OS.get_cmdline_user_args():
			if argument == "--veil=rust":
				rust = true
			elif argument == "--veil=gdscript":
				rust = false
	return rust and ClassDB.class_exists("VeilSolver")


func on_rust() -> bool:
	return _solver != null


## Confie l'aile au solveur Rust, avec la forme et le corps mesurés ici.
func _hire() -> void:
	_solver = null
	if not wants_rust():
		return
	var shape := {
		"side": _side,
		"fore": fold.wing.pair == 0,
		"scale": _scale,
		"length": fold.length,
		"spar": fold.spar.size(),
		"width": _width,
		"long": _long,
		"rim": _rim,
	}
	var made: Object = ClassDB.instantiate("VeilSolver")
	if made.call("setup", shape, _capsules()):
		_solver = made
	else:
		push_warning("VeilCloth: VeilSolver refused the wing, GDScript keeps it")


func _capsules() -> Dictionary:
	return {
		"square": _flesh.square,
		"thick": _flesh.thick,
		"taper": _flesh.taper,
		"near": _near,
		"front": _flesh.front,
	}


## Squelette de calcul relu : nouvelle pose, nouvelles capsules, l'étoffe renaît.
func rebind(flesh: Flesh, state: WingPose.Fold) -> void:
	fold = state
	_flesh = flesh
	_born = false
	if _solver != null and not _solver.call("set_body", _capsules()):
		push_warning("VeilCloth: VeilSolver refused the new body, back to GDScript")
		_solver = null


## Longueurs au repos d'un panneau, lues sur la nappe calculée en Rust.
func _measure(block: Dictionary) -> void:
	var grid: PackedVector3Array = block["points"]
	var across: int = block["across"]
	var rows: int = block["rows"]
	var lines: Array[PackedVector3Array] = []
	for r in ROWS:
		var line := PackedVector3Array()
		var row := roundi(float(r) * (rows - 1) / (ROWS - 1)) * across
		for c in COLS:
			var u := float(c) * (across - 1) / (COLS - 1)
			var k := mini(int(u), across - 2)
			line.append(grid[row + k].lerp(grid[row + k + 1], u - k))
		lines.append(line)
		var width := 0.0
		for c in COLS - 1:
			width += line[c].distance_to(line[c + 1])
		_width.append(width)
	for r in ROWS:
		for c in COLS:
			_long.append(lines[r][c].distance_to(lines[r - 1][c]) if r > 0 else 0.0)


func _read_rim(block: Dictionary) -> void:
	var wing := fold.wing
	var arm := 0.0
	for i in wing.spar:
		arm += _plan.bones[i].length()
	var whole := arm + fold.length[-1]
	for r in ROWS:
		var left := whole * r / (ROWS - 1)
		var seat := Vector2(-1, 0)
		for k in wing.spar.size():
			var length := _plan.bones[wing.spar[k]].length()
			if left <= length:
				seat = Vector2(k, left / length)
				break
			left -= length
		if seat.x < 0:
			seat.y = clampf(left / fold.length[-1], 0.0, 1.0)
		_rim.append(seat)
		var row: int = roundi(float(r) * (block["rows"] - 1) / (ROWS - 1))
		var bone: int = block["pins"][row]
		var point: Vector3 = block["points"][row * block["across"] + block["across"] - 1]
		_pin_bone.append(bone)
		_pin_local.append(_plan.bones[bone].rest.affine_inverse() * point)
	pins.resize(ROWS)


## À appeler avant `solve`, hors des tâches : ancre les pinces du flanc et vise les rayons.
func aim(shown: Array[Transform3D], center: Vector3, jump: Vector3) -> void:
	origin = center
	_jump = jump
	for r in ROWS:
		pins[r] = shown[_pin_bone[r]] * _pin_local[r] - center
	var wrist := fold.spar[-1] - center
	var up := fold.frame.y
	# Ouverts, les rayons s'arquent sous la charge ; au repos ils restent droits.
	var bow := (0.09 * clampf(load, 0.0, 2.0) - 0.05) * fold.open
	for k in rays:
		var length := fold.length[k]
		var step := length / (ROWS - 1)
		var place := wrist
		for i in ROWS:
			if i > 0:
				place += (fold.inner[k] if i <= HINGE else fold.outer[k]) * step
			var s := float(i) / (ROWS - 1)
			# Ouverts, ils filent aussi vers l'arrière en bout : le bord d'attaque s'arrondit.
			var lead := 1.0 - float(k) / maxi(rays - 1, 1)
			var swept := 0.11 * lead * fold.open * length * s * s
			_aim[k * ROWS + i] = place + up * (bow * length * s * s) - fold.frame.z * swept
	if not _born or jump.length() > 1.5:
		_born = false


func solve(delta: float) -> void:
	if _solver != null:
		_solve_rust(delta)
		return
	_clock += delta
	_owed += delta
	if _rests():
		return
	var dt := clampf(_owed, 0.002, 0.034)
	_owed = 0.0
	_measure_capsules()
	_read_below()
	var closed := smoothstep(0.30, 0.97, fold.fan)
	if fold.rate < -0.15:
		_closing = move_toward(_closing, 1.0, dt * 8.0)
	elif fold.rate > 0.15:
		_closing = move_toward(_closing, 0.0, dt * 8.0)
	# À l'ouverture les rangs se libèrent franchement l'un après l'autre, de la base au bout.
	var stagger := lerpf(1.6, 0.5, _closing)
	for r in ROWS:
		var s := float(r) / (ROWS - 1)
		var order := lerpf(1.0 - s, s, _closing)
		_stow[r] = clampf(closed * (1.0 + stagger) - stagger * order, 0.0, 1.0)
	_bend_rays(dt)
	_stretch(dt)
	_born = true


## Même résultat, au même endroit, que le chemin GDScript. Un refus rend l'aile au GDScript pour de
## bon.
func _solve_rust(delta: float) -> void:
	var under := PackedVector3Array()
	if below != null and below._born:
		under = below._at
	var made: PackedVector4Array = _solver.call(
		"step",
		PackedFloat32Array([delta, fold.fan, fold.open, fold.rate, soak, load, speed]),
		origin,
		_jump,
		fold.frame,
		air,
		push,
		fold.spar,
		_aim,
		pins,
		_flesh.from,
		_flesh.axis,
		floors,
		under
	)
	if made.is_empty():
		push_warning("VeilCloth: VeilSolver refused a step, back to GDScript")
		_solver = null
		_born = false
		solve(delta)
		return
	sheet = made
	_at = _solver.call("points")
	ray = _solver.call("rays")
	_born = true


## Fermée et immobile, l'aile saute une image sur deux : rien ne bouge autour d'elle.
func _rests() -> bool:
	var still := _born and fold.fan > 0.97 and absf(fold.rate) < 0.05 and _owed < 0.02
	if not still:
		_seen = _aim.duplicate()
		_seen.append_array(pins)
		return false
	for n in _aim.size():
		if _aim[n].distance_squared_to(_seen[n]) > STILL * STILL:
			return false
	for r in ROWS:
		if pins[r].distance_squared_to(_seen[_aim.size() + r]) > STILL * STILL:
			return false
	return true


func _measure_capsules() -> void:
	_low_box.resize(_flesh.count)
	_high_box.resize(_flesh.count)
	for i in _flesh.count:
		var a := _flesh.from[i]
		var b := a + _flesh.axis[i]
		var wide := Vector3.ONE * (_flesh.thick[i] + maxf(_flesh.taper[i], 0.0) + SKIN * _scale)
		_low_box[i] = a.min(b) - wide
		_high_box[i] = a.max(b) + wide


## Ne garde que les capsules qui peuvent toucher ces points (relatifs à `origin`).
func _gather(points: PackedVector3Array, room: float) -> void:
	var low := points[0]
	var high := points[0]
	for point in points:
		low = low.min(point)
		high = high.max(point)
	var box := AABB(low + origin, high - low).grow(room)
	_by_rear.clear()
	_by_front.clear()
	for i in _near:
		if box.intersects(AABB(_low_box[i], _high_box[i] - _low_box[i])):
			_by_rear.append(i)
	for i in _flesh.front:
		if box.intersects(AABB(_low_box[i], _high_box[i] - _low_box[i])):
			_by_front.append(i)


# --- Rayons ---


func _bend_rays(dt: float) -> void:
	var shut := fold.fan
	var closed := smoothstep(0.30, 0.97, shut)
	var wrist := _aim[0]
	var margin := SKIN * _scale * 0.8
	var stiff := lerpf(1.0, 1.7, shut) / sqrt(_scale / 0.37)
	_gather(_aim, 0.2 * _scale)
	for k in rays:
		var length := fold.length[k]
		var step := length / (ROWS - 1)
		var before := wrist
		for i in ROWS:
			var n := k * ROWS + i
			var goal := _aim[n]
			if not _born:
				_pull[n] = goal
				_speed[n] = Vector3.ZERO
			var drive := (goal - _pull[n]) / dt
			_pull[n] = goal
			if i == 0 or not _born:
				ray[n] = goal
				_speed[n] = drive
				before = goal
				continue
			var s := float(i) / (ROWS - 1)
			# Raide à la racine, souple au bout ; l'air freine ce que le poignet emporte.
			var w := minf(lerpf(62.0, 23.0, sqrt(s)) * stiff, 0.9 / dt)
			var pace := _speed[n]
			pace += (w * w * (goal - ray[n]) + 1.1 * w * (drive * 0.72 - pace)) * dt
			pace += (push - Vector3(0, 2.5 * soak, 0)) * (dt * s)
			var place := ray[n] + pace * dt
			var most := lerpf(0.17, 0.035, shut) * s * length
			var off := place - goal
			if off.length_squared() > most * most:
				place = goal + off.normalized() * most
			place = before + (place - before).normalized() * step
			if shut > 0.2 or i < 4:
				place = _outside(place, margin, shut)
			if shut > 0.2:
				place = _over(place)
			place.y = maxf(place.y, _low(k, s))
			_speed[n] = (place - ray[n]) / dt
			ray[n] = place
			before = place
	_keep_order()
	# Fermée, l'aile ne bat plus au hasard : chaque rayon rejoint sa place dans le paquet, puis
	# rien ne reste sous la peau, ouverte ou non.
	for k in rays:
		for i in ROWS:
			var n := k * ROWS + i
			# À l'ouverture, un rayon quitte le paquet d'un bloc : retenu par le bout seulement,
			# il se roulait en petit amas. La toile, elle, se libère de la base au bout.
			var held := lerpf(clampf(closed * 2.2 - 1.2, 0.0, 1.0), _stow[i], _closing)
			if i > 0 and held > 0.0:
				ray[n] = ray[n].lerp(_packed(k, float(i) / (ROWS - 1), margin), held)
				_speed[n] *= 1.0 - held
	_keep_order()
	_gather(ray, 0.08 * _scale)
	# Jamais plus long qu'au repos ; le sol, puis le dessous, puis la peau ont le dernier mot.
	for k in rays:
		var step := fold.length[k] / (ROWS - 1)
		for i in range(1, ROWS):
			var n := k * ROWS + i
			var s := float(i) / (ROWS - 1)
			var place := _within(ray[n], ray[n - 1], step * 1.02)
			place.y = maxf(place.y, _low(k, s))
			if shut > 0.2:
				place = _over(place)
			place = _clean(place, margin)
			place = _clean(_within(place, ray[n - 1], step * 1.04), margin)
			# La peau et le sol ont le dernier mot ; la longueur se reprend avant eux.
			place = _clean(_within(place, ray[n - 1], step * 1.07), margin)
			place.y = maxf(place.y, _low(k, s))
			ray[n] = place
	_close_roots()


## Contre le poignet, les rayons voisins ne s'écartent pas plus que la toile, même après la peau.
func _close_roots() -> void:
	for k in range(1, rays):
		for i in range(1, 3):
			var n := k * ROWS + i
			var most := maxf(_width[(k - 1) * ROWS + i], 0.02) * 1.15
			ray[n] = _within(ray[n], ray[n - ROWS], most)


func _within(place: Vector3, from: Vector3, most: float) -> Vector3:
	var way := place - from
	return from + way.limit_length(most)


## Un rayon ne s'écarte pas de son voisin plus que la toile ne le permet, et ne le dépasse pas.
func _keep_order() -> void:
	for k in range(1, rays):
		for i in range(1, ROWS):
			var n := k * ROWS + i
			var near := ray[n - ROWS]
			var gap := ray[n] - near
			var goal := _aim[n] - _aim[n - ROWS]
			if _stow[i] < 0.3 and goal.length_squared() > 0.000001:
				var way := goal.normalized()
				var lack := goal.length() * 0.45 - gap.dot(way)
				if lack > 0.0:
					gap += way * lack
			var most := maxf(_width[(k - 1) * ROWS + i], 0.02) * 1.05
			ray[n] = near + gap.limit_length(most)


## Hauteur du sol sous un rayon, à la fraction `s` de sa longueur.
func _low(k: int, s: float) -> float:
	var a := floors[k * 2]
	var b := floors[k * 2 + 1]
	if a == -INF or b == -INF:
		return -INF
	return lerpf(a, b, s) - origin.y + 0.02


## Hors du corps, et de son côté de l'échine.
func _outside(place: Vector3, margin: float, shut: float) -> Vector3:
	var spot := _flesh.push(place + origin, margin, _by_rear)
	if shut > 0.2:
		spot = _flesh.push(spot, margin, _by_front)
	return _beside(spot - origin, margin)


func _beside(place: Vector3, margin: float) -> Vector3:
	var across := fold.frame.x * _side
	var off := (place + origin - fold.spar[0]).dot(across)
	if off < margin * 0.5:
		place += across * (margin * 0.5 - off)
	return place


## Place d'un rayon dans l'aile fermée : une lame en goutte contre le haut du flanc. Le bord
## d'attaque file droit en haut, les autres rayons descendent puis le rejoignent vers la pointe.
func _packed(k: int, s: float, margin: float) -> Vector3:
	var rank := float(k) / maxi(rays - 1, 1)
	var up := fold.frame.y
	var across := fold.frame.x * _side
	var wrist := fold.spar[-1] - origin
	var place := wrist - fold.frame.z * (_reach * (1.0 - 0.03 * rank) * s)
	place += up * (_scale * 0.07 * sin(PI * minf(s * 1.3, 1.0)))
	place += (
		up
		* (_scale * 0.10 * (1.0 - rank) * sin(PI * s) - _deep * rank * sin(PI * (0.12 + 0.86 * s)))
	)
	var lateral := (wrist + origin - fold.spar[0]).dot(across)
	var wanted := lerpf(lateral, 0.06 * _scale, smoothstep(0.1, 1.0, s))
	wanted += _scale * ((0.06 if fold.wing.pair == 0 else 0.0) + 0.008 * k)
	# L'aile avant se couche par-dessus l'aile arrière : elle reste plus loin de la peau.
	var room := margin + (0.07 * _scale if fold.wing.pair == 0 else 0.0)
	place += across * (wanted - (place + origin - fold.spar[0]).dot(across))
	# Le corps pousse vers le dehors seulement : la silhouette du paquet reste nette.
	for attempt in 8:
		var at := place + origin
		var clear := _flesh.push(_flesh.push(at, room, _near), room, _flesh.front)
		if clear.distance_to(at) < 0.002:
			break
		place += across * clear.distance_to(at)
	return place


## Hors de toute chair.
func _clean(place: Vector3, margin: float) -> Vector3:
	for attempt in 5:
		var spot := _flesh.push(place + origin, margin * 0.5, _by_rear)
		spot = _flesh.push(spot, margin * 0.5, _by_front) - origin
		if spot.is_equal_approx(place):
			break
		place = spot
	return _beside(place, margin)


# --- Aile du dessous ---


## Relief de l'aile du dessous, vu du dehors : la hauteur la plus haute par maille.
func _read_below() -> void:
	_relief.clear()
	if below == null or not below._born:
		return
	var high := fold.frame.y.slerp(
		(fold.frame.x * _side + fold.frame.y * 0.6).normalized(), fold.fan
	)
	var along := (fold.frame.z - high * high.dot(fold.frame.z)).normalized()
	_relief_axes = Basis(along, high.cross(along), high).transposed()
	var spots := PackedVector3Array()
	var sheet_below: PackedVector3Array = below._at
	for n in sheet_below.size():
		spots.append(_relief_axes * sheet_below[n])
		if n % (ROWS * COLS) >= COLS:
			spots.append(_relief_axes * ((sheet_below[n] + sheet_below[n - COLS]) * 0.5))
	var low := Vector2(INF, INF)
	var top := Vector2(-INF, -INF)
	for spot in spots:
		low = low.min(Vector2(spot.x, spot.y))
		top = top.max(Vector2(spot.x, spot.y))
	# Un tronçon enjambe ce qui dépasse entre ses deux bouts : le relief déborde d'autant.
	var reach := Vector2(fold.length[0] / (ROWS - 1), 0.05 * _scale)
	low -= reach
	top += reach
	_relief_low = low
	_relief_cell = ((top - low) / Vector2(RELIEF - Vector2i.ONE)).max(Vector2.ONE * 0.001)
	_relief.resize(RELIEF.x * RELIEF.y)
	_relief.fill(-INF)
	for spot in spots:
		var u := (spot.x - low.x) / _relief_cell.x
		var v := (spot.y - low.y) / _relief_cell.y
		var n := mini(int(v), RELIEF.y - 2) * RELIEF.x + mini(int(u), RELIEF.x - 2)
		for corner: int in [n, n + 1, n + RELIEF.x, n + RELIEF.x + 1]:
			_relief[corner] = maxf(_relief[corner], spot.z)
	var cells := ceili(reach.x * 0.75 / _relief_cell.x)
	var sharp := _relief.duplicate()
	for j in RELIEF.y:
		for i in RELIEF.x:
			var most := -INF
			for k in range(maxi(i - cells, 0), mini(i + cells, RELIEF.x - 1) + 1):
				most = maxf(most, sharp[j * RELIEF.x + k])
			_relief[j * RELIEF.x + i] = most


## Par-dessus l'aile du dessous.
func _over(place: Vector3) -> Vector3:
	if _relief.is_empty():
		return place
	var spot := _relief_axes * place
	var u := (spot.x - _relief_low.x) / _relief_cell.x
	var v := (spot.y - _relief_low.y) / _relief_cell.y
	if u < 0.0 or v < 0.0 or u > RELIEF.x - 1 or v > RELIEF.y - 1:
		return place
	var i := mini(int(u), RELIEF.x - 2)
	var j := mini(int(v), RELIEF.y - 2)
	var sum := 0.0
	var whole := 0.0
	for k in 4:
		var height := _relief[(j + k / 2) * RELIEF.x + i + k % 2]
		if height > -INF:
			var share := absf(1 - k % 2 - (u - i)) * absf(1 - k / 2 - (v - j)) + 0.0001
			sum += height * share
			whole += share
	if whole <= 0.0:
		return place
	var lack := sum / whole + LAYER * _scale - spot.z
	return place + _relief_axes.transposed().z * lack if lack > 0.0 else place


# --- Membrane ---


func _stretch(dt: float) -> void:
	var shut := fold.fan
	var margin := SKIN * _scale
	var h := dt / SUBSTEPS
	var damp := exp(-lerpf(4.5, 9.0, maxf(soak, shut)) * h)
	var slack := lerpf(1.035, 1.06, shut) - 0.02 * soak
	var weight := Vector3(0, -lerpf(2.0, 7.0, maxf(soak, shut)), 0) + push * 0.8
	var lift := 14.0 * clampf(load, 0.0, 2.4) * fold.open
	var drum := minf(speed * speed * 0.22, 38.0) * fold.open + air.length() * 0.6
	var out := (fold.frame.x * _side + fold.frame.y * 0.35).normalized()
	for p in panels:
		var flank := p == panels - 1
		var first := p * ROWS * COLS
		var normals := PackedVector3Array()
		var gaps := PackedFloat32Array()
		var from_a := PackedVector3Array()
		var from_b := PackedVector3Array()
		var to_a := PackedVector3Array()
		var to_b := PackedVector3Array()
		# Bords : les rayons, ou le bras et le flanc.
		for r in ROWS:
			var a := _rim_point(r) if flank else ray[p * ROWS + r]
			var b := pins[r] if flank else ray[(p + 1) * ROWS + r]
			if flank and _stow[r] > 0.0:
				# Fermée, la peau du flanc disparaît sous le dernier rayon : aucun lobe ne pend.
				var last := ray[(rays - 1) * ROWS + r]
				a = a.lerp(last, _stow[r])
				b = b.lerp(last - fold.frame.y * (0.02 * _scale), _stow[r])
			to_a.append(a)
			to_b.append(b)
			from_a.append(_at[first + r * COLS] if _born else a)
			from_b.append(_at[first + r * COLS + COLS - 1] if _born else b)
			gaps.append(minf(a.distance_to(b), _width[p * ROWS + r] * 1.04))
			# Une attache qui saute emporte sa toile avec elle, sans la lancer.
			var jump_a := a - from_a[r]
			var jump_b := b - from_b[r]
			if maxf(jump_a.length_squared(), jump_b.length_squared()) > JUMP * JUMP:
				for c in range(1, COLS - 1):
					var n := first + r * COLS + c
					_at[n] += jump_a.lerp(jump_b, float(c) / (COLS - 1))
					_flow[n] = Vector3.ZERO
				from_a[r] = a
				from_b[r] = b
		for r in ROWS:
			var here := first + r * COLS
			var above := maxi(r - 1, 0)
			var below := mini(r + 1, ROWS - 1)
			var along := to_a[below] - to_a[above] + to_b[below] - to_b[above]
			var face := (to_b[r] - to_a[r]).cross(along) * -_side
			normals.append(face.normalized() if face.length_squared() > 1e-10 else out)
		var held := _at.slice(first, first + ROWS * COLS)
		held.append_array(to_a)
		held.append_array(to_b)
		_gather(held, 0.08 * _scale)
		var fresh := PackedVector3Array()
		fresh.resize(ROWS * COLS)
		var wanted := PackedVector3Array()
		wanted.resize(ROWS * COLS)
		for turn in SUBSTEPS:
			var part := float(turn + 1) / SUBSTEPS
			# Air, poids, élan.
			for r in ROWS:
				var here := first + r * COLS
				var a := from_a[r].lerp(to_a[r], part)
				var b := from_b[r].lerp(to_b[r], part)
				fresh[r * COLS] = a
				fresh[r * COLS + COLS - 1] = b
				var back := maxi(r - 1, 0)
				var rear_a := from_a[back].lerp(to_a[back], part)
				var rear_b := from_b[back].lerp(to_b[back], part)
				var over := 0.09 * r
				var up := normals[r]
				var s := float(r) / (ROWS - 1)
				for c in range(1, COLS - 1):
					var t := float(c) / (COLS - 1)
					var bow := 4.0 * t * (1.0 - t)
					var goal := a.lerp(b, t)
					if not flank:
						# Le bord libre avance en pétale entre deux rayons.
						goal += (goal - rear_a.lerp(rear_b, t)) * (over * bow)
						# Cambrure : la toile porteuse bombe vers le haut entre ses rayons.
						var camber := 0.17 * _scale * clampf(load, 0.4, 2.2) * fold.open
						goal += up * (camber * bow * sin(PI * minf(s, 0.85)))
					var n := r * COLS + c
					wanted[n] = goal
					if not _born or r == 0:
						fresh[n] = goal
						_at[here + c] = goal
						_flow[here + c] = Vector3.ZERO
						continue
					var pace := _flow[here + c]
					# La toile prend l'air : pression sur sa face, ondes qui courent vers le bord.
					var wind := (air - pace).dot(up)
					var wave := sin(_clock * (17.0 + 1.1 * speed) - r * 1.15 + p * 1.7 + c * 0.6)
					pace += (
						(
							(goal - _at[here + c]) * 55.0
							+ (
								up
								* (
									lift
									+ clampf(wind * absf(wind) * 0.9, -60.0, 60.0)
									+ wave * drum * s * s
								)
							)
							+ weight
						)
						* h
					)
					pace *= damp
					_flow[here + c] = pace
					fresh[n] = _at[here + c] + pace * h
			_tie(fresh, p, gaps, slack)
			# Garde-fou, corps, sol : après les liens, à chaque pas.
			var touch := shut > 0.2
			for r in range(1, ROWS):
				var s := float(r) / (ROWS - 1)
				var low := maxf(_low(mini(p, rays - 1), s), _low(mini(p + 1, rays - 1), s))
				var most := gaps[r] * 0.30 + 0.004
				for c in range(1, COLS - 1):
					var n := r * COLS + c
					var off := fresh[n] - wanted[n]
					if off.length_squared() > most * most:
						fresh[n] = wanted[n] + off.normalized() * most
					if touch or flank or r < 3:
						fresh[n] = _outside(fresh[n], margin, shut)
					if fresh[n].y < low:
						fresh[n].y = low
			if turn == SUBSTEPS - 1:
				_settle(fresh, p, margin, touch or flank)
			for r in range(1, ROWS):
				for c in range(1, COLS - 1):
					var n := r * COLS + c
					if _born:
						_flow[first + n] = (
							((fresh[n] - _at[first + n]) / h).limit_length(10.0) * (1.0 - _stow[r])
						)
					_at[first + n] = fresh[n]
			for r in ROWS:
				_at[first + r * COLS] = fresh[r * COLS]
				_at[first + r * COLS + COLS - 1] = fresh[r * COLS + COLS - 1]
		_write(p, first, normals, out, shut)


## Liens : ils tirent, ils ne poussent pas. Puis l'attache à longue portée vers les deux bords
## et vers le poignet.
func _tie(fresh: PackedVector3Array, p: int, gaps: PackedFloat32Array, slack: float) -> void:
	for r in range(1, ROWS):
		var line := r * COLS
		var tie := gaps[r] * slack / (COLS - 1)
		for c in COLS - 1:
			var way := fresh[line + c + 1] - fresh[line + c]
			var span := way.length()
			if span > tie and span > 0.0001:
				way *= (span - tie) / span
				if c == 0:
					fresh[line + 1] -= way
				elif c == COLS - 2:
					fresh[line + c] += way
				else:
					fresh[line + c] += way * 0.5
					fresh[line + c + 1] -= way * 0.5
		for c in range(1, COLS - 1):
			var way := fresh[line + c] - fresh[line + c - COLS]
			var span := way.length()
			var most := _long[(p * ROWS + r) * COLS + c] * 1.05
			if span > most and span > 0.0001:
				way *= (span - most) / span
				if r == 1:
					fresh[line + c] -= way
				else:
					fresh[line + c] -= way * 0.5
					fresh[line + c - COLS] += way * 0.5
	_tether(fresh, p)


func _tether(fresh: PackedVector3Array, p: int, give := REACH) -> void:
	var flank := p == panels - 1
	for r in range(1, ROWS):
		var line := r * COLS
		var a := fresh[line]
		var b := fresh[line + COLS - 1]
		var rest := maxf(maxf(_width[p * ROWS + r], a.distance_to(b)), 0.02) * give
		for c in range(1, COLS - 1):
			var t := float(c) / (COLS - 1)
			var place := _within(fresh[line + c], a, rest * t)
			place = _within(place, b, rest * (1.0 - t))
			if not flank:
				var far := maxf(_from_root[(p * ROWS + r) * COLS + c], 0.02) * give
				place = _within(place, fresh[c], far)
			fresh[line + c] = place


## Fin de l'image : paquet fermé, aile du dessous, longueurs, et la peau a le dernier mot.
func _settle(fresh: PackedVector3Array, p: int, margin: float, layered: bool) -> void:
	var flank := p == panels - 1
	if layered:
		for r in range(1, ROWS):
			for c in range(1, COLS - 1):
				fresh[r * COLS + c] = _over(fresh[r * COLS + c])
	# Rangés : un seul pli rond entre deux rayons, posé par-dessus.
	for r in range(1, ROWS):
		if _stow[r] <= 0.0 or flank:
			continue
		var a := fresh[r * COLS]
		var b := fresh[r * COLS + COLS - 1]
		for c in range(1, COLS - 1):
			var t := float(c) / (COLS - 1)
			var ridge := (
				fold.frame.x * _side * (0.028 * _scale * sin(PI * t) * sin(PI * float(r) / ROWS))
			)
			fresh[r * COLS + c] = fresh[r * COLS + c].lerp(a.lerp(b, t) + ridge, _stow[r])
	for r in range(1 if not flank else 2, ROWS):
		for c in range(1, COLS - 1):
			var n := r * COLS + c
			fresh[n] = _clean(fresh[n], margin)
	_clear_between(fresh, margin)
	_hold(fresh, p, margin, layered)
	_cap(fresh, p)
	_tether(fresh, p)
	for r in range(1 if not flank else 2, ROWS):
		var s := float(r) / (ROWS - 1)
		var low := maxf(_low(mini(p, rays - 1), s), _low(mini(p + 1, rays - 1), s))
		for c in range(1, COLS - 1):
			var n := r * COLS + c
			fresh[n] = _clean(fresh[n], margin)
			fresh[n].y = maxf(fresh[n].y, low)
	_clear_between(fresh, margin)
	# Borne dure, lâche : rare, elle empêche qu'une peau contournée étire la toile sans fin.
	_tether(fresh, p, 1.25)


## Dernier mot : la toile ne s'allonge pas, passe sur l'aile du dessous et reste hors de la peau.
## Trois tours : ramener une longueur peut renvoyer sous la peau, et inversement.
func _hold(fresh: PackedVector3Array, p: int, margin: float, layered: bool) -> void:
	for turn in 3:
		# Le rang d'attache du flanc sort du corps : on n'y touche pas.
		for r in range(2 if p == panels - 1 else 1, ROWS):
			var line := r * COLS
			var a := fresh[line]
			var b := fresh[line + COLS - 1]
			var span := 0.0
			for c in COLS - 1:
				if c > 0 and p < panels - 1:
					var rest := maxf(_long[(p * ROWS + r) * COLS + c], 0.02)
					fresh[line + c] = _within(fresh[line + c], fresh[line + c - COLS], rest * 1.07)
				span += fresh[line + c].distance_to(fresh[line + c + 1])
			var most := _allowed(p, r, a, b) * 1.07
			if span > most:
				# Trop de longueur : la rangée revient vers sa corde.
				var chord := a.distance_to(b)
				var back := clampf((span - most) / maxf(span - chord, 0.001), 0.0, 1.0)
				for c in range(1, COLS - 1):
					var straight := a.lerp(b, float(c) / (COLS - 1))
					fresh[line + c] = fresh[line + c].lerp(straight, back)
			for c in range(1, COLS - 1):
				var n := line + c
				if layered:
					fresh[n] = _over(fresh[n])
				fresh[n] = _clean(fresh[n], margin)


## Plafond de longueur : 9 % au plus, quitte à effleurer la peau près de l'attache.
func _cap(fresh: PackedVector3Array, p: int) -> void:
	for turn in 2:
		for r in range(3 if p == panels - 1 else 1, ROWS):
			var line := r * COLS
			if p < panels - 1:
				for c in range(1, COLS - 1):
					var rest := maxf(_long[(p * ROWS + r) * COLS + c], 0.02)
					fresh[line + c] = _within(fresh[line + c], fresh[line + c - COLS], rest * 1.09)
			var a := fresh[line]
			var b := fresh[line + COLS - 1]
			var span := 0.0
			for c in COLS - 1:
				span += fresh[line + c].distance_to(fresh[line + c + 1])
			var most := _allowed(p, r, a, b) * 1.09
			if span > most:
				var chord := a.distance_to(b)
				var back := clampf((span - most) / maxf(span - chord, 0.001), 0.0, 1.0)
				for c in range(1, COLS - 1):
					var straight := a.lerp(b, float(c) / (COLS - 1))
					fresh[line + c] = fresh[line + c].lerp(straight, back)


## Une maille peut enjamber un os sans qu'aucun de ses points n'y soit : on écarte son milieu.
## Les bords (rayons, attache) restent en place, les points intérieurs font tout le chemin.
func _clear_between(fresh: PackedVector3Array, margin: float) -> void:
	if _by_rear.is_empty() and _by_front.is_empty():
		return
	for attempt in 3:
		var moved := false
		for r in range(1, ROWS):
			for c in COLS - 1:
				var n := r * COLS + c
				if _part(fresh, n, n + 1, c > 0, c + 1 < COLS - 1, margin):
					moved = true
				# Le premier rang tient à l'épaule : seul le point du dessous s'écarte.
				if c > 0 and _part(fresh, n, n - COLS, true, r > 1, margin):
					moved = true
		if not moved:
			return


func _part(
	fresh: PackedVector3Array, a: int, b: int, free_a: bool, free_b: bool, margin: float
) -> bool:
	var middle := (fresh[a] + fresh[b]) * 0.5 + origin
	var clear := _clean(middle - origin, margin) + origin - middle
	if clear.length_squared() < 0.000001:
		return false
	# Un bout fixé qui est lui-même sous la peau ne se dégage jamais : sans borne, le point libre
	# fuyait à chaque tour, et la toile s'allongeait de plusieurs fois.
	var share := 1.0 if free_a and free_b else 1.4
	clear = clear.limit_length(0.04 * _scale)
	if free_a:
		fresh[a] += clear * share
	if free_b:
		fresh[b] += clear * share
	return true


func _rim_point(r: int) -> Vector3:
	var seat := _rim[r]
	if seat.x >= 0.0:
		return fold.spar[int(seat.x)].lerp(fold.spar[int(seat.x) + 1], seat.y) - origin
	var u := seat.y * (ROWS - 1)
	var k := mini(int(u), ROWS - 2)
	var first := (rays - 1) * ROWS + k
	return ray[first].lerp(ray[first + 1], u - k)


## Points et plis pour le shader. L'étoffe en trop sur une rangée se range en accordéon.
func _write(p: int, first: int, normals: PackedVector3Array, out: Vector3, shut: float) -> void:
	var half := panels * ROWS * COLS
	var most := 0.030 * _scale / 0.37
	for r in ROWS:
		var line := first + r * COLS
		var span := 0.0
		for c in COLS - 1:
			span += _at[line + c].distance_to(_at[line + c + 1])
		# Repliée, la peau se contracte aussi d'elle-même.
		var rest := _width[p * ROWS + r] * lerpf(0.985, 0.52, shut)
		var spare := sqrt(maxf(rest * rest - span * span, 0.0)) * 0.5 / PLEATS
		var way := normals[r].slerp(out, shut) if normals[r].dot(out) > -0.95 else out
		var high := minf(spare, most) * (1.0 - _stow[r]) + 0.009 * _scale * _stow[r]
		for c in COLS:
			var at := _at[line + c]
			sheet[line + c] = Vector4(at.x, at.y, at.z, shut)
			sheet[half + line + c] = Vector4(way.x, way.y, way.z, high)


# --- Mesures ---


## Pire défaut de l'image, en mètres : sous la peau, au-delà de l'échine, sous le sol.
func faults() -> Dictionary:
	# Avant le premier pas (ou juste après un saut), il n'y a pas encore d'étoffe à juger.
	if not _born:
		return {"skin": 0.0, "spine": 0.0, "ground": 0.0, "stretch": 0.0, "root": 0.0}
	var deep := 0.0
	var cross := 0.0
	var sunk := 0.0
	var across := fold.frame.x * _side
	var spots := PackedVector3Array()
	for p in panels:
		# Au ras de l'épaule, l'étoffe sort du corps : c'est son attache, pas un défaut.
		for r in range(1 if p < panels - 1 else 2, ROWS):
			var line := (p * ROWS + r) * COLS
			for c in COLS - 1:
				if p == panels - 1 and c == COLS - 2:
					continue
				spots.append((_at[line + c] + _at[line + c + 1]) * 0.5)
			for c in range(1, COLS - 1):
				spots.append(_at[line + c])
				spots.append((_at[line + c] + _at[line + c - COLS]) * 0.5)
	spots.append_array(ray)
	for n in spots.size():
		var spot := spots[n]
		var under := maxf(
			_flesh.depth(spot + origin, _near), _flesh.depth(spot + origin, _flesh.front)
		)
		if under > deep:
			deep = under
			var sheets := spots.size() - ray.size()
			where["skin"] = (
				"ray %d/%d" % [(n - sheets) / ROWS, (n - sheets) % ROWS]
				if n >= sheets
				else "sheet %d/%d" % [n, sheets]
			)
		cross = maxf(cross, -(spot + origin - fold.spar[0]).dot(across))
	for k in rays:
		for i in ROWS:
			sunk = maxf(sunk, _low(k, float(i) / (ROWS - 1)) - 0.02 - ray[k * ROWS + i].y)
	var root := 0.0
	for r in range(1, 3):
		var line := ((panels - 1) * ROWS + r) * COLS
		var length := 0.0
		for c in COLS - 1:
			length += _at[line + c].distance_to(_at[line + c + 1])
		root = maxf(root, length / _allowed(panels - 1, r, _at[line], _at[line + COLS - 1]))
	return {"skin": deep, "spine": cross, "ground": sunk, "stretch": stretched(), "root": root}


## Plus grand rapport longueur / longueur au repos : tronçons des rayons, rangées et fil de toile.
## Le panneau du flanc, élastique entre bras et corps, compte depuis son écart réel s'il dépasse
## son repos.
func stretched() -> float:
	var most := 0.0
	for k in rays:
		var step := fold.length[k] / (ROWS - 1)
		for i in range(1, ROWS):
			var ratio := ray[k * ROWS + i].distance_to(ray[k * ROWS + i - 1]) / step
			if ratio > most:
				most = ratio
				where["stretch"] = "ray %d/%d" % [k, i]
	for p in panels:
		# Au flanc, les deux rangs contre l'épaule contournent le corps : ils ne comptent pas.
		for r in range(3 if p == panels - 1 else 1, ROWS):
			var line := (p * ROWS + r) * COLS
			var span := 0.0
			for c in COLS - 1:
				span += _at[line + c].distance_to(_at[line + c + 1])
			var wide := span / _allowed(p, r, _at[line], _at[line + COLS - 1])
			if wide > most:
				most = wide
				where["stretch"] = (
					"row p%d r%d span %.3f rest %.3f edges %.3f"
					% [p, r, span, _width[line / COLS], _at[line].distance_to(_at[line + COLS - 1])]
				)
			if p == panels - 1:
				continue
			for c in range(1, COLS - 1):
				var rest := maxf(_long[line + c], 0.02)
				var tall := _at[line + c].distance_to(_at[line + c - COLS]) / rest
				if tall > most:
					most = tall
					where["stretch"] = "long p%d r%d c%d rest %.3f" % [p, r, c, rest]
	return most


## Longueur de repos d'une rangée de toile.
func _allowed(p: int, r: int, a: Vector3, b: Vector3) -> float:
	var rest := maxf(_width[p * ROWS + r], 0.02)
	return maxf(rest, a.distance_to(b)) if p == panels - 1 else rest
