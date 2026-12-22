extends Control
## Case d'organite : un pictogramme dans une vésicule ronde, que le liquide remplit
## quand l'organite a une charge (réserve, digestion en cours).

const Pictogram := preload("res://ui/pictogram.gd")
const GlassBody := preload("res://ui/glass_body.gd")
const SIDE := 70.0
const INSET := 15.0

var _body: GlassBody


func _init(kind: StringName = &"beater") -> void:
	size = Vector2(SIDE, SIDE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pictogram := Pictogram.new(kind, SIDE - 2.0 * INSET)
	pictogram.size = pictogram.custom_minimum_size
	pictogram.position = Vector2(INSET, INSET)
	add_child(pictogram)


func join(body: GlassBody) -> void:
	_body = body
	_body.follow(self)


## Négatif : cet organite n'a pas de charge.
func set_charge(value: float) -> void:
	_body.set_level(self, value)
