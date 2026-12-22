extends RefCounted
## Y a-t-il de l'herbe haute ou des roseaux sous ce point ? Pour le froissement seulement.
## Mêmes poids que `meadow()` (ground.gdshaderinc) et la hauteur des brins (grass.gdshader).

const Place := preload("res://landscape/place.gd")
## Vigueur des brins à partir de laquelle ils frôlent le corps.
const TALL := 0.75


static func tall(land: Node3D, at: Vector2) -> bool:
	var ground: Node3D = land.ground
	var a: Vector4 = ground.sample(at.x, at.y)
	var b: Vector4 = ground.sample_extra(at.x, at.y)
	var over: float = a.x - ground.water_y(at.y) - land.river.rise
	var reeds := (
		smoothstep(-0.30, -0.05, over)
		* smoothstep(0.42, 0.12, over)
		* smoothstep(0.50, 0.62, b.w)
		* (1.0 - a.w)
	)
	if reeds > 0.3 and float(Place.get_value("reeds")) > 0.0:
		return true
	var meadow := (
		smoothstep(0.30, 0.95, over + (b.w - 0.5) * 0.7)
		* (1.0 - a.w)
		* lerpf(0.28, 1.0, smoothstep(0.20, 0.38, b.w + a.y * 0.25))
		* smoothstep(1.05, 0.55, Vector2(b.x, b.y).length())
	)
	var vigor := clampf(0.60 + 0.75 * a.y + 0.9 * (b.w - 0.4), 0.28, 1.4)
	return meadow > 0.5 and vigor * float(Place.get_value("grass_tall")) >= TALL
