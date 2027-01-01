extends VBoxContainer
## Le panneau du visage, au troisième temps de la Trame : quatre onglets (régime, tête, bouche,
## yeux) et leurs boutons. Un corps hérité sans crâne n'a pas l'onglet « Tête ». Le panneau dit ce
## que le joueur veut ; l'écran décide et fait changer.

signal picked(gesture: int)
signal wanted(choices: Dictionary)
## Survol ou focus d'un bouton : ce qu'il donnerait.
signal aimed(choices: Dictionary)
## « − » ou « + » sur la taille, « ‹ » ou « › » sur la tête du geste en cours.
signal stepped(way: int)

const Membrane := preload("res://ui/membrane.gd")
const Chip := preload("res://editor/trame_chip.gd")
const Cloth := preload("res://editor/trame_cloth.gd")
const Rules := preload("res://editor/trame_rules.gd")
const Words := preload("res://editor/trame_words.gd")
const GESTURES := ["Régime", "Tête", "Bouche", "Yeux"]
const DIET := 0
const HEAD := 1
const MOUTH := 2
const EYES := 3
## Clé de la taille de chaque geste.
const SIZES := {MOUTH: ["mouth_size"], EYES: ["eyes_size"]}

var tabs: Array[Button] = []
## Les choix que donnerait vraiment un geste, pertes comprises (`trame.gd`, `_outcome`).
var outcome := Callable()

## Les choix montrés, pour savoir ce que « − » et « + » donneraient.
var _choices := {}
## Vrai si le corps porte un crâne.
var _skull := false
## La plus grande bouche que porte ce corps, en %.
var _mouth_most := 0
var _pages: Array[VBoxContainer] = []
var _diets: Array[Button] = []
var _pairs: Array[Button] = []
## Par geste : ce qui s'écrit entre les deux boutons de pas.
var _step_words := {}
var _more := {}
## Ce qu'une tête décide, sous son nom.
var _widest: Label
var _place_words := {}
var _extra_words := {}
var _backs := {}


func _init() -> void:
	add_theme_constant_override("separation", 10)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	for i in GESTURES.size():
		var tab := Chip.make(GESTURES[i], true)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# Quatre onglets de front dans la largeur de la carte.
		Chip.tighten(tab, 6.0)
		tab.add_theme_font_size_override("font_size", Words.SMALL_PX - 2)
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
	_build_steps(HEAD, "‹", "›", 44.0)
	_widest = Words.label("", &"Small")
	_pages[HEAD].add_child(_widest)
	_build_part(MOUTH, "mouth", "Reprendre la place héritée")
	_build_part(EYES, "eyes", "Reprendre la place d'office")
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


## Le choix d'un pas de plus ou de moins : la tête voisine, ou une taille.
func step_of(gesture: int, way: int) -> Dictionary:
	if gesture == HEAD:
		return {"head": Rules.next_head(_choices, way)}
	return {SIZES[gesture][0]: sized_to(gesture, way)}


## La dizaine voisine, dans les bornes : une bouche part de celle que le corps montre, et 100 %
## reste à portée quel que soit le plafond de la tête.
func sized_to(gesture: int, way: int) -> int:
	var key: String = SIZES[gesture][0]
	var bounds := Rules.range_of(key)
	var most: int = _mouth_most if gesture == MOUTH else bounds[1]
	var shown := mini(int(_choices[key]), most)
	var next := (floori(shown / 10.0) + 1) * 10 if way > 0 else (ceili(shown / 10.0) - 1) * 10
	next = clampi(next, bounds[0], most)
	if way > 0 and next == most and most < 100:
		# Une petite gueule : au bout du réglage, la taille héritée, entière sous une autre tête.
		return maxi(int(_choices[key]), 100)
	return int(_choices[key]) if next == shown else next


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


## `skull` : sa première paire d'yeux est dans ses orbites ; `heir_eyes` : yeux du corps hérité ;
## `mouth_most` : la plus grande bouche de ce corps, en %.
func show_choices(
	rules: Rules, choices: Dictionary, skull: bool, heir_eyes: int, mouth_most: int
) -> void:
	_choices = choices
	_skull = skull
	_mouth_most = mouth_most
	tabs[HEAD].visible = skull
	_step_words[HEAD].text = Words.HEADS[int(choices["head"])]
	_widest.text = Words.WIDEST % mouth_most
	var leaning: int = rules.leanings()["diet"]
	var names := ["Brouteur", "Mêle-tout"]
	for i in 2:
		_diets[i].text = "%s\n%s" % [names[i], _diet_note(rules, i + 1, leaning)]
		_diets[i].set_pressed_no_signal(int(choices["diet"]) == i + 1)
	var extra := rules.price(_with("eye_pairs", 2)) - rules.price(_with("eye_pairs", 1))
	var kept: bool = not skull and choices["eyes"].is_empty() and heir_eyes != 2
	_pairs[0].text = "Yeux hérités : %d" % heir_eyes if kept else "Une paire d'yeux"
	_pairs[1].text = "Deux paires · étoffe %d" % extra
	for i in 2:
		_pairs[i].set_pressed_no_signal(int(choices["eye_pairs"]) == i + 1)
	for which: int in SIZES:
		var key: String = SIZES[which][0]
		var cost := rules.price(choices) - rules.price(_with(key, 100))
		var shown: int = choices[key] if which == EYES else mini(choices[key], mouth_most)
		var words := "Taille %d %%" % shown
		_step_words[which].text = words + (" · étoffe %d" % cost if cost > 0 else "")
	_place_words[MOUTH].text = (
		"Place : héritée" if choices["mouth"].is_empty() else "Place : choisie"
	)
	var added := int(choices["eye_pairs"]) > 1
	_place_words[EYES].text = "Place : dans l'orbite"
	if not skull:
		_place_words[EYES].text = (
			"Place : d'office" if choices["eyes"].is_empty() else "Place : choisie"
		)
	elif added:
		_place_words[EYES].text = (
			"Seconde paire : place d'office"
			if choices["eyes"].is_empty()
			else "Seconde paire : place choisie"
		)
	_backs[EYES].visible = added or not skull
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


## Ce que coûte ce régime, compté sur ce que l'appui donnerait : sa tête, et la bouche qu'elle rend.
func _diet_note(rules: Rules, diet: int, leaning: int) -> String:
	var then := rules.price(outcome.call({"diet": diet}))
	if diet == leaning:
		var back := then - rules.price(_choices)
		return "offert par ta cellule" + (" · étoffe %d" % back if back > 0 else "")
	var due := then - rules.price(outcome.call({"diet": leaning}))
	if due < 0 and diet != int(_choices["diet"]):
		return "rend %d d'étoffe" % -due
	return "étoffe %d" % due if due > 0 else "sans étoffe en plus"


func _with(key: String, value: Variant) -> Dictionary:
	var other := _choices.duplicate()
	other[key] = value
	return Rules.settled(other, _skull)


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
	_backs[which] = back
	_build_steps(which, "−", "+", 76.0)
	var extra := Words.label("", &"Small")
	extra.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	extra.custom_minimum_size.x = 430.0
	page.add_child(extra)
	_extra_words[which] = extra


## Deux boutons qui font un pas, et entre eux ce qui est choisi.
func _build_steps(which: int, back: String, on: String, wide: float) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var less := Chip.make(back, false)
	var words := Words.label("", &"Value")
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var more := Chip.make(on, false)
	for pair: Array in [[less, -1], [more, 1]]:
		var button: Button = pair[0]
		button.custom_minimum_size.x = wide
		button.pressed.connect(func() -> void: stepped.emit(pair[1]))
		_foresees(button, func() -> Dictionary: return step_of(which, pair[1]))
	row.add_child(less)
	row.add_child(words)
	row.add_child(more)
	_more[which] = more
	_pages[which].add_child(row)
	_step_words[which] = words
