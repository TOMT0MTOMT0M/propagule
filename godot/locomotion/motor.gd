extends RefCounted
## Reflet de l'état de mouvement calculé en Rust (`CreatureBody.advance`) : position au sol,
## vitesse, cap, saut, souffle. C'est tout ce que la simulation transportera ; le reste du dossier
## ne fait que lire ces valeurs. Aucune limite n'est choisie ici : elles viennent du corps.

enum Air { GROUND, COIL, FLIGHT }

var position := Vector2.ZERO
## Cap en radians autour de +Y ; 0 regarde +Z.
var heading := 0.0
var speed := 0.0
var turn_rate := 0.0
var acceleration := 0.0

## Saut : hauteur des appuis dans le monde, vitesse verticale, part de l'armement.
var air := Air.GROUND
var height := 0.0
var rise := 0.0
var floor_height := 0.0
var coil := 0.0
## Souffle restant, de 0 à 1 ; à zéro, le corps retombe à son allure de croisière.
var breath := 1.0
var winded := false
var swimming := false

## Capacités (`CreatureBody.capabilities`), en unités SI.
var walk_speed := 1.0
var run_from := 2.0
var gallop_from := INF
var cruise_speed := 3.0
var top_speed := 5.0
var jump_speed := 0.0
var mass := 1.0

var _body: CreatureBody


func setup(body: CreatureBody, at: Vector2, toward: float) -> void:
	_body = body
	var able := body.capabilities()
	walk_speed = able.walk
	run_from = able.run_from
	gallop_from = able.gallop_from
	cruise_speed = able.cruise
	top_speed = able.sprint
	jump_speed = able.jump_speed
	mass = able.mass
	position = at
	heading = toward
	body.place_at(at, toward)


func forward() -> Vector2:
	return Vector2(sin(heading), cos(heading))


## `wish` : direction voulue dans le plan (x, z), nulle pour s'arrêter.
func advance(wish: Vector2, wish_speed: float, delta: float) -> void:
	var state := _body.advance(wish, wish_speed, floor_height, delta)
	position = state.position
	heading = state.heading
	speed = state.speed
	turn_rate = state.turn_rate
	acceleration = state.acceleration
	air = state.air
	height = state.height
	rise = state.rise
	coil = state.coil
	breath = state.breath
	winded = state.winded
	swimming = state.swimming


## Faux si le corps ne peut pas sauter maintenant.
func jump() -> bool:
	return _body.jump()
