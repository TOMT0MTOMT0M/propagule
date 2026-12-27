extends "res://ui/colony.gd"
## Menu de pause : quelques vésicules et un titre qui bourgeonne au-dessus. Quand la partie n'a pas
## pu être gardée (`tell`), un avis se pose sous le titre, « Réessayer de garder » prend la main, et
## les deux départs disent ce qu'ils font.

signal resumed
signal options_wanted
signal home_wanted
signal leave_wanted
signal quit_wanted
signal retry_wanted

const Pictogram := preload("res://ui/pictogram.gd")
const KEPT := "Partie gardée."
const HOME := ["Menu principal", "Menu principal, sans garder"]
const QUIT := ["Quitter", "Quitter sans garder"]
## Le menu vient de changer sous la main : un double-clic n'y part pas sans garder (ms).
const CALM := 450

## Passage à l'âge suivant : montré seulement quand la phase est finie.
var leave: VesicleButton
## Caché quand aucun menu n'attend derrière (`world/open_pause.gd`).
var home: VesicleButton
var quit: VesicleButton
var retry: VesicleButton
## La partie n'est pas gardée : les départs le disent, et partent au premier appui.
var lost := false

var _resume: VesicleButton
## L'avis : un galet plat et teinté, un signe et des mots. Rien ne s'y presse.
var _note := PanelContainer.new()
var _sign := Pictogram.new(&"alert", 34.0)
var _words := Label.new()
## Écritures ratées depuis l'ouverture du menu.
var _tries := 0
var _changed := -CALM


func _init() -> void:
	super(380.0)
	add_title("Pause")
	_build_note()
	_resume = add_button(VesicleButton.new("Reprendre", &"resume"))
	_resume.pressed.connect(func() -> void: resumed.emit())
	retry = add_button(VesicleButton.new("Réessayer de garder", &"keep"))
	retry.pressed.connect(func() -> void: retry_wanted.emit())
	retry.hide()
	leave = add_button(VesicleButton.new("Sortir de l'eau", &"climb"))
	leave.pressed.connect(func() -> void: leave_wanted.emit())
	leave.hide()
	var options := add_button(VesicleButton.new("Options", &"options"))
	options.pressed.connect(func() -> void: options_wanted.emit())
	home = add_button(VesicleButton.new(HOME[0], &"back"))
	home.pressed.connect(_go.bind(home_wanted))
	quit = add_button(VesicleButton.new(QUIT[0], &"quit"))
	quit.pressed.connect(_go.bind(quit_wanted))
	focus_first(_resume)


func _ready() -> void:
	super()
	steady()
	# L'avis a son propre fond : l'encre du verre, qui s'accorde au paysage, n'y vaut rien.
	for part: Control in [_note, _sign, _words]:
		part.material = null


func open() -> void:
	if not lost:
		_note.hide()
	super()


## La partie n'a pas pu être gardée : `words` le dit, et compte les essais ratés.
func tell(words: String) -> void:
	_tries += 1
	_show_note(words if _tries == 1 else "%s Essai %d." % [words, _tries], true)
	_set_lost(true)


## Un nouvel essai a réussi : le menu redevient celui d'avant, et le dit.
func tell_kept() -> void:
	settle()
	_show_note(KEPT, false)


## Le menu de tous les jours.
func settle() -> void:
	_tries = 0
	_note.hide()
	_set_lost(false)


func _set_lost(on: bool) -> void:
	if on != lost:
		_changed = Time.get_ticks_msec()
	lost = on
	home.text = HOME[int(on)]
	quit.text = QUIT[int(on)]
	retry.visible = on
	focus_first(retry if on else _resume)
	if is_visible_in_tree():
		_first.grab_focus()
	_recenter.call_deferred()


func _go(way: Signal) -> void:
	if not lost or Time.get_ticks_msec() - _changed > CALM:
		way.emit()


func _build_note() -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	line.add_child(_sign)
	line.add_child(_words)
	_words.add_theme_font_size_override("font_size", 24)
	_words.add_theme_color_override("font_color", Membrane.INK)
	_note.add_child(line)
	_note.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_note)
	_note.hide()


## Il se rallume à chaque fois : le même avis redit se voit.
func _show_note(words: String, bad: bool) -> void:
	_words.text = words
	_sign.kind = &"alert" if bad else &"accept"
	var fill := Membrane.chip(Membrane.DANGER if bad else Membrane.PALE, 10.0)
	fill.set_content_margin_all(12.0)
	fill.content_margin_right = 22.0
	_note.add_theme_stylebox_override("panel", fill)
	_note.show()
	_note.modulate = Color(1.0, 1.0, 1.0, 0.0)
	var glow := _note.create_tween().set_trans(Tween.TRANS_SINE)
	glow.tween_property(_note, "modulate:a", 1.0, Membrane.seconds(0.35))


func _recenter() -> void:
	reset_size()
	position.y = roundf(((get_parent() as Control).size.y - size.y) * 0.5)
