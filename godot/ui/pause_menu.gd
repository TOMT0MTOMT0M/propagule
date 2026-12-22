extends "res://ui/colony.gd"
## Menu de pause : trois vésicules et un titre qui bourgeonne au-dessus.

signal resumed
signal options_wanted
signal quit_wanted


func _init() -> void:
	super(380.0)
	add_title("Pause")
	var resume := add_button(VesicleButton.new("Reprendre", &"resume"))
	resume.pressed.connect(func() -> void: resumed.emit())
	var options := add_button(VesicleButton.new("Options", &"options"))
	options.pressed.connect(func() -> void: options_wanted.emit())
	var quit := add_button(VesicleButton.new("Quitter", &"quit"))
	quit.pressed.connect(func() -> void: quit_wanted.emit())
	focus_first(resume)
