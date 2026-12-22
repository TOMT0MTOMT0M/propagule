extends Control
## L'état du corps et du jour, discrets (décision 45) : le souffle seul en permanence ; un anneau
## (ventre, eau, chaleur) n'apparaît que quand sa réserve passe sous 40 %. Puis la course du
## soleil, l'invite d'action, le gîte, le côté de la chasseuse.

const Membrane := preload("res://ui/membrane.gd")
const GlassBody := preload("res://ui/glass_body.gd")
const VesicleGauge := preload("res://ui/vesicle_gauge.gd")
const Chips := preload("res://game/chips.gd")
const Keycap := preload("res://ui/keycap.gd")
const Fonts := preload("res://ui/fonts.gd")
const MARGIN := 44.0
const LOW := 0.4
const URGENT := 0.15
const GAUGES := {&"breath": "Souffle"}
## L'air de plongée se lit en bulles : on ne le confond pas avec le souffle.
const BUBBLES := 8
const WATERY := Color(0.62, 0.86, 1.0)
## Leçon du guide : touche, bouton, geste.
const LESSONS := {
	"wings": ["Maj", "RT", "Courir"],
	"flap": ["Espace", "A", "Battre des ailes"],
	"glide": ["Espace", "A", "Relâcher pour planer"],
	"stoop": ["Ctrl", "LT", "Piquer"],
	"dive": ["Ctrl", "LT", "Plonger"],
	"under": ["Espace", "A", "Remonter"],
}
const NEEDS: Array = [[&"hunger", "Ventre"], [&"thirst", "Eau"], [&"heat", "Chaleur"]]
const RING := 27.0
## Fondu d'un anneau, par seconde, et marge avant qu'il se retire : il ne clignote pas au seuil.
const FADE := 1.6
const SLACK := 0.03
## Part du fondu pendant laquelle le souffle monte : l'anneau ne paraît qu'ensuite.
const RISEN := 0.4
const PALE := Color(0.93, 0.96, 0.94)
const AMBER := Color(0.96, 0.66, 0.22)
const ACTIONS: Array[String] = ["", "Manger", "Boire", "Dormir"]
## Jaune : l'objectif, et lui seul. Rouge-orangé : le danger.
const GOAL := Color(1.0, 0.86, 0.28)
const DANGER := Color(1.0, 0.42, 0.20)
const SHADE := Color(0.02, 0.05, 0.06, 0.55)

## Posé par `shore_shine.gd`.
var day := 1
## Distance des chevrons au centre de l'écran.
var reach := 280.0

var _state := {}
var _air := 1.0
var _drowned := 0.0
var _recovering := false
## Présence de chaque anneau, de 0 à 1.
var _seen := {&"hunger": 0.0, &"thirst": 0.0, &"heat": 0.0}
var _column := VBoxContainer.new()
var _body := GlassBody.new()
var _gauges := {}
var _alerts := Chips.new([&"wound", &"sick", &"stew", &"hunger", &"thirst", &"heat"] as Array[StringName])
var _prompt := Chips.new([&"act"] as Array[StringName], Control.SIZE_SHRINK_CENTER)
var _caps := Node2D.new()
var _lesson := ""
var _shown := ""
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
	add_child(_caps)
	_label_caps("E", "X")


## La leçon dont la touche s'affiche en bas quand aucune action n'est à portée ; vide : aucune.
func coach(lesson: String, _pad: bool) -> void:
	_lesson = lesson if LESSONS.has(lesson) else ""


func _label_caps(key: String, pad: String) -> void:
	if _shown == key + pad:
		return
	_shown = key + pad
	for old in _caps.get_children():
		_caps.remove_child(old)
		old.queue_free()
	var left := 0.0
	for cap: Keycap in [Keycap.new(&"key", key), Keycap.new(&"pad", pad)]:
		cap.position.x = left
		left += cap.width + 8.0
		_caps.add_child(cap)
	_caps.set_meta(&"wide", left + 4.0)


func show_state(state: Dictionary, breath: float, lungs := 1.0) -> void:
	_state = state
	_gauge(&"breath", breath, true)
	_air = lungs
	var drowned: float = state.get("drowning", 0.0)
	if drowned != _drowned:
		_recovering = drowned < _drowned
		_drowned = drowned
	_alert(&"wound", "Blessée" if state["wounded"] else "", true)
	_alert(&"sick", "Malade" if state.get("sick", false) else "", state.get("illness", 0.0) > 0.6)
	var stew: float = state.get("stew", 0.0)
	_alert(&"stew", "Brûlante" if stew >= 0.7 else "", stew >= 0.95)
	_alert(&"hunger", "Affamée" if state["hunger"] <= URGENT else "", state["hunger"] <= 0.0)
	_alert(&"thirst", "Assoiffée" if state["thirst"] <= URGENT else "", state["thirst"] <= 0.0)
	_alert(&"heat", "Transie" if state["heat"] <= LOW else "", state["heat"] <= URGENT)
	var target: int = state.get("target", 0)
	if target == 3 and state["hour"] < 1.0:
		target = 0
	# La nuit finie, il n'y a plus rien à faire : la lumière a toute la place.
	var done: bool = state.get("over", false)
	if done:
		target = 0
	if target == 0 and not done and not _lesson.is_empty():
		var lesson: Array = LESSONS[_lesson]
		_label_caps(lesson[0], lesson[1])
		_prompt.say(&"act", lesson[2])
		return
	_label_caps("E", "X")
	_prompt.say(&"act", ACTIONS[target])


## `goal` : place du repère dans ce Control, ou `INF`.
func point(goal: Vector2, words: String) -> void:
	# Le repère s'écarte du cadran du jour, en haut à droite.
	if goal.is_finite() and goal.x > size.x - 280.0 and goal.y < 200.0:
		goal.y = 200.0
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
	var most := 0.0
	for key: StringName in _seen:
		var value: float = _state.get(key, 1.0)
		var wanted := value < (LOW + SLACK if _seen[key] > 0.0 else LOW)
		_seen[key] = move_toward(_seen[key], 1.0 if wanted else 0.0, delta * FADE)
		most = maxf(most, _seen[key])
	# Sans anneau, le souffle descend à leur place.
	var lifted := (RING * 2.0 + 46.0) * smoothstep(0.0, RISEN, most)
	_column.position = Vector2(MARGIN, size.y - MARGIN - _column.size.y - lifted)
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
	if not _state.is_empty():
		_draw_needs()
		_draw_air()
		_draw_drowning()
		_draw_day()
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


## Les réserves qui manquent, chacune dans un anneau : ambre quand elle baisse, rouge-orangé
## quand elle menace la vie. Ceux qui restent se serrent à gauche.
func _draw_needs() -> void:
	var place := 0.0
	for need: Array in NEEDS:
		var shown: float = smoothstep(RISEN, 1.0, _seen[need[0]])
		if shown <= 0.0:
			continue
		var value: float = clampf(_state[need[0]], 0.0, 1.0)
		var at := Vector2(MARGIN + RING + place, size.y - MARGIN - RING - 22.0)
		place += (RING * 2.0 + 30.0) * shown
		var ink := AMBER
		var beat := 0.0
		if value <= URGENT:
			ink = DANGER
			beat = 2.5 * absf(sin(_clock * 3.5))
		ink.a = shown
		draw_circle(at, RING + 6.0 + beat, Color(SHADE, SHADE.a * shown), true, -1.0, true)
		draw_arc(at, RING, 0.0, TAU, 48, Color(PALE, 0.16 * shown), 6.0, true)
		if value > 0.005:
			draw_arc(at, RING, -PI * 0.5, -PI * 0.5 + TAU * value, 48, ink, 6.0, true)
		_draw_need(at, need[0], ink)
		_say_at(at + Vector2(0.0, RING + 30.0), need[1], 17, ink)


func _draw_air() -> void:
	if _air >= 0.995:
		return
	var at := _column.position + Vector2(24.0, -26.0)
	var ink := DANGER if _air < 0.3 else WATERY
	_say_at(at + Vector2(12.0, 7.0), "Air", 20, ink)
	for i in BUBBLES:
		var spot := at + Vector2(46.0 + i * 25.0, 0.0)
		draw_circle(spot, 10.0, SHADE, true, -1.0, true)
		if i < ceili(_air * BUBBLES):
			draw_circle(spot, 8.0, Color(ink, 0.85), true, -1.0, true)
			draw_circle(spot + Vector2(-2.5, -2.5), 2.2, Color.WHITE, true, -1.0, true)
		else:
			draw_arc(spot, 8.0, 0.0, TAU, 24, Color(PALE, 0.35), 1.5, true)


## La noyade : le bord de l'image bat, et la marge restante se vide au-dessus de l'invite. Le
## souffle revenu (la marge se refait), l'alarme se tait.
func _draw_drowning() -> void:
	var drowned: float = _state.get("drowning", 0.0)
	if drowned <= 0.0:
		return
	var ink := PALE if _recovering else DANGER
	if not _recovering:
		var beat := 0.5 + 0.5 * sin(_clock * 6.0)
		for i in 14:
			var edge := Rect2(Vector2.ZERO, size).grow(-i * 9.0)
			var deep := (0.10 + 0.14 * beat) * (1.0 - i / 14.0)
			draw_rect(edge, Color(DANGER, deep), false, 9.0)
	var words := "Tu reprends souffle" if _recovering else "Tu te noies. Arrête de nager"
	var middle := Vector2(size.x * 0.5, size.y - 232.0)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(SHADE, 0.72)
	back.set_corner_radius_all(16)
	draw_style_box(back, Rect2(middle + Vector2(-220.0, -40.0), Vector2(440.0, 82.0)))
	_say_at(middle, words, 30, ink)
	var bar := Rect2(middle + Vector2(-180.0, 16.0), Vector2(360.0, 12.0))
	draw_rect(bar, Color(PALE, 0.16))
	bar.size.x *= clampf(1.0 - drowned, 0.0, 1.0)
	draw_rect(bar, ink)


## Pictogrammes tracés : une baie, une goutte, une flamme.
func _draw_need(at: Vector2, key: StringName, ink: Color) -> void:
	if key == &"hunger":
		draw_circle(at + Vector2(-4.0, 3.0), 6.5, ink, true, -1.0, true)
		draw_circle(at + Vector2(6.0, 4.0), 5.0, ink, true, -1.0, true)
		draw_line(at + Vector2(-3.0, -3.0), at + Vector2(4.0, -11.0), ink, 2.5, true)
		return
	var tall := 13.0
	var shape := PackedVector2Array()
	if key == &"thirst":
		shape.append(at + Vector2(0.0, -tall))
		for i in 13:
			var turn := -0.35 + i * (PI + 0.7) / 12.0
			shape.append(at + Vector2(cos(turn) * 8.0, 3.0 + sin(turn) * 8.0))
	else:
		for point: Vector2 in [
			Vector2(2, -13),
			Vector2(5, -5),
			Vector2(9, 0),
			Vector2(8, 7),
			Vector2(3, 11),
			Vector2(-3, 11),
			Vector2(-8, 7),
			Vector2(-9, 1),
			Vector2(-4, -6),
			Vector2(-3, -1),
			Vector2(0, -4)
		]:
			shape.append(at + point)
	draw_colored_polygon(shape, ink)


## La course du soleil : un demi-cercle en haut à droite, le jour puis la nuit, l'aube en jaune.
func _draw_day() -> void:
	var hour: float = clampf(_state["hour"], 0.0, 3.0)
	var at := Vector2(size.x - MARGIN - 78.0, MARGIN + 66.0)
	var reach := 58.0
	var plate := Rect2(at - Vector2(84.0, 78.0), Vector2(168.0, 116.0))
	var back := StyleBoxFlat.new()
	back.bg_color = SHADE
	back.set_corner_radius_all(44)
	back.set_border_width_all(1)
	back.border_color = Color(PALE, 0.35)
	back.anti_aliasing = true
	draw_style_box(back, plate)
	# Le jour occupe les deux premiers tiers, la nuit le dernier.
	draw_arc(at, reach, PI, PI + PI * 2.0 / 3.0, 40, Color(PALE, 0.55), 3.0, true)
	draw_arc(at, reach, PI + PI * 2.0 / 3.0, TAU, 20, Color(0.50, 0.66, 1.0, 0.85), 3.0, true)
	draw_circle(at + Vector2(reach, 0.0), 4.5, GOAL, true, -1.0, true)
	var turn := PI + PI * hour / 3.0
	var sun := at + Vector2(cos(turn), sin(turn)) * reach
	if hour < 2.0:
		draw_circle(sun, 13.0, Color(AMBER, 0.28), true, -1.0, true)
		draw_circle(sun, 8.0, PALE.lerp(AMBER, clampf(hour, 0.0, 1.0)), true, -1.0, true)
	else:
		draw_circle(sun, 8.0, Color(0.80, 0.88, 1.0), true, -1.0, true)
		draw_circle(sun + Vector2(4.0, -3.0), 7.0, Color(0.05, 0.09, 0.12), true, -1.0, true)
	var moment := "Jour"
	if _state.get("over", false) and _state.get("cause", 0) < 0:
		moment = "Aube"
	elif hour >= 2.0:
		moment = "Nuit"
	elif hour >= 1.0:
		moment = "Crépuscule"
	_say_at(at + Vector2(0.0, -12.0), "Jour %d" % day, 20, Color.WHITE)
	_say_at(at + Vector2(0.0, 24.0), moment if moment != "Jour" else "Lumière", 17, PALE)


func _say_at(at: Vector2, words: String, tall: int, ink: Color) -> void:
	var wide := _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, tall).x
	var from := at - Vector2(wide * 0.5, 0.0)
	var back := Color(SHADE, SHADE.a * ink.a)
	draw_string_outline(_font, from, words, HORIZONTAL_ALIGNMENT_LEFT, -1, tall, 6, back)
	draw_string(_font, from, words, HORIZONTAL_ALIGNMENT_LEFT, -1, tall, ink)


## Trois chevrons emboîtés, pointés du côté de la chasseuse : on la situe sans le son.
func _draw_threat() -> void:
	var middle := size * 0.5
	for i in 3:
		var way := Vector2.UP.rotated(_threat)
		var root := middle + way * (reach + i * 24.0)
		var side := way.orthogonal() * (20.0 + i * 5.0)
		var line := PackedVector2Array([root + side, root + way * 16.0, root - side])
		draw_polyline(line, SHADE, 11.0, true)
		draw_polyline(line, DANGER, 6.0, true)
