extends "res://ui/colony.gd"
## Crédits : la licence du jeu, puis les emprunts. Copie de `THIRD_PARTY.md` (hors de `res://`,
## donc absent d'un jeu exporté) : toute ligne ajoutée là-bas s'ajoute ici. Les textes de licence
## sont dans `res://THIRD_PARTY_NOTICES.txt`.

signal closed

const HIGH := 600.0
const WIDE := 860.0
## Pixels par seconde au stick et aux flèches.
const SPEED := 620.0
const ABOUT := (
	"PROPAGULE est un logiciel libre, sous licence GPL v3 ou ultérieure.\n"
	+ "Tu peux le jouer, l'étudier, le modifier et le partager aux mêmes conditions.\n"
	+ "Il est fourni sans aucune garantie."
)
## [titre, [[nom, auteur et usage, licence]]].
const SECTIONS: Array = [
	[
		"Moteur et code",
		[
			["Godot Engine", "Juan Linietsky, Ariel Manzur et les contributeurs", "MIT"],
			["godot-rust (gdext)", "le lien entre le moteur et les règles du jeu", "MPL 2.0"],
			["fast-surface-nets", "bonsairobo, les surfaces des créatures", "MIT ou Apache 2.0"],
			["SplitMix64", "Sebastiano Vigna, le hasard", "CC0"],
			["GodotOceanWaves", "Ethan Truong, la houle de l'ouverture", "MIT"],
			["OTFFT", "Takuya Okahisa, le calcul de la houle", "MIT"],
			["Hex-Tiling", "Morten S. Mikkelsen, méthode de pavage du sol", "MIT"],
			["Bruits, minimum lisse et distances", "Inigo Quilez, peaux, glace et roches", "MIT"],
			["PCG2D et PCG3D", "Mark Jarzynski et Marc Olano, le hasard des images", "MIT"],
			["PCG", "Melissa O'Neill, le hasard des roches et des sols", "MIT ou Apache 2.0"],
			["Hash without Sine", "David Hoskins, le grain des sols et de l'eau", "MIT"],
			["Quality hashes collection", "nimitz, le hasard de la houle", "MIT, à confirmer"],
			["hash-prospector", "Christopher Wellons, le hasard de l'ouverture", "domaine public"],
			["ACES Filmic Tone Mapping Curve", "Krzysztof Narkowicz, la lumière de l'ouverture", "CC0 ou MIT"],
			["xxHash", "Yann Collet, le semis des sous-bois", "BSD 2 clauses"],
			["Bibliothèques Rust", "glam, ndshape, nanoserde, venial, heck, libc, proc-macro2, quote, static_assertions, unicode-ident", "MIT ou Apache 2.0"],
		]
	],
	[
		"Matières et plantes",
		[
			["Poly Haven", "sable, roche, mousse, sol, écorce, plantes", "CC0"],
			["ambientCG", "feuilles", "CC0"],
		]
	],
	[
		"Polices",
		[
			["Bricolage Grotesque", "Mathieu Triay", "SIL OFL 1.1"],
			["Atkinson Hyperlegible Next", "Braille Institute et ses dessinateurs", "SIL OFL 1.1"],
			["Young Serif", "Bastien Sozeau", "SIL OFL 1.1"],
			["Unbounded", "l'équipe NaN", "SIL OFL 1.1"],
			["Onest", "Dmitri Voloshin, Andrey Kudryavtsev", "SIL OFL 1.1"],
		]
	],
]

var _scroll := ScrollContainer.new()
var _place := 0.0


func _init() -> void:
	super(WIDE + 80.0)
	add_title("Crédits")
	var card := MarginContainer.new()
	for side: String in ["left", "right"]:
		card.add_theme_constant_override("margin_" + side, 40)
	for side: String in ["top", "bottom"]:
		card.add_theme_constant_override("margin_" + side, 24)
	add_vesicle(card)
	_scroll.custom_minimum_size = Vector2(WIDE, HIGH)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card.add_child(_scroll)
	_fill()
	var back := add_button(VesicleButton.new("Retour", &"back", 58.0))
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.custom_minimum_size.x = 260.0
	back.pressed.connect(func() -> void: closed.emit())
	focus_first(back)
	# Le verre plus laiteux : une page de texte se lit sur n'importe quel fond.
	body.tune({"milk": 0.78, "blur": 3.5})


func _ready() -> void:
	super()
	steady(0.72)
	var bar := _scroll.get_v_scroll_bar()
	bar.custom_minimum_size.x = 12.0
	bar.material = null
	bar.add_theme_stylebox_override("scroll", Membrane.chip(Color(Membrane.INK, 0.12), 6.0))
	for state: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
		bar.add_theme_stylebox_override(state, Membrane.chip(Color(0.05, 0.33, 0.36, 0.9), 6.0))


func open() -> void:
	_scroll.scroll_vertical = 0
	_place = 0.0
	super()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	# La souris garde la main : on repart de là où elle a laissé la page.
	if absf(_place - _scroll.scroll_vertical) > 1.0:
		_place = _scroll.scroll_vertical
	var way := Input.get_axis("ui_up", "ui_down")
	way += Input.get_axis("ui_page_up", "ui_page_down") * 2.0
	way += _right_stick()
	if way == 0.0:
		return
	var bar := _scroll.get_v_scroll_bar()
	_place = clampf(_place + way * SPEED * delta, 0.0, bar.max_value - bar.page)
	_scroll.scroll_vertical = roundi(_place)


func _right_stick() -> float:
	for pad in Input.get_connected_joypads():
		var push := Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y)
		if absf(push) > 0.25:
			return push
	return 0.0


func _fill() -> void:
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 10)
	# De l'air à droite : la barre ne passe pas sur les licences.
	var room := MarginContainer.new()
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room.add_theme_constant_override("margin_right", 28)
	_scroll.add_child(room)
	room.add_child(page)
	_line(page, ABOUT, &"Value")
	for section: Array in SECTIONS:
		_gap(page)
		_line(page, section[0], &"CardTitle")
		for entry: Array in section[1]:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 20)
			page.add_child(row)
			var names := VBoxContainer.new()
			names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			names.add_theme_constant_override("separation", -4)
			row.add_child(names)
			_line(names, entry[0], &"Value")
			_line(names, entry[1], &"Small")
			var licence := _line(row, entry[2], &"Detail")
			licence.autowrap_mode = TextServer.AUTOWRAP_OFF
			licence.custom_minimum_size.x = 210.0
			licence.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_gap(page)
	_line(page, "Licence de Godot Engine", &"CardTitle")
	_line(page, Engine.get_license_text(), &"Small")


func _gap(page: Container) -> void:
	page.add_child(HSeparator.new())


func _line(within: Container, words: String, role: StringName) -> Label:
	var label := Label.new()
	label.text = words
	label.theme_type_variation = role
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	within.add_child(label)
	return label
