extends "res://locomotion/motor.gd"
## Mouvement d'un chasseur que la règle place elle-même (Affût, Aplomb) : `shore_cast.gd` écrit
## les champs, le marcheur n'avance pas le corps.


func advance(_wish: Vector2, _wish_speed: float, _delta: float) -> void:
	if air == Air.GROUND or air == Air.COIL:
		height = floor_height
	altitude = maxf(height - floor_height, 0.0)


func jump() -> bool:
	return false
