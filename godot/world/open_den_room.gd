extends "res://shore/den_room.gd"
## La place libre au gîte du monde ouvert, où viennent aussi de grands corps. Celle de la rive
## ignore les racines fines, qui n'arrêtent pas l'œil : elles cachent pourtant le corps. Ici on les
## voit, et l'œil peut se poser plus loin devant l'entrée, là où un grand corps tient dans l'image.

## Reculs de plus devant l'entrée (m), caps et hauteurs.
const OUT := [2.9, 3.4, 4.0]
const OUT_TURNS := [-0.35, -0.15, 0.0, 0.15, 0.35]
const OUT_HEIGHTS := [0.6, 0.9, 1.2]
## Ce que coûte un corps caché tout entier, en plus de ce qu'il coûte sur la rive.
const HIDDEN := 2.5
## Ce que vaut l'œil dehors quand rien ne cache le corps : moins qu'une bonne place dedans.
const OUTDOORS := 1.0
## Un obstacle si près du corps le touche : il ne le cache pas (m).
const SKIN := 0.05

var _fine := TriangleMesh.new()


func _sort(parts: Array[Dictionary]) -> void:
	super(parts)
	var all := PackedVector3Array()
	for part in parts:
		all.append_array(part["at"] * (part["faces"] as PackedVector3Array))
	if not all.is_empty():
		_fine.create_from_faces(all)


func _lay_out() -> void:
	super()
	for far: float in OUT:
		for turn: float in OUT_TURNS:
			for high: float in OUT_HEIGHTS:
				var at := (_mouth * cos(turn) + _side * sin(turn)) * far
				at.y = maxf(_floor.call(at), 0.0) + high
				_spots.append(at)


func _is_out(from: Vector3) -> bool:
	return Vector2(from.x, from.z).length() > OUT[0] - 0.1


## Dehors, le corps seul : l'entrée est sous l'œil, la viser aussi mettrait le corps de côté.
func _aim(from: Vector3) -> Vector3:
	return _body if _is_out(from) else super(from)


func _judge(from: Vector3, wide: float) -> float:
	if not _is_out(from):
		var worth := super(from, wide)
		return worth if worth == -INF else worth - _barred(from) * HIDDEN
	# Dehors, face à l'entrée : l'intérieur du gîte est le décor, seul le corps compte.
	var gap := from.distance_to(_body)
	if gap < _need or open_along(from, Vector3.UP, 1.0) < GIRTH:
		return -INF
	var best := _need * (1.1 + 0.4 * _need)
	return OUTDOORS - _barred(from) * (1.3 + HIDDEN) - absf(gap - best) * 0.45


## Part du corps que les parois et les racines, fines comprises, cachent à cet œil.
func _barred(from: Vector3) -> float:
	var half := maxf(_need - 0.3, 0.2)
	var side := (_body - from).cross(Vector3.UP).normalized() * half
	var shut := 0.0
	var count := 0.0
	for off: float in [-0.8, -0.4, 0.0, 0.4, 0.8]:
		for high: float in [-0.35, 0.15]:
			var way := _body + side * off + Vector3.UP * high * minf(half, 0.8) - from
			var hit := _fine.intersect_ray(from, way.normalized())
			count += 1.0
			if not hit.is_empty() and from.distance_to(hit["position"]) < way.length() - SKIN:
				shut += 1.0
	return shut / count
