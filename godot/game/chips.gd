extends VBoxContainer
## Pastilles : répit, série, effort, progrès à l'abri ou non. Chacune n'existe que si elle a
## quelque chose à dire.

const Membrane := preload("res://ui/membrane.gd")
const GlassBody := preload("res://ui/glass_body.gd")
const VesicleLabel := preload("res://ui/vesicle_label.gd")
const HEIGHT := 46.0
const MARGIN := 48.0

var _body := GlassBody.new()
var _labels := {}


func _init(names: Array[StringName], side := Control.SIZE_SHRINK_BEGIN) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 12)
	add_child(_body)
	_body.tune({"merge": 14.0, "bevel": 18.0, "bend": 34.0})
	for title in names:
		var label := VesicleLabel.new("", 21, HEIGHT)
		label.size_flags_horizontal = side
		label.hide()
		add_child(label)
		_body.follow(label)
		_labels[title] = label
	var ink := Membrane.make_material(Membrane.INK_SHADER)
	_body.share_ink(ink)
	Membrane.ink(self, ink)


## Un texte vide retire la pastille.
func say(title: StringName, words: String) -> void:
	var label: VesicleLabel = _labels[title]
	if label.text == words:
		return
	label.text = words
	label.visible = not words.is_empty()
	if label.visible:
		label.fit(MARGIN)
