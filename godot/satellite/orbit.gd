extends RefCounted
## Où regarde le satellite, et d'où. Nombres en double précision : un `Vector2` perdrait le mètre.
## L'altitude se compte au-dessus du sol visé, à la verticale, quelle que soit l'inclinaison.

const PLANET := 64512.0 / TAU
const WIDTH := 64512.0
const DEPTH := 32256.0
const FOV := 45.0
const LOWEST := 3.0
const HIGHEST := 90000.0
## La planète se déroule entre ces deux altitudes.
const FLAT := 2000.0
const ROUND := 6000.0
## Hauteurs vraies jusqu'à la première altitude, écrasées à `ROUNDED` dès la seconde.
const TRUE_RELIEF := 4000.0
const FAR_RELIEF := 40000.0
const ROUNDED := 0.25
const MOST_TILT := 82.0

var x := WIDTH * 0.5
var y := DEPTH * 0.5
var high := 40000.0
## Degrés : direction du haut de l'image (0 nord, 90 est), puis angle depuis la verticale.
var heading := 0.0
var tilt := 0.0
var hour := 11.0
## Altitude du sol visé, tel qu'il est posé (hauteurs écrasées comprises).
var floor_level := 0.0


func latitude() -> float:
	return 90.0 - y * 180.0 / DEPTH


## Part de sphère : 1 en orbite, 0 près du sol.
func unroll() -> float:
	return smoothstep(log(FLAT), log(ROUND), log(high))


func curve() -> float:
	return unroll() / PLANET


## Part des hauteurs gardée à la pose des sommets. Des sommets de 700 m bosselleraient, vus de loin, une
## planète de 10 km de rayon. L'ombrage lit toujours les hauteurs vraies.
func height_keep() -> float:
	return lerpf(1.0, ROUNDED, smoothstep(log(TRUE_RELIEF), log(FAR_RELIEF), log(high)))


## Hauteur d'échelle de l'air. Lisière fine en orbite, brume vraie au sol ; l'épaisseur optique à la
## verticale, elle, ne bouge pas.
func air_scale() -> float:
	return exp(lerpf(log(2600.0), log(120.0), smoothstep(log(900.0), log(30000.0), log(high))))


## Largeur vraie, sur l'image, d'un mètre de carte vers l'est.
func squeeze() -> float:
	return maxf(cos(deg_to_rad(latitude()) * unroll()), 0.05)


## Vers le soleil, au point visé, pour l'heure solaire `hour` d'une fin de printemps.
func sun() -> Vector3:
	var lat := deg_to_rad(latitude())
	var angle := deg_to_rad((hour - 12.0) * 15.0)
	const LEAN := 0.21
	var east := -cos(LEAN) * sin(angle)
	var up := sin(lat) * sin(LEAN) + cos(lat) * cos(LEAN) * cos(angle)
	var north := cos(lat) * sin(LEAN) - sin(lat) * cos(LEAN) * cos(angle)
	return Vector3(east, up, -north).normalized()


func altitude_of(point: Vector3) -> float:
	var q := 2.0 * point.y + curve() * (
		point.x * point.x + point.y * point.y + point.z * point.z
	)
	return q / (1.0 + sqrt(maxf(1.0 + curve() * q, 0.0)))


func view() -> Transform3D:
	var ahead := Vector3(sin(deg_to_rad(heading)), 0.0, -cos(deg_to_rad(heading)))
	var lean := deg_to_rad(tilt)
	var back := -ahead * sin(lean) + Vector3.UP * cos(lean)
	var top := ahead * cos(lean) + Vector3.UP * sin(lean)
	var foot := Vector3(0.0, floor_level, 0.0)
	# Sur la sphère, reculer éloigne aussi du sol : la bonne distance se cherche.
	var short := 0.0
	var long := high / maxf(cos(lean), 0.05) + 1.0
	for _k in 40:
		var half := (short + long) * 0.5
		if altitude_of(foot + back * half) - floor_level < high:
			short = half
		else:
			long = half
	return Transform3D(Basis(top.cross(back), top, back), foot + back * long)


## Place d'un point de l'espace sur la carte (m, monde).
func under(point: Vector3) -> Vector2:
	var c := curve()
	if c < 1e-7:
		return Vector2(x + point.x, y + point.z)
	var up := (point * c + Vector3.UP).normalized()
	var base := deg_to_rad(latitude()) * unroll()
	var lat := asin(clampf(-up.z * cos(base) + up.y * sin(base), -1.0, 1.0))
	return Vector2(
		x + atan2(up.x, up.y * cos(base) + up.z * sin(base)) / c, y + (base - lat) / c
	)


## La verticale en un point de la carte (m, monde), comme `frame_at` dans le shader.
func up_at(px: float, py: float) -> Vector3:
	var c := curve()
	var base := deg_to_rad(latitude()) * unroll()
	var a := _eastward(px) * c
	var f := base + (y - py) * c
	return Vector3(
		cos(f) * sin(a),
		sin(f) * sin(base) + cos(f) * cos(base) * cos(a),
		-(sin(f) * cos(base) - cos(f) * sin(base) * cos(a))
	)


## Un point de la carte à l'altitude `tall`, dans l'espace : l'inverse de `under`.
func place(px: float, py: float, tall: float) -> Vector3:
	var c := curve()
	if c < 1e-7:
		return Vector3(_eastward(px), tall, py - y)
	var up := up_at(px, py)
	return (up - Vector3.UP) / c + up * tall


## Du point visé à la longitude de `px`, par le plus court.
func _eastward(px: float) -> float:
	return wrapf(px - x, -WIDTH * 0.5, WIDTH * 0.5)


func move(east: float, south: float) -> void:
	x += east / squeeze()
	y = clampf(y + south, DEPTH * 0.004, DEPTH * 0.996)
