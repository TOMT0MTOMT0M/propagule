extends Node
## Valeurs des paramètres globaux `wx_*` quand aucune météo ne pilote la scène, et touches d'essai.
## Un directeur météo présent les réécrit à chaque image : rien ici ne s'y oppose.

signal changed(values: Dictionary)

const Globals := preload("res://weather/globals.gd")

const PRESETS := {
	"sec":
	{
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


## À appeler avant de charger le moindre shader qui lit les `wx_*`.
static func ensure() -> void:
	Globals.ensure()


func apply(preset: String) -> void:
	var values: Dictionary = PRESETS.get(preset, PRESETS.sec)
	for key: String in values:
		Globals.put(key, values[key])
	changed.emit(values)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and KEYS.has(event.keycode):
		apply(KEYS[event.keycode])
