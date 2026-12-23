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
## Encre d'eau : sombre sur verre clair, l'encre du verre la retourne sur fond de nuit.
const WATERY := Color(0.05, 0.36, 0.52)
## Les bulles restent bleues de jour comme de nuit : corps clair, cerne sombre.
const BUBBLE_BLUE := Color(0.40, 0.72, 0.98)
const BUBBLE_RIM := Color(0.04, 0.27, 0.50)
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
const PALE := Membrane.PALE
const AMBER := Membrane.AMBER
const INK := Membrane.INK
const ACTIONS: Array[String] = ["", "Manger", "Boire", "Dormir", "Creuser"]
const GOAL := Membrane.GOAL
const DANGER := Membrane.DANGER
## Cerne des repères posés à même le monde.
const SHADE := Color(Membrane.SHADE, 0.55)
## Chasseur seulement perçu : pâle, le rouge-orangé reste à l'avertissement.
const FAINT := Color(1.0, 0.93, 0.82)
## Vésicules de l'état du corps et du jour, en pixels de l'interface.
const BUBBLE := Vector2(80.0, 106.0)
const DIAL := Vector2(172.0, 122.0)
const DIAL_REACH := 56.0
const AIR_STRIP := Vector2(262.0, 44.0)
const DROWN := Vector2(480.0, 92.0)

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
var _alerts := Chips.new(
	[&"wound", &"sick", &"stew", &"hunger", &"thirst", &"heat"] as Array[StringName]
)
var _prompt := Chips.new([&"act"] as Array[StringName], Control.SIZE_SHRINK_CENTER)
var _caps := Node2D.new()
## Le verre sous les jauges et le cadran, et ce qu'on y dessine.
var _glass := GlassBody.new()
var _face := Node2D.new()
## Les bulles d'air, par-dessus le verre mais sans l'encre adaptative.
var _water := Node2D.new()
var _bubbles := {}
var _dial := Control.new()
var _strip := Control.new()
var _drown := Control.new()
var _lesson := ""
var _shown := ""
var _font := Fonts.face(&"Value")
var _goal := Vector2.INF
var _goal_words := ""
var _threat := INF
var _marks: Array[Dictionary] = []
var _hurt := 0.0
var _clock := 0.0
var _was_live := true
var _face_was: Array = [null]
var _water_was: Array = []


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
	_make_vessels()
	for part: Control in [_column, _alerts, _prompt]:
		add_child(part)
	add_child(_caps)
	_label_caps("E", "X")


func _make_vessels() -> void:
	add_child(_glass)
	_glass.tune({"merge": 16.0, "bevel": 20.0, "bend": 36.0})
	for need: Array in NEEDS:
		_bubbles[need[0]] = Control.new()
	for vessel: Control in _bubbles.values() + [_dial, _strip, _drown]:
		vessel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vessel.hide()
		add_child(vessel)
		_glass.follow(vessel, 58.0 if vessel == _dial else -1.0, 5.0)
	var ink := Membrane.make_material(Membrane.INK_SHADER)
	_glass.share_ink(ink)
	# Le même point de mesure que le souffle : tout le bas bascule ensemble.
	_glass.follow_probe(_body)
	_face.material = ink
	_face.draw.connect(_draw_face)
	add_child(_face)
	_water.draw.connect(_draw_air)
	add_child(_water)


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


## Chasseurs perçus sans avertissement : `angle` (0 devant), `near` (0 loin, 1 sur toi),
## `heard` (entendu sans être vu).
func perceive(marks: Array[Dictionary]) -> void:
	_marks = marks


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
	var lifted := (BUBBLE.y + 14.0) * smoothstep(0.0, RISEN, most)
	_column.position = Vector2(MARGIN, size.y - MARGIN - _column.size.y - lifted)
	_alerts.position = Vector2(MARGIN, MARGIN)
	_prompt.reset_size()
	_prompt.position = Vector2((size.x - _prompt.size.x) * 0.5, size.y - 150.0)
	_caps.visible = _prompt.size.x > 10.0 and _prompt.get_combined_minimum_size().x > 10.0
	_caps.position = _prompt.position + Vector2(-_caps.get_meta(&"wide"), 5.0)
	_place_vessels()
	_redraw_changed()


## Ne redessine que ce qui a changé : au repos, seul le soleil du cadran avance, d'un dixième
## de pixel à la fois. Tout ce qui bat ou se déplace (danger, repère, noyade) redessine à
## chaque image comme avant.
func _redraw_changed() -> void:
	var live: bool = (
		_hurt > 0.0
		or _state.get("drowning", 0.0) > 0.0
		or _goal.is_finite()
		or not _marks.is_empty()
		or is_finite(_threat)
	)
	if live or _was_live:
		queue_redraw()
	_was_live = live
	var face := _face_key()
	if face != _face_was:
		_face_was = face
		_face.queue_redraw()
	var water := [_state.is_empty(), _strip.visible, _strip.position, ceili(_air * BUBBLES)]
	water.append(_air < 0.3)
	if water != _water_was:
		_water_was = water
		_water.queue_redraw()


## Tout ce dont dépend le dessin posé sur le verre (`_draw_face`).
func _face_key() -> Array:
	if _state.is_empty():
		return []
	var key := [size, day, _strip.visible, _strip.position, _air < 0.3, _dial.position]
	for need: Array in NEEDS:
		var bubble: Control = _bubbles[need[0]]
		if not bubble.visible:
			continue
		var value: float = _state[need[0]]
		key.append_array([need[0], bubble.position, bubble.size, _seen[need[0]], value])
		if value <= URGENT:
			# L'anneau bat : il se redessine à chaque image.
			key.append(_clock)
	if _drown.visible:
		key.append_array([_drown.position, _state.get("drowning", 0.0), _recovering])
	# Le soleil parcourt 59 pixels par unité d'heure : pas de 0,002, soit 0,12 pixel.
	key.append_array([snappedf(_state["hour"], 0.002), floori(_state["hour"])])
	key.append_array([_state.get("over", false), _state.get("cause", 0)])
	return key


## Ceux des besoins qui restent se serrent à gauche ; une vésicule naît en gonflant.
func _place_vessels() -> void:
	var told := not _state.is_empty()
	var place := 0.0
	for need: Array in NEEDS:
		var bubble: Control = _bubbles[need[0]]
		var shown: float = smoothstep(RISEN, 1.0, _seen[need[0]])
		bubble.visible = told and shown > 0.0
		bubble.size = BUBBLE * lerpf(0.6, 1.0, shown)
		var middle := Vector2(MARGIN + BUBBLE.x * 0.5 + place, size.y - MARGIN - BUBBLE.y * 0.5)
		bubble.position = middle - bubble.size * 0.5
		place += (BUBBLE.x + 8.0) * shown
	_dial.visible = told
	_dial.size = DIAL
	_dial.position = Vector2(size.x - MARGIN - DIAL.x, MARGIN)
	_strip.visible = told and _air < 0.995
	_strip.size = AIR_STRIP
	_strip.position = _column.position + Vector2(0.0, -AIR_STRIP.y - 14.0)
	_drown.visible = told and _state.get("drowning", 0.0) > 0.0
	_drown.size = DROWN
	_drown.position = Vector2((size.x - DROWN.x) * 0.5, size.y - 280.0)


## Sous le verre : ce qui se pose sur l'image entière ou sur le monde.
func _draw() -> void:
	if _hurt > 0.0:
		_pulse_edge(24, 0.32 * _hurt)
	var drowned: float = _state.get("drowning", 0.0)
	if drowned > 0.0 and not _recovering:
		_pulse_edge(14, 0.10 + 0.14 * (0.5 + 0.5 * sin(_clock * 6.0)))
	if _goal.is_finite():
		_draw_goal()
	for mark: Dictionary in _marks:
		_draw_mark(mark)
	if is_finite(_threat):
		_draw_threat()


## Le bord de l'image se teinte de danger.
func _pulse_edge(bands: int, deep: float) -> void:
	for i in bands:
		var edge := Rect2(Vector2.ZERO, size).grow(-i * 9.0)
		draw_rect(edge, Color(DANGER, deep * (1.0 - float(i) / bands)), false, 9.0)


## Sur le verre : réserves, air, noyade, course du soleil.
func _draw_face() -> void:
	if _state.is_empty():
		return
	_draw_needs()
	if _strip.visible:
		var label := _strip.position + Vector2(34.0, AIR_STRIP.y * 0.5 + 7.0)
		_say_at(label, "Air", 20, DANGER if _air < 0.3 else INK)
	if _drown.visible:
		_draw_drowning()
	_draw_day()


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


## Les réserves qui manquent, chacune dans sa vésicule : ambre quand elle baisse, rouge-orangé
## quand elle menace la vie.
func _draw_needs() -> void:
	for need: Array in NEEDS:
		var bubble: Control = _bubbles[need[0]]
		if not bubble.visible:
			continue
		var shown: float = smoothstep(RISEN, 1.0, _seen[need[0]])
		var value: float = clampf(_state[need[0]], 0.0, 1.0)
		var at := bubble.position + Vector2(bubble.size.x * 0.5, bubble.size.x * 0.5)
		var tint := AMBER
		var beat := 0.0
		if value <= URGENT:
			tint = DANGER
			beat = 2.5 * absf(sin(_clock * 3.5))
		tint.a = shown
		var reach := RING + beat
		_face.draw_arc(at, reach, 0.0, TAU, 48, Color(INK, 0.20 * shown), 6.0, true)
		if value > 0.005:
			var to := -PI * 0.5 + TAU * value
			_face.draw_arc(at, reach, -PI * 0.5, to, 48, Color(INK, 0.30 * shown), 9.0, true)
			_face.draw_arc(at, reach, -PI * 0.5, to, 48, tint, 6.0, true)
		_draw_need(at, need[0], tint)
		var under := Vector2(at.x, bubble.position.y + bubble.size.y - 14.0)
		_say_at(under, need[1], 17, Color(INK, shown))


func _draw_air() -> void:
	if _state.is_empty() or not _strip.visible:
		return
	var at := _strip.position + Vector2(28.0, AIR_STRIP.y * 0.5)
	var low := _air < 0.3
	for i in BUBBLES:
		var spot := at + Vector2(44.0 + i * 24.0, 0.0)
		if i < ceili(_air * BUBBLES):
			var body := DANGER if low else BUBBLE_BLUE
			_water.draw_circle(spot, 9.0, body, true, -1.0, true)
			_water.draw_arc(spot, 9.0, 0.0, TAU, 32, Color(BUBBLE_RIM, 0.85), 1.6, true)
			_water.draw_circle(spot + Vector2(-2.8, -2.8), 2.4, Color.WHITE, true, -1.0, true)
		else:
			_water.draw_circle(spot, 8.0, Color(BUBBLE_BLUE, 0.14), true, -1.0, true)
			_water.draw_arc(spot, 8.0, 0.0, TAU, 24, Color(0.52, 0.76, 0.98, 0.85), 1.6, true)


## La noyade : le bord de l'image bat, et la marge restante se vide au-dessus de l'invite. Le
## souffle revenu (la marge se refait), l'alarme se tait.
func _draw_drowning() -> void:
	var drowned: float = _state.get("drowning", 0.0)
	var tint := INK if _recovering else DANGER
	var words := "Tu reprends souffle" if _recovering else "Tu te noies. Arrête de nager"
	var middle := _drown.position + Vector2(DROWN.x * 0.5, 44.0)
	_say_at(middle, words, 28, tint)
	var from := middle + Vector2(-170.0, 24.0)
	var reach := 340.0 * clampf(1.0 - drowned, 0.0, 1.0)
	_capillary(from, 340.0, Color(INK, 0.20))
	if reach > 0.0:
		_capillary(from, reach, DANGER if not _recovering else WATERY)


## Un trait épais aux bouts ronds.
func _capillary(from: Vector2, long: float, tint: Color) -> void:
	var to := from + Vector2(long, 0.0)
	_face.draw_line(from, to, tint, 10.0, true)
	for end: Vector2 in [from, to]:
		_face.draw_circle(end, 5.0, tint, true, -1.0, true)


## Pictogrammes tracés : une baie, une goutte, une flamme.
func _draw_need(at: Vector2, key: StringName, ink: Color) -> void:
	if key == &"hunger":
		_face.draw_circle(at + Vector2(-4.0, 3.0), 6.5, ink, true, -1.0, true)
		_face.draw_circle(at + Vector2(6.0, 4.0), 5.0, ink, true, -1.0, true)
		_face.draw_line(at + Vector2(-3.0, -3.0), at + Vector2(4.0, -11.0), ink, 2.5, true)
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
	_face.draw_colored_polygon(shape, ink)


## La course du soleil : un demi-cercle en haut à droite, le jour puis la nuit, l'aube en jaune.
func _draw_day() -> void:
	var hour: float = clampf(_state["hour"], 0.0, 3.0)
	var at := _dial.position + Vector2(DIAL.x * 0.5, DIAL.y * 0.62)
	var reach := DIAL_REACH
	# Le jour occupe les deux premiers tiers, la nuit le dernier.
	_face.draw_arc(at, reach, PI, PI + PI * 2.0 / 3.0, 40, Color(INK, 0.45), 3.0, true)
	_face.draw_arc(at, reach, PI + PI * 2.0 / 3.0, TAU, 20, Color(0.52, 0.66, 1.0), 3.0, true)
	_face.draw_circle(at + Vector2(reach, 0.0), 6.0, Color(INK, 0.6), true, -1.0, true)
	_face.draw_circle(at + Vector2(reach, 0.0), 4.0, GOAL, true, -1.0, true)
	var turn := PI + PI * hour / 3.0
	var sun := at + Vector2(cos(turn), sin(turn)) * reach
	if hour < 2.0:
		_face.draw_circle(sun, 13.0, Color(AMBER, 0.28), true, -1.0, true)
		_face.draw_circle(
			sun, 8.0, Color(1.0, 0.92, 0.60).lerp(AMBER, clampf(hour, 0.0, 1.0)), true, -1.0, true
		)
	else:
		_face.draw_circle(sun, 8.0, Color(0.60, 0.74, 1.0), true, -1.0, true)
		_face.draw_circle(sun + Vector2(4.0, -3.0), 7.0, Color(0.86, 0.91, 0.97), true, -1.0, true)
	var moment := "Jour"
	if _state.get("over", false) and _state.get("cause", 0) < 0:
		moment = "Aube"
	elif hour >= 2.0:
		moment = "Nuit"
	elif hour >= 1.0:
		moment = "Crépuscule"
	_say_at(at + Vector2(0.0, -12.0), "Jour %d" % day, 20, INK)
	_say_at(at + Vector2(0.0, 24.0), moment if moment != "Jour" else "Lumière", 17, INK)


func _say_at(at: Vector2, words: String, tall: int, tint: Color) -> void:
	var wide := _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, tall).x
	var from := at - Vector2(wide * 0.5, 0.0)
	_face.draw_string(_font, from, words, HORIZONTAL_ALIGNMENT_LEFT, -1, tall, tint)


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


## Un chevron au bord de l'image, qui grossit quand le chasseur approche : plein pour l'œil,
## en pointillé et plus flou pour l'oreille.
func _draw_mark(mark: Dictionary) -> void:
	var way := Vector2.UP.rotated(mark["angle"])
	# En bas, la marque reste au-dessus de l'invite.
	var half := size * 0.5 - Vector2(90.0, 90.0 if way.y < 0.0 else 210.0)
	var root := size * 0.5 + way * half
	var near: float = mark["near"]
	var grown := lerpf(0.7, 1.7, near)
	var side := way.orthogonal() * 22.0 * grown
	var tip := root + way * 15.0 * grown
	var ends: Array[Vector2] = [root + side, root - side]
	for end: Vector2 in ends:
		if mark["heard"]:
			var alpha := lerpf(0.4, 0.65, near)
			draw_dashed_line(end, tip, Color(FAINT, alpha * 0.25), 12.0 * grown, 9.0 * grown)
			draw_dashed_line(end, tip, Color(FAINT, alpha), 4.0 * grown, 9.0 * grown)
		else:
			draw_line(end, tip, SHADE, 9.0 * grown, true)
			draw_line(end, tip, Color(FAINT, lerpf(0.65, 0.9, near)), 4.5 * grown, true)
