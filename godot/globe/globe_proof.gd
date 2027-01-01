extends Node3D
## Choix du lieu de naissance : la planète de la partie, tirée de sa graine, que l'on fait tourner.
## Souris : glisser, molette, clic sur un repère. Manette : stick gauche, gâchettes,
## croix ou LB/RB pour passer d'un site à l'autre, A pour valider, Y pour la nuit.
## Clavier : flèches, Entrée, N, Échap. Échap ou B referme la fiche d'un lieu ; sans fiche, on
## renonce (`cancelled`).
## La planète se calcule en 8 à 17 s, une minute sur machine chargée : `is_planet_ready()`, puis
## le signal `planet_ready`.
## Arguments après `--` : `--seed=`, `--site=<id>`, `--night`, `--at=lon,lat`, `--far=2.6`.

signal site_chosen(id: StringName)
## Le joueur ne veut plus choisir : retour d'où il vient.
signal cancelled
## L'attente est finie. Part toujours, même si la planète n'a pas pu se faire (`has_planet`).
signal planet_ready

const Membrane := preload("res://ui/membrane.gd")
const Sites := preload("res://globe/sites.gd")
const Place := preload("res://landscape/place.gd")
const Caption := preload("res://ui/caption.gd")
const SiteCard := preload("res://globe/site_card.gd")
const SiteMarkers := preload("res://globe/site_markers.gd")
const PlanetView := preload("res://satellite/planet_view.gd")
const Orbit := preload("res://satellite/orbit.gd")
const Weather := preload("res://globe/weather.gd")
const PlanetStage := preload("res://opening/planet_stage.gd")
const PlanetSound := preload("res://audio/ambience/planet_sound.gd")
const THEME := preload("res://ui/membrane_theme.tres")
const CARD_MARGIN := 110.0
const FOV := 32.0
const NEAR := 1.55
const FAR := 5.5
const HOME := 4.25
const CLOSE := 2.15
const DEAD_ZONE := 0.18
const SUN_DAY := Vector3(-0.50, 0.34, 0.80)
const SUN_NIGHT := Vector3(0.80, 0.22, -0.72)
const CLOUDS := 0.45
## Les nuages rasent les sommets écrasés : plus haut, ils se détacheraient du bord.
const CLOUD_HIGH := 260.0
## Les nuages vont et viennent : de combien (m), et à quel rythme (rad/s).
const DRIFT := Vector2(700.0, 0.025)
## Un repère s'efface sous un verre de l'écran, sur cette largeur (pixels).
const VEILED := 26.0
## Exposition de jour et de nuit : la planète s'éclaire plus que dans le satellite.
const FILM := Vector2(2.7, 1.75)
const STARS := 2.6
## Rayon de la lueur du lieu caché, en mètres.
const GLOW := 70.0
## Passé ce délai, on n'attend plus la planète (s).
const PATIENCE := 240.0
const NO_SEED := -1

## Le dernier lieu confirmé : l'ouverture le lit quand la partie n'a pas de rang à lui donner.
static var last_chosen: StringName = &""

## Graine de la partie, à poser avant `add_child`. Sinon `--seed=`, sinon 1.
var world_seed := NO_SEED

var _hidden := false
## L'écran est quitté sans planète : il attend, caché, la fin de ses calculs.
var _gone := false
## Un lieu est confirmé : la planète passe au film d'ouverture.
var _sent := false
var _view := PlanetView.new()
var _since := Time.get_ticks_msec()
var _weather := Weather.new()
var _sound := PlanetSound.new()
var _done := false
var _drawn := false
## Lieux de naissance de cette planète : `at` (m, monde), `lonlat` et `temperature`, par `id`.
var _homes := {}
var _wait := Caption.new()
var _foot := Caption.new()
var _title := Caption.new()
var _shade := ColorRect.new()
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
	if world_seed == NO_SEED:
		world_seed = int(_options.get("seed", 1))
	_build_interface()
	_view.fov = FOV
	_view.floor_pace = 0.0
	_view.clouds = CLOUDS
	_view.cloud_high = CLOUD_HIGH
	_view.star_gain = STARS
	_view.glow_size = GLOW
	add_child(_view)
	add_child(_sound)
	if not _view.open(world_seed):
		_give_up.call_deferred()


## La planète est là, ou l'attente est finie.
func is_planet_ready() -> bool:
	return _done


## Faux tant qu'elle n'est pas là, et pour toujours si l'attente a fini sans elle.
func has_planet() -> bool:
	return _drawn


## L'écran s'en va sans sa planète. Ses calculs tournent peut-être encore : les attendre ici figerait
## le jeu. Il reste donc dans l'arbre, caché et sourd, et se libère quand ils ont fini.
func let_go() -> void:
	_gone = true
	hide()
	set_process_input(false)
	set_process_unhandled_input(false)
	_view.camera.clear_current()
	for part in find_children("*", "WorldEnvironment", true, false):
		part.queue_free()
	for part in get_children():
		if part is CanvasLayer:
			part.hide()


func _process(delta: float) -> void:
	if _gone:
		if _weather.done() and _view.data.is_idle():
			queue_free()
		return
	_clock += delta
	if not _drawn:
		_view.show_stars(delta)
		_wait.modulate.a = 0.72 + 0.28 * sin(_clock * 2.4)
	if not _done:
		var there := _view.read()
		if not _weather.started() and _view.data.has_climate():
			_start_weather()
		if there and _weather.done():
			_reveal()
		elif Time.get_ticks_msec() - _since > PATIENCE * 1000.0:
			_give_up()
		return
	_read_sticks(delta)
	_glide(delta)
	if _drawn:
		_aim()
		_view.show_planet(delta)
		_place_markers(delta)
		# Lieu confirmé : on ne l'appelle plus, il se tait avant que l'écran s'en aille.
		if not _sent:
			_sound.watch(_view, _named_spot())
	var room := get_viewport().get_visible_rect().size
	_card.position = Vector2(room.x - _card.size.x - CARD_MARGIN, (room.y - _card.size.y) * 0.5)
	Membrane.advance(_clock, _look * 4.0)


func _exit_tree() -> void:
	_weather.stop()
	if _sent and _drawn:
		# Une seule planète, du choix du lieu à la cellule.
		remove_child(_view)
		PlanetStage.hand(_view, world_seed, get_tree().root)


func _start_weather() -> void:
	var homes := PackedVector2Array()
	for home: Dictionary in _view.data.map.call("birthplaces"):
		homes.append(home["lonlat"])
	_weather.start(world_seed, _view.data.climate, _view.data.ground_kind, homes)


## La planète est calculée : on pose les lieux, puis elle sort de l'ombre.
func _reveal() -> void:
	for home: Dictionary in _view.data.map.call("birthplaces"):
		var at := Vector2(home["at"]) / 1000.0
		_homes[home["id"]] = {
			"at": at, "lonlat": home["lonlat"],
			"temperature": "environ %d °C" % roundi(_view.data.celsius(at.x, at.y)),
		}
	for id: StringName in Sites.ALL.map(_id_of) + [Place.HIDDEN]:
		if not _homes.has(id):
			push_error("GLOBE: birthplace missing: " + id)
			_homes[id] = {"at": Vector2.ZERO, "lonlat": Vector2(-180.0, 90.0), "temperature": "—"}
	_view.cloud_map = _weather.picture
	_view.glow_spot = _homes[Place.HIDDEN]["at"]
	_look = _middle()
	_drawn = true
	_read_options()
	_aim()
	_shade.color.a = 1.0
	create_tween().tween_property(_shade, "color:a", 0.0, 1.4)
	_foot.show()
	_wait.hide()
	_announce()


## Pas de planète : le jeu revient au menu (`game.gd`). Lancé seul, l'écran garde ses fiches, et les
## flèches y mènent.
func _give_up() -> void:
	push_error("GLOBE: the planet of seed %d never came" % world_seed)
	for i in Sites.ALL.size():
		_homes[_id_of(Sites.ALL[i])] = {
			"at": Vector2.ZERO, "lonlat": Vector2(-160.0 + 40.0 * i, 0.0), "temperature": "—",
		}
	_wait.hide()
	_foot.show()
	_announce()


func _announce() -> void:
	_done = true
	print("GLOBE: planet of seed %d in %.1f s" % [world_seed, (Time.get_ticks_msec() - _since) / 1000.0])
	planet_ready.emit()


## Le côté de la planète où il y a le plus de lieux : c'est lui qu'on voit d'abord.
func _middle() -> Vector2:
	var sum := Vector3.ZERO
	for site: Dictionary in Sites.ALL:
		var spot: Vector2 = _homes[site["id"]]["lonlat"] * (PI / 180.0)
		sum += Vector3(cos(spot.y) * cos(spot.x), sin(spot.y), cos(spot.y) * sin(spot.x))
	sum = sum.normalized()
	return Vector2(rad_to_deg(atan2(sum.z, sum.x)), clampf(rad_to_deg(asin(sum.y)), -24.0, 24.0))


func _id_of(site: Dictionary) -> StringName:
	return site["id"]


func _input(event: InputEvent) -> void:
	if not _done:
		return
	# Le stick fait tourner le globe : il ne doit pas aussi déplacer le focus.
	if event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_left") or _pad(event, JOY_BUTTON_LEFT_SHOULDER):
		_step(-1)
	elif event.is_action_pressed("ui_right") or _pad(event, JOY_BUTTON_RIGHT_SHOULDER):
		_step(1)
	elif event.is_action_pressed("ui_cancel"):
		if _picked >= 0 or _hidden:
			_release()
		else:
			cancelled.emit()
	elif _pad(event, JOY_BUTTON_Y) or (event is InputEventKey and _key(event, KEY_N)):
		_dusk_goal = 1.0 - _dusk_goal
	else:
		return
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not _drawn:
		return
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


func _build_interface() -> void:
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
	var layer := CanvasLayer.new()
	add_child(layer)
	_shade.color = Color(0.0, 0.0, 0.0, 0.0)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_shade)
	layer.add_child(_veil(Vector2(0.0, 0.0), Vector2(0.42, 0.42)))
	layer.add_child(_veil(Vector2(0.0, 1.0), Vector2(0.55, 0.55)))
	layer.add_child(_markers)
	layer.add_child(_card)
	_card.theme = THEME
	_card.chosen.connect(_confirm)
	var title := _title
	title.position = Vector2(326.0, 40.0)
	title.add_line(_words("Où naître ?", 44, &"ScreenTitle"))
	title.add_line(_words("Une planète, longtemps après ses bâtisseurs", 21, &"CardTitle"))
	layer.add_child(title)
	title.set_density(0.42)
	title.set_dark(true)
	var help := "Glisser ou stick : tourner     Molette ou gâchettes : approcher"
	help += "     ◄ ► : site suivant     N ou Y : jour et nuit     Échap ou B : retour"
	_foot.add_line(_words(help, 17, &"Small"))
	_foot.anchor_left = 0.5
	_foot.anchor_right = 0.5
	_foot.anchor_top = 1.0
	_foot.anchor_bottom = 1.0
	_foot.offset_top = -92.0
	_foot.offset_bottom = -92.0
	layer.add_child(_foot)
	_foot.set_density(0.42)
	_foot.set_dark(true)
	_foot.hide()
	_wait.add_line(_words("La planète se forme…", 26, &"CardTitle"))
	_wait.anchor_left = 0.5
	_wait.anchor_right = 0.5
	_wait.anchor_top = 0.5
	_wait.anchor_bottom = 0.5
	layer.add_child(_wait)
	_wait.set_density(0.42)
	_wait.set_dark(true)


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


func _aim() -> void:
	var orbit := _view.orbit
	var spot: Vector2i = _view.data.map.call("place_mm", _look.x, _look.y)
	orbit.x = spot.x / 1000.0
	orbit.y = clampf(spot.y / 1000.0, Orbit.DEPTH * 0.004, Orbit.DEPTH * 0.996)
	orbit.high = (_far - 1.0) * Orbit.PLANET
	# Le globe se décale quand une fiche occupe la droite de l'écran.
	_view.aside = 0.17 * _slide * (_far - 0.6) * Orbit.PLANET
	var side := SUN_DAY.normalized()
	_view.sun_from_eye = side.slerp(SUN_NIGHT.normalized(), _dusk)
	_view.moon = _dusk
	_view.cloud_drift = DRIFT.x * sin(_clock * DRIFT.y)
	_view.film_gain = lerpf(FILM.x, FILM.y, _dusk)
	# Le lieu caché ne luit que la nuit, vu de près, et bat lentement.
	var beat := 0.30 + 0.70 * pow(0.5 + 0.5 * sin(_clock * 0.45), 3.0)
	_view.glow_power = beat * _dusk * smoothstep(3.3, 2.7, _far)


## Le lieu dont la fiche est ouverte, ou `NOWHERE`.
func _named_spot() -> Vector2:
	if _hidden:
		return _homes[Place.HIDDEN]["at"]
	return _homes[Sites.ALL[_picked]["id"]]["at"] if _picked >= 0 else PlanetSound.NOWHERE


func _place_markers(delta: float) -> void:
	var spots := PackedVector2Array()
	var facing := PackedFloat32Array()
	for site: Dictionary in Sites.ALL:
		var at: Vector2 = _homes[site["id"]]["at"]
		var spot := _view.camera.unproject_position(_view.ground_spot(at))
		spots.append(spot)
		facing.append(_view.facing(at) * _clear_of(_foot, spot) * _clear_of(_title, spot))
	_markers.place(spots, facing, delta)


## 0 sous une légende de verre, 1 à l'écart : un repère coupé par son bord se lirait mal.
func _clear_of(caption: Caption, spot: Vector2) -> float:
	var glass: Rect2 = caption._card.get_global_rect()
	var away := spot - spot.clamp(glass.position, glass.end)
	return smoothstep(0.35, 1.0, away.length() / VEILED)


## La fiche d'un site, complétée par ce que dit la carte.
func _sheet(index: int) -> Dictionary:
	var site: Dictionary = Sites.ALL[index]
	return site.merged({"temperature": _homes[site["id"]]["temperature"]})


func _hover(index: int) -> void:
	var shown := index if index >= 0 else _picked
	if shown == _markers.active:
		return
	_markers.active = shown
	if shown < 0:
		_card.close()
	else:
		_card.fill(_sheet(shown))
		_card.present(false)


## Le lac trop rond : rien ne le signale, il ne luit que la nuit, vu de près.
func _glows_under(point: Vector2) -> bool:
	if _dusk < 0.6 or _far > 3.0:
		return false
	var at: Vector2 = _homes[Place.HIDDEN]["at"]
	if _view.facing(at) < 0.6:
		return false
	return _view.camera.unproject_position(_view.ground_spot(at)).distance_to(point) < 24.0


func _pick_hidden() -> void:
	_release()
	_hidden = true
	_goal = _homes[Place.HIDDEN]["lonlat"]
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
	_goal = _homes[Sites.ALL[index]["id"]]["lonlat"]
	_goal.y = clampf(_goal.y, -80.0, 80.0)
	_far_goal = minf(_far_goal, CLOSE)
	_markers.active = index
	_card.fill(_sheet(index))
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
	# Le pilote du jeu demande un site sans attendre la planète : sa demande est tenue.
	if not _done:
		await planet_ready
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
	return _homes[Sites.ALL[index]["id"]]["lonlat"].x


func _zoom(factor: float) -> void:
	_far_goal = clampf(_far_goal * factor, NEAR, FAR)


func _confirm() -> void:
	if not _done:
		await planet_ready
	_sent = _hidden or _markers.active >= 0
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
