extends "res://shore/shore_camera.gd"
## La caméra de la rive sur un sol nu : aucune herbe par-dessus laquelle lever l'œil, et l'eau des
## lacs à leur niveau.

const OpenLakes := preload("res://world/open_lakes.gd")

var lakes: OpenLakes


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
