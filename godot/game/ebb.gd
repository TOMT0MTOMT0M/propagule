extends CanvasLayer
## L'Étiage et la première inspiration (décision 52) : la flaque se retire, on gagne la berge,
## puis on tient pour gonfler et l'on relâche dans la lumière. Un échec ne coûte rien : on
## recommence, et la fenêtre s'élargit. Moment de mise en scène : aucune règle de la partie.

signal done
signal shot_wanted(title: String, wait: float)
signal spoke(words: String, danger: bool)

enum Step { SWIM, BREATH, BORN }

const SHADER := preload("res://game/ebb.gdshader")
const EbbSound := preload("res://game/ebb_sound.gd")
const LivingCell := preload("res://editor/living_cell.gd")
const Bindings := preload("res://ui/bindings.gd")
const Keycap := preload("res://ui/keycap.gd")
const Settings := preload("res://ui/settings.gd")
const Fonts := preload("res://ui/fonts.gd")
const SIZE := Vector2(1920.0, 1080.0)
const BANK := 1560.0
## Durée du retrait de l'eau jusqu'à la berge.
const DRAIN_SECONDS := 12.0
const START := Vector2(430.0, 540.0)
const SPEED := 330.0
## Hors de l'eau, le temps qu'on tient.
const DRY_SECONDS := 2.0
const FILL_SECONDS := 2.2
const GOLD := Color(1.0, 0.80, 0.28)
const DANGER := Color(1.0, 0.36, 0.20)
const PALE := Color(0.96, 0.97, 0.93)
## Cailloux à contourner : centre et rayon.
const ROCKS := [[Vector2(850, 410), 74.0], [Vector2(1110, 690), 92.0], [Vector2(1300, 420), 58.0]]

var _skin := ShaderMaterial.new()
var _frame := Control.new()
var _cell: LivingCell
var _marks := Node2D.new()
var _title := Label.new()
var _hint := Label.new()
var _caps := Node2D.new()
var _sound := EbbSound.new()
var _auto := false
var _step := Step.SWIM
var _clock := 0.0
var _drain := 0.0
var _dry := 0.0
var _at := START
var _way := Vector2.ZERO
var _charge := -1.0
var _held := false
## Il faut relâcher avant de recommencer à tirer.
var _armed := false
var _window := Vector2(0.62, 0.86)
var _fails := 0
var _born_time := 0.0
var _pause := 0.0
var _droplets: Array[Dictionary] = []


func _init(world: Node, recipe: PackedByteArray, autoplay: bool) -> void:
	layer = 10
	_auto = autoplay
	_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_frame)
	var water := ColorRect.new()
	water.size = SIZE
	water.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skin.shader = SHADER
	var stones := PackedVector3Array()
	for rock: Array in ROCKS:
		stones.append(Vector3(rock[0].x, rock[0].y, rock[1]))
	_skin.set_shader_parameter("rocks", stones)
	water.material = _skin
	_frame.add_child(water)
	_marks.draw.connect(_draw_marks)
	_frame.add_child(_marks)
	_cell = LivingCell.new(world)
	_cell.radius = 92.0
	_frame.add_child(_cell)
	_cell.show_recipe(recipe)
	for entry: Array in [[_title, &"CardTitle", 56, 54.0], [_hint, &"Lead", 30, 134.0]]:
		var label: Label = entry[0]
		label.add_theme_font_override("font", Fonts.face(entry[1]))
		label.add_theme_font_size_override("font_size", roundi(entry[2] * Settings.value("text")))
		label.add_theme_color_override("font_color", PALE)
		label.add_theme_color_override("font_outline_color", Color(0.02, 0.05, 0.05, 0.85))
		label.add_theme_constant_override("outline_size", 12)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.position = Vector2(0.0, entry[3])
		label.size = Vector2(SIZE.x, 80.0)
		_frame.add_child(label)
	_frame.add_child(_caps)
	add_child(_sound)


func _ready() -> void:
	get_viewport().size_changed.connect(_fit)
	_fit()
	_frame.modulate.a = 0.0
	create_tween().tween_property(_frame, "modulate:a", 1.0, 0.9)
	_begin_swim("L'Étiage", "L'eau s'en va. Gagne la berge qui luit.")


func _fit() -> void:
	var window := get_viewport().get_visible_rect().size
	var zoom := maxf(window.x / SIZE.x, window.y / SIZE.y)
	_frame.scale = Vector2.ONE * zoom
	_frame.position = (window - SIZE * zoom) * 0.5
	_frame.size = SIZE


func _process(delta: float) -> void:
	_clock += delta
	_pause -= delta
	match _step:
		Step.SWIM:
			_swim(delta)
		Step.BREATH:
			_breathe(delta)
		Step.BORN:
			_live(delta)
	var edge := lerpf(-90.0, BANK - 190.0, _drain)
	_skin.set_shader_parameter("edge_x", edge)
	_skin.set_shader_parameter("squeeze", _drain)
	_skin.set_shader_parameter("clock", _clock)
	_skin.set_shader_parameter("goal", 1.0 if _step != Step.BORN else 0.3)
	_cell.position = _at
	_marks.queue_redraw()


func _begin_swim(title: String, hint: String) -> void:
	_step = Step.SWIM
	_at = START
	_drain = 0.0
	_dry = 0.0
	_way = Vector2.ZERO
	_cell.radius = 92.0
	_say(title, hint)
	_show_caps([])


func _swim(delta: float) -> void:
	_drain = minf(_drain + delta / (DRAIN_SECONDS * (1.0 + 0.25 * _fails)), 1.0)
	var wish := Input.get_vector("swim_left", "swim_right", "swim_up", "swim_down")
	if Input.is_action_pressed("swim_to_pointer"):
		wish = ((_frame.get_local_mouse_position() - _at) / 140.0).limit_length(1.0)
	if _auto:
		wish = _pilot()
	var edge := lerpf(-90.0, BANK - 190.0, _drain)
	var wet := _at.x > edge + 20.0
	# Dans la vase on rame : quatre fois plus lent.
	_way = _way.lerp(wish * SPEED * (1.0 if wet else 0.28), 1.0 - exp(-4.0 * delta))
	_at += _way * delta
	for rock: Array in ROCKS:
		var gap: Vector2 = _at - rock[0]
		var room: float = rock[1] + 60.0
		if gap.length() < room:
			_at = rock[0] + gap.normalized() * room
	var high := lerpf(560.0, 250.0, _drain)
	_at = _at.clamp(Vector2(70.0, 540.0 - high), Vector2(BANK - 30.0, 540.0 + high))
	_cell.effort = 0.25 + 0.7 * wish.length()
	_dry = clampf(_dry + (-delta if wet else delta) / DRY_SECONDS, 0.0, 1.0)
	_sound.strain = maxf(_drain * 0.7, _dry)
	if _clock > 4.0:
		shot_wanted.emit("06a-etiage", 0.0)
	if not wet and _dry > 0.15:
		_say("L'Étiage", "La vase te prend. Retourne à l'eau !")
	if _dry >= 1.0:
		_fails += 1
		_sound.drown()
		spoke.emit("L'eau remonte. Recommence.", false)
		_begin_swim("L'eau revient", "Une autre lignée tente sa chance. Reste devant le retrait.")
	elif _at.x > BANK - 90.0:
		_begin_breath()


## Droit vers la berge, en s'écartant des cailloux.
func _pilot() -> Vector2:
	var wish := (Vector2(BANK, 540.0) - _at).normalized()
	for rock: Array in ROCKS:
		var gap: Vector2 = _at - rock[0]
		var near: float = gap.length() - rock[1] - 60.0
		if near < 90.0 and rock[0].x > _at.x - 20.0:
			wish += gap.normalized() * 1.4 * (1.0 - near / 90.0)
	return wish.limit_length(1.0)


func _begin_breath() -> void:
	_step = Step.BREATH
	_charge = -1.0
	_armed = false
	_pause = 0.6
	_way = Vector2.ZERO
	_sound.strain = 0.45
	_say("Au bord de l'air", "Tiens pour gonfler. Relâche quand l'anneau touche la lumière.")
	_show_caps(["burst"])


func _breathe(delta: float) -> void:
	_at = _at.lerp(Vector2(BANK - 70.0, 540.0), 1.0 - exp(-3.0 * delta))
	_drain = move_toward(_drain, 0.86, delta * 0.12)
	var pressed := (
		Input.is_action_pressed("burst")
		or Input.is_action_pressed("ui_accept")
		or Input.is_action_pressed("swim_to_pointer")
	)
	if _auto:
		var middle := (_window.x + _window.y) * 0.5
		pressed = _pause <= 0.0 and _charge < middle
	if not pressed:
		_armed = true
	if _pause > 0.0:
		pressed = false
	if pressed and _armed:
		_charge = maxf(_charge, 0.0) + delta / FILL_SECONDS
		if _charge > 0.35:
			shot_wanted.emit("06b-inspire", 0.55)
		if _charge >= 1.0:
			_choke("Trop. Tu tousses. Relâche plus tôt.")
	elif _charge >= 0.0:
		if _charge >= _window.x and _charge <= _window.y:
			_be_born()
			return
		_choke("Trop tôt. L'air n'entre pas. Tiens plus longtemps.")
	_sound.inhale(_charge)
	var swell := maxf(_charge, 0.0)
	_cell.radius = 92.0 * (1.0 + 0.42 * swell)
	_cell.effort = 0.15 + 0.5 * swell


func _choke(words: String) -> void:
	_charge = -1.0
	_armed = false
	_pause = 0.9
	_fails += 1
	# Chaque échec élargit la fenêtre.
	_window = Vector2(maxf(_window.x - 0.05, 0.45), minf(_window.y + 0.03, 0.93))
	_sound.cough()
	_say("Au bord de l'air", words)


func _be_born() -> void:
	_step = Step.BORN
	_born_time = 0.0
	_sound.born()
	_say("Première inspiration", "L'air entre. Plus rien ne sera pareil.")
	_show_caps([])
	shot_wanted.emit("06c-naissance", 1.1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for i in 90:
		var way := Vector2.from_angle(rng.randf() * TAU)
		(
			_droplets
			. append(
				{
					"way": way,
					"speed": rng.randf_range(90.0, 420.0),
					"size": rng.randf_range(2.0, 7.0),
				}
			)
		)


func _live(delta: float) -> void:
	_born_time += delta
	var calm: bool = Settings.value("calm_flash")
	_skin.set_shader_parameter("dawn", smoothstep(0.0, 2.2 if calm else 1.0, _born_time))
	_cell.radius = 92.0 * (1.42 - 0.22 * smoothstep(0.3, 2.2, _born_time))
	_cell.effort = 0.3
	_at = _at.lerp(Vector2(BANK + 90.0, 540.0), 1.0 - exp(-0.8 * delta))
	if _born_time > 4.2:
		set_process(false)
		_sound.stop_all()
		done.emit()


func _say(title: String, hint: String) -> void:
	_title.text = title
	_hint.text = hint


## Le geste, au clavier et à la manette.
func _show_caps(actions: Array) -> void:
	for old in _caps.get_children():
		_caps.remove_child(old)
		old.queue_free()
	for action: String in actions:
		var key := Keycap.new(&"key", Bindings.key_name(action))
		var pad := Keycap.new(&"pad", Bindings.pad_name(action))
		var left := (SIZE.x - key.width - pad.width - 16.0) * 0.5
		key.position = Vector2(left, 960.0)
		pad.position = Vector2(left + key.width + 16.0, 960.0)
		_caps.add_child(key)
		_caps.add_child(pad)


func _draw_marks() -> void:
	if _step == Step.SWIM:
		if _dry > 0.02:
			# Danger : le corps sèche.
			_marks.draw_arc(_at, 126.0, -PI * 0.5, -PI * 0.5 + TAU * _dry, 64, DANGER, 9.0, true)
	elif _step == Step.BREATH:
		var reach := 170.0
		_marks.draw_arc(_at, reach, 0.0, TAU, 96, Color(0.02, 0.05, 0.05, 0.55), 20.0, true)
		var top := -PI * 0.5
		_marks.draw_arc(
			_at, reach, top + TAU * _window.x, top + TAU * _window.y, 64, GOLD, 20.0, true
		)
		if _charge > 0.0:
			var tip := top + TAU * _charge
			_marks.draw_arc(_at, reach, top, tip, 96, PALE, 9.0, true)
			_marks.draw_circle(_at + Vector2.from_angle(tip) * reach, 14.0, PALE, true, -1.0, true)
	else:
		var spread := 1.0 - exp(-_born_time * 1.6)
		var fade := clampf(1.0 - _born_time / 3.0, 0.0, 1.0)
		for i in 3:
			var wave := _born_time - i * 0.35
			if wave > 0.0 and wave < 2.0:
				var ring := Color(1.0, 0.93, 0.72, 0.7 * (1.0 - wave / 2.0))
				_marks.draw_arc(_at, 90.0 + wave * 520.0, 0.0, TAU, 128, ring, 6.0, true)
		for drop in _droplets:
			var at: Vector2 = _at + drop["way"] * drop["speed"] * spread
			_marks.draw_circle(at, drop["size"] * fade, Color(1.0, 0.96, 0.84, fade), true, -1.0, true)

