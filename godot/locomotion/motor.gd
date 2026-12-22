extends RefCounted
## Tient la place de la simulation Rust autoritaire : position au sol, vitesse, cap. C'est tout ce
## que le réseau transportera ; le reste du dossier ne fait que lire ces valeurs.

enum Air { GROUND, COIL, FLIGHT }

var position := Vector2.ZERO
## Cap en radians autour de +Y ; 0 regarde +Z.
var heading := 0.0
var speed := 0.0
var turn_rate := 0.0
var acceleration := 0.0

var top_speed := 5.0
## Saut : hauteur des appuis dans le monde, vitesse verticale, temps d'armement.
var air := Air.GROUND
var height := 0.0
var rise := 0.0
var floor_height := 0.0
var coil := 0.0
var coil_time := 0.24
var jump_speed := 3.5

## Accélération et braquage d'un corps lourd.
var agility := 1.0


func forward() -> Vector2:
	return Vector2(sin(heading), cos(heading))


## `wish` : direction voulue dans le plan (x, z), nulle pour s'arrêter.
func advance(wish: Vector2, wish_speed: float, delta: float) -> void:
	var goal_speed := 0.0
	var goal_turn := 0.0
	if wish.length() > 0.05:
		var error := wrapf(atan2(wish.x, wish.y) - heading, -PI, PI)
		# On ralentit pour tourner court au lieu de pivoter à pleine vitesse.
		goal_speed = wish_speed * clampf(1.15 - absf(error) / 1.7, 0.12, 1.0)
		var limit := lerpf(1.9, 1.15, clampf(speed / top_speed, 0.0, 1.0)) * agility
		goal_turn = clampf(error * 2.6, -limit, limit)
	var rate := (3.2 if goal_speed > speed else 4.6) * agility
	if air == Air.FLIGHT:
		# Sans appui, ni accélération ni virage.
		goal_speed = speed
		goal_turn = 0.0
	var before := speed
	speed = move_toward(speed, goal_speed, rate * delta)
	acceleration = lerpf(acceleration, (speed - before) / delta, 1.0 - exp(-8.0 * delta))
	turn_rate = lerpf(turn_rate, goal_turn, 1.0 - exp(-5.0 * delta))
	heading = wrapf(heading + turn_rate * delta, -PI, PI)
	position += forward() * speed * delta
	_advance_air(delta)


func jump() -> void:
	if air == Air.GROUND:
		air = Air.COIL
		coil = 0.0


func _advance_air(delta: float) -> void:
	match air:
		Air.GROUND:
			height = floor_height
			rise = 0.0
		Air.COIL:
			height = floor_height
			coil += delta / coil_time
			if coil >= 1.0:
				air = Air.FLIGHT
				rise = jump_speed
		Air.FLIGHT:
			rise -= 9.81 * delta
			height += rise * delta
			if rise < 0.0 and height <= floor_height:
				air = Air.GROUND
