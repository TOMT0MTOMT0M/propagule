extends Node2D
## Prototype de l'éditeur de cellule, « le Kyste » : modeler, voir ce que la forme implique,
## essayer. Scène autonome, sans serveur : les mesures viennent de `swim_model.gd`, provisoire.
##
## Argument après `--` : `--kyste=start|edited|trial` (état préparé, pour les captures).

enum Grab { NONE, CONTOUR, ORGANELLE, KNOB, NEW }

const CellForm := preload("res://kyste/cell_form.gd")
const CellView := preload("res://kyste/cell_view.gd")
const SwimModel := preload("res://kyste/swim_model.gd")
const Workbench := preload("res://kyste/workbench.gd")
const Basin := preload("res://kyste/basin.gd")
const Overlay := preload("res://kyste/overlay.gd")
const KysteUi := preload("res://kyste/kyste_ui.gd")
const Membrane := preload("res://ui/membrane.gd")
const BACKDROP_SHADER := preload("res://shaders/backdrop.gdshader")
const PARTICLE_SHADER := preload("res://shaders/particles.gdshader")
const LENS_SHADER := preload("res://shaders/lens.gdshader")
const SHELL_SHADER := preload("res://kyste/shell.gdshader")

const MIDDLE := Vector2(960.0, 506.0)
const EDIT_SCALE := 270.0
const TRIAL_SCALE := 62.0
const SHELL_RADIUS := 412.0
## Au-delà de la coque, un organite lâché est retiré.
const OUTSIDE := 1.56
const NOSE_UP := -PI * 0.5
const ZOOM_SECONDS := 0.9
const FORECAST_SECONDS := 0.08
const REST_SECONDS := 0.45
const DEADZONE := 0.22
const PADS := 8
const GRAINS := 1100

var bench := Workbench.new()
var swimming := false

var _grab := Grab.NONE
var _grab_from := Vector2.ZERO
var _grab_bearing := 0.0
var _grab_moved := false
var _grab_dropped := false
var _pad_used := false
var _pad_bearing := 0.0
var _rest := 0.0
var _zoom := 0.0
var _clock := 0.0
var _stale := true
var _wait := 0.0
var _settle_wanted := true
var _demo := ""

var _backdrop := ColorRect.new()
var _grains := MultiMeshInstance2D.new()
var _shell := ColorRect.new()
var _basin := Basin.new()
var _cell := CellView.new()
var _lens := ColorRect.new()
var _overlay := Overlay.new()
var _ui := KysteUi.new()


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--kyste="):
			_demo = argument.trim_prefix("--kyste=")
	_build_layers()
	bench.changed.connect(func() -> void: _stale = true)
	bench.gesture_ended.connect(func() -> void: _settle_wanted = true)
	bench.refused.connect(_ui.notify)
	_ui.organelle_grabbed.connect(_on_organelle_grabbed)
	_ui.organelle_wanted.connect(_on_organelle_wanted)
	_ui.undo_wanted.connect(bench.undo)
	_ui.redo_wanted.connect(bench.redo)
	_ui.symmetry_wanted.connect(_toggle_symmetry)
	_ui.remove_wanted.connect(bench.remove_selected)
	_ui.trial_wanted.connect(_start_trial)
	_ui.editor_wanted.connect(_stop_trial)
	_ui.show_editor()
	_ui.show_symmetry(bench.symmetric)
	if _demo in ["edited", "trial"]:
		_prepare_demo()
	_cell.snap(bench.form)
	if _demo == "trial":
		_start_trial()
	_place_everything(0.0)


func _process(delta: float) -> void:
	_clock += delta
	if swimming:
		_swim(delta)
	else:
		_edit_with_pad(delta)
		_refresh_forecast(delta)
	_place_everything(delta)


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadMotion:
		# Les sticks modèlent la cellule ; la croix directionnelle parcourt les panneaux.
		if absf(event.axis_value) > DEADZONE:
			_pad_used = true
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton:
		_pad_used = true
		if event.pressed and _press_pad(event.button_index):
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		if event.relative.length() > 1.0:
			_pad_used = false
		if _grab != Grab.NONE:
			_drag(event.position)
			# Un appui qui n'a pas bougé reste un clic : le bouton doit le recevoir.
			if _grab != Grab.NEW:
				get_viewport().set_input_as_handled()
		else:
			_hover(event.position)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_release()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and not swimming:
		_press_mouse(event)
	elif event is InputEventKey and event.pressed:
		_press_key(event)


func _press_mouse(event: InputEventMouseButton) -> void:
	match event.button_index:
		MOUSE_BUTTON_LEFT:
			_grab_at(event.position)
		MOUSE_BUTTON_WHEEL_UP:
			_wheel(event, 1.0)
		MOUSE_BUTTON_WHEEL_DOWN:
			_wheel(event, -1.0)


func _press_key(event: InputEventKey) -> void:
	if swimming:
		if event.keycode == KEY_ESCAPE:
			_stop_trial()
		return
	if event.is_command_or_control_pressed():
		if event.keycode == KEY_Y or (event.keycode == KEY_Z and event.shift_pressed):
			bench.redo()
		elif event.keycode == KEY_Z:
			bench.undo()
	elif event.keycode in [KEY_DELETE, KEY_BACKSPACE]:
		bench.remove_selected()


func _press_pad(button: JoyButton) -> bool:
	if swimming:
		if button in [JOY_BUTTON_START, JOY_BUTTON_B]:
			_stop_trial()
			return true
		return false
	match button:
		JOY_BUTTON_LEFT_SHOULDER:
			bench.cycle(-1)
		JOY_BUTTON_RIGHT_SHOULDER:
			bench.cycle(1)
		JOY_BUTTON_B:
			bench.select(-1)
		JOY_BUTTON_X:
			bench.remove_selected()
		JOY_BUTTON_Y:
			_toggle_symmetry()
		JOY_BUTTON_BACK:
			bench.undo()
		JOY_BUTTON_START:
			_start_trial()
		_:
			return false
	return true


func _grab_at(at: Vector2) -> void:
	var local := _overlay.to_cell(at)
	_grab_from = local
	var selected := bench.selected_item()
	if not selected.is_empty():
		var knob := _overlay.to_screen(_overlay.knob_of(selected))
		if knob.distance_to(at) < 24.0 * _overlay.unit:
			_grab = Grab.KNOB
			bench.begin_organelle()
			return
	var index := _organelle_at(local)
	if index >= 0:
		bench.select(index)
		_grab = Grab.ORGANELLE
		_grab_from = local - bench.form.position_of(bench.selected_item())
		bench.begin_organelle()
	elif _is_on_contour(local):
		_grab = Grab.CONTOUR
		_grab_bearing = local.angle()
		bench.begin_contour()
	else:
		bench.select(-1)


func _drag(at: Vector2) -> void:
	var local := _overlay.to_cell(at)
	match _grab:
		Grab.CONTOUR:
			var out := Vector2.from_angle(_grab_bearing)
			bench.pull_contour(_grab_bearing, (local - _grab_from).dot(out))
			_overlay.aimed = _grab_bearing
		Grab.KNOB:
			var item := bench.selected_item()
			var foot := bench.form.position_of(item)
			var gap := local - foot
			var span := _overlay.knob_of(item).distance_to(foot) - Overlay.KNOB_GAP
			var growth := (gap.length() - Overlay.KNOB_GAP) / span
			bench.reshape(gap.angle(), float(item["size"]) * growth)
		Grab.ORGANELLE:
			_carry(at, local, local - _grab_from)
		Grab.NEW:
			_grab_moved = _grab_moved or local.length() < OUTSIDE
			_carry(at, local, local)


## Porte un organite : dans la coque il se pose, dehors il se détache.
func _carry(at: Vector2, local: Vector2, wanted: Vector2) -> void:
	if local.length() < OUTSIDE:
		_grab_dropped = not bench.move_to(wanted)
		_overlay.ghost.visible = _grab_dropped
	elif _grab == Grab.NEW or bench.can_remove() or bench.selected < 0:
		bench.lift()
		_overlay.ghost.show()
	_overlay.ghost.position = at - _overlay.ghost.size * 0.5


func _release() -> void:
	if _grab == Grab.NONE:
		return
	var was := _grab
	_grab = Grab.NONE
	if _grab_dropped and _overlay.ghost.visible:
		bench.refuse_placement()
	_grab_dropped = false
	_overlay.ghost.hide()
	bench.end_gesture()
	if was != Grab.NEW:
		get_viewport().set_input_as_handled()


func _on_organelle_grabbed(kind: StringName) -> void:
	_grab_moved = false
	# `button_down` vient aussi du clavier et de la manette : eux ne glissent pas.
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	bench.begin_new(kind)
	_grab = Grab.NEW
	_overlay.ghost.kind = kind


func _on_organelle_wanted(kind: StringName) -> void:
	if not _grab_moved:
		bench.add(kind)
	_grab_moved = false


func _hover(at: Vector2) -> void:
	_overlay.hovered = -1
	_overlay.aimed = NAN
	if swimming or get_viewport().gui_get_hovered_control() is BaseButton:
		return
	var local := _overlay.to_cell(at)
	_overlay.hovered = _organelle_at(local)
	if _overlay.hovered < 0 and _is_on_contour(local):
		_overlay.aimed = local.angle()


func _wheel(event: InputEventMouseButton, way: float) -> void:
	var local := _overlay.to_cell(event.position)
	var index := _organelle_at(local)
	if index >= 0 or bench.selected >= 0:
		if index >= 0 and not bench.is_busy():
			bench.select(index)
		var turning := event.shift_pressed
		_adjust(way * 0.12 if turning else 0.0, 0.0 if turning else way * 0.012)
	elif _is_on_contour(local):
		bench.nudge_contour(local.angle(), way * 0.02)
		_rest = REST_SECONDS


## Tourne et agrandit l'organite choisi ; le geste se clôt après un court repos.
func _adjust(turn: float, growth: float) -> void:
	if not bench.is_busy():
		bench.begin_organelle()
	var item := bench.selected_item()
	bench.reshape(CellForm.angle_of(item) + turn, float(item["size"]) + growth)
	_rest = REST_SECONDS


func _organelle_at(local: Vector2) -> int:
	var best := -1
	var gap := 1.0
	for i in bench.form.organelles.size():
		var item := bench.form.organelles[i]
		var near := _overlay.middle_of(item).distance_to(local) / _overlay.reach_of(item)
		if near < gap:
			gap = near
			best = i
	return best


func _is_on_contour(local: Vector2) -> bool:
	return absf(local.length() - bench.form.radius_at(local.angle())) < 0.11


func _toggle_symmetry() -> void:
	bench.end_gesture()
	bench.symmetric = not bench.symmetric
	_ui.show_symmetry(bench.symmetric)


## Stick gauche : vise le contour, ou oriente l'organite choisi. Stick droit : le déplace.
## Gâchettes : tirer et pousser, ou agrandir et réduire.
func _edit_with_pad(delta: float) -> void:
	var aim := _stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
	var slide := _stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
	var squeeze := _trigger(JOY_AXIS_TRIGGER_RIGHT) - _trigger(JOY_AXIS_TRIGGER_LEFT)
	var out := aim.rotated(-NOSE_UP)
	if bench.selected < 0:
		if aim.length() > 0.5:
			_pad_bearing = lerp_angle(_pad_bearing, out.angle(), 1.0 - exp(-14.0 * delta))
		if absf(squeeze) > 0.05:
			bench.nudge_contour(_pad_bearing, squeeze * delta * 0.45)
			_rest = REST_SECONDS
	elif _grab == Grab.NONE:
		if slide.length() > 0.0:
			if not bench.is_busy():
				bench.begin_organelle()
				_grab_from = bench.form.position_of(bench.selected_item())
			_grab_from += slide.rotated(-NOSE_UP) * delta * 0.9
			_grab_from = _grab_from.limit_length(1.0)
			bench.move_to(_grab_from)
			_rest = REST_SECONDS
		elif aim.length() > 0.5 or absf(squeeze) > 0.05:
			var angle := CellForm.angle_of(bench.selected_item())
			var turn := 0.0
			if aim.length() > 0.5:
				turn = clampf(angle_difference(angle, out.angle()), -3.0 * delta, 3.0 * delta)
			_adjust(turn, squeeze * delta * 0.18)
	if _pad_used and _grab == Grab.NONE:
		_overlay.hovered = -1
		_overlay.aimed = _pad_bearing if bench.selected < 0 else NAN
	if _rest > 0.0:
		_rest -= delta
		if _rest <= 0.0 and _grab == Grab.NONE:
			bench.end_gesture()


func _stick(x: JoyAxis, y: JoyAxis) -> Vector2:
	var sum := Vector2.ZERO
	for pad in PADS:
		var stick := Vector2(Input.get_joy_axis(pad, x), Input.get_joy_axis(pad, y))
		var strength := inverse_lerp(DEADZONE, 1.0, minf(stick.length(), 1.0))
		if strength > 0.0:
			sum += stick.normalized() * strength
	return sum.limit_length(1.0)


func _trigger(axis: JoyAxis) -> float:
	var most := 0.0
	for pad in PADS:
		most = maxf(most, Input.get_joy_axis(pad, axis))
	return most


func _start_trial() -> void:
	bench.select(-1)
	bench.end_gesture()
	swimming = true
	_basin.start(bench.form, NOSE_UP)
	_ui.show_trial()


func _stop_trial() -> void:
	if swimming:
		swimming = false
		_ui.show_editor()


func _swim(delta: float) -> void:
	var wish := _stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
	# Touches physiques : W A S D sur la carte, donc Z Q S D sur un clavier français.
	for pair: Array in [
		[KEY_A, KEY_LEFT, Vector2.LEFT],
		[KEY_D, KEY_RIGHT, Vector2.RIGHT],
		[KEY_W, KEY_UP, Vector2.UP],
		[KEY_S, KEY_DOWN, Vector2.DOWN],
	]:
		if Input.is_physical_key_pressed(pair[0]) or Input.is_physical_key_pressed(pair[1]):
			wish += pair[2]
	if _demo == "trial":
		wish = _basin.nearest_grain()
	# On ne part qu'une fois la coque ouverte.
	if _zoom > 0.75:
		_basin.advance(wish.limit_length(1.0), delta)
	_ui.show_swim(_basin.speed, _basin.eaten)


func _refresh_forecast(delta: float) -> void:
	_wait -= delta
	_ui.show_history(bench.can_undo(), bench.can_redo())
	_ui.show_removable(bench.can_remove())
	_ui.show_hint(_hint())
	if not _stale or _wait > 0.0:
		return
	_stale = false
	_wait = FORECAST_SECONDS
	var forecast := SwimModel.forecast(bench.form)
	forecast["traits"] = _traits()
	_overlay.mass_center = forecast["center"]
	_ui.show_forecast(forecast, CellForm.BUDGET, bench.affordable())
	if _settle_wanted and not bench.is_busy():
		_settle_wanted = false
		_ui.settle_forecast()


## Aptitudes de 0 à 1, provisoires : surface des organites ; écart entre Goûteurs pour le flair.
func _traits() -> PackedFloat32Array:
	var sums := {&"retort": 0.0, &"garner": 0.0, &"creel": 0.0}
	var tasters := PackedVector2Array()
	for item in bench.form.organelles:
		var kind: StringName = item["kind"]
		if sums.has(kind):
			sums[kind] += item["size"] * item["size"]
		elif kind == &"taster":
			tasters.append(bench.form.position_of(item))
	var spread := 0.0
	for a in tasters:
		for b in tasters:
			spread = maxf(spread, a.distance_to(b))
	var scent := 0.0 if tasters.is_empty() else 0.12 + 0.44 * spread
	return PackedFloat32Array(
		[sums[&"retort"] / 0.16, sums[&"garner"] / 0.16, scent, sums[&"creel"] / 0.16]
	)


func _hint() -> String:
	if _pad_used:
		if bench.selected >= 0:
			return "Stick droit : déplacer\nStick gauche : orienter\nGâchettes : taille   X : retirer"
		return "Stick gauche : viser le contour\nGâchettes : tirer, pousser\nLB, RB : choisir un organite"
	if bench.selected >= 0:
		return "Glisser : déplacer\nPoignée ambre : orienter, agrandir\nHors de la coque : retirer"
	return "Glisser un organite sur la cellule\nTirer le bord pour la modeler\nMolette : ajuster"


func _build_layers() -> void:
	_backdrop.material = _material(BACKDROP_SHADER)
	add_child(_backdrop)
	_setup_grains()
	add_child(_grains)
	_shell.material = _material(SHELL_SHADER)
	add_child(_shell)
	add_child(_basin)
	add_child(_cell)
	for rect: ColorRect in [_backdrop, _shell, _lens]:
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var glass := CanvasLayer.new()
	_lens.material = _material(LENS_SHADER)
	glass.add_child(_lens)
	add_child(glass)
	var above := CanvasLayer.new()
	above.layer = 5
	above.add_child(_overlay)
	add_child(above)
	add_child(_ui)


func _setup_grains() -> void:
	_grains.multimesh = CellView.quads(1.0, GRAINS)
	_grains.material = _material(PARTICLE_SHADER)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	for i in GRAINS:
		_grains.multimesh.set_instance_transform_2d(i, Transform2D.IDENTITY)
		_grains.multimesh.set_instance_color(i, Color.WHITE)
		var seeds := Color(rng.randf(), rng.randf(), rng.randf(), -pow(rng.randf(), 1.5))
		_grains.multimesh.set_instance_custom_data(i, seeds)
	# La position se calcule dans le shader : sans ce cadre, Godot écarterait la couche.
	var everywhere := Rect2(-1e5, -1e5, 2e5, 2e5)
	RenderingServer.canvas_item_set_custom_rect(_grains.get_canvas_item(), true, everywhere)


func _material(shader: Shader) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = shader
	return made


func _place_everything(delta: float) -> void:
	var screen := get_viewport_rect().size
	var unit := screen.y / 1080.0
	var middle := Vector2(screen.x * 0.5, MIDDLE.y * unit)
	_zoom = move_toward(_zoom, 1.0 if swimming else 0.0, delta / ZOOM_SECONDS)
	var t := smoothstep(0.0, 1.0, _zoom)
	var pixels := EDIT_SCALE * pow(TRIAL_SCALE / EDIT_SCALE, t) * unit

	_basin.visible = t > 0.0
	_basin.modulate.a = t
	_basin.position = middle
	_basin.scale = Vector2.ONE * pixels
	_cell.position = middle + _basin.pos * t * pixels
	_cell.rotation = lerp_angle(NOSE_UP, _basin.heading, t) if t > 0.0 else NOSE_UP
	_cell.scale = Vector2.ONE * pixels
	_cell.effort = lerpf(0.30, _basin.effort, t)
	_cell.advance(bench.form, delta, SwimModel.RADIUS_UM)

	_overlay.visible = _zoom < 0.02
	_overlay.form = _cell.shown if bench.selected < 0 and not bench.is_busy() else bench.form
	_overlay.center = middle
	_overlay.heading = NOSE_UP
	_overlay.scale_px = pixels
	_overlay.unit = unit
	_overlay.symmetric = bench.symmetric
	_overlay.selected = bench.selected
	_overlay.queue_redraw()

	for rect: ColorRect in [_backdrop, _shell, _lens]:
		rect.size = screen
	var shell: ShaderMaterial = _shell.material
	shell.set_shader_parameter("middle", middle)
	shell.set_shader_parameter("unit", unit)
	var wall := lerpf(SHELL_RADIUS, Basin.RADIUS * TRIAL_SCALE, t) * unit
	shell.set_shader_parameter("radius", wall)
	_backdrop.material.set_shader_parameter("aspect", screen.x / screen.y)
	_grains.material.set_shader_parameter("screen", screen)
	_grains.material.set_shader_parameter("um_per_px", SwimModel.RADIUS_UM / pixels)
	for node: CanvasItem in [_backdrop, _grains, _shell, _lens]:
		node.material.set_shader_parameter("clock", _clock)
	Membrane.advance(_clock, Vector2.ZERO)


## Une nageuse effilée, par les mêmes gestes que le joueur.
func _prepare_demo() -> void:
	for pull: Array in [[90.0, -0.30], [62.0, -0.16], [125.0, -0.08]]:
		bench.begin_contour()
		bench.pull_contour(deg_to_rad(pull[0]), pull[1])
		bench.end_gesture()
	for kind: StringName in [&"creel", &"taster", &"fringe", &"garner"]:
		bench.add(kind)
	if _demo == "edited":
		for i in bench.form.organelles.size():
			if bench.form.organelles[i]["kind"] == &"beater":
				bench.select(i)
