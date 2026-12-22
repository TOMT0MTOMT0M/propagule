extends Control
## L'état du corps, seulement quand il compte : le souffle quand il baisse, les réserves sous
## 40 %, l'invite d'action, le repère du gîte, le côté d'où vient la chasseuse.

const Membrane := preload("res://ui/membrane.gd")
const GlassBody := preload("res://ui/glass_body.gd")
const VesicleGauge := preload("res://ui/vesicle_gauge.gd")
const Chips := preload("res://game/chips.gd")
const Keycap := preload("res://ui/keycap.gd")
const Fonts := preload("res://ui/fonts.gd")
const MARGIN := 44.0
const LOW := 0.4
const URGENT := 0.15
const GAUGES := {
	&"breath": "Souffle", &"hunger": "Ventre", &"thirst": "Eau", &"heat": "Chaleur"
}
const ACTIONS: Array[String] = ["", "Manger", "Boire", "Dormir"]
## Jaune : l'objectif, et lui seul. Rouge-orangé : le danger.
const GOAL := Color(1.0, 0.86, 0.28)
const DANGER := Color(1.0, 0.42, 0.20)
const SHADE := Color(0.02, 0.05, 0.06, 0.55)

var _column := VBoxContainer.new()
var _body := GlassBody.new()
var _gauges := {}
var _alerts := Chips.new([&"wound", &"hunger", &"thirst", &"heat"] as Array[StringName])
var _prompt := Chips.new([&"act"] as Array[StringName], Control.SIZE_SHRINK_CENTER)
var _caps := Node2D.new()
var _font := Fonts.face(&"Value")
var _goal := Vector2.INF
var _goal_words := ""
var _threat := INF
var _hurt := 0.0
var _clock := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.custom_minimum_size.x = 330.0
	_column.add_child(_body)
	for key: StringName in GAUGES:
		var gauge := VesicleGauge.new(GAUGES[key])
		gauge.hide()
		_column.add_child(gauge)
		_body.follow(gauge)
		_gauges[key] = gauge
	var ink := Membrane.make_material(Membrane.INK_SHADER)
	_body.share_ink(ink)
	Membrane.ink(_column, ink)
	for part: Control in [_column, _alerts, _prompt]:
		add_child(part)
	var left := 0.0
	for cap: Keycap in [Keycap.new(&"key", "E"), Keycap.new(&"pad", "X")]:
		cap.position.x = left
		left += cap.width + 8.0
		_caps.add_child(cap)
	_caps.set_meta(&"wide", left + 4.0)
	add_child(_caps)


func show_state(state: Dictionary, breath: float) -> void:
	_gauge(&"breath", breath, breath < 0.98)
	for key: StringName in [&"hunger", &"thirst"]:
		_gauge(key, state[key], state[key] < LOW)
	_gauge(&"heat", state["heat"], state["heat"] < 0.97)
	_alert(&"wound", "Blessée" if state["wounded"] else "", true)
	_alert(&"hunger", "Affamée" if state["hunger"] <= URGENT else "", state["hunger"] <= 0.0)
	_alert(&"thirst", "Assoiffée" if state["thirst"] <= URGENT else "", state["thirst"] <= 0.0)
	_alert(&"heat", "Transie" if state["heat"] <= LOW else "", state["heat"] <= URGENT)
	var target: int = state.get("target", 0)
	if target == 3 and state["hour"] < 1.0:
		target = 0
	_prompt.say(&"act", ACTIONS[target])


## `goal` : place du repère dans ce Control, ou `INF`.
func point(goal: Vector2, words: String) -> void:
	_goal = goal
	_goal_words = words


## `angle` : côté de la menace, 0 devant ; `INF` : aucune.
func threaten(angle: float) -> void:
	_threat = angle


func hurt() -> void:
	_hurt = 1.0


func _gauge(key: StringName, value: float, wanted: bool) -> void:
	var gauge: VesicleGauge = _gauges[key]
	gauge.visible = wanted
	if wanted and absf(value - gauge.get_meta(&"value", -1.0)) > 0.004:
		gauge.set_meta(&"value", value)
		gauge.set_value(value)


func _alert(key: StringName, words: String, danger: bool) -> void:
	_alerts.say(key, words)
	_alerts.warn(key, danger and not words.is_empty())


func _process(delta: float) -> void:
	_clock += delta
	_hurt = maxf(_hurt - delta * 0.8, 0.0)
	_column.reset_size()
	_column.position = Vector2(MARGIN, size.y - MARGIN - _column.size.y)
	_alerts.position = Vector2(MARGIN, MARGIN)
	_prompt.reset_size()
	_prompt.position = Vector2((size.x - _prompt.size.x) * 0.5, size.y - 150.0)
	_caps.visible = _prompt.size.x > 10.0 and _prompt.get_combined_minimum_size().x > 10.0
	_caps.position = _prompt.position + Vector2(-_caps.get_meta(&"wide"), 5.0)
	queue_redraw()


func _draw() -> void:
	if _hurt > 0.0:
		for i in 24:
			var edge := Rect2(Vector2.ZERO, size).grow(-i * 9.0)
			draw_rect(edge, Color(DANGER, 0.32 * _hurt * (1.0 - i / 24.0)), false, 9.0)
	if _goal.is_finite():
		_draw_goal()
	if is_finite(_threat):
		_draw_threat()


func _draw_goal() -> void:
	var reach := 13.0 + 2.0 * sin(_clock * 2.5)
	draw_arc(_goal, reach, 0.0, TAU, 40, SHADE, 8.0, true)
	draw_arc(_goal, reach, 0.0, TAU, 40, GOAL, 3.5, true)
	draw_circle(_goal, 4.0, GOAL, true, -1.0, true)
	var wide := _font.get_string_size(_goal_words, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	var at := _goal + Vector2(-wide * 0.5, 44.0)
	at.x = clampf(at.x, MARGIN, size.x - MARGIN - wide)
	draw_string_outline(_font, at, _goal_words, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 7, SHADE)
	draw_string(_font, at, _goal_words, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)


## Trois chevrons emboîtés, pointés du côté de la chasseuse : on la situe sans le son.
func _draw_threat() -> void:
	var middle := size * 0.5
	for i in 3:
		var way := Vector2.UP.rotated(_threat)
		var root := middle + way * (280.0 + i * 24.0)
		var side := way.orthogonal() * (20.0 + i * 5.0)
		var line := PackedVector2Array([root + side, root + way * 16.0, root - side])
		draw_polyline(line, SHADE, 11.0, true)
		draw_polyline(line, DANGER, 6.0, true)
