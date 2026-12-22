extends RefCounted
## Du jour finissant à la nuit, puis à l'aube, sur le soleil et le ciel du paysage. Lumière
## seulement : l'heure vient de la règle (0 départ, 1 crépuscule, 2 nuit, 3 aube).

const DUSK_TURN := 56.0
const DAWN_TURN := 208.0
const MOON := Vector2(30.0, -62.0)
const MOON_TONE := Color(0.60, 0.72, 1.0)
const MOON_POWER := 1.7
const NIGHT_AIR := Color(0.30, 0.44, 0.74)
const LOW_TONE := Color(1.0, 0.42, 0.16)
## Le ciel ne se recalcule que tous les tant de degrés.
const SKY_STEP := 0.6

var night := 0.0

var _land: Node3D
var _day_power := 4.4
var _day_tone := Color.WHITE
var _fog_power := 0.55
var _seen := INF


func _init(land: Node3D) -> void:
	_land = land
	_fog_power = land._environment.fog_light_energy


## Après chaque passage de la météo sur le soleil : c'est sa valeur que la nuit module.
func take_day() -> void:
	_day_power = _land._sun.light_energy
	_day_tone = _land._sun.light_color
	_seen = INF


func height_at(hour: float) -> float:
	if hour < 1.0:
		return lerpf(14.0, 3.0, smoothstep(0.35, 1.0, hour))
	if hour < 2.0:
		return lerpf(3.0, -9.0, hour - 1.0)
	return lerpf(-9.0, 5.0, smoothstep(2.55, 3.0, hour))


func apply(hour: float) -> void:
	var high := height_at(hour)
	var turn := DUSK_TURN if hour < 2.3 else DAWN_TURN
	var toward := _way(high, turn)
	var day := smoothstep(-1.5, 5.0, high)
	night = 1.0 - smoothstep(-6.0, 4.0, high)
	var sun: DirectionalLight3D = _land._sun
	var moon := smoothstep(-2.5, -7.0, high)
	var cover: float = _day_power / 4.4
	if moon > 0.0:
		sun.basis = Basis.looking_at(-_way(MOON.x, MOON.y))
		sun.light_energy = MOON_POWER * moon * (0.7 + 0.3 * cover)
		sun.light_color = MOON_TONE
	else:
		sun.basis = Basis.looking_at(-toward)
		sun.light_energy = _day_power * day
		sun.light_color = _day_tone.lerp(LOW_TONE, 0.6 * (1.0 - smoothstep(2.0, 12.0, high)))
	_land._contact.sun = sun.basis.z
	var air: Environment = _land._environment
	air.background_energy_multiplier = lerpf(1.0, 0.075, night)
	air.ambient_light_color = NIGHT_AIR
	air.ambient_light_sky_contribution = 1.0 - 0.92 * night
	air.ambient_light_energy = lerpf(air.ambient_light_energy, 1.5, night)
	air.adjustment_saturation = 1.0 - 0.35 * night
	air.fog_light_energy = _fog_power * lerpf(1.0, 0.05, night)
	air.volumetric_fog_ambient_inject = 0.12 * (1.0 - night)
	air.tonemap_exposure = lerpf(0.95, 2.0, night)
	if absf(high - _seen) > SKY_STEP:
		_seen = high
		_land._dome.set_shader_parameter("sun_dir", toward)
		_land._water.set_shader_parameter("sun_dir", toward)


func _way(high: float, turn: float) -> Vector3:
	return Basis.from_euler(Vector3(deg_to_rad(-high), PI + deg_to_rad(turn), 0.0)).z
