extends VBoxContainer
## Le panneau des yeux et de la bouche, au troisième temps de la Trame : trois onglets (régime,
## bouche, yeux) et leurs boutons. Il dit ce que le joueur veut ; l'écran décide et fait changer.

signal picked(gesture: int)
signal wanted(choices: Dictionary)
## Survol ou focus d'un bouton : ce qu'il donnerait.
signal aimed(choices: Dictionary)
## « − » ou « + » sur la taille du geste en cours.
signal sized(way: int)

const Membrane := preload("res://ui/membrane.gd")
const Chip := preload("res://editor/trame_chip.gd")
const Cloth := preload("res://editor/trame_cloth.gd")
const Rules := preload("res://editor/trame_rules.gd")
const Words := preload("res://editor/trame_words.gd")
const GESTURES := ["Régime", "Bouche", "Yeux"]
const DIET := 0
const MOUTH := 1
const EYES := 2
## Clé de la taille, la plus petite, la plus grande.
const SIZES := {MOUTH: ["mouth_size", 60, 160], EYES: ["eyes_size", 60, 200]}

var tabs: Array[Button] = []

## Les choix montrés, pour savoir ce que « − » et « + » donneraient.
var _choices := {}
var _pages: Array[VBoxContainer] = []
var _diets: Array[Button] = []
var _pairs: Array[Button] = []
var _size_words := {}
var _more := {}
var _place_words := {}
var _extra_words := {}


func _init() -> void:
	add_theme_constant_override("separation", 10)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	for i in GESTURES.size():
		var tab := Chip.make(GESTURES[i], true)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(func() -> void: picked.emit(i))
		row.add_child(tab)
		tabs.append(tab)
	add_child(row)
	for i in GESTURES.size():
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 10)
		_pages.append(page)
	for diet: int in [1, 2]:
		var button := Chip.make("", true)
		button.custom_minimum_size.y = 78.0
		_offers(button, func() -> Dictionary: return {"diet": diet})
		_pages[DIET].add_child(button)
		_diets.append(button)
	_build_part(MOUTH, "mouth", "Reprendre la place héritée")
	_build_part(EYES, "eyes", "Reprendre les yeux hérités")
	for count: int in [1, 2]:
		var button := Chip.make("", true)
		_offers(button, func() -> Dictionary: return {"eye_pairs": count})
		_pages[EYES].add_child(button)
		_pairs.append(button)
	for page in _pages:
		add_child(page)


## Ouvre l'onglet d'un geste.
func show_gesture(gesture: int) -> void:
	for i in GESTURES.size():
		tabs[i].set_pressed_no_signal(i == gesture)
		_pages[i].visible = i == gesture


## Le bouton que la manette et le clavier trouvent en arrivant sur ce geste.
func first_of(gesture: int) -> Button:
	return _diets[int(_choices["diet"]) - 1] if gesture == DIET else tabs[gesture]


## Une taille d'un cran de plus ou de moins, dans ses bornes.
static func sized_to(choices: Dictionary, gesture: int, way: int) -> int:
	var size: Array = SIZES[gesture]
	return clampi(int(choices[size[0]]) + way * 10, size[1], size[2])


## Le bouton dont le choix vient d'être refusé rougit un instant.
func flash_refused(refused: Dictionary) -> void:
	var button: Button = null
	if refused.has("eye_pairs"):
		button = _pairs[int(refused["eye_pairs"]) - 1]
	elif refused.has("diet"):
		button = _diets[int(refused["diet"]) - 1]
	for which: int in SIZES:
		if refused.has(SIZES[which][0]):
			button = _more[which]
	if button != null:
		Chip.refuse(button, Cloth.SHOWN)


## `heir_eyes` : nombre d'yeux du corps hérité.
func show_choices(rules: Rules, choices: Dictionary, heir_eyes: int) -> void:
	_choices = choices
	var leaning: int = rules.leanings()["diet"]
	var names := ["Brouteur", "Mêle-tout"]
	for i in 2:
		var cost := rules.price(_with("diet", i + 1)) - rules.price(_with("diet", leaning))
		var note := "offert par ta cellule" if i + 1 == leaning else "+ %d %% d'étoffe" % cost
		_diets[i].text = "%s\n%s" % [names[i], note]
		_diets[i].set_pressed_no_signal(int(choices["diet"]) == i + 1)
	var extra := rules.price(_with("eye_pairs", 2)) - rules.price(_with("eye_pairs", 1))
	var kept: bool = choices["eyes"].is_empty() and heir_eyes != 2
	_pairs[0].text = "Yeux hérités : %d" % heir_eyes if kept else "Une paire d'yeux"
	_pairs[1].text = "Deux paires · + %d %% d'étoffe" % extra
	for i in 2:
		_pairs[i].set_pressed_no_signal(int(choices["eye_pairs"]) == i + 1)
	for which: int in SIZES:
		var key: String = SIZES[which][0]
		var cost := rules.price(choices) - rules.price(_with(key, 100))
		var words := "Taille %d %%" % choices[key]
		_size_words[which].text = words + (" · + %d %%" % cost if cost > 0 else "")
	_place_words[MOUTH].text = (
		"Place : héritée" if choices["mouth"].is_empty() else "Place : choisie"
	)
	_place_words[EYES].text = (
		"Place : héritée" if choices["eyes"].is_empty() else "Place : choisie"
	)
	var lean := rules.leanings()
	_extra_words[MOUTH].text = (
		"Ta Cornue : l'agrandir ne donne pas plus faim."
		if lean["easy_mouth"]
		else "Plus grande : plus vite rassasié, tête plus lourde."
	)
	_extra_words[EYES].text = (
		"Ta Braise : tu vois plus loin la nuit."
		if int(lean["night"]) > 100
		else "Plus grands : la nuit s'éclaire, la faim monte."
	)
	if kept:
		_extra_words[EYES].text = "Les placer remplace tous les yeux hérités par une paire."


func _with(key: String, value: Variant) -> Dictionary:
	var other := _choices.duplicate()
	other[key] = value
	return other


## Un bouton qui demande ce choix d'un appui, et l'annonce au survol ou au focus.
func _offers(button: Button, choice: Callable) -> void:
	button.pressed.connect(func() -> void: wanted.emit(choice.call()))
	_foresees(button, choice)


func _foresees(button: Button, choice: Callable) -> void:
	var soon := func() -> void: aimed.emit(choice.call())
	button.mouse_entered.connect(soon)
	button.focus_entered.connect(soon)


func _build_part(which: int, key: String, back_words: String) -> void:
	var page := _pages[which]
	var place := Words.label("", &"Value")
	page.add_child(place)
	_place_words[which] = place
	var back := Chip.make(back_words, false)
	_offers(back, func() -> Dictionary: return {key: {}})
	page.add_child(back)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var less := Chip.make("−", false)
	var words := Words.label("", &"Value")
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var more := Chip.make("+", false)
	for pair: Array in [[less, -1], [more, 1]]:
		var button: Button = pair[0]
		button.custom_minimum_size.x = 76.0
		button.pressed.connect(func() -> void: sized.emit(pair[1]))
		var size_key: String = SIZES[which][0]
		_foresees(
			button, func() -> Dictionary: return {size_key: sized_to(_choices, which, pair[1])}
		)
	row.add_child(less)
	row.add_child(words)
	row.add_child(more)
	_more[which] = more
	page.add_child(row)
	_size_words[which] = words
	var extra := Words.label("", &"Small")
	extra.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	extra.custom_minimum_size.x = 430.0
	page.add_child(extra)
	_extra_words[which] = extra
