extends Node
## Valeurs des paramètres globaux `wx_*` quand aucune météo ne pilote la scène, et touches d'essai.
## Un directeur météo présent les réécrit à chaque image : rien ici ne s'y oppose.
##
## Dans le monde ouvert, `follow` les tire de la règle (`docs/systemes/pluie-du-monde-ouvert.md`).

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

## Couverture (0 à 1, celle de la règle) où le ciel commence à se fermer, et où il l'est. La première est
## la plus forte du beau temps (`core_sim::planet::sky`, `fair`) : ses petits nuages sont déjà dans la voûte.
const VEILED := 0.70
const CLOSED := 0.96
## Le ciel fermé, celui du temps d'essai « pluie ».
const OVERCAST := 0.92
## Le mouillé qui reste une fois l'averse passée, en part du mouillé de la règle : l'eau libre s'égoutte en
## quelques minutes, la matière reste sombre et ne brille plus. Plein dès cette pluie.
const DAMP := 0.6
const SOAKING := 0.25
## Lissage (s) : le ciel, la pluie et le vent, puis le sol, que le sommeil fait courir huit fois plus vite.
const SKY_EASE := 1.5
const GROUND_EASE := 4.0
## En deçà, la valeur visée est prise exactement.
const CLOSE := 0.001
## `changed` attend ce pas : sous un demi pour cent de lumière, rien ne se voit.
const TOLD := 0.0035
const LIT: Array[String] = ["wx_cloud", "wx_rain", "wx_snow", "wx_river"]

## Le nœud « WeatherDirector » de la scène, qui fait tomber pluie et neige. Il réécrit les globaux à chaque
## image d'après son état : les essais passent donc par cet état.
var sky: Node
## Ce que l'image montre en ce moment, toutes clés comprises.
var now: Dictionary = PRESETS.sec.duplicate()
## Le vent de la pluie (m/s) ; `wx_wind`, lui, ne change pas : les ombres des nuages en feraient un saut.
var wind := Vector2.ZERO

var _told := [0.0, 0.0, 0.0, 0.0]
## Le dernier entré : les `wx_*` sont à lui.
static var _holder := 0


func _enter_tree() -> void:
	_holder = get_instance_id()


## Les `wx_*` sont à tout le jeu : laissés allumés, les arbres lointains du monde suivant seraient photographiés
## mouillés. Un monde déjà ouvert à la place de celui-ci garde les siens.
func _exit_tree() -> void:
	if _holder != get_instance_id():
		return
	for key: String in PRESETS.sec:
		Globals.put(key, PRESETS.sec[key])
	now = PRESETS.sec.duplicate()


## À appeler avant de charger le moindre shader qui lit les `wx_*`.
static func ensure() -> void:
	Globals.ensure()


func apply(preset: String) -> void:
	var values: Dictionary = PRESETS.get(preset, PRESETS.sec)
	for key: String in values:
		Globals.put(key, values[key])
	now = values.duplicate()
	wind = Vector2(now.wx_wind.x, now.wx_wind.z)
	_told = LIT.map(func(key: String) -> float: return now[key])
	if sky != null:
		_drive(preset, values)
	changed.emit(values)


## Ce que la règle dit (`WildSim.weather`), en réglages d'image. Le reste attend son lot : neige, brume,
## glace et orage ne se montrent pas encore, ni la crue.
static func shown(told: Dictionary) -> Dictionary:
	var rain: float = told.get("rain", 0.0)
	var wet: float = told.get("wet", 0.0)
	return {
		"wx_cloud": snappedf(OVERCAST * smoothstep(VEILED, CLOSED, told.get("cover", 0.0)), CLOSE),
		"wx_rain": rain,
		"wx_wetness": wet * lerpf(DAMP, 1.0, smoothstep(0.0, SOAKING, rain)),
		"wx_puddle": told.get("puddle", 0.0),
	}


## Une image vers le temps que dit la règle ; `INF` : tout de suite. N'écrit que ce qui change, et ne dit
## `changed`, toujours avec toutes les clés, que par pas ou une fois arrivé.
func follow(told: Dictionary, delta: float) -> void:
	var goal := shown(told)
	var moved := false
	for key: String in goal:
		var was: float = now[key]
		var to: float = goal[key]
		if was == to:
			continue
		var ease_ := GROUND_EASE if key in ["wx_wetness", "wx_puddle"] else SKY_EASE
		var next := lerpf(was, to, 1.0 - exp(-delta / ease_))
		now[key] = to if absf(next - to) < CLOSE else next
		Globals.put(key, now[key])
		moved = moved or key in LIT
	wind = wind.lerp(told.get("wind", Vector2.ZERO), 1.0 - exp(-delta / GROUND_EASE))
	if not moved:
		return
	for i in LIT.size():
		var at: float = now[LIT[i]]
		if at != _told[i] and (absf(at - _told[i]) > TOLD or at == goal.get(LIT[i], at)):
			_told = LIT.map(func(key: String) -> float: return now[key])
			changed.emit(now)
			return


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
