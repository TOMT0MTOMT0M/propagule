extends RefCounted
## L'état du temps : quelques nombres, rien d'autre. Destiné à venir un jour du serveur (règles en Rust).

const FIELDS := [
	"cloud", "rain", "snowfall", "fog", "wind_speed", "wind_angle", "temperature",
	"wetness", "snow_depth", "puddle", "ice", "river_rise",
]

var cloud := 0.2
var rain := 0.0
var snowfall := 0.0
var fog := 0.0
var wind_speed := 2.0  # m/s
var wind_angle := 0.5  # radians, direction vers laquelle souffle le vent
var temperature := 14.0  # °C
var wetness := 0.0  # 0..1
var snow_depth := 0.0  # mètres
var puddle := 0.0  # remplissage des creux, 0..1
var ice := 0.0  # part gelée des flaques
var river_rise := 0.0  # mètres au-dessus du niveau normal


func to_dict() -> Dictionary:
	var out := {}
	for field: String in FIELDS:
		out[field] = get(field)
	return out


func from_dict(data: Dictionary) -> void:
	for field: String in FIELDS:
		if data.has(field):
			set(field, float(data[field]))


func wind() -> Vector3:
	return Vector3(cos(wind_angle), 0.0, sin(wind_angle)) * wind_speed
