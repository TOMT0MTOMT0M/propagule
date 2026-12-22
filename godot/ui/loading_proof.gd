extends Node
## Essai du rideau de chargement, figé à 40 % : `res://ui/loading_proof.tscn`.

const LoadingVeil := preload("res://ui/loading_veil.gd")


func _ready() -> void:
	var veil := LoadingVeil.new()
	add_child(veil)
	veil.set_label("La première goutte se forme…")
	veil.show_ratio(0.4)
