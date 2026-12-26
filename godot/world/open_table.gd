extends "res://shore/shore_feeding.gd"
## Manger et boire dans le monde ouvert : le geste de la rive, sur les plantes semées et l'eau de la
## carte. `_shore` est `open_life.gd`, qui répond aux mêmes noms.

## Caps essayés autour de la bouche pour trouver l'eau.
const WAYS := 12


func _food() -> Array:
	return _shore.food_at_hand()


## Le bord de l'eau dessinée le plus proche de la bouche. Une rivière que l'on ne voit pas encore se
## boit au sol, devant le corps.
func _water() -> Vector3:
	var at := _ideal()
	var land: Node3D = _shore.land
	for ring in FAR_WATER / 3:
		for k in WAYS if ring > 0 else 1:
			var spot := at + Vector2.from_angle(TAU * k / WAYS) * ring * 0.3
			if land.depth_at(spot) > 0.02:
				return Vector3(spot.x, land.level_at(spot) - DIP, spot.y)
	return Vector3(at.x, land.ground.height(at.x, at.y), at.y)
