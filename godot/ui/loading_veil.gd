extends "res://bake/curtain.gd"
## Rideau de chargement « Membrane » : eau sombre, goutte qui respire avec ses gouttelettes,
## capillaire de verre qui se remplit, nom de l'étape et un conseil. Quelque chose bouge tant
## que le moteur dessine des images.

const Membrane := preload("res://ui/membrane.gd")
const GlassBody := preload("res://ui/glass_body.gd")
const THEME := preload("res://ui/membrane_theme.tres")
const WATER := preload("res://ui/loading_water.gdshader")
const TIPS: Array[String] = [
	"Une cellule plus large que toi peut t’avaler : garde tes distances.",
	"Divise-toi pour transmettre ta forme : ta lignée la garde si tu meurs.",
	"Ton Kyste se forme à l’abri. Profites-en pour ranger tes organites.",
	"Sur la rive, n’attends pas d’avoir très soif pour chercher de l’eau.",
	"La chasseuse s’annonce avant de charger : file vers l’eau profonde ou vers ton gîte.",
	"Nager te coûte du souffle. Reste presque immobile pour le reprendre.",
	"Une plaie se lave à l’eau vive, sinon tu tombes malade.",
	"Accroupie, on t’entend de bien moins loin.",
	"Ton corps prévient avant le danger : il grelotte, il halète, ses lueurs pâlissent.",
	"La nuit, le gîte te garde au chaud et fait passer le temps.",
	"En vol, battre fatigue. Plane quand tu le peux.",
]
const DESIGN_HEIGHT := 1080.0
const DROP := 236.0
const DROP_AT := 430.0
const BAR := Vector2(520.0, 22.0)
const BAR_AT := 728.0
const PALE := Color(0.91, 0.97, 0.94)
const AQUA := Color(0.56, 0.88, 0.80)
## Liquide du capillaire : ni ambre ni rouge, réservés à l'objectif et au danger.
const LIQUID := Color(0.55, 0.90, 0.80)
const TIP_SECONDS := 7.0
## Gouttelettes : diamètre, distance au centre, vitesse, départ.
const SATELLITES: Array = [
	[58.0, 142.0, 0.34, 0.4], [34.0, 160.0, -0.47, 2.7], [22.0, 172.0, 0.62, 4.6]
]

var _stage := Control.new()
var _sea := ShaderMaterial.new()
var _drop := Control.new()
var _beads: Array[Control] = []
var _capillary := Control.new()
var _heart := Node2D.new()
var _flow := Node2D.new()
var _glass: GlassBody
var _tube: GlassBody
var _title := Label.new()
var _tip_head := Label.new()
var _tip := Label.new()
var _tips: Array[String] = []
var _spot: GradientTexture2D
var _clock := 0.0
var _tip_clock := 0.0
var _goal := 0.0
var _shown := 0.0


func _init() -> void:
	super()
	label.get_parent().hide()
	_sea.shader = WATER
	_background.material = _sea
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.theme = THEME
	_root.add_child(_stage)
	_spot = _soft_spot()
	_heart.draw.connect(_draw_heart)
	_stage.add_child(_heart)

	_glass = GlassBody.new()
	_stage.add_child(_glass)
	_glass.tune({"merge": 46.0, "bevel": 54.0, "bend": 74.0, "milk": 0.09, "blur": 0.6})
	for piece: Control in [_drop, _capillary]:
		piece.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stage.add_child(piece)
	_glass.follow(_drop)
	for entry: Array in SATELLITES:
		var bead := Control.new()
		bead.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bead.size = Vector2.ONE * entry[0]
		_stage.add_child(bead)
		_glass.follow(bead)
		_beads.append(bead)

	_tube = GlassBody.new()
	_stage.add_child(_tube)
	_tube.tune({"bevel": 9.0, "bend": 12.0, "milk": 0.20, "shade": 0.0})
	_capillary.size = BAR
	_tube.follow(_capillary)
	# Le liquide luit de lui-même : dans le verre de nuit il serait terne.
	_flow.draw.connect(_draw_flow)
	_stage.add_child(_flow)

	_write(_title, &"CardTitle", 34, PALE)
	_write(_tip_head, &"Small", 20, AQUA)
	_tip_head.text = "CONSEIL"
	_write(_tip, &"Lead", 29, Color(PALE, 0.88))
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_tips = TIPS.duplicate()
	_tips.shuffle()
	_tip.text = _tips[0]


func _ready() -> void:
	super()
	_root.resized.connect(_arrange)
	_arrange()
	_animate()


func _process(delta: float) -> void:
	# Un à-coup de chargement ne doit pas faire sauter l'animation.
	var step := minf(delta, 0.05)
	_clock += step * (0.25 if Membrane.reduced else 1.0)
	_tip_clock += step
	_shown = move_toward(_shown, _goal, step * maxf(0.25, (_goal - _shown) * 5.0))
	if _tip_clock > TIP_SECONDS:
		_turn_tip()
	_animate()


## Fond le rideau sur ce qui est à l'écran ; à attendre avant un travail bloquant.
func drop(seconds := 0.35) -> void:
	seconds = Membrane.seconds(seconds)
	if seconds <= 0.0:
		return
	_root.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(_root, "modulate:a", 1.0, seconds)
	await tween.finished


func set_label(text: String) -> void:
	super(text)
	_title.text = text


func set_ratio(ratio: float) -> void:
	super(ratio)
	_goal = clampf(ratio, 0.0, 1.0)


## Pour les essais : montre la barre à cette valeur, sans attendre.
func show_ratio(ratio: float) -> void:
	set_ratio(ratio)
	_shown = _goal


func _arrange() -> void:
	var window := _root.size
	if window.y <= 0.0:
		return
	var zoom := window.y / DESIGN_HEIGHT
	var room := window / zoom
	_stage.scale = Vector2.ONE * zoom
	_stage.size = room
	var middle := room.x * 0.5
	_capillary.position = Vector2(middle - BAR.x * 0.5, BAR_AT)
	for entry: Array in [[_title, 640.0, 900.0], [_tip_head, 894.0, 300.0], [_tip, 940.0, 1180.0]]:
		var text: Label = entry[0]
		text.size = Vector2(entry[2], 56.0)
		text.position = Vector2(middle - entry[2] * 0.5, entry[1])
	_sea.set_shader_parameter("room", room)
	_sea.set_shader_parameter("heart", Vector2(middle, DROP_AT))


func _animate() -> void:
	var middle := Vector2(_stage.size.x * 0.5, DROP_AT)
	var breath := sin(_clock * 1.25)
	# La goutte respire : elle s'élargit quand elle s'abaisse.
	_drop.size = Vector2(DROP + 9.0 * breath, DROP - 7.0 * breath)
	_drop.position = middle - _drop.size * 0.5
	for i in _beads.size():
		var entry: Array = SATELLITES[i]
		var angle: float = entry[3] + _clock * entry[2]
		var far: float = entry[1] + 22.0 * sin(_clock * 0.55 + i * 2.1)
		_beads[i].position = middle + Vector2.from_angle(angle) * far - _beads[i].size * 0.5
	_flow.queue_redraw()
	for glass: GlassBody in [_glass, _tube]:
		glass.material.set_shader_parameter("clock", _clock)
	_sea.set_shader_parameter("clock", _clock)
	_heart.position = middle
	_heart.queue_redraw()


## Ce que la goutte porte : un noyau et quelques grains, vus à travers le verre.
func _draw_heart() -> void:
	var beat := 1.0 + 0.06 * sin(_clock * 1.25 + 0.6)
	var nucleus := Vector2(10.0 * sin(_clock * 0.41), 8.0 * cos(_clock * 0.33))
	_dab(nucleus, 62.0 * beat, Color(AQUA, 0.55))
	_dab(nucleus, 26.0 * beat, Color(PALE, 0.85))
	for i in 7:
		var angle := i * 2.4 + _clock * (0.11 + 0.025 * i) * (1.0 if i % 2 == 0 else -1.0)
		var far := 46.0 + 7.0 * i + 6.0 * sin(_clock * 0.7 + i)
		var tint := AQUA if i % 3 != 0 else Color(0.66, 0.78, 1.0)
		_dab(Vector2.from_angle(angle) * far, 8.0 + float(i % 3) * 4.0, Color(tint, 0.75))


func _dab(at: Vector2, radius: float, color: Color) -> void:
	_dab_on(_heart, at, radius, color)


func _dab_on(canvas: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	var half := Vector2.ONE * radius
	canvas.draw_texture_rect(_spot, Rect2(at - half, half * 2.0), false, color)


## Le liquide du capillaire, avec une lueur qui le parcourt même quand la barre attend.
func _draw_flow() -> void:
	var tall := BAR.y - 8.0
	var long := maxf((BAR.x - 8.0) * _shown, tall)
	var at := _capillary.position + Vector2(4.0, 4.0)
	_flow.draw_style_box(_flat_drop(LIQUID), Rect2(at, Vector2(long, tall)))
	var glint := at.x + fposmod(_clock * 90.0, maxf(long, 1.0))
	_dab_on(_flow, Vector2(glint, at.y + tall * 0.5), tall * 0.9, Color(1.0, 1.0, 1.0, 0.7))


func _flat_drop(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(int(BAR.y))
	box.shadow_color = Color(color, 0.35)
	box.shadow_size = 7
	return box


func _turn_tip() -> void:
	_tip_clock = 0.0
	_tips.push_back(_tips.pop_front())
	var tween := create_tween()
	tween.tween_property(_tip, "modulate:a", 0.0, Membrane.seconds(0.2))
	tween.tween_callback(func() -> void: _tip.text = _tips[0])
	tween.tween_property(_tip, "modulate:a", 1.0, Membrane.seconds(0.2))


func _write(text: Label, role: StringName, tall: int, color: Color) -> void:
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.theme_type_variation = role
	text.add_theme_font_size_override("font_size", tall)
	text.add_theme_color_override("font_color", color)
	_stage.add_child(text)


static func _soft_spot() -> GradientTexture2D:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	var made := GradientTexture2D.new()
	made.gradient = ramp
	made.fill = GradientTexture2D.FILL_RADIAL
	made.fill_from = Vector2(0.5, 0.5)
	made.fill_to = Vector2(1.0, 0.5)
	made.width = 128
	made.height = 128
	return made
