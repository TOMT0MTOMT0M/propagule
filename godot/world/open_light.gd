extends "res://shore/day_light.gd"
## La lumière du monde ouvert : celle de la rive, dont le jour recommence. Le soleil y va
## de l'est à l'ouest, sans saut quand l'horloge repart de zéro.

## Hauteur ajoutée au plus haut de la course (degrés), et cap dont le ciel attend le changement.
const NOON := 24.0
const TURN_STEP := 3.0

## Le jour tourne ; sinon l'heure est figée, comme avant.
var runs := false
## Le ciel de nuit (`weather/open_sky.gd`), s'il y en a un, et le jour qu'il est.
var sky: Node
var day := 1
var _hour := 0.0
var _turned := INF
## L'air du jour, que la nuit efface et que l'aube doit rendre.
var _air_power := 1.0


func take_day() -> void:
	_air_power = _land._environment.ambient_light_energy
	super()


func apply(hour: float, rise := 0.0) -> void:
	_hour = hour
	if runs and absf(_course() - _turned) > TURN_STEP:
		_turned = _course()
		_seen = INF
	if runs:
		_land._environment.ambient_light_energy = _air_power
	super(hour, rise)
	if sky != null:
		sky.follow(day, hour)


func height_at(hour: float) -> float:
	if not runs or hour >= 1.0:
		return super(hour)
	return lerpf(5.0, 3.0, hour) + NOON * sin(PI * hour)


func _course() -> float:
	return lerpf(DAWN_TURN, DUSK_TURN, clampf(_hour, 0.0, 1.0)) if _hour < 2.3 else DAWN_TURN


func _way(high: float, turn: float) -> Vector3:
	var moon := high == MOON.x and turn == MOON.y
	return super(high, _course() if runs and not moon else turn)
