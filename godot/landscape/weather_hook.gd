extends Node
## Valeurs des paramètres globaux `wx_*` quand aucune météo ne pilote la scène, et touches d'essai.
## Un directeur météo présent les réécrit à chaque image : rien ici ne s'y oppose.

signal changed(values: Dictionary)

const Globals := preload("res://weather/globals.gd")

const PRESETS := {
	"sec":
	{
		"wx_snowfall": 0.0,
		"wx_wetness": 0.0,
		"wx_rain": 0.0,
		"wx_snow": 0.0,
		"wx_snow_depth": 0.0,
		"wx_puddle": 0.0,
		"wx_river": 0.0,
		"wx_cloud": 0.0,
		"wx_gust": 0.0,
		"wx_wind": Vector3(2.6, 0.0, -1.5)
	},
	"pluie":
	{
		"wx_snowfall": 0.0,
		"wx_wetness": 1.0,
		"wx_rain": 0.8,
		"wx_snow": 0.0,
		"wx_snow_depth": 0.0,
		"wx_puddle": 0.85,
		"wx_river": 0.18,
		"wx_cloud": 0.92,
		"wx_gust": 0.3,
		"wx_wind": Vector3(4.2, 0.0, -2.4)
	},
	"neige":
	{
		"wx_snowfall": 0.7,
		"wx_wetness": 0.15,
		"wx_rain": 0.0,
		"wx_snow": 0.92,
		"wx_snow_depth": 0.07,
		"wx_puddle": 0.0,
		"wx_river": 0.0,
		"wx_cloud": 0.7,
		"wx_gust": 0.0,
		"wx_wind": Vector3(1.4, 0.0, -0.8)
	},
	"crue":
	{
		"wx_snowfall": 0.0,
		"wx_wetness": 0.6,
		"wx_rain": 0.2,
		"wx_snow": 0.0,
		"wx_snow_depth": 0.0,
		"wx_puddle": 0.5,
		"wx_river": 0.45,
		"wx_cloud": 0.6,
		"wx_gust": 1.0,
		"wx_wind": Vector3(8.5, 0.0, -4.8)
	},
}
const KEYS := {KEY_7: "sec", KEY_8: "pluie", KEY_9: "neige", KEY_0: "crue"}

## Le nœud « WeatherDirector » de la scène, qui fait tomber pluie et neige. Il réécrit les globaux à chaque
## image d'après son état : les essais passent donc par cet état.
var sky: Node


## À appeler avant de charger le moindre shader qui lit les `wx_*`.
static func ensure() -> void:
	Globals.ensure()


func apply(preset: String) -> void:
	var values: Dictionary = PRESETS.get(preset, PRESETS.sec)
	for key: String in values:
		Globals.put(key, values[key])
	if sky != null:
		_drive(preset, values)
	changed.emit(values)


func _drive(preset: String, values: Dictionary) -> void:
	sky.force("clear" if preset == "sec" else "precip", false)
	var state: RefCounted = sky.director.state
	for field: String in ["cloud", "rain", "snowfall", "snow_depth", "wetness", "puddle"]:
		state.set(field, values["wx_" + field])
	var wind: Vector3 = values.wx_wind
	state.wind_speed = wind.length()
	state.wind_angle = atan2(wind.z, wind.x)
	state.river_rise = values.wx_river
	state.temperature = -4.0 if preset == "neige" else 11.0
	state.fog = 0.0
	state.ice = 0.0


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and KEYS.has(event.keycode):
		apply(KEYS[event.keycode])
