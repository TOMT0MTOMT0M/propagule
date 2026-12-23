extends "res://shore/shore_camera.gd"
## La caméra de la rive sur un sol nu : aucune herbe par-dessus laquelle lever l'œil.


func _above_grass(_eye: Vector3, _delta: float, _share: float, _fresh: bool) -> float:
	return 0.0
