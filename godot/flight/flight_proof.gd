extends Node3D
## Preuve de sensations : voler puis nager. Prototype GDScript, sans règle de jeu du serveur.
##
## Arguments : `--film=dossier` (pilotage scripté, captures, fermeture seule), `--body=0..3`.

const BodyDef := preload("body.gd")
const Sim := preload("sim.gd")
const Terrain := preload("terrain.gd")
const Creature := preload("creature.gd")
const Fx := preload("fx.gd")
const Demo := preload("demo.gd")
const MODES := ["au sol", "en vol", "en surface", "sous l'eau"]

var _bodies: Array = []
var _sim := Sim.new()
var _terrain := Terrain.new()
var _creature := Creature.new()
var _fx := Fx.new()
var _camera := Camera3D.new()
var _environment := Environment.new()
var _sun := DirectionalLight3D.new()
var _current := 0
var _cam_yaw := 0.0
var _cam_pitch := 0.0
var _cam_at := Vector3.ZERO
var _cam_up := Vector3.UP
var _look := Vector2.ZERO
var _look_idle := 9.0
var _fov := 68.0
var _time := 0.0
var _inverted := false
var _info := Label.new()
var _gauges := Label.new()
var _message := Label.new()
var _help := Label.new()
var _breath := ProgressBar.new()
var _air := ProgressBar.new()
var _demo: Demo
var _start := 0


func _ready() -> void:
	var folder := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--film="):
			folder = argument.trim_prefix("--film=")
		elif argument.begins_with("--body="):
			_current = clampi(int(argument.trim_prefix("--body=")), 0, 3)
	_bodies = BodyDef.presets()
	_build_sky()
	add_child(_terrain)
	_terrain.build()
	add_child(_creature)
	add_child(_fx)
	add_child(_camera)
	_camera.current = true
	_camera.far = 2500.0
	_build_hud()
	_sim.terrain = _terrain
	_respawn(0)
	if folder != "":
		_demo = Demo.new()
		_demo.folder = folder
		_help.visible = false
		get_window().borderless = true
		get_window().size = Vector2i(1920, 1080)
		get_window().position = DisplayServer.screen_get_position()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func select(index: int) -> void:
	_current = index
	_sim.body = _bodies[index]
	_creature.kind = index
	_fx.reset()


func place(at: Vector3, heading: float, speed: float) -> void:
	select(_current)
	_sim.setup(_bodies[_current], at, heading, speed)
	_fx.reset()
	_cam_yaw = _sim.heading
	_cam_pitch = 0.0
	_look = Vector2.ZERO
	_cam_at = Vector3.INF


## Points de départ : falaise, lac, pré.
func _respawn(spot: int) -> void:
	_start = spot % 3
	var spots := [Vector3(10, 0, -168), Vector3(5, -0.02, 30), Vector3(30, 0, 190)]
	var at: Vector3 = spots[_start]
	if _start != 1:
		at.y = _terrain.height(at.x, at.z) + 0.1
	place(at, 0.0 if _start != 2 else PI, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if _demo:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look += event.relative * 0.004
		_look_idle = 0.0
	elif event is InputEventKey and event.pressed and not event.echo:
		var code: int = event.physical_keycode
		if code >= KEY_1 and code <= KEY_4:
			select(code - KEY_1)
		elif code == KEY_R:
			_respawn(_start)
		elif code == KEY_T:
			_respawn(_start + 1)
		elif code == KEY_I:
			_inverted = not _inverted
		elif code == KEY_H:
			_help.visible = not _help.visible
		elif code == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_Y:
			select((_current + 1) % 4)
		elif event.button_index == JOY_BUTTON_BACK:
			_respawn(_start)
		elif event.button_index == JOY_BUTTON_START:
			_respawn(_start + 1)


func _axis(negative: int, positive: int, joy: int) -> float:
	var value := float(Input.is_physical_key_pressed(positive)) - float(Input.is_physical_key_pressed(negative))
	var stick := Input.get_joy_axis(0, joy)
	if absf(stick) > 0.18:
		value += signf(stick) * pow((absf(stick) - 0.18) / 0.82, 1.4)
	return clampf(value, -1.0, 1.0)


func _human() -> Dictionary:
	# Manche : tirer (S) cabre, pousser (Z) pique. Au sol, Z avance.
	var pitch := _axis(KEY_W, KEY_S, JOY_AXIS_LEFT_Y)
	if _inverted and _sim.mode != Sim.GROUND:
		pitch = -pitch
	return {
		"turn": _axis(KEY_A, KEY_D, JOY_AXIS_LEFT_X),
		"pitch": pitch,
		"flap": Input.is_physical_key_pressed(KEY_SPACE) or Input.is_joy_button_pressed(0, JOY_BUTTON_A),
		"tuck": Input.is_physical_key_pressed(KEY_SHIFT) or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) > 0.3,
		"brake": Input.is_physical_key_pressed(KEY_CTRL) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
			or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT) > 0.3,
	}


func _process(delta: float) -> void:
	var dt := minf(delta, 1.0 / 25.0)
	_time += dt
	var input: Dictionary
	if _demo:
		input = _demo.drive(self, _sim, dt)
		if _demo.done:
			get_tree().quit()
	else:
		input = _human()
	for i in 4:
		_sim.step(dt / 4.0, input)
	for event: Array in _sim.events:
		match event[0]:
			"splash":
				_fx.splash(event[1], event[2])
				if _sim.mode == Sim.WATER:
					_fx.bubbles(_sim.pos, 60)
			"breathe":
				_fx.splash(event[1], 0.3)
			"crash", "land", "jump":
				pass
	_sim.events.clear()
	_creature.transform = Transform3D(_sim.basis(), _sim.pos)
	if _sim.tumble > 0.0:
		_creature.basis = _creature.basis * Basis(Vector3.RIGHT, _sim.tumble / 0.8 * TAU)
	_creature.animate(_sim, dt)
	_terrain.animate(_time)
	_move_camera(dt)
	_fx.update(_sim, _creature.tips, _camera, dt)
	_update_hud()
	if _demo:
		_demo.capture(self)


func _move_camera(dt: float) -> void:
	var b := _sim.body
	_look_idle += dt
	if _demo == null:
		var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
		if stick.length() > 0.2:
			_look += stick * dt * 2.6
			_look_idle = 0.0
	if _look_idle > 1.2:
		_look *= exp(-2.5 * dt)
	_look.y = clampf(_look.y, -0.9, 1.1)
	var goal_yaw := _sim.heading
	var goal_pitch := 0.0
	var reach := maxf(b.span_m, b.length_m * 1.6)
	var distance := 0.75 + reach * 1.05
	var goal_fov := 66.0
	var lift := 0.24
	var follow := 4.0
	var fast := 0.0
	if _sim.mode == Sim.AIR:
		goal_pitch = clampf(asin(clampf(_sim.vel.normalized().y, -1.0, 1.0)) * 0.8 - 0.26, -1.2, 0.3)
		fast = clampf(_sim.airspeed / maxf(b.cruise_speed, 8.0) - 0.8, 0.0, 2.2)
		goal_fov = minf(68.0 + fast * 13.0, 92.0)
		distance *= 1.0 - 0.22 * minf(fast, 1.0)
	elif _sim.mode == Sim.WATER:
		goal_pitch = _sim.pitch * 0.8 - 0.2
		goal_fov = 70.0 + _sim.vel.length() * 2.5
		lift = 0.18
	elif _sim.mode == Sim.SURFACE:
		lift = 0.45
	else:
		goal_pitch = -0.08
	if _demo:
		goal_yaw += _demo.orbit
		distance *= _demo.zoom
	# Léger retard : la créature part devant, la caméra la rattrape.
	_cam_yaw = lerp_angle(_cam_yaw, goal_yaw, 1.0 - exp(-follow * dt))
	_cam_pitch = lerpf(_cam_pitch, goal_pitch, 1.0 - exp(-3.0 * dt))
	_fov = lerpf(_fov, goal_fov, 1.0 - exp(-3.0 * dt))
	var yaw := _cam_yaw - _look.x
	var tilt := _cam_pitch - _look.y
	var back := Vector3(-sin(yaw) * cos(tilt), -sin(tilt), -cos(yaw) * cos(tilt))
	var target := _sim.pos + Vector3.UP * reach * lift
	var at := target + back * distance
	if _cam_at == Vector3.INF:
		_cam_at = at - _sim.pos
	_cam_at = _cam_at.lerp(at - _sim.pos, 1.0 - exp(-9.0 * dt))
	at = _sim.pos + _cam_at
	at.y = maxf(at.y, _terrain.height(at.x, at.z) + 0.35)
	# La caméra reste du même côté de la surface que la créature.
	if _sim.mode == Sim.WATER and _sim.pos.y < -0.5:
		at.y = minf(at.y, -0.25)
	else:
		at.y = maxf(at.y, 0.3)
	if fast > 0.9:
		var shake := (fast - 0.9) * 0.012 * reach
		at += Vector3(sin(_time * 47.0), sin(_time * 61.0), 0) * shake
	_camera.position = at
	var roll := Basis(Vector3(sin(yaw), 0, cos(yaw)), _sim.bank * 0.35)
	_cam_up = _cam_up.lerp(roll * Vector3.UP, 1.0 - exp(-5.0 * dt)).normalized()
	_camera.look_at(target + _sim.vel * 0.025, _cam_up)
	_camera.fov = _fov
	_camera.near = 0.05
	_under_water(at.y < 0.0, at.y)


func _under_water(under: bool, y: float) -> void:
	var deep := clampf(-y / 20.0, 0.0, 1.0)
	_environment.fog_light_color = Color(0.02, 0.19, 0.22).lerp(Color(0.003, 0.03, 0.06), deep) if under else Color(0.55, 0.65, 0.75)
	_environment.fog_density = 0.032 if under else 0.0013
	_environment.fog_sky_affect = 1.0 if under else 0.0
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR if under else Environment.AMBIENT_SOURCE_SKY
	_environment.ambient_light_color = Color(0.2, 0.55, 0.6)
	_environment.ambient_light_energy = lerpf(1.1, 0.5, deep) if under else 1.0
	_sun.light_color = Color(0.45, 0.85, 0.85) if under else Color(1.0, 0.9, 0.76)


func _build_sky() -> void:
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.12, 0.27, 0.52)
	sky.sky_horizon_color = Color(0.66, 0.72, 0.76)
	sky.ground_horizon_color = Color(0.62, 0.68, 0.7)
	sky.ground_bottom_color = Color(0.3, 0.36, 0.34)
	sky.ground_curve = 0.2
	sky.sun_angle_max = 3.0
	var clouds := NoiseTexture2D.new()
	clouds.width = 1024
	clouds.height = 512
	clouds.seamless = true
	var noise := FastNoiseLite.new()
	noise.frequency = 0.006
	noise.fractal_octaves = 6
	clouds.noise = noise
	var ramp := Gradient.new()
	ramp.set_offset(0, 0.5)
	ramp.set_color(0, Color(0, 0, 0))
	ramp.set_offset(1, 0.85)
	ramp.set_color(1, Color(0.45, 0.43, 0.4))
	clouds.color_ramp = ramp
	sky.sky_cover = clouds
	_environment.background_mode = Environment.BG_SKY
	_environment.sky = Sky.new()
	_environment.sky.sky_material = sky
	_environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	_environment.tonemap_exposure = 1.15
	_environment.fog_enabled = true
	_environment.fog_aerial_perspective = 0.4
	_environment.glow_enabled = true
	_environment.ssao_enabled = true
	var world := WorldEnvironment.new()
	world.environment = _environment
	add_child(world)
	_sun.rotation = Vector3(-0.6, 0.85, 0)
	_sun.light_energy = 1.7
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 220.0
	add_child(_sun)


func _label(layer: CanvasLayer, label: Label, size: int, at: Vector2) -> void:
	label.position = at
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", Color(0.93, 0.96, 0.92))
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	label.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(label)


func _bar(layer: CanvasLayer, bar: ProgressBar, at: Vector2, color: Color) -> void:
	bar.position = at
	bar.size = Vector2(380, 12)
	bar.max_value = 1.0
	bar.step = 0.001
	bar.show_percentage = false
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.45)
	back.set_corner_radius_all(6)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(6)
	bar.add_theme_stylebox_override("background", back)
	bar.add_theme_stylebox_override("fill", fill)
	layer.add_child(bar)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_label(layer, _info, 22, Vector2(40, 30))
	_label(layer, _gauges, 26, Vector2(40, 940))
	_label(layer, _message, 40, Vector2(660, 150))
	_message.size = Vector2(600, 60)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label(layer, _help, 19, Vector2(1300, 30))
	_help.text = """CLAVIER (ZQSD)                         MANETTE
Z / S : piquer / cabrer          stick gauche
Q / D : incliner, tourner       stick gauche
Espace : sauter, battre, nager           A
Maj : replier les ailes (piqué)        RT
Ctrl ou clic droit : freiner, atterrir  LT
Souris : regarder                  stick droit
1 à 4 : changer de corps                Y
R : recommencer                    Retour
T : falaise, lac, pré               Start
I : inverser Z/S   H : aide   Échap : souris
Au sol : Z avance, Espace maintenu puis lâché
Sur l'eau : Z plonge, S + Espace pour s'envoler"""
	_bar(layer, _breath, Vector2(40, 1030), Color(0.95, 0.65, 0.2))
	_bar(layer, _air, Vector2(440, 1030), Color(0.3, 0.8, 0.9))


func _update_hud() -> void:
	var b := _sim.body
	var lines := "%s  ·  %s\n%.2f kg" % [b.label, b.note, b.mass_kg]
	if b.wing_area_m2 > 0.0:
		lines += "  ·  envergure %.2f m  ·  surface %.3f m²  ·  finesse %.0f\n" % [b.span_m, b.wing_area_m2, b.glide_ratio]
		lines += "puissance : %.0f W soutenus, %.0f W en pointe, %.0f W nécessaires  →  vol %s" % [
			b.sustained_power_w, b.peak_power_w, b.cruise_power_w, b.flight_mode()]
	else:
		lines += "  ·  sans ailes  →  nage %.1f m/s" % (b.dive_speed * Sim.WATER_GAME)
	_info.text = lines
	var gauges := "%s   %3.0f km/h" % [MODES[_sim.mode], _sim.airspeed * 3.6]
	if _sim.mode >= Sim.SURFACE:
		gauges += "   profondeur %.1f m" % maxf(-_sim.pos.y, 0.0)
		if _sim.rhythm > 0.4:
			gauges += "   en rythme"
	else:
		var ground := maxf(_terrain.height(_sim.pos.x, _sim.pos.z), 0.0)
		gauges += "   hauteur %.0f m   vario %+.1f m/s" % [maxf(_sim.pos.y - ground, 0.0), _sim.vel.y]
		if _sim.updraft > 0.8:
			gauges += "   ASCENDANCE +%.1f" % _sim.updraft
	_gauges.text = gauges + "\nsouffle musculaire                                   air"
	_gauges.position.y = 955
	_message.text = _sim.message
	_breath.value = _sim.breath
	_air.value = _sim.oxygen
