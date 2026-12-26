extends RefCounted
## Reflet de l'état de mouvement calculé en Rust (`CreatureBody.advance`) : position au sol,
## vitesse, cap, saut, souffle. C'est tout ce que la simulation transportera ; le reste du dossier
## ne fait que lire ces valeurs. Aucune limite n'est choisie ici : elles viennent du corps.

enum Air { GROUND, COIL, FLIGHT }

const Buoyancy := preload("buoyancy.gd")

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

## Vol porté : voiles ouvertes (`air` vaut alors FLIGHT). `bank` positif tourne vers les caps
## croissants, `beat` compte les battements, `load` vaut 1 quand la portance égale le poids.
var flying := false
var bank := 0.0
## Assiette du corps, nez en haut, en vol comme sous l'eau.
var pitch := 0.0
var airspeed := 0.0
var stall := 0.0
var flap := 0.0
var beat := 0.0
var tuck := 0.0
var brake := 0.0
var load := 0.0
## Hauteur des pieds au-dessus du sol ou de l'eau.
var altitude := 0.0
## Sous la surface, air des poumons (0 à 1), temps à terre après une mauvaise arrivée.
var under := false
var lungs := 1.0
var stumble := 0.0

## Capacités (`CreatureBody.capabilities`), en unités SI.
var walk_speed := 1.0
var run_from := 2.0
var gallop_from := INF
var cruise_speed := 3.0
var top_speed := 5.0
var jump_speed := 0.0
var mass := 1.0
## « None », « Glide », « Burst », « Flap » ou « Hover ».
var flight := "None"
var dive_speed := 1.0
var swim_mode := "Paddle"
## Flottaison, donnée par `float_with` : pieds sous la surface (m), nez levé, cou relevé (radians).
var draft := 0.0
var trim := 0.0
var neck := 0.0
## Le cou relevé de cette image, nul hors de la nage en surface.
var crest := 0.0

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
	flight = able.flight
	dive_speed = maxf(able.dive, 0.1)
	swim_mode = able.swim_mode
	position = at
	heading = toward
	body.place_at(at, toward)
	_float()


## Règle la flottaison sur ce corps (`Buoyancy.of`), avant ou après `setup`. Seul endroit d'où elle
## se décide. Un pont qui ne sait pas lever le nez garde le corps à plat, donc plus haut sur l'eau.
func float_with(plan: RefCounted, flesh: RefCounted) -> void:
	var rises := ClassDB.class_has_method("CreatureBody", "set_trim")
	var found := Buoyancy.of(plan, flesh, rises)
	draft = found.x
	trim = found.y
	neck = found.z
	if OS.get_cmdline_user_args().has("--avant"): # ESSAI
		draft = plan.hip_height * 1.05 # ESSAI
		trim = 0.0 # ESSAI
		neck = 0.0 # ESSAI
	_float()


func _float() -> void:
	if _body == null or draft <= 0.0:
		return
	_body.set_draft(draft)
	if _body.has_method("set_trim"):
		_body.call("set_trim", trim, neck)


## Le corps dont ce mouvement est le reflet ; nul avant `setup`.
func body() -> CreatureBody:
	return _body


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
	flying = state.flying
	bank = state.bank
	pitch = state.pitch
	crest = state.get("crest", 0.0)
	airspeed = state.airspeed
	stall = state.stall
	flap = state.flap
	beat = state.beat
	tuck = state.tuck
	brake = state.brake
	load = state.load
	altitude = state.altitude
	under = state.under
	lungs = state.lungs
	stumble = state.stumble


## Faux si le corps ne peut pas sauter maintenant.
func jump() -> bool:
	return _body.jump()
