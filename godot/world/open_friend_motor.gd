extends "res://locomotion/motor.gd"
## Mouvement du corps d'un ami dans le monde ouvert (spec 038, règle 21) : la place reçue, recopiée.
## Rien ne se décide ici. `open_friends.gd` écrit `place` avant chaque image ; ce que le réseau ne
## dit pas (battement, voiles, armement) n'est que de l'affichage, déduit de ce qu'il dit.

## Bornes de ce qu'on montre : la plus grande vitesse admise par l'hôte (m/s), et la hauteur
## au-dessus du sol (m).
const FASTEST := 120.0
const HIGHEST := 3000.0
## Armement montré quand l'ami se ramasse, et ce qu'il prend par seconde.
const COILED := 0.7
const COILING := 1.4
## Vitesse verticale sous laquelle un corps en vol plane, puis replie ses voiles (m/s).
const GLIDING := -0.5
const DIVING := -8.0

## La dernière place de `PartyLink.friend_places`, dans le repère de Godot.
var place := {}


func advance(_wish: Vector2, _wish_speed: float, delta: float) -> void:
	if place.is_empty():
		return
	position = place["at"]
	heading = place["heading"]
	pitch = place["pitch"]
	bank = place["bank"]
	var now := clampf(place["speed"], 0.0, FASTEST)
	if delta > 0.0:
		acceleration = lerpf(acceleration, (now - speed) / delta, 1.0 - exp(-8.0 * delta))
	speed = now
	rise = clampf(place["rise"], -FASTEST, FASTEST)
	turn_rate = place["turn"]
	swimming = place["swimming"]
	under = place["under"]
	flying = place["flying"]
	var coiling: bool = place["coiling"]
	air = Air.GROUND
	if flying or place["jumping"]:
		air = Air.FLIGHT
	elif coiling:
		air = Air.COIL
	coil = move_toward(coil, COILED if coiling else 0.0, COILING * delta)
	# Au sol, le relief d'ici fait foi ; en l'air et dans l'eau, la hauteur reçue.
	var free := air == Air.FLIGHT or swimming or under
	height = clampf(place["height"], floor_height, floor_height + HIGHEST) if free else floor_height
	altitude = maxf(height - floor_height, 0.0)
	_spread_wings(delta)


func jump() -> bool:
	return false


func _spread_wings(delta: float) -> void:
	airspeed = Vector2(speed, rise).length() if flying else 0.0
	load = 1.0 if flying else 0.0
	flap = move_toward(flap, 0.6 if flying and rise > GLIDING else 0.0, 2.0 * delta)
	tuck = move_toward(tuck, 0.8 if flying and rise < DIVING else 0.0, 3.0 * delta)
	if flap > 0.1:
		beat = fposmod(beat + 1.6 * delta, 1000.0)
