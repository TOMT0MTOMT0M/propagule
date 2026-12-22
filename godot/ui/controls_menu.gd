extends "res://ui/settings_page.gd"
## « Commandes » : sensibilités, inversions et zones mortes, en trois onglets.

const PAGES: Array[String] = ["Souris", "Manette", "En jeu"]
const LOW := 0.2
const HIGH := 3.0
## Hauteur de la page la plus longue : le panneau ne saute pas d'un onglet à l'autre.
const TALLEST := 6

var _tabs: Array[VesicleButton] = []
var _pages: Array[VBoxContainer] = []
## clé -> curseur ou interrupteur, pour les valeurs d'origine.
var _widgets := {}


func _init() -> void:
	super(900.0)
	add_theme_constant_override("separation", 26)
	add_title("Commandes")
	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", 30)
	add_child(top)
	for i in PAGES.size():
		var tab := VesicleButton.new(PAGES[i], &"", 54.0)
		tab.custom_minimum_size.x = 220.0
		tab.pressed.connect(show_page.bind(i))
		_tabs.append(add_button(tab, top))
	var card := add_card()
	card.custom_minimum_size.y = TALLEST * ROW + (TALLEST - 1) * 6.0

	var mouse := _page(card)
	var glass := new_inlay(mouse)
	_slide(mouse, "Vitesse gauche-droite", "look_mouse_x", glass)
	_slide(mouse, "Vitesse haut-bas", "look_mouse_y", glass)
	_flip(mouse, "Inverser haut et bas", "invert_y_mouse", glass)

	var pad := _page(card)
	glass = new_inlay(pad)
	_slide(pad, "Vitesse gauche-droite", "look_pad_x", glass)
	_slide(pad, "Vitesse haut-bas", "look_pad_y", glass)
	_flip(pad, "Inverser gauche et droite", "invert_x_pad", glass)
	_flip(pad, "Inverser haut et bas", "invert_y_pad", glass)
	_dead(pad, "Zone morte pour avancer", "dead_move", glass)
	_dead(pad, "Zone morte pour regarder", "dead_look", glass)

	var play := _page(card)
	glass = new_inlay(play)
	_flip(play, "En vol, pousser en avant fait piquer", "invert_y_flight", glass)
	_slide(play, "Pointeur, en cellule", "cell_cursor", glass)

	var foot := add_foot()
	var reset := VesicleButton.new("Valeurs d’origine", &"", 58.0)
	reset.custom_minimum_size.x = 320.0
	reset.pressed.connect(restore)
	add_button(reset, foot)
	add_back(foot)
	focus_first(_tabs[0])
	show_page(0)


func show_page(index: int) -> void:
	for i in _pages.size():
		_pages[i].visible = i == index
		_tabs[i].modulate = Color.WHITE if i == index else Color(1, 1, 1, 0.55)


func restore() -> void:
	for key: String in _widgets:
		var widget: Control = _widgets[key]
		if widget is VesicleSwitch:
			widget.button_pressed = Settings.DEFAULTS[key]
		else:
			widget.value = Settings.DEFAULTS[key]


func _page(card: VBoxContainer) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 6)
	card.add_child(page)
	_pages.append(page)
	return page


func _slide(page: VBoxContainer, words: String, key: String, glass: GlassBody) -> void:
	_widgets[key] = add_percent(add_line(page, words), key, LOW, HIGH, 0.1, glass)


func _dead(page: VBoxContainer, words: String, key: String, glass: GlassBody) -> void:
	_widgets[key] = add_percent(add_line(page, words), key, 0.05, 0.5, 0.05, glass)


func _flip(page: VBoxContainer, words: String, key: String, glass: GlassBody) -> void:
	var switch := add_switch(add_line(page, words), Settings.value(key), glass)
	switch.toggled.connect(func(on: bool) -> void: Settings.put(key, on))
	_widgets[key] = switch
