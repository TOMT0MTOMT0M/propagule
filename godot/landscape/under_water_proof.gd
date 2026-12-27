extends SceneTree
## Preuve de `under_water.gd` (spec 032, étape 2 bis : B1, B2, B4, B5, B8, B9), sur un trajet écrit, sans
## fenêtre ni pont :
##   godot --headless --path godot --script res://landscape/under_water_proof.gd
## Verdict : « UNDER-WATER: PASS » ou « UNDER-WATER: FAIL ».
##
## Images, dans le jeu, par de vraies touches (carte graphique, jeton de fenêtre) :
##   godot --path godot --fixed-fps 60 --resolution 1920x1080 --script res://landscape/under_water_proof.gd
##     -- --dive=<dossier> --quality=2 --series=<qualité>:<lieu>:<heures>:<profondeurs>:<regards>:<options>[/…]
## Lieu : `x,y`, `sea` ou `beach` (la mer la plus proche du départ de la partie, toujours la même).
## Options : `pair`, chaque vue aussi sans l'effet, au même instant ; `cross`, les images autour de la sortie
## puis de l'entrée ; `swim`, le corps à la surface ; `skim`, l'œil juste sous elle, de dos puis de côté ; `bare`, chaque vue aussi sans
## les grains ; `stroke`, trois images de suite en nageant, puis au sec. Ex. : 2:10900,14500:0.5,2.3:1,3:0,0.4:pair+cross

const UnderWater := preload("under_water.gd")
const TICK := 1.0 / 60.0
const LEVEL := 12.0
## En regard droit, le haut de l'image est au moins tant de fois plus clair que le bas.
const CLEARER := 1.25


## Ce que `under_water.gd` lit du paysage.
class Land:
	extends Node3D
	var _environment := Environment.new()
	var _sun := DirectionalLight3D.new()
	var _grade := Grade.new()
	var _profile := {"fog": true}


class Grade:
	extends CanvasLayer
	var cloud := 0.0
	var _paint := ShaderMaterial.new()
	var _optics := Optics.new()


class Optics:
	var sun_at := Vector2.ZERO


## La vie d'essai, propre à ce lancement : deux prises de front ne se marchent pas dessus.
var _record := "user://essai-sous-l-eau-%d.sav.monde" % OS.get_process_id()
var _failed := 0
var _land: Land
var _under: UnderWater
var _eye: Camera3D
var _lake := ShaderMaterial.new()
var _sea := ShaderMaterial.new()
var _tops: Array[Shader] = []
## La météo et l'heure du moment, comme les écrivent `_on_weather` et `day_light.gd`.
var _weather := {"fog_density": 0.0004, "fog_light_color": Color(0.6, 0.7, 0.8)}
var _sun_power := 4.4
var _air_power := 0.55

var _options := {}
var _world: Node3D
var _depth := 0.0
var _look := 0.0
## Hauteur du corps à tenir (m), ou INF : c'est l'œil qu'on place.
var _held := INF
var _hour := 0.5
var _place := Vector2.ZERO
var _heading := 0.0
var _sea_at := Vector2.INF
var _born := Vector2.ZERO
## Tour de la vue autour du corps (rad), ou INF : on n'y touche pas.
var _turn := INF
var _to_shore := Vector2.ZERO
var _keys := {}


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_run.call_deferred()


func _run() -> void:
	if _options.has("dive"):
		await _dive()
	else:
		_build()
		_sheets_read()
		_trip()
		_waters()
		_weather_below()
		_jump_away()
		_night()
		_grains()
		_off()
	print("UNDER-WATER: %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(0 if _failed == 0 else 1)


func _expect(good: bool, what: String) -> void:
	print("  %s : %s" % ["ok" if good else "RATÉ", what])
	if not good:
		_failed += 1


# --- Le trajet écrit ---


func _build() -> void:
	_land = Land.new()
	root.add_child(_land)
	_land.add_child(_land._sun)
	_land.add_child(_land._grade)
	var air := _land._environment
	air.fog_enabled = true
	air.fog_aerial_perspective = 0.82
	air.fog_sky_affect = 0.0
	air.volumetric_fog_enabled = true
	_eye = Camera3D.new()
	_land.add_child(_eye)
	_lake.shader = load("res://world/shaders/open_lake.gdshader")
	_sea.shader = load("res://world/shaders/open_sea.gdshader")
	_tops = [_sea.shader, _lake.shader]
	_under = UnderWater.new()
	_under.setup(_land, [_sea, _lake], _level_at, _kind_at)
	_land.add_child(_under)
	_write_weather()


## Un lac perché de x = 0 à 100, à 12 m ; la mer au-delà de 200, à 0 ; du sol sec entre les deux.
func _level_at(at: Vector2) -> float:
	if at.x >= 0.0 and at.x < 100.0:
		return LEVEL
	return 0.0 if at.x > 200.0 else -INF


func _kind_at(at: Vector2) -> int:
	if at.x > 200.0:
		return UnderWater.Water.SEA
	return UnderWater.Water.POOL if at.x > 50.0 else UnderWater.Water.LAKE


func _write_weather() -> void:
	for key: String in _weather:
		_land._environment.set(key, _weather[key])


## Une image du jeu : l'heure écrit, puis l'œil, puis l'eau, puis les passes d'image.
func _frame(eye: Vector3, night := 0.0, away := 4.0) -> void:
	_land._sun.light_energy = _sun_power
	_land._environment.fog_light_energy = _air_power
	_eye.position = eye
	_under.follow(_eye, eye + Vector3(0.0, 0.0, -away), TICK, night)
	_land._environment.fog_sun_scatter = 0.04
	if _under.is_processing():
		_under._process(TICK)


## Les nappes d'en dessous se lisent : une faute d'écriture sortirait ici en `SHADER ERROR`.
func _sheets_read() -> void:
	for path: String in ["res://world/shaders/open_lake.gdshader", "res://world/shaders/open_sea.gdshader"]:
		var below := UnderWater.from_below(load(path))
		var names := below.get_shader_uniform_list().map(func(one: Dictionary) -> String: return one.name)
		_expect("under_ball" in names, "la variante de %s se lit (%d réglages)" % [path.get_file(), names.size()])


func _is_dry() -> bool:
	var air := _land._environment
	var near := func(a: float, b: float) -> bool: return is_equal_approx(a, b)
	return (
		not _under.under
		and not _under._layer.visible
		and not _under._motes.visible
		and _sea.shader == _tops[0]
		and _lake.shader == _tops[1]
		and near.call(air.fog_density, _weather.fog_density)
		and air.fog_light_color.is_equal_approx(_weather.fog_light_color)
		and near.call(air.fog_light_energy, _air_power)
		and near.call(air.fog_aerial_perspective, 0.82)
		and near.call(air.fog_sky_affect, 0.0)
		and near.call(air.fog_sun_scatter, 0.04)
		and air.volumetric_fog_enabled == _land._profile.fog
		and near.call(_land._sun.light_energy, _sun_power)
		and near.call(_land._sun.light_specular, 1.0)
	)


func _is_wet() -> bool:
	var air := _land._environment
	return (
		_under.under
		and _under._layer.visible
		and _under._motes.visible
		and _sea.shader != _tops[0]
		and _lake.shader != _tops[1]
		and air.fog_density > 0.05
		and air.fog_sky_affect == 1.0
		and air.fog_sun_scatter == 0.0
		and not air.volumetric_fog_enabled
		and _land._sun.light_specular == 0.0
	)


func _trip() -> void:
	_frame(Vector3(10.0, LEVEL + 0.13, 0.0))
	_expect(_is_dry(), "B8, au sec : rien n'est écrit")
	_frame(Vector3(10.0, LEVEL - 0.13, 0.0))
	_expect(_is_wet(), "B1, l'œil passe : tout est là dans la même image")
	var before := INF
	var darker := true
	var told: Array[float] = []
	for depth: float in [1.0, 3.0, 5.0]:
		_frame(Vector3(10.0, LEVEL - depth, 0.0))
		var power := _land._environment.fog_light_energy / UnderWater.GLOW
		darker = darker and power < before
		darker = darker and is_equal_approx(_land._sun.light_energy, _sun_power * maxf(exp(-0.24 * depth), 0.35))
		told.append(snappedf(power, 0.01))
		before = power
	_expect(darker, "B5, voile et soleil baissent avec la profondeur %s" % [told])
	_frame(Vector3(10.0, LEVEL - 30.0, 0.0))
	_expect(is_equal_approx(_land._environment.fog_light_energy, UnderWater.GLOW * 0.35), "B5, jamais sous 0,35 le jour")
	var kept := exp(-_land._environment.fog_density * 4.0)
	_expect(kept >= 0.548, "B3, à 4 m le corps garde %.0f %% de son contraste" % (kept * 100.0))
	_frame(Vector3(10.0, LEVEL - 1.0, 0.0), 0.0, 9.0)
	kept = exp(-_land._environment.fog_density * 9.0)
	_expect(kept >= 0.548, "B3, caméra reculée d'un coup à 9 m : %.0f %%" % (kept * 100.0))
	_frame(Vector3(10.0, LEVEL + 0.13, 0.0))
	_expect(_is_dry(), "B9, sorti : tout est rendu dans la même image")
	for i in 4:
		_frame(Vector3(10.0, LEVEL + 1.0, 0.0))
	var idle := not _under.is_processing()
	var blended := is_equal_approx(_land._environment.volumetric_fog_temporal_reprojection_amount, 0.9)
	_expect(idle and blended, "B8, quelques images plus tard : plus aucun calcul, la brume a repris son mélange")
	_frame(Vector3(150.0, -3.0, 0.0))
	_expect(_is_dry(), "B2, sous le niveau de la mer mais sur du sol : rien")


func _waters() -> void:
	_frame(Vector3(49.0, LEVEL - 1.0, 0.0), 0.0, 1.0)
	var before := _land._environment.fog_density
	var leap := 0.0
	for i in 240:
		_frame(Vector3(51.0, LEVEL - 1.0, 0.0), 0.0, 1.0)
		leap = maxf(leap, absf(_land._environment.fog_density - before))
		before = _land._environment.fog_density
	var there := absf(before - UnderWater.DENSITY[UnderWater.Water.POOL]) < 0.005
	_expect(there and leap < 0.01, "B4, du lac à la vasque sans saut (%.4f au plus par image)" % leap)
	_frame(Vector3(300.0, 1.0, 0.0))
	_frame(Vector3(300.0, -1.0, 0.0))
	var sea: Color = UnderWater.VEIL[UnderWater.Water.SEA]
	_expect(_land._environment.fog_light_color.is_equal_approx(sea), "B4, la mer a sa couleur dès l'entrée")
	_frame(Vector3(300.0, 1.0, 0.0))
	_expect(_is_dry(), "B9, sorti de la mer")


func _weather_below() -> void:
	_frame(Vector3(10.0, LEVEL - 2.0, 0.0))
	_weather = {"fog_density": 0.0032, "fog_light_color": Color(0.3, 0.32, 0.35)}
	_write_weather()
	_sun_power = 0.9
	_air_power = 0.2
	# Le joueur baisse aussi son réglage : la brume volumétrique s'en va.
	_land._profile.fog = false
	_land._environment.volumetric_fog_enabled = false
	_frame(Vector3(10.0, LEVEL - 2.0, 0.0))
	_expect(_is_wet(), "B9, l'orage pendant la plongée ne perce pas le voile")
	for i in 30:
		_frame(Vector3(10.0, LEVEL - 2.0, 0.0))
	_frame(Vector3(10.0, LEVEL + 1.0, 0.0))
	_expect(_is_dry(), "B9, on ressort sous l'orage, au réglage baissé")
	_land._profile.fog = true
	_land._environment.volumetric_fog_enabled = true


func _jump_away() -> void:
	_frame(Vector3(10.0, LEVEL - 2.0, 0.0))
	_under.clear()
	_land._sun.light_energy = _sun_power
	_land._environment.fog_sun_scatter = 0.04
	_expect(_is_dry(), "B9, voyage ou mort sous l'eau : tout est rendu avant que la vue saute")
	_under.clear()
	_expect(_is_dry(), "rendre deux fois ne change rien")


func _night() -> void:
	_frame(Vector3(10.0, LEVEL - 1.0, 0.0), 1.0)
	var power := _land._environment.fog_light_energy / UnderWater.GLOW
	_expect(power > 0.15 and power < 0.25, "B5, la nuit le voile garde %.2f de sa clarté" % power)
	for sea: bool in [false, true]:
		_frame(Vector3(10.0, LEVEL + 1.0, 0.0), 0.0)
		for night: float in [0.0, 1.0]:
			var told: Array[float] = []
			for depth: float in [1.0, 3.0, 5.0]:
				told.append(snappedf(_above_below(depth, night, sea), 0.01))
			var least: float = told.min()
			var when := ("en mer" if sea else "au lac") + (" la nuit" if night > 0.5 else " le jour")
			_expect(least >= CLEARER, "B3, %s, le haut est plus clair que le bas : %s fois" % [when, told])
	_frame(Vector3(10.0, LEVEL + 1.0, 0.0), 0.0)


## Clarté du haut sur celle du bas, en regard droit, à un quart de radian de l'horizon, d'après l'air
## calculé. En haut, le voile seul ; en bas, le fond à 5 m sous le voile. Ce que renvoie le fond, sans
## traînée de soleil et à fleur d'eau, est déduit des images du 26/12 : le pré du lac, puis le sable de la
## mer, chacun de jour et de nuit. La lune éclaire bien moins que le soleil : une seule valeur ne va pas.
func _above_below(depth: float, night: float, sea: bool) -> float:
	const MEADOW := Vector2(0.255, 0.069)
	const SAND := Vector2(0.21, 0.068)
	const RAY := 5.0
	const SCREEN := 0.71
	_frame(Vector3(300.0, -depth, 0.0) if sea else Vector3(10.0, LEVEL - depth, 0.0), night, 4.5)
	var air := _land._environment
	var veil := air.fog_light_color.srgb_to_linear().get_luminance() * air.fog_light_energy
	var kept := exp(-air.fog_density * RAY)
	var bed := SAND if sea else MEADOW
	var ground := lerpf(bed.x, bed.y, night) * _land._sun.light_energy / _sun_power
	var bottom := (1.0 - kept) * veil + kept * ground
	var lift: Vector2 = _under._lens.get_shader_parameter("lift")
	var by := func(way: float) -> float: return lerpf(lift.x, lift.y, smoothstep(-0.55, 0.55, way))
	return pow(veil / bottom, SCREEN) * by.call(0.25) / by.call(-0.25)


## Les grains : plus rares en mer, moitié moins en « bas », pâles la nuit, et les mêmes après un recentrage.
func _grains() -> void:
	var motes := _under._motes
	var count := func() -> int: return motes.multimesh.visible_instance_count
	var color := func() -> Vector3: return motes._matter.get_shader_parameter("color")
	_frame(Vector3(10.0, LEVEL - 1.0, 0.0))
	var lake: int = count.call()
	var day: Vector3 = color.call()
	_expect(motes._matter.get_shader_parameter("pace") == Vector3.ZERO, "grains : aucune traînée en entrant")
	_frame(Vector3(10.0, LEVEL - 1.0, 2.0 * TICK))
	var pace: Vector3 = motes._matter.get_shader_parameter("pace")
	_expect(absf(pace.length() - 2.0) < 0.05, "grains : ils filent à la vitesse de l'œil (%.2f m/s pour 2)" % pace.length())
	_frame(Vector3(10.0, LEVEL - 1.0, 1536.0))
	_expect(motes._matter.get_shader_parameter("pace") == Vector3.ZERO, "grains : aucune traînée quand le monde se recentre")
	var wrapped := is_zero_approx(fmod(1536.0, motes.BOX)) and ("BOX = %.1f;" % motes.BOX) in motes.CODE
	_expect(wrapped, "grains : la boîte divise le pas du monde, le shader a la même")
	_frame(Vector3(10.0, LEVEL - 1.0, 0.0), 1.0)
	_expect((color.call() as Vector3).length() < 0.25 * day.length(), "grains : pâles la nuit")
	_land._profile = {"fog": true, "name": "bas"}
	_frame(Vector3(10.0, LEVEL - 1.0, 0.0))
	_expect(count.call() * 2 == lake, "grains : moitié moins en « bas » (%d pour %d)" % [count.call(), lake])
	_land._profile = {"fog": true}
	_frame(Vector3(10.0, LEVEL + 1.0, 0.0))
	_expect(not motes.visible, "grains : rien au sec")
	_frame(Vector3(300.0, -1.0, 0.0))
	_expect(count.call() < lake / 2.0, "grains : plus rares en mer (%d pour %d)" % [count.call(), lake])
	_frame(Vector3(300.0, 1.0, 0.0))


func _off() -> void:
	_under.enabled = false
	_frame(Vector3(10.0, LEVEL - 2.0, 0.0))
	_expect(_is_dry(), "--under-water=off : l'image d'avant")
	_under.enabled = true


# --- Les images, dans le jeu ---


func _dive() -> void:
	var folder: String = _options["dive"]
	DirAccess.make_dir_recursive_absolute(folder)
	_new_life()
	# Chargé ici : la preuve sans fenêtre n'a pas besoin du pont.
	var open_world: GDScript = load("res://world/open_world.gd")
	open_world.launch = {"record": _record}
	change_scene_to_file("res://world/open_world.tscn")
	await _until(func() -> bool: return current_scene != null and current_scene.get("is_open") == true, 100.0)
	_world = current_scene
	print("UNDER-WATER: in the world after %d ms" % Time.get_ticks_msec())
	_world._life._sim.call("set_untouchable", true)
	_born = Vector2(_world.place_mm()) / 1000.0
	process_frame.connect(_steer)
	for told in str(_options.get("series", "2:10900,14500:0.5,2.3:1,3,5:0,0.4,-0.9:pair")).split("/"):
		await _series(folder, told.split(":"))
	process_frame.disconnect(_steer)
	_press("creature_crouch", false)
	_press("creature_jump", false)


## Une série : qualité, lieu, heures, profondeurs, regards, options.
func _series(folder: String, told: PackedStringArray) -> void:
	var quality := int(told[0])
	if quality != int(_world.land._quality):
		_world.land.set_quality(quality)
	var name_series := "q%d-%s" % [quality, told[1] if told[1] in ["sea", "beach"] else "lac"]
	_spot(told[1])
	for hour in told[2].split_floats(","):
		_hour = hour
		for depth in told[3].split_floats(","):
			_look = 0.0
			_depth = depth
			# Plonger fait avancer : on repart du même endroit, sinon le corps finit sur la rive.
			await _world.travel(_place, _heading)
			var good := await _settle(depth)
			var eye: Camera3D = _world.land.walker.camera
			print(
				"UNDER-WATER: %s, hour %.1f, eye %.2f m under (asked %.0f, %s), body %.1f m off, air %.2f, kind %d, fog %.3f"
				% [name_series, hour, _sunk(), depth, "ok" if good else "NOT REACHED",
				eye.global_position.distance_to(_world.player.global_position),
				_motor().lungs, _world._water_kind(_flat()), _world.land._environment.fog_density]
			)
			if not good:
				var m := _motor()
				print(
					"UNDER-WATER: no dive: bed %.2f, level %.2f, height %.2f, swimming %s, under %s, winded %s, crouch %s, awake %s, %d fps"
					% [_bed_at(_place), _sunk() + eye.global_position.y, m.height, m.swimming, m.under, m.winded,
					Input.is_action_pressed("creature_crouch"), _world.get("is_open"), Engine.get_frames_per_second()]
				)
			for look in told[4].split_floats(","):
				_look = look
				await _frames(45)
				var way: String = {0.0: "droit"}.get(look, "haut" if look > 0.0 else "fond")
				var title := "%s-h%.1f-%dm-%s" % [name_series, hour, roundi(depth), way]
				await _shot(folder, title)
				if look == 0.0:
					_measure(folder.path_join(title + ".jpg"), title)
				if "bare" in told[5]:
					_world._under._motes.layers = 0
					await _frames(20)
					await _shot(folder, title + "-sans")
					_world._under._motes.layers = 1
				if "pair" in told[5]:
					_world._under.enabled = false
					await _frames(25)
					await _shot(folder, title + "-avant")
					_world._under.enabled = true
		if "cross" in told[5]:
			await _world.travel(_place, _heading)
			await _cross(folder, "%s-h%.1f" % [name_series, hour])
		if "stroke" in told[5]:
			await _world.travel(_place, _heading)
			await _stroke(folder, "%s-h%.1f" % [name_series, hour])
		if "skim" in told[5]:
			await _world.travel(_place, _heading)
			await _skim(folder, "%s-h%.1f" % [name_series, hour])
		if "swim" in told[5]:
			await _world.travel(_place, _heading)
			await _swim(folder, "%s-h%.1f" % [name_series, hour])


## Le même contrôle de clarté sur l'image, hors de l'interface et du corps.
func _measure(path: String, title: String) -> void:
	var seen := Image.load_from_file(path)
	seen.convert(Image.FORMAT_L8)
	var size := Vector2(seen.get_size())
	var mean := func(top: float, down: float) -> float:
		var sum := 0.0
		var whole := seen.get_region(Rect2i(Vector2(0.21, top) * size, Vector2(0.62, down - top) * size))
		var data := whole.get_data()
		for i in range(0, data.size(), 7):
			sum += data[i]
		return sum / ceilf(data.size() / 7.0)
	var above: float = mean.call(0.14, 0.32)
	var below: float = mean.call(0.66, 0.80)
	_expect(above >= CLEARER * below, "B3 sur l'image %s : haut %.0f, bas %.0f, %.2f fois" % [title, above, below, above / below])


## L'œil à cette profondeur, et qui y reste ; la hauteur du corps est alors gardée pour les autres regards.
func _settle(depth: float) -> bool:
	_held = INF
	var calm := 0
	var since := Time.get_ticks_msec()
	while calm < 40:
		if Time.get_ticks_msec() - since > 14000:
			break
		await process_frame
		calm = calm + 1 if absf(_sunk() - depth) < 0.3 and _motor().under else 0
	_held = _motor().height
	return calm >= 40


## Les images de suite autour de la sortie de l'eau, puis de l'entrée.
func _cross(folder: String, title: String) -> void:
	_look = 0.0
	_held = INF
	for way: String in ["sortie", "entree"]:
		_depth = 1.0 if way == "sortie" else -9.0
		await _until(func() -> bool: return _world._under.under == (way == "sortie"), 12.0)
		await _frames(30)
		_depth = -9.0 if way == "sortie" else 1.5
		var was: bool = _world._under.under
		var kept: Array[Image] = []
		var left := 40
		var since := Time.get_ticks_msec()
		while left > 0 and Time.get_ticks_msec() - since < 15000:
			await RenderingServer.frame_post_draw
			var after: bool = _world._under.under != was
			# Avant et juste après, toutes ; plus tard, une de temps en temps : rien ne doit monter lentement.
			if not after or left > 36 or left in [30, 15, 1]:
				kept.append(root.get_texture().get_image())
			if after:
				left -= 1
			elif kept.size() > 3:
				kept.pop_front()
		for i in kept.size():
			kept[i].save_jpg(folder.path_join("%s-%s-%d.jpg" % [title, way, i]), 0.9)
		print("UNDER-WATER: %s, %s, %d images" % [title, way, kept.size()])


## Trois images de suite en nageant sous l'eau, puis l'œil au sec, au même endroit.
func _stroke(folder: String, title: String) -> void:
	_look = 0.0
	_depth = 1.5
	await _settle(_depth)
	_press("swim_up", true)
	await _frames(50)
	for i in 3:
		await _frames(2)
		await _shot(folder, "%s-elan-%d" % [title, i])
	var pace: Vector3 = _world._under._motes._matter.get_shader_parameter("pace")
	print("UNDER-WATER: %s, stroke, eye at %.2f m/s" % [title, pace.length()])
	_press("swim_up", false)
	_held = INF
	_depth = -9.0
	await _until(func() -> bool: return not _world._under.under, 12.0)
	await _frames(40)
	_expect(not _world._under._motes.visible, "grains : rien au sec, dans le jeu")
	await _shot(folder, title + "-sec")


## L'œil juste sous la surface, le corps dedans : la ligne d'eau et le double, de dos, puis de côté.
func _skim(folder: String, title: String) -> void:
	_look = 0.0
	_held = INF
	_depth = 0.3
	await _until(func() -> bool: return _world._under.under and absf(_sunk() - _depth) < 0.1, 12.0)
	await _frames(40)
	for i in 6:
		if i == 3:
			_turn = _world._camera.yaw + 1.2
			await _frames(40)
		await _frames(9)
		await _shot(folder, "%s-ras-%d" % [title, i])
	print("UNDER-WATER: %s, skim, eye %.2f m under" % [title, _sunk()])
	_turn = INF


## Le corps qui nage et bondit à la surface, vu d'au-dessus.
func _swim(folder: String, title: String) -> void:
	_look = -0.2
	_held = INF
	_depth = -9.0
	await _until(func() -> bool: return not _world._under.under, 12.0)
	await _frames(40)
	_press("swim_up", true)
	for i in 6:
		await _frames(14)
		await _shot(folder, "%s-nage-%d" % [title, i])
	_press("swim_up", false)


## Tient le corps à la profondeur voulue, le regard et l'heure ; avant chaque image du jeu.
func _steer() -> void:
	if _world.get("is_open") != true:
		return
	_world._life._sim.call("force_hour", _hour)
	_world._camera.pitch = _look
	_world._camera._looked = 0.0
	if is_finite(_turn):
		_world._camera.yaw = _turn
	# Le regard levé ou baissé déplace l'œil, pas le corps : la profondeur prise, on tient la hauteur du corps.
	var gap: float = _depth - _sunk() if is_inf(_held) else _motor().height - _held
	gap += _motor().rise * 0.5
	_press("creature_crouch", gap > 0.15)
	_press("creature_jump", gap < -0.15)


func _sunk() -> float:
	return maxf(_world._lakes.level_at(_flat()), _world.land.water_level(_flat().y)) - _world.land.walker.camera.global_position.y


func _flat() -> Vector2:
	var eye: Vector3 = _world.land.walker.camera.global_position
	return Vector2(eye.x, eye.z)


func _motor() -> RefCounted:
	return _world.player.motor


## Où plonger, et vers où : `x,y` dans le monde (m) ; `sea`, 6 m de mer au moins, face à une plage proche ;
## `beach`, là où cette mer n'a plus que 3 m.
func _spot(asked: String) -> void:
	_heading = 0.0
	if not asked in ["sea", "beach"]:
		var parts := asked.split_floats(",")
		_place = Vector2(parts[0], parts[1])
		return
	if _sea_at == Vector2.INF:
		_find_sea()
	_place = _sea_at
	_heading = atan2(_to_shore.x, _to_shore.y)
	if asked == "beach":
		while _bed_at(_place) < -3.0 and _place.distance_to(_sea_at) < 130.0:
			_place += _to_shore
	print("UNDER-WATER: %s at %s, bed %.1f m" % [asked, _place, _bed_at(_place)])


func _bed_at(at: Vector2) -> float:
	return _world.land.ground.source.call("height_mm", int(at.x * 1000.0), int(at.y * 1000.0)) / 1000.0


func _find_sea() -> void:
	var from := _born
	for ring in range(1, 160):
		for k in ring * 6:
			var at := from + Vector2.from_angle(TAU * k / (ring * 6.0)) * ring * 150.0
			var bed := _bed_at(at)
			if bed > -6.0 or bed < -12.0:
				continue
			for way in 12:
				var toward := Vector2.from_angle(TAU * way / 12.0)
				if _bed_at(at + toward * 120.0) > 0.5:
					_sea_at = at
					_to_shore = toward
					return
	push_error("UNDER-WATER: no sea found")
	_sea_at = from


func _new_life() -> void:
	for end: String in ["", ".bak"]:
		if FileAccess.file_exists(_record + end):
			DirAccess.remove_absolute(_record + end)
	var open_world: GDScript = load("res://world/open_world.gd")
	var body := Marshalls.raw_to_base64(ClassDB.class_call_static("CreatureBody", "sample", 4))
	(
		open_world
		. book(_record)
		. write(
			{
				"age": open_world.AGE,
				"version": open_world.SAVE_VERSION,
				"seed": str(_options.get("seed", "1")),
				"site": open_world.HOME,
				"lineage": 0,
				"temper": 1,
				"cell": "",
				"born": body,
				"body": body,
				"trame": {},
			}
		)
	)


func _press(action: String, down: bool) -> void:
	if _keys.get(action, false) == down:
		return
	_keys[action] = down
	for bound: InputEvent in InputMap.action_get_events(action):
		if bound is InputEventKey:
			var event: InputEventKey = bound.duplicate()
			event.pressed = down
			Input.parse_input_event(event)
			return


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _until(done: Callable, patience: float) -> bool:
	var since := Time.get_ticks_msec()
	while not done.call():
		if Time.get_ticks_msec() - since > patience * 1000.0:
			return false
		await process_frame
	return true


func _shot(folder: String, title: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(folder.path_join(title + ".jpg"), 0.93)
