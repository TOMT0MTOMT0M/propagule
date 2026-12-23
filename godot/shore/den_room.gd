extends RefCounted
## La place libre dans le gîte, lue sur ses vraies parois : combien l'œil peut reculer sans rien
## traverser, et d'où l'on voit à la fois le corps, les parois et l'entrée. Repère local du gîte.

## Un objet plus petit ne gêne pas l'œil : cailloux, champignons, chevelu de racines.
const SMALL := 0.6
## Surface sous laquelle un triangle est une radicelle ou un glaçon, en m².
const HAIR := 0.0008
## Loin du centre, les parois ne comptent plus.
const SPAN := 4.5
## Garde entre l'œil et une paroi.
const GIRTH := 0.22
## Places essayées : recul depuis le centre, cap (0 vers l'entrée), hauteur sur le sol. Le fond
## d'abord, puis l'embrasure quand le corps remplit l'abri.
const BACK := [1.75, 1.5, 1.25, 1.0]
const BACK_TURNS := [PI - 0.35, PI + 0.35, PI - 0.75, PI + 0.75, PI, PI - 1.15, PI + 1.15]
const FRONT := [2.0, 2.4]
const FRONT_TURNS := [-0.35, 0.35, 0.0]
const HEIGHTS := [0.95, 0.65, 1.25]
## Ce que l'entrée montre : un point dehors, à hauteur de regard.
const OUTSIDE := 3.4
## Part du regard qui glisse du corps vers l'entrée.
const TOWARD := 0.3
const PER_STEP := 6

var _walls := TriangleMesh.new()
var _job := -1
var _mouth := Vector3.RIGHT
var _side := Vector3.BACK
var _floor: Callable

var _spots: Array[Vector3] = []
var _tried := 0
var _best := -INF
var _eye := Vector3.INF
var _look := Vector3.ZERO
var _body := Vector3.INF
var _need := 0.6


## `floor_at` rend la hauteur du sol sous un point local. Le tri des triangles part dans un fil.
func build(den: Node3D, floor_at: Callable) -> void:
	_mouth = Vector3(den.mouth.x, 0.0, den.mouth.y)
	_side = Vector3(-_mouth.z, 0.0, _mouth.x)
	_floor = floor_at
	var parts: Array[Dictionary] = []
	for node: MeshInstance3D in den.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = node.transform * node.mesh.get_aabb()
		if box.get_longest_axis_size() > SMALL:
			parts.append({"faces": node.mesh.get_faces(), "at": node.transform})
	_job = WorkerThreadPool.add_task(_sort.bind(parts), false, "den walls")


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _job != -1:
		WorkerThreadPool.wait_for_task_completion(_job)


func _sort(parts: Array[Dictionary]) -> void:
	var kept := PackedVector3Array()
	for part in parts:
		var faces: PackedVector3Array = part["at"] * (part["faces"] as PackedVector3Array)
		for i in range(0, faces.size(), 3):
			var a := faces[i]
			if absf(a.x) > SPAN or absf(a.z) > SPAN:
				continue
			var b := faces[i + 1]
			var c := faces[i + 2]
			if (b - a).cross(c - a).length_squared() > 4.0 * HAIR * HAIR:
				kept.append(a)
				kept.append(b)
				kept.append(c)
	if not kept.is_empty():
		_walls.create_from_faces(kept)


func ready() -> bool:
	if _job != -1 and WorkerThreadPool.is_task_completed(_job):
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
	return _job == -1


## Mètres libres depuis `from` vers `way` (unitaire), au plus `most`.
func open_along(from: Vector3, way: Vector3, most: float) -> float:
	if not ready():
		return most
	var hit := _walls.intersect_ray(from, way)
	if hit.is_empty():
		return most
	return minf(from.distance_to(hit["position"]), most)


## Le cadrage de l'intérieur pour un corps posé en `body` : quelques places par appel. Vrai quand
## `eye()` et `look()` sont bons ; `need` : recul le plus court.
func seek(body: Vector3, need: float, wide: float, whole := false) -> bool:
	if not ready():
		return false
	if _spots.is_empty():
		_lay_out()
	if not _body.is_finite() or _body.distance_to(body) > 0.35 or absf(need - _need) > 0.1:
		_body = body
		_need = need
		_tried = 0
		_best = -INF
		_eye = Vector3.INF
	var last := _spots.size() if whole else mini(_tried + PER_STEP, _spots.size())
	while _tried < last:
		var worth := _judge(_spots[_tried], wide)
		if worth > _best:
			_best = worth
			_eye = _spots[_tried]
		_tried += 1
	if _tried < _spots.size():
		return false
	if not _eye.is_finite():
		_eye = _under_arch()
	_look = _aim(_eye)
	return true


func eye() -> Vector3:
	return _eye if _eye.is_finite() else _under_arch()


func look() -> Vector3:
	return _look


## Aucune place dedans : sous l'arche, vers l'intérieur.
func _under_arch() -> Vector3:
	var at := _mouth * 2.4
	at.y = _floor.call(at) + 0.8
	return at


func _lay_out() -> void:
	for ring: Array in [[BACK, BACK_TURNS], [FRONT, FRONT_TURNS]]:
		for far: float in ring[0]:
			for turn: float in ring[1]:
				for high: float in HEIGHTS:
					var at := (_mouth * cos(turn) + _side * sin(turn)) * far
					at.y = maxf(_floor.call(at), 0.0) + high
					_spots.append(at)


## Vers le corps, un peu tiré du côté de l'entrée si l'œil lui fait face.
func _aim(from: Vector3) -> Vector3:
	var door := _mouth * OUTSIDE + Vector3.UP * 0.8
	if (door - from).normalized().dot((_body - from).normalized()) < 0.3:
		return _body
	return _body.lerp(from + (door - from).normalized() * from.distance_to(_body), TOWARD)


func _judge(from: Vector3, wide: float) -> float:
	var gap := from.distance_to(_body)
	if gap < _need or gap > 3.6:
		return -INF
	# Rien entre l'œil et le corps : l'œil est donc du bon côté des parois.
	if open_along(from, (_body - from) / gap, gap) < gap - 0.05:
		return -INF
	for way: Vector3 in [
		_mouth,
		-_mouth,
		_side,
		-_side,
		Vector3.UP,
		(_mouth + _side) * 0.7,
		(_mouth - _side) * 0.7,
		(_side - _mouth) * 0.7,
		(-_side - _mouth) * 0.7
	]:
		if open_along(from, way, 1.0) < GIRTH:
			return -INF
	# Une paroi plaquée contre l'objectif ferait une masse : on veut du champ partout.
	var frame := Basis.looking_at(_aim(from) - from)
	var half := tan(deg_to_rad(wide) * 0.5) * 0.85
	var open := 0.0
	var shut := 0.0
	for x: float in [-1.5, -0.75, 0.0, 0.75, 1.5]:
		for y: float in [-0.4, 0.3, 1.0]:
			var far := open_along(from, frame * Vector3(x * half, y * half, -1.0).normalized(), 4.0)
			open += minf(far, 2.5) / 2.5
			shut += 1.0 - smoothstep(0.35, 0.8, far)
	var worth := open / 15.0 - shut / 5.0
	worth -= absf(gap - (_need + 0.7)) * 0.35
	# L'entrée dans l'image, sans que le corps la bouche.
	var door := _mouth * OUTSIDE + Vector3.UP * 0.8
	var seen := frame.inverse() * (door - from)
	var length := from.distance_to(door)
	var framed := seen.z < 0.0 and absf(seen.x / seen.z) < half * 1.5
	if framed and open_along(from, (door - from) / length, length) > length - 0.1:
		worth += 1.0
		var heart := frame.inverse() * (_body - from)
		var apart := angle_difference(atan2(seen.x, -seen.z), atan2(heart.x, -heart.z))
		worth += 0.35 * smoothstep(0.08, 0.35, absf(apart))
	return worth
