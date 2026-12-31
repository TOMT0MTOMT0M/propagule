extends "res://ui/settings_page.gd"
## « Image » en onglets : le préréglage et l'écran, puis chaque effet du paysage, tiré de sa
## liste (`video_presets.gd`). Tout est rangé par `VideoSettings` (`bake/video.gd`). Un passage
## en plein écran (ou en fenêtre) se confirme, sinon il est annulé au bout de quelques secondes ;
## il n'est enregistré qu'à « Garder » : fermer le jeu sur une image noire ne le garde pas.

const Video := preload("res://bake/video.gd")
const VideoPresets := preload("res://ui/video_presets.gd")
const CONFIRM_SECONDS := 10.0
const CHOICE_WIDTH := 500.0
const SLIDER_WIDTH := 390.0
const GENERAL := "Général"
const CUSTOM := 4
const PRESET_WORDS: Array[String] = ["Bas", "Moyen", "Élevé", "Ultra", "Personnalisé"]
## Dans l'ordre de `VideoSettings.SHARPNESS`.
const SHARP_WORDS: Array[String] = ["Fluide", "Équilibrée", "Nette"]
const FPS: Array[int] = [30, 60, 120, 144, 0]
const FPS_WORDS: Array[String] = ["30", "60", "120", "144", "Sans limite"]
const SCREEN_WORDS: Array[String] = ["Fenêtre", "Plein écran"]

var _preset := VesicleChoice.new(PRESET_WORDS, CUSTOM)
var _sharp := VesicleChoice.new(SHARP_WORDS)
## clé de l'effet -> interrupteur, curseur ou choix
var _widgets := {}
var _tabs: Array[VesicleButton] = []
var _pages: Array[VBoxContainer] = []
var _tab_row: HBoxContainer
var _fps := VesicleChoice.new(FPS_WORDS)
var _screen := VesicleChoice.new(SCREEN_WORDS)
var _vsync: VesicleSwitch
var _cache: Label
var _empty: VesicleButton
var _card: Control
var _foot: HBoxContainer
var _ask: Control
var _revert: VesicleButton
var _countdown := Label.new()
var _left := 0.0
var _previous := false


func _init() -> void:
	super(960.0)
	add_theme_constant_override("separation", 22)
	add_title("Image")
	_tab_row = HBoxContainer.new()
	_tab_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_tab_row.add_theme_constant_override("separation", 30)
	add_child(_tab_row)
	var card := add_card()
	_card = card.get_parent()
	var rows := VideoPresets.PAGE_ROWS
	card.custom_minimum_size.y = rows * ROW + (rows - 1) * 6.0

	_build_general(_page(card, GENERAL))
	var options := VideoPresets.options()
	for first in range(0, options.size(), rows):
		var index := first / rows
		var names := VideoPresets.PAGE_NAMES
		var words: String = names[index] if index < names.size() else "Suite %d" % (index - 1)
		var page := _page(card, words)
		var glass := new_inlay(page)
		for option: Dictionary in options.slice(first, first + rows):
			_add_option(page, option, glass)

	_build_question()
	_foot = add_foot()
	add_back(_foot)
	focus_first(_tabs[0])
	show_page(0)


func show_page(index: int) -> void:
	for i in _pages.size():
		_pages[i].visible = i == index
		mark_tab(_tabs[i], i == index)


func open() -> void:
	refresh()
	super()


func close() -> void:
	if _left > 0.0:
		_answer(false, false)
	super()


func _process(delta: float) -> void:
	if _left <= 0.0:
		return
	_left -= delta
	if _left <= 0.0:
		_answer(false)
	else:
		_show_countdown()


## Question posée après un changement d'affichage ; `previous` : ce à quoi revenir.
func ask(previous: bool) -> void:
	_previous = previous
	_left = CONFIRM_SECONDS
	_show_countdown()
	_swap(true)
	_revert.grab_focus()


## Relit les réglages sans rien enregistrer.
func refresh() -> void:
	_show_cache()
	for option: Dictionary in VideoPresets.options():
		_show_option(option)
	_preset.show_choice(CUSTOM if VideoPresets.is_custom() else Video.preset_index())
	_sharp.show_choice(_nearest_sharpness(float(Video.value("scale"))))
	_fps.show_choice(maxi(FPS.find(int(Video.value("max_fps"))), 0))
	_screen.show_choice(1 if Video.value("fullscreen") else 0)
	_vsync.set_pressed_no_signal(Video.value("vsync"))


## Les calculs gardés sur le disque : leur poids, et de quoi les jeter (ils se refont seuls).
func _build_cache(rows: Container) -> void:
	var line := add_line(rows, "")
	_cache = line.get_child(0)
	_empty = VesicleButton.new("Vider", &"", 46.0)
	_empty.custom_minimum_size.x = CHOICE_WIDTH * 0.5
	add_inlay(_empty, line)
	_empty.pressed.connect(_on_empty)
	_empty.focus_exited.connect(_show_cache)


func _show_cache() -> void:
	var megabytes := DiskCache.size_bytes() / 1048576.0
	_cache.text = "Cache : %s Mo" % String.num(megabytes, 1).replace(".", ",")
	_empty.text = "Vider"


## Deux appuis : le premier demande, le second vide. Quitter le bouton annule.
func _on_empty() -> void:
	if _empty.text == "Vider":
		_empty.text = "Confirmer ?"
		return
	DiskCache.clear()
	_show_cache()


func _add_choice(rows: Container, words: String, choice: VesicleChoice) -> void:
	choice.custom_minimum_size.x = CHOICE_WIDTH
	add_line(rows, words).add_child(choice)


func _nearest_sharpness(wanted: float) -> int:
	var steps: Array = Video.SHARPNESS.values()
	var best := 0
	for i in steps.size():
		if absf(steps[i] - wanted) < absf(steps[best] - wanted):
			best = i
	return best


func _on_preset(index: int) -> void:
	Video.choose_preset(Video.PRESETS[index])
	refresh()


func _on_sharp(index: int) -> void:
	Video.put("scale", Video.SHARPNESS.values()[index])
	Video.apply(get_viewport())


func _page(card: VBoxContainer, words: String) -> VBoxContainer:
	var tab := VesicleButton.new(words, &"", 54.0)
	tab.custom_minimum_size.x = 250.0
	tab.pressed.connect(show_page.bind(_pages.size()))
	_tabs.append(add_button(tab, _tab_row))
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 6)
	card.add_child(page)
	_pages.append(page)
	return page


func _build_general(page: VBoxContainer) -> void:
	_add_choice(page, "Préréglage", _preset)
	_preset.chosen.connect(_on_preset)
	_add_choice(page, "Netteté de la 3D", _sharp)
	_sharp.chosen.connect(_on_sharp)
	_add_choice(page, "Images par seconde", _fps)
	_fps.chosen.connect(func(index: int) -> void: Video.put("max_fps", FPS[index]))
	_add_choice(page, "Affichage", _screen)
	_screen.chosen.connect(_on_screen)
	var line := add_line(page, "Image sans déchirure")
	_vsync = add_switch(line, Video.value("vsync"), new_inlay(page))
	_vsync.toggled.connect(_on_vsync)
	_build_cache(page)


## Une ligne par entrée de la liste du paysage : interrupteur, choix ou curseur.
func _add_option(page: VBoxContainer, option: Dictionary, glass: GlassBody) -> void:
	var key: String = option["key"]
	var line := add_line(page, option["label"])
	if option["type"] == "bool":
		var switch := add_switch(line, VideoPresets.current(key), glass)
		switch.toggled.connect(func(on: bool) -> void: _keep(key, on))
		_widgets[key] = switch
	elif option.has("choices"):
		# Les noms de la liste s'il y en a, sinon la valeur et son unité.
		var names: Array = option.get("names", [])
		var words: Array[String] = []
		for i in option["choices"].size():
			words.append(names[i] if i < names.size() else _amount(option, option["choices"][i]))
		var choice := VesicleChoice.new(words)
		choice.custom_minimum_size.x = SLIDER_WIDTH + 106.0
		line.add_child(choice)
		choice.chosen.connect(func(index: int) -> void: _keep(key, option["choices"][index]))
		_widgets[key] = choice
	else:
		var slider := VesicleSlider.new()
		slider.custom_minimum_size.x = SLIDER_WIDTH
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.min_value = option["min"]
		slider.max_value = option["max"]
		slider.step = option["step"]
		line.add_child(slider)
		var shown := Label.new()
		shown.custom_minimum_size.x = 90.0
		shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		shown.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		line.add_child(shown)
		slider.join(glass)
		slider.set_meta(&"shown", shown)
		slider.value_changed.connect(
			func(value: float) -> void:
				shown.text = _amount(option, value)
				_keep(key, int(value) if option["type"] == "int" else snappedf(value, 0.01))
		)
		_widgets[key] = slider


## Montre la valeur en cours sans rien enregistrer.
func _show_option(option: Dictionary) -> void:
	var key: String = option["key"]
	var value: Variant = VideoPresets.current(key)
	var widget: Control = _widgets[key]
	if widget is VesicleSwitch:
		widget.set_pressed_no_signal(value)
		widget.show_state()
	elif widget is VesicleChoice:
		widget.show_choice(maxi(option["choices"].find(value), 0))
	else:
		widget.set_value_no_signal(value)
		widget.show_state()
		widget.get_meta(&"shown").text = _amount(option, value)


## La valeur et l'unité que donne la liste ; « % » : une part, écrite en centièmes.
func _amount(option: Dictionary, value: Variant) -> String:
	var suffix: String = option.get("suffix", "")
	if suffix == "%":
		return "%d %%" % roundi(float(value) * 100.0)
	var number := str(roundi(value))
	if option["type"] != "int" and float(option.get("step", 1.0)) < 1.0:
		number = String.num(value, 2).replace(".", ",")
	return number if suffix.is_empty() else "%s %s" % [number, suffix]


func _keep(key: String, wanted: Variant) -> void:
	VideoPresets.keep(key, wanted)
	_preset.show_choice(CUSTOM if VideoPresets.is_custom() else Video.preset_index())


func _on_vsync(on: bool) -> void:
	Video.put("vsync", on)


func _on_screen(index: int) -> void:
	var previous: bool = Video.value("fullscreen")
	Video.put("fullscreen", index == 1, false)
	ask(previous)


func _build_question() -> void:
	var rows := add_card()
	rows.add_theme_constant_override("separation", 18)
	_ask = rows.get_parent()
	var question := Label.new()
	question.text = "Garder cet affichage ?"
	for label: Label in [question, _countdown]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rows.add_child(label)
	var answers := HBoxContainer.new()
	answers.alignment = BoxContainer.ALIGNMENT_CENTER
	answers.add_theme_constant_override("separation", 18)
	rows.add_child(answers)
	_revert = VesicleButton.new("Revenir", &"", 58.0)
	var keep := VesicleButton.new("Garder", &"", 58.0)
	for button: VesicleButton in [_revert, keep]:
		button.custom_minimum_size.x = 260.0
		add_inlay(button, answers)
	_revert.pressed.connect(_answer.bind(false))
	keep.pressed.connect(_answer.bind(true))
	_ask.hide()


func _show_countdown() -> void:
	_countdown.text = "Retour à l’ancien affichage dans %d s" % ceili(_left)


## La question prend la place des réglages : rien d'autre ne se touche.
func _swap(asking: bool) -> void:
	_card.visible = not asking
	_tab_row.visible = not asking
	_foot.visible = not asking
	_ask.visible = asking
	_recenter.call_deferred()


func _recenter() -> void:
	var room := get_parent() as Control
	if room != null:
		reset_size()
		position.y = roundf((room.size.y - size.y) * 0.5)


## `stay` : faux quand le menu se ferme ; l'écran suivant a déjà pris le focus.
func _answer(keep: bool, stay := true) -> void:
	_left = 0.0
	if keep:
		Video.put("fullscreen", Video.value("fullscreen"))
	else:
		Video.put("fullscreen", _previous, false)
	_swap(false)
	refresh()
	if visible:
		show_page(0)
		if stay:
			_screen.grab_focus()
