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
