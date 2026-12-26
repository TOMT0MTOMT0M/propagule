extends Node3D
## Le satellite, outil de studio : une caméra libre autour du monde, de la planète entière au sol.
## Rien n'est écrit dans une partie. Page : `docs/technique/satellite.md`.
##
## Arguments, après `--` : `--lat= --lon=` (degrés) ou `--x= --y=` (m du monde), `--alt=` (m au-dessus du
## sol), `--cap=`, `--inclinaison=`, `--heure=`, `--seed=`, `--nuages=` (0 à 1), `--size=1920x1080`,
## `--couvert=` (0 à 1 : houppiers dessinés, une teinte de forêt). Puis, au choix : `--out=<png>` ; `--serie=<dossier>` ; `--film=<dossier>` ; sinon à la main.

const Orbit := preload("res://satellite/orbit.gd")
const PlanetView := preload("res://satellite/planet_view.gd")
const Banner := preload("res://satellite/banner.gd")
const PlanetSound := preload("res://audio/ambience/planet_sound.gd")

const SERIES: Array[int] = [40000, 15000, 6000, 4000, 2000, 1000, 500, 200]
const FILM_SECONDS := 10.0
const FILM_RATE := 12.0
## Attente maximale d'une vue, en secondes.
const PATIENCE := 150.0

var _view := PlanetView.new()
var orbit := _view.orbit
var data := _view.data

var _options := {}
var _banner := Banner.new()
var _sound: PlanetSound
var _by_hand := true
## Vitesses qui s'éteignent d'elles-mêmes : est, sud (part de la hauteur par s), zoom (e par s), cap, angle.
var _slide := Vector2.ZERO
var _zoom := 0.0
var _turn := Vector2.ZERO
var _grabbed := false
var _turning := false


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_by_hand = not (_options.has("out") or _options.has("serie") or _options.has("film"))
	_view.clouds = clampf(float(_options.get("nuages", 0.5 if _by_hand else 0.0)), 0.0, 1.0)
	_view.fineness = float(_options.get("finesse", 1.0))
	_view.floor_pace = 6.0 if _by_hand else INF
	_open_window()
	add_child(_view)
	var crowns := clampf(float(_options.get("couvert", 1.0)), 0.0, 1.0)
	if not _view.open(int(_options.get("seed", 1)), crowns, int(_options.get("controle", 0))):
		get_tree().quit(1)
		return
	_place()
	if _by_hand:
		_sound = PlanetSound.new()
		add_child(_sound)
	if _by_hand or _options.has("bandeau"):
		_hang_banner()
	if not _by_hand:
		_work.call_deferred()


## L'outil n'a pas de chef d'orchestre pour fermer la banque de sons à sa place.
func _exit_tree() -> void:
	if _sound != null:
		PlanetSound.Bank.shutdown()


func _open_window() -> void:
	var window := get_window()
	window.title = "PROPAGULE - satellite"
	var size: PackedStringArray = str(_options.get("size", "1920x1080")).split("x")
	var wanted := Vector2i(int(size[0]), int(size[1]))
	if _by_hand:
		window.msaa_3d = Viewport.MSAA_2X
		return
	window.borderless = true
	window.size = wanted
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	# Une image se calcule au double de sa taille : les crêtes et les rivières fines n'ont pas d'escalier.
	window.scaling_3d_scale = 1.5 if _options.has("film") else 2.0


func _place() -> void:
	if _options.has("lat") or _options.has("lon"):
		var spot: Vector2i = data.map.call(
			"place_mm", float(_options.get("lon", 0.0)), float(_options.get("lat", 0.0))
		)
		orbit.x = spot.x / 1000.0
		orbit.y = spot.y / 1000.0
	orbit.x = float(_options.get("x", orbit.x))
	orbit.y = clampf(float(_options.get("y", orbit.y)), Orbit.DEPTH * 0.004, Orbit.DEPTH * 0.996)
	orbit.high = clampf(float(_options.get("alt", 40000.0)), Orbit.LOWEST, Orbit.HIGHEST)
	orbit.heading = float(_options.get("cap", 0.0))
	orbit.tilt = clampf(float(_options.get("inclinaison", 0.0)), 0.0, Orbit.MOST_TILT)
	orbit.hour = float(_options.get("heure", 11.0))


func _hang_banner() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(_banner)
	_banner.set_anchors_and_offsets_preset(
		Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 28
	)
	_banner.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_banner.tell("Le monde se calcule...", "")


func _process(delta: float) -> void:
	if not _view.read():
		return
	if _by_hand:
		_steer(delta)
	_view.show_planet(delta)
	if _sound != null:
		_sound.watch(_view)
	if _banner.is_inside_tree():
		_banner.tell(_where(), _command())


# --- À la main ---------------------------------------------------------------------------------


func _steer(delta: float) -> void:
	var push := Vector2(
		float(Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_LEFT)),
		float(Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_UP))
	)
	if push != Vector2.ZERO:
		_slide = _slide.lerp(push * 0.7, 1.0 - exp(-8.0 * delta))
	var climb := (
		float(Input.is_physical_key_pressed(KEY_PAGEUP))
		- float(Input.is_physical_key_pressed(KEY_PAGEDOWN))
	)
	if climb != 0.0:
		_zoom = lerpf(_zoom, climb * 1.3, 1.0 - exp(-8.0 * delta))
	var hours := float(Input.is_physical_key_pressed(KEY_P)) - float(Input.is_physical_key_pressed(KEY_O))
	orbit.hour = fposmod(orbit.hour + hours * delta * 2.0, 24.0)
	if not _grabbed:
		_glide(_slide * orbit.high * delta)
	_slide *= exp(-(0.0 if _grabbed else 5.0) * delta)
	orbit.high = clampf(orbit.high * exp(_zoom * delta), Orbit.LOWEST, Orbit.HIGHEST)
	_zoom *= exp(-4.5 * delta)
	orbit.heading = fposmod(orbit.heading + _turn.x * delta, 360.0)
	orbit.tilt = clampf(orbit.tilt + _turn.y * delta, 0.0, Orbit.MOST_TILT)
	_turn *= exp(-9.0 * delta)


## Déplace le point visé de `by` mètres dans le sens de l'image : droite, puis bas.
func _glide(by: Vector2) -> void:
	var turned := by.rotated(deg_to_rad(orbit.heading))
	orbit.move(turned.x, turned.y)


func _unhandled_input(event: InputEvent) -> void:
	if not _by_hand or not data.ready:
		return
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				_grabbed = event.pressed
				if event.pressed:
					_slide = Vector2.ZERO
			MOUSE_BUTTON_RIGHT:
				_turning = event.pressed
			MOUSE_BUTTON_WHEEL_UP when event.pressed:
				_zoom -= 1.1
			MOUSE_BUTTON_WHEEL_DOWN when event.pressed:
				_zoom += 1.1
	elif event is InputEventMouseMotion:
		var unit := 2.0 * tan(deg_to_rad(Orbit.FOV * 0.5)) / get_window().size.y
		if _grabbed:
			var by: Vector2 = -event.relative * unit
			by.y /= maxf(cos(deg_to_rad(orbit.tilt)), 0.35)
			_glide(by * orbit.high)
			var pace := maxf(get_process_delta_time(), 0.004)
			_slide = _slide.lerp((by / pace).limit_length(1.6), 0.3)
		elif _turning:
			_turn += Vector2(event.relative.x, -event.relative.y) * 1.6
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_H:
				_banner.visible = not _banner.visible
			KEY_N:
				_view.clouds = 0.0 if _view.clouds > 0.9 else snappedf(_view.clouds + 0.25, 0.25)
			KEY_HOME:
				orbit.heading = 0.0
				orbit.tilt = 0.0
			KEY_C:
				DisplayServer.clipboard_set(_command())
			KEY_ESCAPE:
				get_tree().quit()


func _where() -> String:
	var spot: Vector2 = data.map.call("lonlat", roundi(orbit.x * 1000.0), roundi(orbit.y * 1000.0))
	var tall := "%.1f km" % (orbit.high / 1000.0) if orbit.high >= 10000.0 else "%d m" % roundi(orbit.high)
	return (
		"%.3f° %s   %.3f° %s   %s au-dessus du sol   cap %d°   %02d h %02d"
		% [
			absf(spot.y), "N" if spot.y >= 0.0 else "S", absf(spot.x), "E" if spot.x >= 0.0 else "O",
			tall, roundi(orbit.heading) % 360, int(orbit.hour), int(fposmod(orbit.hour, 1.0) * 60.0)
		]
	)


func _command() -> String:
	var spot: Vector2 = data.map.call("lonlat", roundi(orbit.x * 1000.0), roundi(orbit.y * 1000.0))
	return (
		"bash scripts/satellite.sh --lat=%.5f --lon=%.5f --alt=%d --cap=%d --inclinaison=%d --heure=%.1f --seed=%s --nuages=%.2f --out=out/satellite.png"
		% [
			spot.y, spot.x, roundi(orbit.high), roundi(orbit.heading) % 360, roundi(orbit.tilt),
			orbit.hour, str(_options.get("seed", "1")), _view.clouds
		]
	)


# --- Images -----------------------------------------------------------------------------------


func _work() -> void:
	var good := true
	if _options.has("out"):
		good = await _shoot(str(_options["out"])) != null
	elif _options.has("serie"):
		for high in SERIES:
			orbit.high = high
			good = await _shoot("%s/%05d.png" % [_options["serie"], high]) != null and good
	else:
		good = await _film(str(_options["film"]))
	print("SATELLITE: %s" % ("DONE" if good else "FAILED"))
	get_tree().quit(0 if good else 1)


## Attend que tout soit là et que plus rien ne fonde, puis prend l'image.
func _shoot(path: String) -> Image:
	var since := Time.get_ticks_msec()
	var calm := 0
	while calm < 4:
		await get_tree().process_frame
		calm = calm + 1 if data.settled() else 0
		if Time.get_ticks_msec() - since > PATIENCE * 1000.0:
			push_error("SATELLITE: the view never settled")
			return null
	await RenderingServer.frame_post_draw
	var picture := get_window().get_texture().get_image()
	picture.convert(Image.FORMAT_RGB8)
	if picture.save_png(path) != OK:
		push_error("SATELLITE: cannot write " + path)
		return null
	print("SATELLITE: %d m in %.1f s" % [roundi(orbit.high), (Time.get_ticks_msec() - since) / 1000.0])
	return picture


## La descente. Entre deux images voisines, le même sol est comparé : le centre de la première, agrandi
## du rapport des altitudes, contre la seconde entière. Une rupture est un pic de cet écart.
func _film(folder: String) -> bool:
	var count := int(FILM_SECONDS * FILM_RATE)
	var before: Image = null
	var last := 0.0
	var gaps := PackedStringArray(["image,altitude_m,ecart_sur_255"])
	var sizes: Array[float] = []
	for k in count:
		orbit.high = 40000.0 * pow(200.0 / 40000.0, k / float(count - 1))
		var picture := await _shoot("%s/%03d.png" % [folder, k])
		if picture == null:
			return false
		if before != null:
			var part := Vector2(before.get_size()) * orbit.high / last
			var old := before.get_region(
				Rect2i(Vector2i((Vector2(before.get_size()) - part) * 0.5), Vector2i(part))
			)
			var gap := _gap(old, picture.duplicate())
			sizes.append(gap)
			gaps.append("%d,%.0f,%.3f" % [k, orbit.high, gap])
		before = picture
		last = orbit.high
	var file := FileAccess.open(folder + "/ecarts.csv", FileAccess.WRITE)
	file.store_string("\n".join(gaps) + "\n")
	file.close()
	var ranked := sizes.duplicate()
	ranked.sort()
	var worst: float = ranked[-1]
	print(
		"SATELLITE: film, ecart median %.2f, pire %.2f sur 255 (image %d)"
		% [ranked[ranked.size() / 2], worst, sizes.find(worst) + 1]
	)
	return true


func _gap(a: Image, b: Image) -> float:
	# Moyenne vraie de 16 × 9 cases : `resize` seul saute des pixels, et son bruit cachait la mesure.
	const SMALL := Vector2i(16, 9)
	var sum := 0.0
	for one: Image in [a, b]:
		one.convert(Image.FORMAT_RGBF)
		one.resize(SMALL.x * 64, SMALL.y * 64, Image.INTERPOLATE_BILINEAR)
		for _k in 6:
			one.shrink_x2()
	for j in SMALL.y:
		for i in SMALL.x:
			var c := a.get_pixel(i, j) - b.get_pixel(i, j)
			sum += (absf(c.r) + absf(c.g) + absf(c.b)) / 3.0
	return sum / (SMALL.x * SMALL.y) * 255.0
