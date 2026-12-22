extends "res://ui/colony.gd"
## Menu de pause : quelques vésicules et un titre qui bourgeonne au-dessus.

signal resumed
signal options_wanted
signal home_wanted
signal leave_wanted
signal quit_wanted

## Passage à l'âge suivant : montré seulement quand la phase est finie.
var leave: VesicleButton


func _init() -> void:
	super(380.0)
	add_title("Pause")
	var resume := add_button(VesicleButton.new("Reprendre", &"resume"))
	resume.pressed.connect(func() -> void: resumed.emit())
	leave = add_button(VesicleButton.new("Sortir de l'eau", &"climb"))
	leave.pressed.connect(func() -> void: leave_wanted.emit())
	leave.hide()
	var options := add_button(VesicleButton.new("Options", &"options"))
	options.pressed.connect(func() -> void: options_wanted.emit())
	var home := add_button(VesicleButton.new("Menu principal", &"back"))
	home.pressed.connect(func() -> void: home_wanted.emit())
	var quit := add_button(VesicleButton.new("Quitter", &"quit"))
	quit.pressed.connect(func() -> void: quit_wanted.emit())
	focus_first(resume)


func _ready() -> void:
	super()
	steady()
