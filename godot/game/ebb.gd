extends CanvasLayer
## L'Étiage et la première inspiration (décision 52) : la flaque se retire, on gagne la berge,
## puis on tient pour inspirer et l'on relâche dans la lumière. Un échec ne coûte rien : on
## recommence, et la fenêtre s'élargit. Moment de mise en scène : aucune règle de la partie.
## La créature reste un mystère : une ombre floue sous la surface, que son sillage trahit.

signal done
signal shot_wanted(title: String, wait: float)
signal spoke(words: String, danger: bool)

enum Step { SWIM, BREATH, BORN }

const SHADER := preload("res://game/ebb.gdshader")
const GRID := Vector2i(480, 270)
const EbbSound := preload("res://game/ebb_sound.gd")
const WakeSound := preload("res://audio/ambience/wake_sound.gd")
const SoundBank := preload("res://audio/ambience/ambience_bank.gd")
const Bindings := preload("res://ui/bindings.gd")
const Keycap := preload("res://ui/keycap.gd")
const Settings := preload("res://ui/settings.gd")
const SIZE := Vector2(1920.0, 1080.0)
const BANK := 1560.0
## Durée du retrait de l'eau jusqu'à la berge.
const DRAIN_SECONDS := 12.0
const START := Vector2(430.0, 540.0)
const SPEED := 330.0
## Hors de l'eau, le temps qu'on tient.
const DRY_SECONDS := 2.0
const FILL_SECONDS := 2.2
const Membrane := preload("res://ui/membrane.gd")
const Caption := preload("res://ui/caption.gd")
const THEME := preload("res://ui/membrane_theme.tres")
const GOLD := Membrane.GOAL
const DANGER := Membrane.DANGER
const PALE := Membrane.PALE
## Cailloux à contourner : centre et rayon.
const ROCKS := [[Vector2(830, 370), 80.0], [Vector2(1100, 730), 100.0], [Vector2(1310, 390), 62.0]]
## Sillage : mêmes tailles de tableaux que dans `ebb.gdshader`.
const TRAIL := 24
const RINGS := 8
const TRAIL_STEP := 0.11
## Écartement des bras du V, en part de la vitesse (angle d'environ 19 degrés).
const SPREAD := 0.34
const RING_LIFE := 2.2
## Le V part du museau, en avant du milieu du corps.
const NOSE := 26.0
## Vitesse à laquelle s'ouvre le train d'ondes derrière elle, en px/s (borne du calcul).
const WAVE_REACH := 190.0
## Silence laissé au clapot de l'arrivée.
const HUSH_SECONDS := 1.0

## La cuvette ne change jamais : calculée une fois, gardée d'une ouverture à l'autre.
static var _heights := PackedFloat32Array()
static var _relief: Image
static var _job := -1

## La première inspiration se prend ailleurs (la Trame) : l'Étiage finit à la berge.
var breath_elsewhere := false

var _skin := ShaderMaterial.new()
## Hauteur du relief, une case pour 4 pixels : le shader et le jeu lisent la même.
var _ground := PackedFloat32Array()
var _veil := TextureRect.new()
var _words := Label.new()
var _frame := Control.new()
var _marks := Node2D.new()
var _caption := Caption.new()
var _title := Label.new()
var _hint := Label.new()
var _caps := Node2D.new()
var _sound := EbbSound.new()
var _wake := WakeSound.new()
## Le sillage s'entend depuis qu'elle a pris de la vitesse.
var _wake_heard := false
var _auto := false
var _step := Step.SWIM
var _clock := 0.0
var _drain := 0.0
var _dry := 0.0
var _at := START
var _way := Vector2.ZERO
## Points passés, du plus récent au plus ancien, et cercles qui s'élargissent.
var _trail: Array[Dictionary] = []
var _rings: Array[Dictionary] = []
var _was := START
var _pace := Vector2.ZERO
var _heading := Vector2.RIGHT
var _trail_wait := 0.0
var _ring_wait := 0.0
var _swell := 0.0
## Temps passé depuis l'arrivée à la berge ; négatif tant qu'on nage.
var _landed := -1.0
var _charge := -1.0
var _held := false
## Il faut relâcher avant de recommencer à tirer.
var _armed := false
var _window := Vector2(0.62, 0.86)
var _fails := 0
var _born_time := 0.0
var _pause := 0.0
var _droplets: Array[Dictionary] = []


func _init(_world: Node, _recipe: PackedByteArray, autoplay: bool) -> void:
	# Au-dessus de l'interface : le voile de la fin couvre la construction de la rive.
	layer = 90
	_auto = autoplay
	_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	_frame.theme = THEME
	add_child(_frame)
	var water := ColorRect.new()
	water.size = SIZE
	water.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skin.shader = SHADER
	_skin.set_shader_parameter("ground", _raise_ground())
	water.material = _skin
	_frame.add_child(water)
	_marks.draw.connect(_draw_marks)
	_frame.add_child(_marks)
	# Le verre lit l'écran tel qu'il est sous lui : l'eau, et non une copie plus ancienne.
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	_frame.add_child(copy)
	for entry: Array in [[_title, &"CardTitle", 52], [_hint, &"Lead", 28]]:
		var label: Label = entry[0]
		label.theme_type_variation = entry[1]
		label.add_theme_font_size_override("font_size", roundi(entry[2] * Settings.value("text")))
		_caption.add_line(label)
	_caption.position = Vector2(SIZE.x * 0.5, 40.0)
	_frame.add_child(_caption)
	_frame.add_child(_caps)
	_veil.texture = _morning()
	_veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_veil.modulate.a = 0.0
	_veil.size = SIZE
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(_veil)
	_words.theme_type_variation = &"CardTitle"
	_words.add_theme_font_size_override("font_size", roundi(38 * Settings.value("text")))
	_words.add_theme_color_override("font_color", Color(0.14, 0.11, 0.06))
	_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_words.size = SIZE
	_words.modulate.a = 0.0
	_frame.add_child(_words)
	add_child(_sound)
	# La Trame met l'Étiage en pause derrière son rideau : le clapot d'arrivée finit quand même.
	_wake.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_wake)


static func _level(drain: float) -> float:
	return lerpf(1.10, 0.17, drain)


## Lance le calcul de la cuvette en fil, avant d'en avoir besoin.
static func prepare() -> void:
	if _job == -1 and _relief == null:
		_job = WorkerThreadPool.add_task(_dig, false, "ebb ground")
		# Les sons du sillage aussi : l'arrivée resterait muette s'ils n'étaient pas prêts.
		var sounds: Array[String] = ["wake_loop"]
		for i in WakeSound.EDDIES:
			sounds.append("wake_eddy_%d" % i)
		for i in WakeSound.LANDS:
			sounds.append("wake_land_%d" % i)
		SoundBank.prepare(sounds)


## Attend le calcul en cours, s'il y en a un.
static func settle() -> void:
	if _job != -1:
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1


func _raise_ground() -> ImageTexture:
	settle()
	if _relief == null:
		_dig()
	_ground = _heights
	return ImageTexture.create_from_image(_relief)


## La cuvette : haute à gauche, creuse au pied de la berge, avec des bosses qui gardent des
## flaques et des pierres qui émergent. Calcul pur : ni arbre de scène ni GPU.
static func _dig() -> void:
	var broad := FastNoiseLite.new()
	broad.seed = 7
	broad.frequency = 0.0032
	broad.fractal_octaves = 4
	var lumpy := FastNoiseLite.new()
	lumpy.seed = 23
	lumpy.frequency = 0.013
	var image := Image.create_empty(GRID.x, GRID.y, false, Image.FORMAT_RGF)
	var heights := PackedFloat32Array()
	heights.resize(GRID.x * GRID.y)
	for row in GRID.y:
		for column in GRID.x:
			var p := Vector2(column, row) * 4.0
			var side := (p.y - 540.0) / 600.0
			var h := 0.80 * (1.0 - clampf(p.x / BANK, 0.0, 1.0)) + 0.55 * pow(absf(side), 2.6)
			h += 0.34 * broad.get_noise_2dv(p) + 0.04
			# La berge se relève : l'eau bute dessus.
			h += 1.4 * smoothstep(BANK - 30.0, BANK + 90.0, p.x + 60.0 * lumpy.get_noise_2dv(p))
			var stone := 0.0
			for rock: Array in ROCKS:
				var reach: float = rock[1] * (1.0 + 0.30 * lumpy.get_noise_2dv(p))
				var far: float = p.distance_to(rock[0]) / reach
				if far < 1.0:
					stone = maxf(stone, sqrt(1.0 - far * far))
			h += stone * 1.2
			heights[row * GRID.x + column] = h
			image.set_pixel(column, row, Color(h, stone, 0.0))
	_heights = heights
	_relief = image


## Le matin : une source chaude à droite, qui se fond vers un vert d'eau.
static func _morning() -> GradientTexture2D:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.30, 0.65, 1.0])
	ramp.colors = PackedColorArray(
		[
			Color(1.0, 0.99, 0.93),
			Color(0.99, 0.90, 0.68),
			Color(0.78, 0.74, 0.55),
			Color(0.33, 0.42, 0.36),
		]
	)
	var made := GradientTexture2D.new()
	made.gradient = ramp
	made.fill = GradientTexture2D.FILL_RADIAL
	made.fill_from = Vector2(0.72, 0.40)
	made.fill_to = Vector2(-0.15, 1.05)
	made.width = 480
	made.height = 270
	return made


func _wet(at: Vector2) -> bool:
	var column := clampi(int(at.x / 4.0), 0, GRID.x - 1)
	var row := clampi(int(at.y / 4.0), 0, GRID.y - 1)
	return _ground[row * GRID.x + column] < _level(_drain)


## La lumière envahit tout, et la phrase se lit sur elle.
func whiten(words: String) -> void:
	_words.text = words
	var tween := create_tween()
	tween.tween_property(_veil, "modulate:a", 1.0, 1.4).set_trans(Tween.TRANS_SINE)
	tween.tween_property(_words, "modulate:a", 1.0, 0.5)
	tween.tween_interval(1.4)
	await tween.finished


## La rive est prête derrière : le blanc se retire.
func reveal() -> void:
	for part: CanvasItem in _frame.get_children():
		if part != _veil and part != _words:
			part.hide()
	var tween := create_tween()
	tween.tween_property(_words, "modulate:a", 0.0, 0.5)
	tween.tween_property(_veil, "modulate:a", 0.0, 1.8).set_trans(Tween.TRANS_SINE)
	await tween.finished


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
			if _landed < 0.0:
				_swim(delta)
		Step.BREATH:
			_breathe(delta)
		Step.BORN:
			_live(delta)
	if _landed >= 0.0:
		_landed += delta
	_ripple(delta)
	_skin.set_shader_parameter("level", _level(_drain))
	_skin.set_shader_parameter("clock", _clock)
	_marks.queue_redraw()


## Ce que l'eau raconte : l'ombre sous la surface, les bras du sillage et les cercles.
func _ripple(delta: float) -> void:
	var speed_now := (_at - _was) / maxf(delta, 0.001)
	_was = _at
	var speed := speed_now.length()
	if speed > 20.0:
		_heading = _heading.slerp(speed_now / speed, 1.0 - exp(-10.0 * delta))
	var quench := 1.0 - clampf(_landed / 0.6, 0.0, 1.0) if _landed >= 0.0 else 1.0
	var head := {
		"at": _at + _heading * NOSE,
		"side": _heading.orthogonal() * speed * SPREAD,
		"born": _clock,
		"force": clampf(speed / SPEED, 0.0, 1.0),
	}
	_trail_wait -= delta
	if _trail_wait <= 0.0:
		_trail_wait = TRAIL_STEP
		_trail.push_front(head)
		if _trail.size() >= TRAIL:
			_trail.resize(TRAIL - 1)

	# Un cercle quand l'allure change, un frémissement quand elle s'arrête.
	_ring_wait -= delta
	var breathing := _step == Step.BREATH
	var gone := breath_elsewhere and _landed > 0.8
	if _ring_wait <= 0.0 and not gone:
		if (speed_now - _pace).length() > 140.0:
			_ring(_at, 0.8)
			_ring_wait = 0.35
			_pace = speed_now
		elif speed < 40.0:
			var swell := maxf(_charge, 0.0) if breathing else 0.0
			_ring(_at, 0.55 + 0.4 * swell)
			_ring_wait = 0.8 - 0.45 * swell
	_hear_wake(speed)
	_pace = _pace.lerp(speed_now, 1.0 - exp(-3.0 * delta))
	while not _rings.is_empty() and _clock - _rings.back()["born"] > RING_LIFE:
		_rings.pop_back()

	var points := PackedVector4Array()
	var lives := PackedVector2Array()
	var low := _at
	var high := _at
	var samples: Array[Dictionary] = [head]
	samples.append_array(_trail)
	for sample in samples:
		var at: Vector2 = sample["at"]
		var side: Vector2 = sample["side"]
		var age: float = _clock - sample["born"]
		points.append(Vector4(at.x, at.y, side.x, side.y))
		lives.append(Vector2(age, sample["force"] * quench))
		var reach := Vector2.ONE * (maxf(side.length(), WAVE_REACH) * age + 90.0)
		low = low.min(at - reach)
		high = high.max(at + reach)
		if points.size() == TRAIL:
			break
	var count := points.size()
	points.resize(TRAIL)
	lives.resize(TRAIL)
	var circles := PackedVector4Array()
	for ring in _rings:
		var at: Vector2 = ring["at"]
		circles.append(Vector4(at.x, at.y, _clock - ring["born"], ring["force"]))
	circles.resize(RINGS)

	_swell = move_toward(_swell, maxf(_charge, 0.0) if breathing else 0.0, delta * 2.5)
	var quiver := 0.0
	if breathing and not Settings.value("calm_shake"):
		quiver = 1.6 * _swell * sin(_clock * 38.0)
	# Là où l'on n'inspire pas ici, l'ombre quitte l'eau : il ne reste que la trace mouillée.
	var presence := 1.0
	if breath_elsewhere and _landed >= 0.0:
		presence = 1.0 - smoothstep(0.0, 0.8, _landed)
	var damp := smoothstep(0.0, 0.6, _landed) if _landed >= 0.0 else 0.0
	_skin.set_shader_parameter("trail", points)
	_skin.set_shader_parameter("trail_life", lives)
	_skin.set_shader_parameter("trail_count", count)
	_skin.set_shader_parameter("wake_box", Vector4(low.x, low.y, high.x, high.y))
	_skin.set_shader_parameter("rings", circles)
	_skin.set_shader_parameter("body", Vector4(_at.x + quiver, _at.y, _heading.x, _heading.y))
	_skin.set_shader_parameter("presence", presence)
	_skin.set_shader_parameter("shore", Vector3(_at.x, _at.y, damp))
	_skin.set_shader_parameter("swell", _swell)


## Le son suit la nage : de plus en plus près à mesure que la berge approche.
func _hear_wake(speed: float) -> void:
	if _step != Step.SWIM or _landed >= 0.0:
		return
	if not _wake_heard:
		if speed < 40.0:
			return
		_wake_heard = true
		_wake.start()
	_wake.set_progress(inverse_lerp(START.x, BANK - 90.0, _at.x))
	_wake.set_speed(speed / SPEED)


## Elle touche la terre : le cœur et l'eau se taisent sous le clapot.
func _land() -> void:
	_landed = 0.0
	_ring(_at, 1.0)
	_wake.landfall()
	_sound.strain = -1.0
	if breath_elsewhere:
		var tween := create_tween().set_parallel()
		for player in _sound.get_children():
			if player is AudioStreamPlayer:
				tween.tween_property(player, "volume_db", -60.0, 0.3)
		done.emit()
	else:
		_begin_breath()


func _ring(at: Vector2, force: float) -> void:
	_rings.push_front({"at": at, "born": _clock, "force": force})
	if _rings.size() > RINGS:
		_rings.resize(RINGS)


func _begin_swim(title: String, hint: String) -> void:
	_step = Step.SWIM
	_at = START
	_drain = 0.0
	_dry = 0.0
	_way = Vector2.ZERO
	_landed = -1.0
	_wake.stop()
	_wake_heard = false
	_was = _at
	_pace = Vector2.ZERO
	_heading = Vector2.RIGHT
	_trail.clear()
	_rings.clear()
	_say(title, hint)
	_show_caps([])


func _swim(delta: float) -> void:
	_drain = minf(_drain + delta / (DRAIN_SECONDS * (1.0 + 0.25 * _fails)), 1.0)
	var wish := Input.get_vector("swim_left", "swim_right", "swim_up", "swim_down")
	if Input.is_action_pressed("swim_to_pointer"):
		wish = ((_frame.get_local_mouse_position() - _at) / 140.0).limit_length(1.0)
	if _auto:
		wish = _pilot()
	var wet := _wet(_at)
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
		# Le sillage meurt au bord ; l'eau continue de vivre, sans plus de règle.
		_land()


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
	_say("Au bord de l'air", "Tiens pour inspirer. Relâche quand l'anneau touche la lumière.")
	_show_caps(["burst"])


func _breathe(delta: float) -> void:
	if _landed > HUSH_SECONDS:
		_sound.strain = 0.45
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
	_ring(_at, 1.0)
	_say("Première inspiration", "L'air entre. Tu respires hors de l'eau.")
	_show_caps([])
	shot_wanted.emit("06c-rupture", 0.28)
	shot_wanted.emit("06c-naissance", 1.6)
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
					"size": rng.randf_range(2.0, 11.0),
				}
			)
		)


func _live(delta: float) -> void:
	_born_time += delta
	var calm: bool = Settings.value("calm_flash")
	_skin.set_shader_parameter("dawn", smoothstep(0.0, 2.2 if calm else 1.0, _born_time))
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
		if _dry > 0.02 and _landed < 0.0:
			# Danger : le corps sèche.
			_marks.draw_arc(_at, 52.0, -PI * 0.5, -PI * 0.5 + TAU * _dry, 48, DANGER, 7.0, true)
	elif _step == Step.BREATH:
		var reach := 132.0
		_marks.draw_arc(_at, reach, 0.0, TAU, 96, Color(0.02, 0.05, 0.05, 0.55), 16.0, true)
		var top := -PI * 0.5
		_marks.draw_arc(
			_at, reach, top + TAU * _window.x, top + TAU * _window.y, 64, GOLD, 16.0, true
		)
		if _charge > 0.0:
			var tip := top + TAU * _charge
			_marks.draw_arc(_at, reach, top, tip, 96, PALE, 8.0, true)
			_marks.draw_circle(_at + Vector2.from_angle(tip) * reach, 11.0, PALE, true, -1.0, true)
	else:
		# Quelques gouttes, à l'échelle d'une si petite bête.
		var spread := 1.0 - exp(-_born_time * 2.6)
		var fade := clampf(1.0 - _born_time / 2.4, 0.0, 1.0)
		for drop in _droplets:
			var way: Vector2 = drop["way"]
			var flown: float = 8.0 + drop["speed"] * 0.35 * spread
			var tail: float = drop["speed"] * 0.07 * exp(-_born_time * 2.6)
			var at: Vector2 = _at + way * flown
			var width: float = drop["size"] * 0.3 * fade
			if tail > 2.0:
				var back := at - way * tail
				_marks.draw_line(back, at, Color(0.85, 0.95, 0.90, 0.28 * fade), width * 0.55, true)
			_marks.draw_circle(at, width, Color(0.80, 0.93, 0.88, 0.55 * fade), true, -1.0, true)
			var glint := at + Vector2(width, -width) * 0.3
			_marks.draw_circle(glint, width * 0.35, Color(1.0, 0.98, 0.9, fade), true, -1.0, true)
