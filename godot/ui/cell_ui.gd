extends CanvasLayer
## Interface de la phase cellule : HUD, pause, options, Kyste. Une seule couche,
## donc une seule copie d'écran pour tout le verre.

signal quit_wanted
signal screen_changed(screen: StringName)

const Membrane := preload("res://ui/membrane.gd")
const Fonts := preload("res://ui/fonts.gd")
const Colony := preload("res://ui/colony.gd")
const CellHud := preload("res://ui/cell_hud.gd")
const PauseMenu := preload("res://ui/pause_menu.gd")
const OptionsMenu := preload("res://ui/options_menu.gd")
const CystPanel := preload("res://ui/cyst_panel.gd")
const ComfortMenu := preload("res://ui/comfort_menu.gd")
const BindingsMenu := preload("res://ui/bindings_menu.gd")
const Settings := preload("res://ui/settings.gd")
const Bindings := preload("res://ui/bindings.gd")
const ControlsMenu := preload("res://ui/controls_menu.gd")
const ImageMenu := preload("res://ui/image_menu.gd")
const CreditsMenu := preload("res://ui/credits_menu.gd")
const Video := preload("res://bake/video.gd")
## Sous-panneaux des options : on en revient aux options.
const SUB_OPTIONS: Array[StringName] = [&"comfort", &"keys", &"controls", &"image"]
const THEME := preload("res://ui/membrane_theme.tres")
const MARGIN := 44.0
const MENU_LEFT := 120.0
const DESIGN_HEIGHT := 1080.0

var screen: StringName = &"none"

var _root := Control.new()
var _hud := CellHud.new()
var _pause := PauseMenu.new()
var _options := OptionsMenu.new()
var _cyst := CystPanel.new()
var _comfort := ComfortMenu.new()
var _keys := BindingsMenu.new()
var _controls := ControlsMenu.new()
var _image := ImageMenu.new()
var _credits := CreditsMenu.new()
var _menus := {
	&"pause": _pause,
	&"options": _options,
	&"editor": _cyst,
	&"comfort": _comfort,
	&"keys": _keys,
	&"controls": _controls,
	&"image": _image,
	&"credits": _credits,
}
## Écran de jeu de l'âge en cours : `hud` pour la cellule, `shore` pour la créature.
var _play: StringName = &"hud"
## Écran d'où l'on a ouvert les options.
var _from: StringName = &"pause"
var _wanted_scale := 1.0
var _clock := 0.0


func _init() -> void:
	layer = 20
	Fonts.dress(THEME)
	Bindings.apply()
	Settings.apply()
	_root.theme = THEME
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.add_child(_hud)
	for menu: Colony in _menus.values():
		_root.add_child(menu)
	_hud.hide()
	_pause.resumed.connect(func() -> void: open(_play))
	_pause.options_wanted.connect(open.bind(&"options"))
	_pause.quit_wanted.connect(func() -> void: quit_wanted.emit())
	_options.closed.connect(func() -> void: open(_from))
	_options.quality_chosen.connect(Membrane.set_quality)
	_options.scale_chosen.connect(_on_scale_chosen)
	_options.reduced_chosen.connect(Membrane.set_reduced)
	_options.comfort_wanted.connect(open.bind(&"comfort"))
	_options.keys_wanted.connect(_open_keys)
	_comfort.closed.connect(open.bind(&"options"))
	_keys.closed.connect(open.bind(&"options"))
	_options.controls_wanted.connect(open.bind(&"controls"))
	_options.image_wanted.connect(open.bind(&"image"))
	_controls.closed.connect(open.bind(&"options"))
	_image.closed.connect(open.bind(&"options"))
	_cyst.accepted.connect(open.bind(&"hud"))
	_cyst.cancelled.connect(open.bind(&"hud"))


func _ready() -> void:
	_learn_pad()
	_apply_saved_video()
	get_viewport().size_changed.connect(_layout)
	_layout.call_deferred()


func _process(delta: float) -> void:
	_clock += delta
	# La rive et le globe remettent la netteté à 100 % : le choix du joueur prime.
	if Video.has("scale"):
		var sharp := clampf(float(Video.value("scale")), 0.5, 1.0)
		if not is_equal_approx(get_viewport().scaling_3d_scale, sharp):
			Video.apply(get_viewport())


func _unhandled_input(event: InputEvent) -> void:
	var handled := true
	if event.is_action_pressed("ui_cancel"):
		_go_back()
	elif (
		event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START
	):
		open(_play if screen == &"pause" else &"pause")
	elif _asks_for_cyst(event):
		open(&"hud" if screen == &"editor" else &"editor")
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


## Racine à l'échelle de l'interface : ce qu'on y ajoute suit la taille choisie.
func root() -> Control:
	return _root


func pause_menu() -> PauseMenu:
	return _pause


## Bord haut du HUD, pour poser un rappel juste au-dessus.
func hud_top() -> float:
	return _hud.position.y


## `wanted` : `none`, `hud`, `pause`, `options`, `editor` ou un de `SUB_OPTIONS`.
func open(wanted: StringName) -> void:
	if wanted == screen:
		return
	if wanted in [&"hud", &"shore"]:
		_play = wanted
	if wanted == &"options" and not screen in SUB_OPTIONS:
		_from = screen
	for key: StringName in _menus.keys():
		var menu: Colony = _menus[key]
		if key == wanted:
			menu.open()
		else:
			menu.close()
	if wanted == &"hud":
		_hud.wake()
	else:
		_hud.hide()
	screen = wanted
	# Pour la partie, un sous-panneau reste « les options » : le monde reste arrêté.
	screen_changed.emit(&"options" if wanted in SUB_OPTIONS else wanted)


## `view` : position de la vue, pour que les reflets glissent avec le mouvement.
func show_state(state: Dictionary, view: Vector2) -> void:
	Membrane.advance(_clock, view)
	if screen == &"hud":
		_hud.show_state(state)


func _go_back() -> void:
	match screen:
		&"hud", &"shore":
			open(&"pause")
		&"options":
			open(_from)
		_:
			open(&"options" if screen in SUB_OPTIONS else _play)


func _asks_for_cyst(event: InputEvent) -> bool:
	if screen != &"hud" and screen != &"editor":
		return false
	return event.is_action_pressed("cyst") and not event.is_echo()


## Au lancement, seulement si le joueur a réglé la fenêtre ou le moteur : sinon les options
## de lancement (`--max-fps`, `--fullscreen`, captures) gardent la main.
func _apply_saved_video() -> void:
	var asked := OS.get_cmdline_user_args()
	if asked.has("--demo") or asked.has("--autoplay"):
		return
	for key: String in Video.DEFAULTS:
		if key != "preset" and Video.has(key):
			Video.apply(get_viewport())
			return


## Godot ne lie aucun bouton de manette à « valider » ni à « annuler » par défaut.
func _learn_pad() -> void:
	for pair: Array in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var button := InputEventJoypadButton.new()
		button.device = -1
		button.button_index = pair[1]
		if not InputMap.action_has_event(pair[0], button):
			InputMap.action_add_event(pair[0], button)


func _open_keys() -> void:
	_keys.show_group("shore" if _play == &"shore" else "water")
	open(&"keys")


func _on_scale_chosen(value: float) -> void:
	_wanted_scale = value
	_layout()


func _layout() -> void:
	var window := get_viewport().get_visible_rect().size
	var zoom := window.y / DESIGN_HEIGHT * _wanted_scale
	_root.scale = Vector2.ONE * zoom
	var room := window / zoom
	_root.size = room
	_hud.position = Vector2(MARGIN, room.y - MARGIN - _hud.size.y)
	for menu: Colony in _menus.values():
		menu.reset_size()
		menu.position.y = roundf((room.y - menu.size.y) * 0.5)
	for menu: Colony in _menus.values():
		menu.position.x = MENU_LEFT
	_cyst.position.x = room.x - MARGIN - _cyst.size.x
