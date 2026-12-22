extends "res://ui/settings_page.gd"
## « Image » : un préréglage, chaque réglage séparément, puis l'écran. Tout est rangé par
## `VideoSettings` (`bake/video.gd`). Un passage en plein écran (ou en fenêtre) se confirme,
## sinon il est annulé au bout de quelques secondes.

const Video := preload("res://bake/video.gd")
const VideoPresets := preload("res://ui/video_presets.gd")
const CONFIRM_SECONDS := 10.0
const CHOICE_WIDTH := 500.0
const CUSTOM := 4
const PRESET_WORDS: Array[String] = ["Bas", "Moyen", "Élevé", "Ultra", "Personnalisé"]
## Dans l'ordre de `VideoSettings.SHARPNESS`.
const SHARP_WORDS: Array[String] = ["Fluide", "Équilibrée", "Nette"]
const FPS: Array[int] = [30, 60, 120, 144, 0]
const FPS_WORDS: Array[String] = ["30", "60", "120", "144", "Sans limite"]
const SCREEN_WORDS: Array[String] = ["Fenêtre", "Plein écran"]

var _preset := VesicleChoice.new(PRESET_WORDS, CUSTOM)
var _sharp := VesicleChoice.new(SHARP_WORDS)
## clé de l'effet -> choix
var _levels := {}
var _fps := VesicleChoice.new(FPS_WORDS)
var _screen := VesicleChoice.new(SCREEN_WORDS)
var _vsync: VesicleSwitch
var _cache: Label
var _empty: VesicleButton
var _cards: Array[Control] = []
var _foot: HBoxContainer
var _ask: Control
var _revert: VesicleButton
var _countdown := Label.new()
var _left := 0.0
var _previous := false


func _init() -> void:
	super(960.0)
	add_theme_constant_override("separation", 14)
	add_title("Image")
	var quality := add_card()
	_cards.append(quality.get_parent())
	_add_choice(quality, "Préréglage", _preset)
	_preset.chosen.connect(_on_preset)
	_add_choice(quality, "Netteté de la 3D", _sharp)
	_sharp.chosen.connect(_on_sharp)
	for effect: Array in VideoPresets.EFFECTS:
		var choice := VesicleChoice.new(VideoPresets.LEVEL_NAMES)
		_add_choice(quality, effect[1], choice)
		choice.chosen.connect(_on_level.bind(effect[0]))
		_levels[effect[0]] = choice

	var display := add_card()
	_cards.append(display.get_parent())
	_add_choice(display, "Images par seconde", _fps)
	_fps.chosen.connect(func(index: int) -> void: Video.put("max_fps", FPS[index]))
	_add_choice(display, "Affichage", _screen)
	_screen.chosen.connect(_on_screen)
	var line := add_line(display, "Image sans déchirure")
	_vsync = add_switch(line, Video.value("vsync"), inlay)
	_vsync.toggled.connect(_on_vsync)
	_build_cache(display)

	_build_question()
	_foot = add_foot()
	add_back(_foot)
	focus_first(_preset)


func open() -> void:
	refresh()
	super()


func close() -> void:
	if _left > 0.0:
		_answer(false)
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
	var base := Video.preset_index()
	var custom := false
	for key: String in _levels:
		custom = custom or Video.has(key)
		_levels[key].show_choice(clampi(int(Video.value(key, base)), 0, 3))
	_preset.show_choice(CUSTOM if custom else base)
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


## Revenir à la valeur du préréglage efface le réglage séparé.
func _on_level(index: int, key: String) -> void:
	if index == Video.preset_index():
		Video.forget(key)
	else:
		Video.put(key, index)
	refresh()


func _on_vsync(on: bool) -> void:
	Video.put("vsync", on)


func _on_screen(index: int) -> void:
	var previous: bool = Video.value("fullscreen")
	Video.put("fullscreen", index == 1)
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
	for card in _cards:
		card.visible = not asking
	_foot.visible = not asking
	_ask.visible = asking
	_recenter.call_deferred()


func _recenter() -> void:
	var room := get_parent() as Control
	if room != null:
		reset_size()
		position.y = roundf((room.size.y - size.y) * 0.5)


func _answer(keep: bool) -> void:
	_left = 0.0
	if not keep:
		Video.put("fullscreen", _previous)
	_swap(false)
	refresh()
	if visible:
		_screen.grab_focus()
