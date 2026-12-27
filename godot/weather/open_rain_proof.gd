extends SceneTree
## Preuve sans fenêtre de la pluie du monde ouvert (`docs/systemes/pluie-du-monde-ouvert.md`) : une averse
## entière dite par un faux pont, jouée image par image par le vrai `open_world.gd`, sa lumière et ses gouttes.
## Rien n'est dessiné : ni l'allure des gouttes, ni la compilation des shaders ne sont jugées ici.
##
## `godot --headless --path godot --script res://weather/open_rain_proof.gd` : « OPEN-RAIN: PASS ».

const World := preload("res://world/open_world.gd")
const Land := preload("res://world/open_land.gd")
const Light := preload("res://world/open_light.gd")
const Hook := preload("res://landscape/weather_hook.gd")
const OpenSky := preload("res://weather/open_sky.gd")
const Rain := preload("res://weather/open_rain.gd")
const Grade := preload("res://landscape/grade.gd")
const OpenShader := preload("res://world/open_shader.gd")
const FRAME := 1.0 / 60.0
## Un jour de la règle, et le début de l'averse (s) ; ses nuages arrivent une minute avant.
const FALLS := 200.0
const LASTS := 90.0
const FRONT := 60.0
## Le plus fort changement d'une image à l'autre, toléré : une part de la lumière du jour, ou d'un global.
## Au gîte, où l'heure va huit fois plus vite, le double.
const LEAP := 0.008
## Prairie, bois, départ (mm), les onze clés du temps, et l'attente de la carte au plus (ms).
const DOORS: Array[Vector2i] = [Vector2i(39178000, 24452000), Vector2i(7001000, 16807000), Vector2i(48408000, 27096000)]
const TOLD_KEYS := ["cover", "rain", "snowfall", "fog", "storm", "wet", "puddle", "ice", "snow_depth", "wind", "temperature"]
const DOORS_WAIT := 90000

var _bad := 0
var _heard := 0
var _short := 0


## Ce que dit la règle : `at` en secondes depuis le premier matin.
class Rule:
	static func told(at: float) -> Dictionary:
		# Par marches de 4 %, comme la règle entre deux lectures.
		var shield := smoothstep(FALLS - FRONT, FALLS, at) * (1.0 - smoothstep(FALLS + LASTS, FALLS + LASTS + FRONT, at))
		var fair := 0.375 + 0.325 * sin(at * 0.05)
		var rain := smoothstep(FALLS, FALLS + 25.0, at) * (1.0 - smoothstep(FALLS + LASTS - 25.0, FALLS + LASTS, at)) * 0.8
		var soaked := smoothstep(FALLS, FALLS + 40.0, at)
		return {
			"cover": snappedf(1.0 - (1.0 - fair) * (1.0 - 0.95 * shield), 0.04 if shield > 0.0 else 0.001),
			"rain": rain, "snowfall": 0.0, "fog": 0.0, "storm": 0.0,
			"wet": soaked * (1.0 - smoothstep(FALLS + LASTS, FALLS + LASTS + 150.0, at)),
			"puddle": 0.8 * soaked * (1.0 - smoothstep(FALLS + LASTS, FALLS + LASTS + 200.0, at)),
			"ice": 0.0, "snow_depth": 0.0, "temperature": 14.0,
			"wind": Vector2(3.0 + 3.0 * shield, -2.0 * shield),
		}


class Bridge:
	extends RefCounted
	var world: World
	var lead := 0
	var calls := 0
	var ready := true
	## Lectures vides avant que le ciel soit prêt, et demandes de la prochaine averse.
	var late := 0
	var asked := 0

	func weather(_at: Vector2i) -> Dictionary:
		calls += 1
		return Rule.told(world._cloud_clock() / 1000.0 + lead) if ready and calls > late else {}

	func next_rain(_at: Vector2i) -> int:
		asked += 1
		return int(FALLS - world._cloud_clock() / 1000.0)

	func weather_ahead(seconds: int) -> void:
		lead = seconds


## Le monde seul, qu'un pilote lit sans vie ouverte.
class Source:
	extends RefCounted
	var calls := 0

	func weather(_at: Vector2i, day: int, clock: int) -> Dictionary:
		calls += 1
		return Rule.told((day - 1) * 600.0 + clock / 30.0)

	func next_rain(_at: Vector2i, day: int, clock: int) -> int:
		return int(FALLS - (day - 1) * 600.0 - clock / 30.0)


class Shade:
	var eye := Vector2.ZERO
	var canopy := ImageTexture.create_from_image(Image.create_empty(4, 4, false, Image.FORMAT_L8))

	func canopy_at(_at: Vector2) -> float:
		return 0.5


class Ground:
	extends Node3D
	var source: RefCounted = Source.new()
	var anchor := Vector2i(3, 2)
	var near_material := ShaderMaterial.new()
	var shade := Shade.new()

	func height(_x: float, _z: float) -> float:
		return 10.0


class Contact:
	extends CompositorEffect
	var power := 0.0
	var sun := Vector3.ZERO


class River:
	extends Node3D
	var rise := 0.0


class Walker:
	extends Node3D
	var camera := Camera3D.new()

	func _init() -> void:
		add_child(camera)
		camera.position = Vector3(5.0, 11.5, 7.0)


func _initialize() -> void:
	# L'arbre n'est prêt qu'à la première image.
	await process_frame
	_wired()
	_fair()
	_shower(1.0)
	_shower(8.0)
	_arrivals()
	_left()
	await _now()
	_silent()
	_pilot()
	_drops()
	_mirrors()
	await _doors()
	_shaders()
	print("variante du sol : %s" % ("sèche" if OpenShader.is_dry() else "entière"))
	print("OPEN-RAIN: %s" % ("PASS" if _bad == 0 else "FAIL (%d)" % _bad))
	quit(0 if _bad == 0 else 1)


## Le monde, avec ce que `_wake` y monte pour le temps qu'il fait.
func _open(at: float, options := {}, lived := true) -> World:
	var world := World.new()
	world.options = options
	var land := Land.new()
	world.land = land
	land.ground = Ground.new()
	land.walker = Walker.new()
	land.river = River.new()
	land._environment = Environment.new()
	land._sun = DirectionalLight3D.new()
	land._dome = ShaderMaterial.new()
	land._water = ShaderMaterial.new()
	land._contact = Contact.new()
	land._grade = Grade.new()
	land._grade._sun = land._sun
	land._grade._dome = land._dome
	land._profile = {"sdfgi": true}
	for node: Node in [land.ground, land.walker, land.river, land._sun, land._grade]:
		# La preuve joue elle-même les images.
		node.process_mode = Node.PROCESS_MODE_DISABLED
		root.add_child(node)
	if options.has("old"):
		land.ground.source = RefCounted.new()
	land.weather = Hook.new()
	root.add_child(land.weather)
	land.weather.changed.connect(land._on_weather)
	land.weather.changed.connect(_on_changed)
	land.weather.apply(str(options.get("weather", "sec")))
	if options.get("rain", "") != "off":
		world._rain = Rain.new()
		world._rain.setup(land, func(_at: Vector2) -> float: return -INF)
		root.add_child(world._rain)
	world._light = Light.new(land)
	world._light.take_day()
	world._light.runs = true
	land.weather.changed.connect(func(_values: Dictionary) -> void: world._light.take_day())
	if world._rain != null:
		world._rain.light = world._light
	if lived:
		var bridge := Bridge.new()
		bridge.world = world
		bridge.late = 5 if options.has("late") else 0
		world._life._sim = bridge
	_clock(world, at)
	world._rain_now = options.has("rain-now")
	world._meet_weather()
	_heard = 0
	_short = 0
	return world


func _on_changed(values: Dictionary) -> void:
	_heard += 1
	_short += int(not values.has_all(Hook.PRESETS.sec.keys()))


func _clock(world: World, at: float) -> void:
	var told := World.OpenClouds.day_hour(int(at * 1000.0))
	world._life.now = {"day": told[0], "hour": told[1]}


## Une image de `_process`, pour ce qui touche au temps ; l'heure du soleil est tenue à midi, pour que tout
## changement de lumière vienne du temps qu'il fait.
func _image(world: World, at: float) -> Array:
	_clock(world, at)
	world._time += FRAME
	world._heed_weather(FRAME)
	world._light.apply(0.5)
	if world._rain != null and world._rain.is_processing():
		world._rain._process(FRAME)
	return _seen(world)


func _seen(world: World) -> Array:
	var land := world.land
	var now: Dictionary = land.weather.now
	var air: Environment = land._environment
	return [
		now.wx_cloud, now.wx_rain, now.wx_wetness, now.wx_puddle,
		land._sun.light_energy / 4.4, land._sun.light_color.r, land._sun.light_color.b, air.ambient_light_energy,
		air.fog_density * 100.0, air.fog_light_color.r, land._grade.cloud, land._contact.power,
		# Le reflet du soleil, au bout de deux baisses à la fois. L'eau et l'herbe le font scintiller : un pas de
		# 1,3 % ne s'y voit pas, il compte pour les deux tiers.
		land._sun.light_specular * land._sun.light_energy / 4.4 * 0.65,
		air.sdfgi_energy / Light.SHUT_GROUND,
	]


func _close(world: World) -> void:
	for node: Node in [world.land.ground, world.land.walker, world.land.river, world.land._sun, world.land._grade, world.land.weather]:
		node.free()
	if world._rain != null:
		world._rain.free()
	world._life._sim = null
	world.land.free()
	world._sea.free()
	world._under.free()
	world._den.free()
	world._moves.free()
	world._life.free()
	world._herds.free()
	world.player.free()
	world.free()


## `_wake` lui-même demande la carte graphique : on lit son code. `_open` monte la pluie à sa place, et ne verrait
## donc pas qu'elle manque au jeu.
func _wired() -> void:
	var code: String = (load("res://world/open_world.gd") as GDScript).source_code
	var from := code.find("\nfunc _wake(")
	var wake := code.substr(from, code.find("\nfunc ", from + 6) - from)
	var last := -1
	var missing := PackedStringArray()
	for step: String in ["await _warm_waters()", "_rain = OpenRain.new()", "_rain.setup(land, _water_over)", "add_child(_rain)", "await _rain.warm()", "_rain.light = _light", "await _meet_weather()"]:
		var at := wake.find("\t" + step + "\n", last + 1)
		if at < 0:
			missing.append(step)
		else:
			last = at
	_check("la pluie du jeu est montée par `_wake`, à sa place (manque : %s)" % ("rien" if missing.is_empty() else ", ".join(missing)), from > 0 and missing.is_empty())


## Un monde quitté sous l'averse rend les réglages communs au sec : la vie suivante photographie ses arbres avec.
func _left() -> void:
	var world := _open(FALLS + 45.0)
	var hook: Node = world.land.weather
	var rained: float = hook.now.wx_rain
	root.remove_child(hook)
	_check("un monde quitté sous l'averse (%.2f) laisse le sec derrière lui" % rained, rained > 0.5 and hook.now == Hook.PRESETS.sec)
	_close(world)


func _fair() -> void:
	var world := _open(0.0)
	var plain := _image(world, 0.0)
	var other := 0
	var most := 0.0
	for i in int((FALLS - FRONT) / FRAME):
		other += int(_image(world, i * FRAME) != plain)
		most = maxf(most, world._weather.cover)
	_check("beau temps, couverture jusqu'à %.2f : rien ne change (%d images, %d annonces)" % [most, other, _heard], other == 0 and _heard == 0 and most > 0.69)
	_check("et rien ne tourne : ni goutte, ni rideau", not world._rain.is_processing() and not world._rain.visible)
	var reads: int = world._life._sim.calls
	_check("deux lectures du pont par seconde (%d en %d s)" % [reads, FALLS - FRONT], absf(reads / (FALLS - FRONT) - 2.0) < 0.1)
	_check("le temps sec est celui d'avant", world.land.weather.now == Hook.PRESETS.sec)
	_close(world)


## Le ciel des flaques, à travers `open_sky.gd` : la couche de pluie à midi, le reflet du moteur au sec et la nuit.
func _mirrors() -> void:
	var world := _open(0.0)
	world._light.sky = OpenSky.new(1, world.land._dome, world._light)
	var seen: Array[Vector4] = []
	var given: Array[float] = []
	for cloud: Array in [[0.0, 0.5], [Hook.OVERCAST, 0.5], [Hook.OVERCAST, 2.2]]:
		world.land._grade.cloud = cloud[0]
		world._light.apply(cloud[1])
		seen.append(world.land.ground.near_material.get_shader_parameter(&"pool_sky_low"))
		given.append(world.land._environment.sdfgi_energy)
	_check("à midi, les flaques renvoient la couche de pluie (%.2f)" % seen[1].y, seen[1].w > 0.95 and absf(seen[1].y - OpenSky.RAIN_SKY[0].y) < 0.08)
	_check("au sec et la nuit, elles gardent le ciel du moteur (%.2f, %.2f)" % [seen[0].w, seen[2].w], seen[0].w == 0.0 and seen[2].w < 0.05)
	var half := lerpf(1.0, Light.SHUT_GROUND, pow(1.0 - world._light.sky.covered(), 2.0))
	_check("le ciel fermé éclaire le sol proche de jour seulement (%.2f, %.2f sous un demi-couvert, %.2f la nuit)" % given, given[0] == 1.0 and absf(given[1] - half) < 0.02 and given[2] < 1.02)
	var layer := FileAccess.get_file_as_string("res://landscape/shaders/night_sky.gdshaderinc")
	for tone: Vector3 in OpenSky.RAIN_SKY:
		_check("et c'est la couche que dessine le ciel", "vec3(%.3f, %.3f, %.3f)" % [tone.x, tone.y, tone.z] in layer)
	world._light.sky.free()
	world._light.sky = null
	_close(world)


## L'averse entière ; `pace` : 8 quand on dort au gîte.
func _shower(pace: float) -> void:
	var world := _open(0.0)
	var dry := _image(world, 0.0)
	var last := dry
	var leap := 0.0
	var where := 0
	var peak := [0.0, 0.0, 0.0]
	var wrong := 0
	var least := INF
	var glint := INF
	var at := FALLS - FRONT - 20.0
	world._weather_at = int(at * 1000.0)
	while at < FALLS + LASTS + 230.0 + 30.0 * pace:
		var now := _image(world, at)
		for k in now.size():
			if absf(now[k] - last[k]) > leap:
				leap = absf(now[k] - last[k])
				where = k
		last = now
		for k in 3:
			peak[k] = maxf(peak[k], now[[0, 1, 2][k]])
		least = minf(least, now[4])
		glint = minf(glint, now[12])
		wrong += int(world._rain.visible if now[1] == 0.0 else not world._rain.visible and now[1] > 0.01)
		at += FRAME * pace
	var mode := "au gîte, " if pace > 1.0 else ""
	_check("%saverse : aucun saut d'une image à l'autre (%.4f au plus, n° %d)" % [mode, leap, where], leap < LEAP * (2.0 if pace > 1.0 else 1.0))
	_check("%sle ciel se ferme (%.2f), il pleut (%.2f), le sol se mouille (%.2f), le soleil baisse à %.0f %%" % [mode, peak[0], peak[1], peak[2], 100.0 * least / dry[4]], peak[0] > 0.9 and peak[1] > 0.7 and peak[2] > 0.8 and least < 0.4 * dry[4])
	_check("%sau plus fort, le soleil n'a plus aucun reflet (%.3f) et garde moins d'un dixième de sa force" % [mode, glint], glint == 0.0 and least < 0.1 * dry[4] and dry[12] == dry[4] * 0.65)
	_check("%sles gouttes tombent quand il pleut, jamais autrement (%d images)" % [mode, wrong], wrong == 0)
	_check("%saprès l'averse, le sec exact d'avant" % mode, last == dry and world.land.weather.now == Hook.PRESETS.sec and not world._rain.is_processing())
	_check("%s`changed` porte toutes les clés (%d annonces)" % [mode, _heard], _short == 0 and _heard > 50)
	_close(world)


func _arrivals() -> void:
	var middle := FALLS + 45.0
	var world := _open(middle)
	var told := Hook.shown(Rule.told(middle))
	var now: Dictionary = world.land.weather.now
	_check("partie rouverte sous l'averse : elle tombe avant la première image", now.wx_rain == told.wx_rain and now.wx_cloud == told.wx_cloud and world._rain.is_processing())
	world._light.apply(0.5)
	var under := world.land._sun.light_energy
	_clock(world, 5.0)
	world._read_weather(false)
	world._light.apply(0.5)
	_check("l'horloge recule (une mort) : le sec, tout de suite", now == Hook.PRESETS.sec and world.land._sun.light_energy > under * 2.0)
	_clock(world, 10.0)
	world._read_weather(true)
	world._life._sim.ready = false
	world._read_weather(true)
	_check("carte pas prête : on garde le dernier temps lu", not world._weather.is_empty())
	_close(world)


func _now() -> void:
	var world := _open(3.0, {"rain-now": ""})
	var at := 3.0
	while world.land.weather.now.wx_rain == 0.0 and at < 60.0:
		at += FRAME
		_image(world, at)
	_check("--rain-now : la première goutte après %.1f s" % (at - 3.0), absf(at - 3.0 - 20.0) < 2.5)
	_check("`next_rain` n'est demandé qu'une fois", world._life._sim.asked == 1)
	_close(world)
	world = _open(FALLS + 45.0, {"rain-now": ""})
	_check("--rain-now sous l'averse : on y reste", world._life._sim.lead == 0 and world.land.weather.now.wx_rain > 0.5)
	_close(world)
	world = _open(3.0, {"late": ""})
	await _until(world)
	_check("ciel prêt après la carte : on l'attend, puis il se pose", world._weather.size() > 0 and world._life._sim.calls > 5)
	_close(world)


func _until(world: World) -> void:
	for i in 30:
		if not world._weather.is_empty():
			return
		await process_frame


func _silent() -> void:
	for preset: String in ["pluie", "sec"]:
		var world := _open(FALLS + 40.0, {"weather": preset, "rain-now": ""})
		for i in 200:
			_image(world, FALLS + 40.0 + i * FRAME)
		var kept: bool = world.land.weather.now == Hook.PRESETS[preset]
		_check("--weather=%s : la règle se tait" % preset, kept and world._life._sim.calls == 0 and world.land.ground.source.calls == 0)
		_check("--weather=%s : les gouttes suivent l'essai" % preset, world._rain.visible == (preset == "pluie"))
		_close(world)
	var off := _open(FALLS + 40.0, {"rain": "off"})
	_image(off, FALLS + 40.0)
	_check("--rain=off : le monde d'avant", off._rain == null and off._life._sim.calls == 0 and off.land.weather.now == Hook.PRESETS.sec)
	_close(off)
	var old := _open(0.0, {"rain-now": "", "old": ""}, false)
	for i in 100:
		_image(old, FALLS + 40.0 + i * FRAME)
	_check("pont d'avant, sans `weather` : sec, sans erreur", old.land.weather.now == Hook.PRESETS.sec)
	_close(old)


## Sans vie ouverte (`--ribbon=walk`), le monde répond, à l'heure figée de la lumière.
func _pilot() -> void:
	var world := _open(0.0, {}, false)
	world._life.now = {}
	world._read_weather(true)
	_check("sans vie, on lit le monde", world.land.ground.source.calls > 0 and world._weather == Rule.told(0.0))
	_close(world)
	world = _open(0.0, {"rain-now": ""}, false)
	var at := 0.0
	while world.land.weather.now.wx_rain == 0.0 and at < 60.0:
		at += FRAME
		world._time += FRAME
		world._heed_weather(FRAME)
	_check("sans vie, --rain-now : l'averse arrive quand même, après %.1f s" % at, absf(at - 20.0) < 2.5)
	_close(world)


func _drops() -> void:
	var world := _open(FALLS + 45.0)
	var rain := world._rain
	var camera: Camera3D = world.land.walker.camera
	# Une rafale : la vitesse change, le chemin fait ne saute pas.
	var jump := 0.0
	for i in 600:
		var was := rain._drift
		world.land.weather.wind = Vector2(2.0, 0.0) if i % 100 < 50 else Vector2(-14.0, 9.0)
		rain._process(FRAME)
		jump = maxf(jump, rain._drift.distance_to(was))
	_check("le vent tourne d'un coup : les gouttes avancent de %.2f m par image au plus" % jump, jump < 0.2)
	var before := Vector2(camera.position.x, camera.position.z) - rain._drift
	rain.recentre(Vector2(1536.0, -1536.0))
	camera.position -= Vector3(1536.0, 0.0, -1536.0)
	var after := Vector2(camera.position.x, camera.position.z) - rain._drift
	_check("l'origine glisse, le motif reste en place", before.distance_to(after) < 0.001)
	rain._process(FRAME)
	_check("et l'œil n'a pas couru", rain._speed.length() < 0.001)
	rain.cover(Vector4(5.0, 7.0, 2.0, 12.0))
	var told: Vector4 = rain.drops[0].material_override.get_shader_parameter(&"shelter")
	_check("le toit du gîte est dit aux gouttes et au sol", told == world.land.ground.near_material.get_shader_parameter(&"shelter") and told.z == 2.0)
	rain._water = func(_at: Vector2) -> float: return 100.0
	rain._process(FRAME)
	_check("sous l'eau, rien ne tombe", not rain.visible)
	rain._water = func(_at: Vector2) -> float: return -INF
	world._light.apply(2.2)
	rain._process(FRAME)
	var air: Environment = world.land._environment
	var shine: Vector3 = rain.drops[0].material_override.get_shader_parameter(&"drop_light")
	var glare: Vector3 = rain.drops[0].material_override.get_shader_parameter(&"glare")
	var dark := Rain._lit(air.fog_light_color, air.fog_light_energy)
	_check("la nuit, une goutte n'est pas plus claire que l'air (%.4f)" % shine.y, shine.is_equal_approx(dark) and glare.length() < 0.001 and shine.y < 0.02)
	for name: String in ["box.y / LAP", "STARE"]:
		_check("open_rain.gdshader : `%s` y est" % name, name in Rain.DROPS.code)
	_check("LAP est le même des deux côtés", "LAP = %.1f;" % Rain.LAP in Rain.DROPS.code)
	_check("aucune vitesse × TIME", not "* TIME" in Rain.DROPS.code and not "TIME *" in Rain.HAZE.code)
	_close(world)


## Les deux portes du pont disent le même temps, au même lieu et à la même heure (`docs/systemes/meteo-du-monde.md`).
## Au jour 4 : la trêve de naissance change encore le sol pendant les deux jours du monde qui la suivent.
func _doors() -> void:
	for owner: StringName in [&"WildSim", &"WorldGround"]:
		if not ClassDB.class_has_method(owner, &"weather"):
			print("  -- pont sans météo (%s.weather absent) : les deux portes ne sont pas comparées" % owner)
			_without()
			return
	var ground: Object = ClassDB.instantiate("WorldGround")
	ground.call("configure", 1)
	var from := Time.get_ticks_msec()
	while ground.call("weather", DOORS[0], 1, 0).is_empty() and Time.get_ticks_msec() - from < DOORS_WAIT:
		await process_frame
	var life: Object = ClassDB.instantiate("WildSim")
	var site: Dictionary = life.call("den_site", ground, DOORS[0])
	life.call("open", ground, {"home": site["at"]}, PackedByteArray())
	life.call("force_hour", 0.0)
	var now := (int(life.call("day")) - 1) * 600
	var wrong := PackedStringArray()
	var wet := 0
	for at: Vector2i in DOORS:
		for second in range(3 * 600, 5 * 600, 50):
			life.call("weather_ahead", second - now)
			var mine: Dictionary = life.call("weather", at)
			var plain: Dictionary = ground.call("weather", at, second / 600 + 1, second % 600 * 30)
			wet += int(plain.get("rain", 0.0) > 0.0)
			for key: String in TOLD_KEYS:
				if not mine.has(key) or mine[key] != plain.get(key):
					wrong.append("%s à %s, %d s" % [key, at, second])
			if mine.size() != TOLD_KEYS.size() or plain.size() != TOLD_KEYS.size():
				wrong.append("%d et %d clés" % [mine.size(), plain.size()])
	_check("les deux portes du pont disent le même temps (%d écarts %s, %d lectures sous la pluie)" % [wrong.size(), ", ".join(wrong.slice(0, 3)), wet], wrong.is_empty() and wet > 0)


## Le vrai pont, quand il ne dit pas le temps : le jeu reste au sec, sans rien demander qu'il n'ait pas.
func _without() -> void:
	var world := _open(0.0, {"old": true}, false)
	world.land.ground.source = ClassDB.instantiate("WorldGround")
	world._life._sim = ClassDB.instantiate("WildSim")
	world._rain_now = true
	world._meet_weather()
	for i in 90:
		_image(world, 60.0 + i * FRAME)
	_check("avec ce pont, le monde reste au beau temps", world._weather.is_empty() and world.land.weather.now == Hook.PRESETS.sec and not world._rain.is_processing())
	_close(world)


## Ce que le moteur sait lire sans carte : les shaders du lot, assemblés comme en jeu, et la place des appels.
func _shaders() -> void:
	var made := OpenShader.new()
	var patch := "res://world/shaders/open_ground.gdshaderinc"
	var ground := made.build("res://landscape/shaders/terrain.gdshader", patch, false)
	var faults := made.faults.size()
	var grass := made.build_grass("res://landscape/shaders/grass.gdshader", patch, "res://world/shaders/open_grass.gdshaderinc")
	faults += made.faults.size()
	_check("sol et herbe s'assemblent sans faute", faults == 0)
	for shader: Shader in [ground, grass]:
		_check("un seul calcul de flaque, celui du monde ouvert", shader.code.count("vec3 open_puddle(") == 1 and shader.code.count("return open_puddle(w, wx_puddle, over, tracked).x;") == 1)
	for path: String in ["res://landscape/shaders/sky.gdshader", "res://world/shaders/open_lake.gdshader", "res://world/shaders/open_sea.gdshader"]:
		var names := (load(path) as Shader).get_shader_uniform_list().map(func(one: Dictionary) -> String: return one.name)
		_check("%s connaît la couche de pluie" % path.get_file(), "rain_lid" in names)
	for shader: Shader in [ground, grass, Rain.DROPS, Rain.HAZE]:
		_check("%d réglages lus" % shader.get_shader_uniform_list().size(), not shader.get_shader_uniform_list().is_empty())


func _check(what: String, good: bool) -> void:
	print("  %s %s" % ["ok" if good else "NON", what])
	_bad += int(not good)
