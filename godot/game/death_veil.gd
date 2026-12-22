extends ColorRect
## Mort : un voile sobre, la cause, ce que l'on garde. Il se lève à la renaissance.

const Membrane := preload("res://ui/membrane.gd")
## Léger : la dissolution du corps doit se voir derrière.
const SHADE := Color(0.02, 0.05, 0.06, 0.30)
const PALE := Color(0.95, 0.97, 0.94)
## Le temps de lire, même si la renaissance arrive plus tôt.
const LINGER := 1.1
const OUTLINE := 10

var _title := Label.new()
var _cause := Label.new()
var _kept := Label.new()
var _tween: Tween


func _init() -> void:
	color = SHADE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	for entry: Array in [
		[_title, &"ScreenTitle", -92.0], [_cause, &"Lead", 6.0], [_kept, &"Detail", 50.0]
	]:
		var label: Label = entry[0]
		label.theme_type_variation = entry[1]
		pale(label)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.set_anchors_and_offsets_preset(Control.PRESET_HCENTER_WIDE)
		label.offset_top = entry[2]
		add_child(label)
	hide()


## Encre claire cernée de sombre : lisible sans assombrir toute l'image.
static func pale(label: Label) -> void:
	label.add_theme_color_override("font_color", PALE)
	label.add_theme_color_override("font_outline_color", Color(SHADE, 0.75))
	label.add_theme_constant_override("outline_size", OUTLINE)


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
