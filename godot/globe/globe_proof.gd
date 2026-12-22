extends Node3D
## Choix du lieu de naissance : la Terre vers 6200, que l'on fait tourner.
## Souris : glisser, molette, clic sur un repère. Manette : stick gauche, gâchettes,
## croix ou LB/RB pour passer d'un site à l'autre, A pour valider, Y pour la nuit.
## Clavier : flèches, Entrée, N, Échap.
## Arguments de capture après `--` : `--site=<id>`, `--night`, `--at=lon,lat`, `--far=2.6`.

signal site_chosen(id: StringName)

const Membrane := preload("res://ui/membrane.gd")
const Sites := preload("res://globe/sites.gd")
const Place := preload("res://landscape/place.gd")
const Caption := preload("res://ui/caption.gd")
const SiteCard := preload("res://globe/site_card.gd")
const SiteMarkers := preload("res://globe/site_markers.gd")
const PLANET := preload("res://globe/planet.gdshader")
const HEIGHT := "res://globe/data/height.res"
const MAPS := {
	"color_map": "res://globe/data/color.res",
	"mask_map": "res://globe/data/masks.res",
	"cloud_map": "res://globe/data/clouds.res",
}
const THEME := preload("res://ui/membrane_theme.tres")
const CARD_MARGIN := 110.0
const FOV := 32.0
const NEAR := 1.55
const FAR := 5.5
const HOME := 4.25
const CLOSE := 2.15
const DEAD_ZONE := 0.18
const SUN_DAY := Vector3(-0.62, 0.30, 0.72)
const SUN_NIGHT := Vector3(0.80, 0.22, -0.72)
## Lacs d'impact : longitude, latitude, rayon en degrés. Agrandis pour se voir d'ici.
const CRATERS := [
	Vector3(-93.5, 52.3, 0.30),
	Vector3(38.5, 56.6, 0.34),
	Vector3(-103.0, 41.6, 0.30),
	Vector3(77.5, 50.6, 0.36),
	Vector3(104.0, 36.6, 0.28),
	Vector3(2.4, 47.4, 0.24),
	Vector3(76.0, 28.0, 0.28),
]

## Le dernier lieu confirmé : l'ouverture le lit quand la partie n'a pas de rang à lui donner.
static var last_chosen: StringName = &""

var _hidden := false
var _paint := ShaderMaterial.new()
var _camera := Camera3D.new()
var _markers := SiteMarkers.new()
var _card := SiteCard.new()
var _options := {}
var _look := Vector2(12.0, 24.0)
var _spin := Vector2.ZERO
var _goal := Vector2.INF
var _far := HOME
var _far_goal := HOME
var _slide := 0.0
var _dusk := 0.0
var _dusk_goal := 0.0
var _picked := -1
var _dragging := false
var _travel := 0.0
var _clock := 0.0


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_build_space()
	_build_interface()
	_read_options()
	_aim()


func _process(delta: float) -> void:
	_clock += delta
	_read_sticks(delta)
	_glide(delta)
	_aim()
	_place_markers(delta)
	var room := get_viewport().get_visible_rect().size
	_card.position = Vector2(room.x - _card.size.x - CARD_MARGIN, (room.y - _card.size.y) * 0.5)
	Membrane.advance(_clock, _look * 4.0)


func _input(event: InputEvent) -> void:
	# Le stick fait tourner le globe : il ne doit pas aussi déplacer le focus.
	if event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_left") or _pad(event, JOY_BUTTON_LEFT_SHOULDER):
		_step(-1)
	elif event.is_action_pressed("ui_right") or _pad(event, JOY_BUTTON_RIGHT_SHOULDER):
		_step(1)
	elif event.is_action_pressed("ui_cancel"):
		_release()
	elif _pad(event, JOY_BUTTON_Y) or (event is InputEventKey and _key(event, KEY_N)):
		_dusk_goal = 1.0 - _dusk_goal
	else:
		return
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_zoom(0.90)
			MOUSE_BUTTON_WHEEL_DOWN:
				_zoom(1.11)
			MOUSE_BUTTON_LEFT:
				if event.pressed:
					_dragging = true
					_travel = 0.0
				else:
					_dragging = false
					if _travel < 6.0:
						var found := _markers.under(event.position)
						if found < 0 and _glows_under(event.position):
							_pick_hidden()
						else:
							_pick(found)
	elif event is InputEventMouseMotion:
		if _dragging:
			_travel += event.relative.length()
			_goal = Vector2.INF
			# Le point saisi reste à peu près sous le curseur.
			var grip := (_far - 1.0) * FOV / get_viewport().get_visible_rect().size.y
			var turn: Vector2 = Vector2(-event.relative.x, event.relative.y) * grip
			turn.x /= maxf(cos(deg_to_rad(_look.y)), 0.3)
			_look += turn
			_spin = turn / maxf(get_process_delta_time(), 0.004)
		else:
			_hover(_markers.under(event.position))


func _build_space() -> void:
	_paint.shader = PLANET
	for key: String in MAPS:
		_paint.set_shader_parameter(key, load(MAPS[key]))
	var height: Image = load(HEIGHT)
	height.generate_mipmaps()
	_paint.set_shader_parameter("height_map", ImageTexture.create_from_image(height))
	var craters := PackedVector4Array()
	for crater: Vector3 in CRATERS:
		var way := Sites.direction(Vector2(crater.x, crater.y))
		craters.append(Vector4(way.x, way.y, way.z, deg_to_rad(crater.z)))
	_paint.set_shader_parameter("craters", craters)
	var sheet := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	sheet.mesh = quad
	sheet.material_override = _paint
	sheet.extra_cull_margin = 16384.0
	add_child(sheet)
	_camera.fov = FOV
	_camera.near = 0.01
	add_child(_camera)
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = Color.BLACK
	air.tonemap_mode = Environment.TONE_MAPPER_ACES
	air.tonemap_exposure = 0.62
	air.glow_enabled = true
	air.glow_intensity = 0.35
	air.glow_bloom = 0.0
	air.glow_hdr_threshold = 1.1
	air.adjustment_enabled = true
	air.adjustment_contrast = 1.05
	air.adjustment_saturation = 1.05
	var world := WorldEnvironment.new()
	world.environment = air
	add_child(world)


func _build_interface() -> void:
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(_veil(Vector2(0.0, 0.0), Vector2(0.42, 0.42)))
	layer.add_child(_veil(Vector2(0.0, 1.0), Vector2(0.55, 0.55)))
	layer.add_child(_markers)
	layer.add_child(_card)
	_card.theme = THEME
	_card.chosen.connect(_confirm)
	var title := Caption.new()
	title.position = Vector2(300.0, 40.0)
	title.add_line(_words("Où naître ?", 44, &"ScreenTitle"))
	title.add_line(_words("La Terre, vers l'an 6200", 21, &"CardTitle"))
	layer.add_child(title)
	title.set_density(0.42)
	title.set_dark(true)
	var help := "Glisser ou stick : tourner     Molette ou gâchettes : approcher"
	help += "     ◄ ► : site suivant     N ou Y : jour et nuit"
	var foot := Caption.new()
	foot.add_line(_words(help, 17, &"Small"))
	foot.anchor_left = 0.5
	foot.anchor_right = 0.5
	foot.anchor_top = 1.0
	foot.anchor_bottom = 1.0
	foot.offset_top = -92.0
	foot.offset_bottom = -92.0
	layer.add_child(foot)
	foot.set_density(0.42)
	foot.set_dark(true)


## Ombre très douce dans un coin : le texte reste lisible devant les nuages.
func _veil(corner: Vector2, reach: Vector2) -> TextureRect:
	var fade := Gradient.new()
	fade.set_color(0, Color(0.0, 0.01, 0.03, 0.62))
	fade.set_color(1, Color(0.0, 0.01, 0.03, 0.0))
	fade.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	var paint := GradientTexture2D.new()
	paint.gradient = fade
	paint.fill = GradientTexture2D.FILL_RADIAL
	paint.fill_from = corner
	paint.fill_to = Vector2(corner.x + reach.x, corner.y)
	var made := TextureRect.new()
	made.texture = paint
	made.set_anchors_preset(Control.PRESET_FULL_RECT)
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


## Une ligne de légende, que la vésicule (`ui/caption.gd`) centre et encre.
func _words(words: String, tall: int, kind: StringName) -> Label:
	var made := Label.new()
	made.text = words
	made.theme_type_variation = kind
	made.add_theme_font_size_override("font_size", tall)
	return made


func _read_options() -> void:
	if _options.has("night"):
		_dusk_goal = 1.0
	if _options.get("site", "") == String(Place.HIDDEN):
		_dusk_goal = 1.0
		_dusk = 1.0
		_pick_hidden()
	for i in Sites.ALL.size():
		if String(Sites.ALL[i]["id"]) == _options.get("site", ""):
			_pick(i)
	if _goal.is_finite():
		_look = _goal
		_far = _far_goal
		_slide = 1.0
	if _options.has("at"):
		var pair: PackedStringArray = _options["at"].split(",")
		_look = Vector2(float(pair[0]), float(pair[1]))
		_goal = Vector2.INF
	if _options.has("far"):
		_far = float(_options["far"])
		_far_goal = _far
	_dusk = _dusk_goal


func _read_sticks(delta: float) -> void:
	var stick := Vector2(
		Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)
	)
	if stick.length() > DEAD_ZONE:
		_goal = Vector2.INF
		var pace := 26.0 * (_far - 0.9)
		_spin = _spin.lerp(Vector2(stick.x, -stick.y) * pace, 1.0 - exp(-delta * 8.0))
	var closer := Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT)
	var away := Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT)
	if absf(closer - away) > 0.05:
		_zoom(exp((away - closer) * delta * 1.4))


func _glide(delta: float) -> void:
	if _goal.is_finite():
		var ease_in := 1.0 - exp(-delta * 4.0)
		var gap := Vector2(wrapf(_goal.x - _look.x, -180.0, 180.0), _goal.y - _look.y)
		_look += gap * ease_in
		_spin = Vector2.ZERO
	elif not _dragging:
		_look += _spin * delta
		_spin *= exp(-delta * 3.2)
	_look = Vector2(wrapf(_look.x, -180.0, 180.0), clampf(_look.y, -86.0, 86.0))
	_far = lerpf(_far, _far_goal, 1.0 - exp(-delta * 5.0))
	_slide = lerpf(_slide, 1.0 if _picked >= 0 else 0.0, 1.0 - exp(-delta * 5.0))
	_dusk = lerpf(_dusk, _dusk_goal, 1.0 - exp(-delta * 2.0))


func _turned() -> Basis:
	var level := Basis(Vector3.UP, -PI * 0.5 - deg_to_rad(_look.x))
	return Basis(Vector3.RIGHT, deg_to_rad(_look.y)) * level


func _aim() -> void:
	# Le globe se décale quand une fiche occupe la droite de l'écran.
	_camera.position = Vector3(0.17 * _slide * (_far - 0.6), 0.0, _far)
	var angle := _dusk * PI
	var side := SUN_DAY.normalized()
	var other := SUN_NIGHT.normalized()
	var between := side.angle_to(other)
	var sun := side.slerp(other, angle / PI) if between < PI - 0.01 else side
	_paint.set_shader_parameter("sun_dir", sun)
	_paint.set_shader_parameter("to_planet", _turned().transposed())
	_paint.set_shader_parameter("clock", _clock)


func _place_markers(delta: float) -> void:
	var turned := _turned()
	var spots := PackedVector2Array()
	var facing := PackedFloat32Array()
	for site: Dictionary in Sites.ALL:
		var at := turned * Sites.direction(site["at"])
		spots.append(_camera.unproject_position(at))
		var toward := at.dot((_camera.position - at).normalized())
		facing.append(smoothstep(0.05, 0.22, toward))
	_markers.place(spots, facing, delta)


func _hover(index: int) -> void:
	var shown := index if index >= 0 else _picked
	if shown == _markers.active:
		return
	_markers.active = shown
	if shown < 0:
		_card.close()
	else:
		_card.fill(Sites.ALL[shown])
		_card.present(false)


## Le lac trop rond : rien ne le signale, il ne luit que la nuit, vu de près.
func _glows_under(point: Vector2) -> bool:
	if _dusk < 0.6 or _far > 3.0:
		return false
	var at := _turned() * Sites.direction(Vector2(CRATERS[0].x, CRATERS[0].y))
	if at.dot((_camera.position - at).normalized()) < 0.15:
		return false
	return _camera.unproject_position(at).distance_to(point) < 24.0


func _pick_hidden() -> void:
	_release()
	_hidden = true
	_goal = Vector2(CRATERS[0].x, CRATERS[0].y)
	_far_goal = minf(_far_goal, CLOSE)
	_card.fill({
		"name": "Sans nom", "place": "Eau claire. Rien d'autre à signaler.", "temperature": "—",
		"salt": 0, "light": 0, "level": "—",
	})
	_card.present(true)


func _pick(index: int) -> void:
	_hidden = false
	if index < 0:
		_release()
		return
	_picked = index
	_goal = Sites.ALL[index]["at"]
	_goal.y = clampf(_goal.y, -80.0, 80.0)
	_far_goal = minf(_far_goal, CLOSE)
	_markers.active = index
	_card.fill(Sites.ALL[index])
	_card.present(true)


func _release() -> void:
	_hidden = false
	_picked = -1
	_markers.active = -1
	_goal = Vector2.INF
	_far_goal = HOME
	_card.close()


## Passe au site voisin, d'ouest en est.
func _step(way: int) -> void:
	var order := range(Sites.ALL.size())
	order.sort_custom(func(a: int, b: int) -> bool: return _east(a) < _east(b))
	if _picked >= 0:
		_pick(order[posmod(order.find(_picked) + way, order.size())])
		return
	var nearest: int = order[0]
	for index: int in order:
		if (
			absf(wrapf(_east(index) - _look.x, -180.0, 180.0))
			< absf(wrapf(_east(nearest) - _look.x, -180.0, 180.0))
		):
			nearest = index
	_pick(nearest)


func _east(index: int) -> float:
	return Sites.ALL[index]["at"].x


func _zoom(factor: float) -> void:
	_far_goal = clampf(_far_goal * factor, NEAR, FAR)


func _confirm() -> void:
	if _hidden:
		last_chosen = Place.HIDDEN
		site_chosen.emit(Place.HIDDEN)
		print("GLOBE: site %s" % Place.HIDDEN)
		return
	if _markers.active >= 0:
		last_chosen = Sites.ALL[_markers.active]["id"]
		site_chosen.emit(Sites.ALL[_markers.active]["id"])
		print("GLOBE: site %s" % Sites.ALL[_markers.active]["id"])


func _pad(event: InputEvent, button: JoyButton) -> bool:
	return event is InputEventJoypadButton and event.pressed and event.button_index == button


func _key(event: InputEventKey, key: Key) -> bool:
	return event.pressed and not event.echo and event.keycode == key
