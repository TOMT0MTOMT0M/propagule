extends Node
## La fenêtre quittée (Alt+Tab) pendant qu'on joue la cellule : la pause s'ouvre, comme dans le
## monde ouvert (`open_world.gd`, `_heed_window`). Quittée pendant un chargement, un passage ou une
## carte, elle s'ouvre à la première image jouable, si la fenêtre n'est pas revenue. Le Kyste, la
## Strate, la pause et les options attendent déjà.

## Options sans joueur devant : un parcours automatique ou une preuve ne se met jamais en pause,
## sinon une seconde fenêtre l'arrêterait. Un outil neuf qui ouvre le jeu sans l'une d'elles, sans
## `--script` et avec une fenêtre s'arrêtera en pause.
const PILOTED: Array[String] = [
	"autoplay",
	"haste",
	"shots",
	"seconds",
	"ripe",
	"doom",
	"resume",
	"start",
	"save",
	"trame",
	"perf",
	"guide-log",
	"strate-fin",
	"demo"
]
## D'ici, revenir au jeu est un geste du joueur, même si la fenêtre n'a pas la main (manette).
const MENUS: Array[StringName] = [&"pause", &"options"]

## Un joueur est devant.
var watched := false

var _game: Node
## La fenêtre n'a pas la main.
var _left := false
## La pause est due dès que la cellule se joue.
var _due := false
var _screen: StringName = &"none"


func _init(game: Node) -> void:
	_game = game


func _ready() -> void:
	watched = _is_watched()
	_left = not get_window().has_focus()
	_game._ui.screen_changed.connect(_on_screen_changed)


func _process(_delta: float) -> void:
	if _due and _can_pause():
		_due = false
		_game._ui.open(&"pause")


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_left = true
		_due = watched and _screen == &"hud"
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_left = false
		_due = false


func _is_watched() -> bool:
	var led := func(one: String) -> bool: return _game._options.has(one)
	return (
		get_tree().get_script() == null
		and _game.get_parent() == get_tree().root
		and DisplayServer.get_name() != "headless"
		and not OS.has_feature("movie")
		and not PILOTED.any(led)
	)


## La cellule se joue : ni carte, ni Kyste, ni passage, ni fin de chargement.
func _can_pause() -> bool:
	return _screen == &"hud" and _game._world != null and not _game._changing


func _on_screen_changed(screen: StringName) -> void:
	_due = watched and _left and screen == &"hud" and _screen not in MENUS
	_screen = screen
