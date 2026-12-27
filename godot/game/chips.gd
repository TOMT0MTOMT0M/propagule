extends VBoxContainer
## Pastilles : répit, série, effort, progrès à l'abri ou non. Chacune n'existe que si elle a
## quelque chose à dire.

const Membrane := preload("res://ui/membrane.gd")
const GlassBody := preload("res://ui/glass_body.gd")
const VesicleLabel := preload("res://ui/vesicle_label.gd")
const HEIGHT := 46.0
const MARGIN := 48.0
const DANGER := Membrane.DANGER

var _body := GlassBody.new()
var _labels := {}
var _ink: ShaderMaterial
## Dernier liquide envoyé au verre et dernier habit de chaque pastille : on ne renvoie au
## moteur que ce qui change (ces fonctions sont appelées à chaque image).
var _liquid := Color(-1.0, 0.0, 0.0)
var _dress := {}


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
	_ink = Membrane.make_material(Membrane.INK_SHADER)
	_body.share_ink(_ink)
	Membrane.ink(self, _ink)


## Verre dense et encre sombre, lisibles sur une eau comme sur un ciel.
func steady(density := 0.6) -> void:
	_body.tune({"solidity": density})
	_ink.set_shader_parameter("solidity", density)


## Encre imposée, comme `GlassBody.hold`.
func hold(night: float) -> void:
	_body.hold(night)


## Remplit la pastille de rouge-orangé, ou la rend au verre nu.
func warn(title: StringName, on: bool) -> void:
	_pour(DANGER)
	var dress := &"warn" if on else &"bare"
	if _dress.get(title) == dress:
		return
	_dress[title] = dress
	var label: VesicleLabel = _labels[title]
	_body.set_level(label, 1.0 if on else -1.0)
	# Sur le rouge, encre claire fixe : l'encre adaptative y resterait sombre.
	label.material = null if on else _ink
	if on:
		label.add_theme_color_override("font_color", Color.WHITE)
	else:
		label.remove_theme_color_override("font_color")


## Liquide dans la pastille, de 0 à 1 depuis la gauche : un temps qui s'écoule. L'encre claire
## cernée reste lisible sur la part pleine comme sur la part vide.
func fill(title: StringName, level: float, liquid: Color) -> void:
	_pour(liquid)
	var label: VesicleLabel = _labels[title]
	_body.set_level(label, level)
	if _dress.get(title) == &"fill":
		return
	_dress[title] = &"fill"
	label.material = null
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color(Membrane.SHADE, 0.85))
	label.add_theme_constant_override("outline_size", 7)


func _pour(liquid: Color) -> void:
	if liquid != _liquid:
		_liquid = liquid
		_body.tune({"liquid": liquid})


## Un texte vide retire la pastille.
func say(title: StringName, words: String) -> void:
	var label: VesicleLabel = _labels[title]
	if label.text == words:
		return
	label.text = words
	label.visible = not words.is_empty()
	if label.visible:
		label.fit(MARGIN)
