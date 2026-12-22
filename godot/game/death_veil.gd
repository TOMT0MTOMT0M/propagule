extends ColorRect
## Mort : un voile sobre, et une vésicule qui dit la cause et ce que l'on garde. Elle reste sous
## le corps qui se dissout, et se lève à la renaissance.

const Membrane := preload("res://ui/membrane.gd")
const Caption := preload("res://ui/caption.gd")
## Léger : la dissolution du corps doit se voir derrière.
const SHADE := Color(Membrane.SHADE, 0.30)
## Le temps de lire, même si la renaissance arrive plus tôt.
const LINGER := 1.1
## Haut de la vésicule, en part de la hauteur : sous la cellule du joueur, au centre.
const TOP := 0.62

var _card := Caption.new()
var _title := Label.new()
var _cause := Label.new()
var _kept := Label.new()
var _tween: Tween


func _init() -> void:
	color = SHADE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_card)
	# La cause se lit sur eau claire comme sur eau sombre : verre fumé, encre claire.
	_card.set_dark(true)
	for entry: Array in [[_title, &"ScreenTitle"], [_cause, &"Lead"], [_kept, &"Detail"]]:
		var label: Label = entry[0]
		label.theme_type_variation = entry[1]
		_card.add_line(label)
	hide()


func _process(_delta: float) -> void:
	_card.position = Vector2(size.x * 0.5, size.y * TOP)


## Une ligne de plus sous les trois siennes (le relevé de la Strate).
func add_note(label: Label) -> void:
	_card.add_line(label)


func fall(cause: String, kept: String) -> void:
	_title.text = "Absorbée"
	_cause.text = cause
	_kept.text = kept
	_fade(1.0, 0.35, 0.0)


func lift(kept: String) -> void:
	if visible:
		_kept.text = kept
		_fade(0.0, 0.7, LINGER)


func _fade(to: float, duration: float, wait: float) -> void:
	if _tween != null:
		_tween.kill()
	if not visible:
		modulate.a = 0.0
	show()
	_tween = create_tween()
	_tween.tween_interval(wait)
	_tween.tween_property(self, "modulate:a", to, Membrane.seconds(duration))
	if to == 0.0:
		_tween.tween_callback(hide)
