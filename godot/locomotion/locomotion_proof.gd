extends Node3D
## Preuve de locomotion procédurale : trois corps, un seul code. Une créature est pilotée, les
## autres errent.
##
## Clavier : ZQSD ou flèches (touches physiques), Maj pour courir, Espace pour sauter, souris pour
## la caméra, molette pour la distance, 1 à 3 ou Tab pour changer de corps, B pour voir les
## appuis, Échap pour libérer la souris. Manette : stick gauche (l'inclinaison dose la vitesse),
## gâchette droite pour courir, A pour sauter, stick droit pour la caméra, Y pour changer de corps.
##
## Arguments de capture : `--creature=0..2`, `--gait=walk|trot|run`, `--view=chase|side`,
## `--sheet=chemin.png` (6 images d'un cycle, caméra fixe), `--jump=seconde`, `--metrics=secondes`.

const Plan := preload("body_plan.gd")
const Creature := preload("creature.gd")
const Ground := preload("ground.gd")
const PRINT := preload("shaders/print.gdshader")
const PRINTS := 600
const SUN_YAW := -0.95
const SHEET_CELL := Vector2i(640, 540)

var _creatures: Array[Creature] = []
var _wander: Array[Dictionary] = []
var _current := 0
var _camera := Camera3D.new()
var _yaw := 0.6
var _tilt := -0.24
var _distance := 5.2
var _focus := Vector3.ZERO
var _prints := MultiMesh.new()
var _next_print := 0
var _marks: Array[MeshInstance3D] = []
var _show_marks := false
var _label := Label.new()
var _random := RandomNumberGenerator.new()
var _time := 0.0

var _demo := false
var _pace := "walk"
var _view := "chase"
var _sheet := ""
var _sheet_images: Array[Image] = []
var _sheet_start := -1.0
var _metrics := 0.0
var _jump_at := INF


func _ready() -> void:
	_read_arguments()
	_random.seed = 11
	_build_sky()
	var ground := Ground.new()
	add_child(ground)
	ground.build(5)
	_build_prints()
	add_child(_camera)
	_camera.fov = 42.0
	_build_label()
	# Les corps de collision n'existent pour les rayons qu'après un pas de physique.
	set_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var places := [Vector2(0, 0), Vector2(5.5, 3.0), Vector2(-6.0, 4.0)]
	var plans := [Plan.biped(), Plan.quadruped(), Plan.hexapod()]
	for i in 3:
		var creature := Creature.new()
		add_child(creature)
		creature.setup(plans[i], places[(i - _current + 3) % 3], 0.4 * i)
		creature.rig.footfall.connect(_on_footfall)
		_creatures.append(creature)
		_wander.append({"goal": places[i], "wait": 0.0, "speed": 0.0, "look": 0.0})
	_build_marks()
	_focus = _creatures[_current].eye_point()
	if not _demo and _metrics == 0.0:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	set_process(true)


func _process(delta: float) -> void:
	delta = minf(delta, 1.0 / 25.0)
	_time += delta
	for i in _creatures.size():
		if i == _current:
			_drive(_creatures[i], delta)
		else:
			_roam(i, delta)
		_look_around(i, delta)
		_creatures[i].advance(delta)
	_place_marks()
	_move_camera(delta)
	_update_label()
	if not _sheet.is_empty():
		_advance_sheet()
	if _metrics > 0.0 and _time > _metrics:
		_print_metrics()
		get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * 0.003
		_tilt = clampf(_tilt - event.relative.y * 0.003, -1.2, 0.25)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_distance = maxf(_distance * 0.9, 2.2)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_distance = minf(_distance * 1.1, 14.0)
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and not event.echo:
		_on_key(event.physical_keycode)
	elif event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_Y:
			_current = (_current + 1) % 3
		elif event.button_index == JOY_BUTTON_A:
			_creatures[_current].motor.jump()


func _on_key(key: Key) -> void:
	match key:
		KEY_1, KEY_2, KEY_3:
			_current = key - KEY_1
		KEY_TAB:
			_current = (_current + 1) % 3
		KEY_SPACE:
			_creatures[_current].motor.jump()
		KEY_B:
			_show_marks = not _show_marks
		KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


# --- Conduite ---


func _drive(creature: Creature, _delta: float) -> void:
	if _demo:
		_drive_demo(creature)
		return
	var stick := Vector2(
		Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)
	)
	if stick.length() < 0.18:
		stick = Vector2.ZERO
	var held := func(a: Key, b: Key) -> float:
		return 1.0 if Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b) else 0.0
	stick.x += held.call(KEY_D, KEY_RIGHT) - held.call(KEY_A, KEY_LEFT)
	stick.y += held.call(KEY_S, KEY_DOWN) - held.call(KEY_W, KEY_UP)
	var push := minf(stick.length(), 1.0)
	# Direction relative à la caméra : pousser vers le haut éloigne la créature de l'écran.
	var ahead := Vector2(-sin(_yaw), -cos(_yaw))
	var right := Vector2(cos(_yaw), -sin(_yaw))
	creature.wish = (right * stick.x - ahead * stick.y).limit_length(1.0)
	var trigger := Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT)
	var sprint := maxf(trigger, 1.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 0.0)
	var easy := creature.rig.gait.speed_at(0.30)
	creature.wish_speed = lerpf(easy * push, creature.motor.top_speed * push, sprint)


func _drive_demo(creature: Creature) -> void:
	if _time > _jump_at:
		_jump_at = INF if _metrics == 0.0 else _time + 5.0
		creature.motor.jump()
	var froude: float = {"walk": 0.16, "trot": 0.8, "run": 9.0}[_pace]
	creature.wish_speed = minf(creature.rig.gait.speed_at(froude), creature.motor.top_speed)
	var heading := 0.4 * _current
	if _metrics > 0.0:
		# Parcours d'épreuve : arrêts, départs, virages serrés, montée en vitesse.
		var part := int(_time / 4.0) % 6
		var froudes := [0.10, 0.35, 1.0, 9.0, 0.25, 0.0]
		creature.wish_speed = minf(
			creature.rig.gait.speed_at(froudes[part]), creature.motor.top_speed
		)
		heading = _time * (0.55 if part != 3 else 0.35)
	elif _sheet.is_empty() and _view == "chase":
		heading += _time * 0.42
	var wish := Vector2(sin(heading), cos(heading))
	creature.wish = wish if creature.wish_speed > 0.0 else Vector2.ZERO


func _roam(index: int, delta: float) -> void:
	var creature := _creatures[index]
	var state := _wander[index]
	state.wait -= delta
	var to: Vector2 = state.goal - creature.motor.position
	if to.length() < 1.2 or state.wait < -12.0:
		state.wait = _random.randf_range(0.5, 3.5)
		var angle := _random.randf() * TAU
		var around := _creatures[_current].motor.position
		around = around.limit_length(12.0)
		state.goal = around + Vector2.from_angle(angle) * _random.randf_range(3.5, 9.0)
		var pace := 0.75 if _random.randf() < 0.3 else _random.randf_range(0.08, 0.22)
		state.speed = creature.rig.gait.speed_at(pace)
	creature.wish = Vector2.ZERO
	if state.wait <= 0.0:
		var push := Vector2.ZERO
		for other in _creatures:
			var gap := creature.motor.position - other.motor.position
			if other != creature and gap.length() < 3.2:
				push += gap.normalized() * (3.2 - gap.length()) * 0.6
		creature.wish = (to.normalized() + push).limit_length(1.0)
		creature.wish_speed = state.speed


func _look_around(index: int, delta: float) -> void:
	var state := _wander[index]
	state.look -= delta
	if state.look > 0.0:
		return
	state.look = _random.randf_range(1.4, 4.0)
	var creature := _creatures[index]
	if _random.randf() < 0.45:
		creature.rig.look_target = _creatures[(index + 1 + _random.randi() % 2) % 3].eye_point()
	else:
		var forward := creature.motor.forward().rotated(_random.randf_range(-1.1, 1.1)) * 6.0
		var drop := _random.randf_range(-1.6, 0.6)
		creature.rig.look_target = creature.eye_point() + Vector3(forward.x, drop, forward.y)


# --- Décor et caméra ---


func _build_sky() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.62, SUN_YAW, 0)
	sun.light_color = Color(1.0, 0.90, 0.76)
	sun.light_energy = 3.0
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 45.0
	sun.light_angular_distance = 0.6
	add_child(sun)
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.24, 0.36, 0.52)
	sky.sky_horizon_color = Color(0.70, 0.71, 0.68)
	sky.ground_horizon_color = Color(0.70, 0.71, 0.68)
	sky.ground_bottom_color = Color(0.62, 0.62, 0.58)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	environment.sky.sky_material = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.75
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_exposure = 1.15
	environment.ssao_enabled = true
	environment.ssao_radius = 0.7
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.66, 0.67, 0.64)
	environment.fog_density = 0.012
	environment.fog_sky_affect = 0.0
	var holder := WorldEnvironment.new()
	holder.environment = environment
	add_child(holder)


func _build_prints() -> void:
	var quad := PlaneMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var material := ShaderMaterial.new()
	material.shader = PRINT
	quad.material = material
	_prints.transform_format = MultiMesh.TRANSFORM_3D
	_prints.use_colors = true
	_prints.mesh = quad
	_prints.instance_count = PRINTS
	_prints.visible_instance_count = 0
	var view := MultiMeshInstance3D.new()
	view.multimesh = _prints
	view.custom_aabb = AABB(Vector3(-60, -10, -60), Vector3(120, 20, 120))
	add_child(view)


func _on_footfall(at: Vector3, normal: Vector3, yaw: float, radius: float) -> void:
	var basis_up := Basis(Quaternion(Vector3.UP, normal)) * Basis(Vector3.UP, yaw)
	var place := Transform3D(basis_up.scaled_local(Vector3.ONE * radius * 3.0), at + normal * 0.012)
	_prints.set_instance_transform(_next_print % PRINTS, place)
	_prints.set_instance_color(_next_print % PRINTS, Color(1, 1, 1, 1))
	_next_print += 1
	_prints.visible_instance_count = mini(_next_print, PRINTS)


## Un jalon par patte de la créature suivie : il reste planté tant que le pied porte.
func _build_marks() -> void:
	var rod := CylinderMesh.new()
	rod.top_radius = 0.016
	rod.bottom_radius = 0.016
	rod.height = 0.5
	for i in 6:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color.from_hsv(i / 6.0, 0.75, 1.0)
		var mark := MeshInstance3D.new()
		mark.mesh = rod
		mark.material_override = material
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mark)
		_marks.append(mark)


func _place_marks() -> void:
	var feet := _creatures[_current].rig.feet
	for i in _marks.size():
		_marks[i].visible = _show_marks and i < feet.size() and feet[i].planted
		if i < feet.size():
			_marks[i].position = feet[i].contact + Vector3.UP * 0.25


func _move_camera(delta: float) -> void:
	var creature := _creatures[_current]
	var height := creature.plan.hip_height
	var middle := (creature.rig.pose[0].origin + creature.eye_point()) * 0.5
	if not _sheet.is_empty():
		if _sheet_start < 0.0:
			_focus = middle
		return
	_focus = _focus.lerp(middle, 1.0 - exp(-5.0 * delta))
	if _demo:
		_yaw = (
			creature.motor.heading + (PI * 0.5 if _view == "side" else 0.75) * _sunny_side(creature)
		)
		_tilt = -0.10 if _view == "side" else -0.20
		_distance = 5.0
	else:
		_yaw -= _stick(JOY_AXIS_RIGHT_X) * 2.6 * delta
		_tilt = clampf(_tilt - _stick(JOY_AXIS_RIGHT_Y) * 1.8 * delta, -1.2, 0.25)
	var turn := Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _tilt)
	var at := _focus + Vector3.UP * 0.1 * height + turn * Vector3.BACK * _distance
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 6.0, at + Vector3.DOWN * 0.4)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit:
		at.y = maxf(at.y, hit.position.y + 0.4)
	_camera.position = at
	_camera.look_at(_focus)


## 1 si le flanc gauche est au soleil, -1 sinon : les captures montrent le côté éclairé.
func _sunny_side(creature: Creature) -> float:
	return 1.0 if cos(creature.motor.heading + PI * 0.5 - SUN_YAW) > 0.0 else -1.0


func _stick(axis: JoyAxis) -> float:
	var value := Input.get_joy_axis(0, axis)
	return value if absf(value) > 0.15 else 0.0


func _build_label() -> void:
	_label.position = Vector2(28, 24)
	_label.add_theme_font_size_override("font_size", 20)
	_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	add_child(_label)
	_label.visible = _sheet.is_empty()


func _update_label() -> void:
	var creature := _creatures[_current]
	_label.text = (
		"%s : %s, %.1f m/s" % [creature.plan.title, creature.rig.gait.name(), creature.motor.speed]
	)


# --- Captures et mesures ---


func _read_arguments() -> void:
	for argument in OS.get_cmdline_user_args():
		var value := argument.get_slice("=", 1)
		if argument == "--demo":
			_demo = true
		elif argument.begins_with("--creature="):
			_current = int(value)
		elif argument.begins_with("--gait="):
			_pace = value
		elif argument.begins_with("--view="):
			_view = value
		elif argument.begins_with("--sheet="):
			_sheet = value
			_show_marks = true
		elif argument.begins_with("--jump="):
			_jump_at = float(value)
		elif argument.begins_with("--metrics="):
			_metrics = float(value)
			_demo = true


func _advance_sheet() -> void:
	var creature := _creatures[_current]
	if _sheet_start < 0.0:
		# On attend une allure établie et le début d'un cycle, puis la caméra ne bouge plus.
		if _time < 3.0 or creature.rig.gait.cycle > 0.03:
			return
		_sheet_start = _time
		var way := creature.motor.forward()
		var ahead := Vector3(way.x, 0, way.y) * creature.rig.gait.stride * 0.42
		var side := (
			Basis(Vector3.UP, creature.motor.heading) * Vector3(_sunny_side(creature), 0.17, 0)
		)
		_camera.position = _focus + ahead + side * 5.0 * maxf(creature.plan.hip_height, 0.75)
		_camera.look_at(_focus + ahead + Vector3.DOWN * creature.plan.hip_height * 0.28)
		for other in _creatures:
			other.visible = other == creature
	var period := 1.0 / creature.rig.gait.frequency
	if _time - _sheet_start < _sheet_images.size() * period / 6.0:
		return
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var width := image.get_height() * SHEET_CELL.x / SHEET_CELL.y
	var crop := Rect2i((image.get_width() - width) / 2, 0, width, image.get_height())
	image = image.get_region(crop)
	image.resize(SHEET_CELL.x, SHEET_CELL.y, Image.INTERPOLATE_LANCZOS)
	_sheet_images.append(image)
	if _sheet_images.size() == 6:
		var board := Image.create(SHEET_CELL.x * 3, SHEET_CELL.y * 2, false, image.get_format())
		for i in 6:
			var at := Vector2i(i % 3, i / 3) * SHEET_CELL
			board.blit_rect(_sheet_images[i], Rect2i(Vector2i.ZERO, SHEET_CELL), at)
		board.save_png(_sheet)
		print("LOCO_SHEET: ", creature.rig.gait.name())
		get_tree().quit()


func _print_metrics() -> void:
	for creature in _creatures:
		var rig := creature.rig
		print(
			(
				"LOCO %s: clip=%d/%d worst_clip=%.3f steps=%d worst_slip=%.4f m overreach=%d/%d knee=%.0f deg/s h=%.2f"
				% [
					creature.plan.title,
					rig.clip_poses,
					rig.frames * rig.feet.size(),
					rig.worst_clip,
					rig.steps,
					rig.worst_slip,
					rig.overreach_frames,
					rig.frames,
					rad_to_deg(rig.worst_knee_step),
					creature.plan.hip_height
				]
			)
		)
