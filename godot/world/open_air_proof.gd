extends SceneTree
## Preuve sans fenêtre de l'air des pays (`open_air.gd`), sur la vraie carte de la graine 1 : ce qu'il vaut par
## pays, sa continuité le long de marches, le retour exact avec `--country-air=off`, l'ancienne rive intacte.
## `-- --out=<fichier.json>` : écrit les réglages de chaque pays, à midi et le matin, avant et après.

const Air := preload("res://world/open_air.gd")
const Light := preload("res://world/open_light.gd")
const OpenSky := preload("res://weather/open_sky.gd")
const Hook := preload("res://landscape/weather_hook.gd")
const Landscape := preload("res://shore/landscape_stage.gd")

## Un lieu sûr par pays (m), et ce qu'on doit y trouver.
const PLACES := {
	&"forêt tempérée": [Vector2(54216, 9528), []],
	&"forêt humide": [Vector2(10680, 14280), [Air.HUMID]],
	&"désert": [Vector2(22776, 19896), [Air.DRY]],
	&"savane": [Vector2(5880, 17880), [Air.GOLD]],
	&"maquis": [Vector2(2304, 23208), [Air.SCRUB]],
	&"prairie": [Vector2(39178, 24452), [Air.STEPPE]],
	&"taïga": [Vector2(30120, 26136), [Air.BOREAL]],
	&"toundra": [Vector2(48408, 27096), [Air.COLD]],
	&"glace": [Vector2(41448, 29064), [Air.COLD, Air.ICE]],
	&"marais": [Vector2(4584, 15864), [Air.MARSH, Air.HUMID]],
	&"littoral sec": [Vector2(45408, 18696), [Air.SALT, Air.DRY]],
	&"volcan": [Vector2(54384, 7968), [Air.ASH]],
	&"montagne": [Vector2(34008, 8856), [Air.HIGH]],
}
const WOODS: Array[StringName] = [&"forêt tempérée", &"forêt humide", &"taïga"]
## Plus vite que tout corps (m/s) : la règle du sprint s'arrête à 18,6 pour une patte de deux mètres ; le joueur va à 7.
const FASTEST := 20.0
const MIDDAY := 0.5
const MORNING := 0.03
const FRAME := 1.0 / 60.0

var _bad := 0
var _source: Object
var _climate := PackedByteArray()


class Shade:
	static var canopy := 0.0
	var eye := Vector2.ZERO

	func canopy_at(_at: Vector2) -> float:
		return canopy


class Ground:
	extends Node3D
	var source: Object
	var near_material := ShaderMaterial.new()
	var shade := Shade.new()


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


## Le paysage, avec sa vraie météo (`_on_weather`) et sans rien de dessiné.
class Land:
	extends Landscape

	func _ready() -> void:
		pass

	func _process(_delta: float) -> void:
		pass


func _initialize() -> void:
	await process_frame
	var map: Object = ClassDB.instantiate("PlanetMap")
	_source = ClassDB.instantiate("WorldGround")
	map.call("configure", 1)
	_source.call("configure", 1)
	while not (map.call("is_ready") and _source.call("is_ready")):
		await process_frame
	_climate = map.call("overview", 1)
	_countries()
	_plain()
	_night_and_rain()
	_walks()
	_jump()
	_sun_pace()
	_shore()
	print("OPEN-AIR: %s" % ("PASS" if _bad == 0 else "FAIL (%d)" % _bad))
	quit(0 if _bad == 0 else 1)


func _check(what: String, good: bool) -> void:
	print("  %s  %s" % ["ok  " if good else "RATÉ", what])
	_bad += int(not good)


## Le paysage et sa lumière ; `off` : avec `--country-air=off`, comme `open_world.gd` le monte.
func _open(off := false, weather := "sec") -> Light:
	var land := Land.new()
	land.ground = Ground.new()
	land.ground.source = _source
	land.walker = Walker.new()
	land.river = River.new()
	land._sun = DirectionalLight3D.new()
	land._dome = ShaderMaterial.new()
	land._water = ShaderMaterial.new()
	land._contact = Contact.new()
	land._grade = preload("res://landscape/grade.gd").new()
	land._profile = {"sdfgi": true}
	var air := Environment.new()
	air.fog_light_energy = 0.55
	air.fog_aerial_perspective = 0.82
	air.volumetric_fog_density = 0.0003
	air.adjustment_contrast = 1.08
	land._environment = air
	for node: Node in [land.ground, land.walker, land.river, land._sun, land._grade]:
		node.process_mode = Node.PROCESS_MODE_DISABLED
		land.add_child(node)
	root.add_child(land)
	land._on_weather(Hook.PRESETS[weather])
	var light := Light.new(land)
	light.take_day()
	light.runs = true
	light.sky = OpenSky.new(1, land._dome, light)
	land.add_child(light.sky)
	if Air.wanted("off" if off else ""):
		light.country = Air.new(land, _climate)
	return light


func _close(light: Light) -> void:
	light._land.queue_free()
	light.sky = null
	light.country = null


func _stand(light: Light, at: Vector2) -> void:
	if light.country == null:
		return
	light.country._last = Vector2.INF
	light.country.follow(at, FRAME)
	light._land.walker.camera.position.y = light.country._ground + 1.8


## Tout ce que l'air peut toucher, à cette heure.
func _seen(light: Light) -> Array:
	var land: Node3D = light._land
	var air: Environment = land._environment
	var dust: Variant = land._dome.get_shader_parameter(&"site_dust")
	var ray: Variant = land._dome.get_shader_parameter(&"site_ray")
	return [
		air.fog_density, air.fog_light_color, air.fog_light_energy, air.fog_aerial_perspective, air.volumetric_fog_density,
		air.adjustment_saturation, air.adjustment_contrast, air.ambient_light_energy, air.ambient_light_color,
		land._sun.light_energy, land._sun.light_color, land._sun.basis.z, Vector3.ONE if dust == null else dust,
		Vector3.ONE if ray == null else ray, air.volumetric_fog_albedo, air.volumetric_fog_ambient_inject, land._sun.light_volumetric_fog_energy,
	]


func _countries() -> void:
	var before := _open(true)
	var after := _open()
	var told := {}
	var looks: Array[Array] = []
	for name: StringName in PLACES:
		var at: Vector2 = PLACES[name][0]
		Shade.canopy = 1.0 if name in WOODS else 0.0
		_stand(after, at)
		var air: RefCounted = after.country
		var weather: Vector2 = air.climate_at(at)
		var shares := []
		for k in Air.COUNT:
			if air.causes[k] > 0.02:
				shares.append("%s %.2f" % [Air.NAMES[k], air.causes[k]])
		var row := {"at": [at.x, at.y]}
		for hour: float in [MIDDAY, MORNING]:
			for light: Light in [before, after]:
				light.apply(hour)
				var one := _seen(light)
				var plain: Color = one[1].srgb_to_linear()
				var tone: Color = one[10].srgb_to_linear()
				row["%s-%s" % ["midi" if hour == MIDDAY else "matin", "avant" if light == before else "apres"]] = {
					"density": one[0], "fog": [plain.r * one[2], plain.g * one[2], plain.b * one[2]], "share": one[3], "mist": one[4],
					"saturation": one[5], "contrast": one[6], "ambient": one[7], "power": one[9], "tone": [tone.r, tone.g, tone.b],
					"high": light.height_at(hour), "dust": [one[12].x, one[12].y, one[12].z], "ray": [one[13].x, one[13].y, one[13].z],
				}
		var noon: Dictionary = row["midi-apres"]
		var dawn: Dictionary = row["matin-apres"]
		told[name] = row
		print("  %-14s %5.1f °C, eau %.2f | portée %4.1f km | soleil %2.0f°, x%.2f | à 140 m, le matin cache %2.0f %% | %s" % [
			name, weather.x, weather.y, 3.912 / noon.density / 1000.0, noon.high, noon.power / row["midi-avant"].power,
			100.0 * (1.0 - exp(-140.0 * (dawn.mist + dawn.density))), ", ".join(shares)])
		var found := true
		for k: int in PLACES[name][1]:
			found = found and air.causes[k] > 0.5
		_check("%s : ses causes y sont" % name, found)
		looks.append([name, noon])
	var closest := INF
	var pair := ""
	for i in looks.size():
		for j in i:
			var gap := _apart(looks[i][1], looks[j][1])
			if gap < closest:
				closest = gap
				pair = "%s et %s" % [looks[i][0], looks[j][0]]
	_check("deux pays ne se ressemblent jamais tout à fait (le plus proche écart : %.2f, %s)" % [closest, pair], closest > 0.08)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			FileAccess.open(argument.trim_prefix("--out="), FileAccess.WRITE).store_string(JSON.stringify(told, " "))
	_close(before)
	_close(after)
	Shade.canopy = 0.0


## Écart entre deux airs : somme des écarts relatifs d'épaisseur, de couleur de brume, de voile et de soleil.
static func _apart(a: Dictionary, b: Dictionary) -> float:
	var out := absf(log(a.density / b.density)) + absf(log(a.power / b.power)) + absf(a.high - b.high) / 30.0
	for k in 3:
		out += (absf(log(a.fog[k] / b.fog[k])) + absf(log(a.dust[k] / b.dust[k]))) / 3.0
	return out


## Sans l'option ou sans cause, l'image d'avant : mêmes réglages, au bit près, à toute heure.
func _plain() -> void:
	var off := _open(true)
	_check("--country-air=off : l'objet n'existe pas", off.country == null)
	var on := _open()
	on.country.causes.fill(0.0)
	on.country._goal.fill(0.0)
	var other := 0
	for i in 301:
		off.apply(i * 0.01)
		on.apply(i * 0.01)
		other += int(_seen(off) != _seen(on))
	_check("un pays sans cause : l'air d'avant, exactement (%d heures sur 301 diffèrent)" % other, other == 0)
	_stand(on, PLACES[&"forêt tempérée"][0])
	off.apply(MIDDAY)
	on.apply(MIDDAY)
	var a := _seen(off)
	var b := _seen(on)
	_check("forêt tempérée à midi : brume à %.0f %% près, soleil à %.1f %% près" % [absf(b[0] / a[0] - 1.0) * 100.0, absf(b[9] / a[9] - 1.0) * 100.0],
			absf(b[0] / a[0] - 1.0) < 0.10 and absf(b[9] / a[9] - 1.0) < 0.02)
	_close(off)
	_close(on)


func _night_and_rain() -> void:
	var off := _open(true)
	var on := _open()
	var wet_off := _open(true, "pluie")
	var wet_on := _open(false, "pluie")
	var other := 0
	var count := 0
	var worst := 0.0
	for name: StringName in PLACES:
		_stand(on, PLACES[name][0])
		_stand(wet_on, PLACES[name][0])
		for i in 301:
			var hour := i * 0.01
			off.apply(hour)
			on.apply(hour)
			if off.night >= Air.DARK.y:
				count += 1
				other += int(_seen(on) != _seen(off))
		wet_off.apply(MIDDAY)
		wet_on.apply(MIDDAY)
		worst = maxf(worst, absf(wet_on._land._environment.fog_density / wet_off._land._environment.fog_density - 1.0))
		_check("%s sous la pluie : le soleil et la couleur de brume communs" % name, _seen(wet_on)[9] == _seen(wet_off)[9] and _seen(wet_on)[1] == _seen(wet_off)[1])
	_check("la nuit acceptée ne change pas (%d heures, %d différentes)" % [count, other], other == 0 and count > 100)
	_check("sous la pluie, l'épaisseur du pays joue de %.0f %% au plus" % (worst * 100.0), worst < 0.15)
	for light: Light in [off, on, wet_off, wet_on]:
		_close(light)


## Quatre marches de 6 km à 8 m/s, puis en plein matin : d'une image à l'autre, rien ne saute.
func _walks() -> void:
	var light := _open()
	var cost := 0
	var looks := 0
	for walk: Array in [
		["du littoral sec au désert", Vector2(45408, 18696), Vector2(1, 0), MIDDAY],
		["de la toundra vers le nord", Vector2(48408, 27096), Vector2(0, -1), MIDDAY],
		["du marais à la forêt humide", Vector2(4584, 15864), Vector2(1, -0.2), 0.10],
		["de la forêt tempérée au sud", Vector2(54216, 9528), Vector2(0.3, 1), 0.02],
	]:
		var way: Vector2 = walk[2].normalized()
		_stand(light, walk[1])
		light.apply(walk[3])
		var last := _flat(_seen(light))
		var first := last
		var leap := 0.0
		var where := 0
		for i in int(6000.0 / 8.0 / FRAME):
			var from := Time.get_ticks_usec()
			light.country.follow(walk[1] + way * 8.0 * FRAME * i, FRAME)
			light.country.apply(walk[3], light.height_at(walk[3]), light.night, light.sky)
			cost += Time.get_ticks_usec() - from
			looks += 1
			if i % 4 != 0:
				continue
			light.apply(walk[3])
			var now := _flat(_seen(light))
			for k in now.size():
				if absf(now[k] - last[k]) > leap:
					leap = absf(now[k] - last[k])
					where = k
			last = now
		var gone := 0.0
		for k in last.size():
			gone = maxf(gone, absf(last[k] - first[k]))
		_check("%s : au plus %.4f en quatre images (n° %d), %.2f d'un bout à l'autre" % [walk[0], leap, where, gone], leap < 0.008 and gone > 0.05)
	print("  coût : %.0f µs par image en moyenne, lecture de la carte comprise" % (float(cost) / looks))
	_close(light)


## Les réglages en nombres comparables : un pas de 1 y vaudrait tout l'écart d'un réglage.
static func _flat(seen: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array([seen[0] / 0.0004, seen[2], seen[3], seen[4] / 0.004, seen[5], seen[6], seen[7], seen[9] / 4.4, seen[15], seen[16]])
	for one: Variant in [seen[1], seen[10], seen[14]]:
		out.append_array([one.r, one.g, one.b])
	for one: Vector3 in [seen[11], seen[12] / Air.VEILED, seen[13]]:
		out.append_array([one.x, one.y, one.z])
	return out


## Un voyage, une mort : l'air du lieu à la première image ; une marche, elle, prend son temps.
func _jump() -> void:
	var light := _open()
	var fresh := _open()
	_stand(light, PLACES[&"désert"][0])
	light.country.follow(PLACES[&"forêt humide"][0], FRAME)
	_stand(fresh, PLACES[&"forêt humide"][0])
	_check("un voyage pose l'air du lieu d'un coup", light.country.causes == fresh.country.causes and light.country.damp == fresh.country.damp)
	light.country.follow(PLACES[&"forêt humide"][0] + Vector2(60, 0), FRAME)
	light.country.follow(PLACES[&"forêt humide"][0] + Vector2(64512, 0), FRAME)
	var turned: PackedFloat32Array = light.country.causes
	var same := true
	for k in Air.COUNT:
		same = same and absf(turned[k] - fresh.country.causes[k]) < 0.001
	_check("un tour du monde ramène au même air", same)
	_close(light)
	_close(fresh)


## Le soleil de midi change de hauteur avec le pays : à la course la plus rapide, sur douze tours du monde d'ouest
## en est et du nord au sud, à quelle vitesse ?
func _sun_pace() -> void:
	var light := _open()
	var air: RefCounted = light.country
	var free := 0.0
	var held := 0.0
	var late := 0.0
	var where := Vector2.ZERO
	for line in 12:
		var from := Vector2(0, 32256.0 * (line + 0.5) / 8.0) if line < 8 else Vector2(64512.0 * (line - 7.5) / 4.0, 600.0)
		var way := Vector2.RIGHT if line < 8 else Vector2.DOWN
		_stand(light, from)
		air._fresh = 0.0
		var loose: float = air.noon
		for i in int((64512.0 if line < 8 else 31000.0) / FASTEST / Air.EVERY):
			var at := from + way * FASTEST * Air.EVERY * i
			var last: float = air.noon
			air.follow(at, Air.EVERY)
			var goal: float = Air.mixed(air._goal)[Air.NOON]
			var step := (goal - loose) * (1.0 - exp(-FRAME / Air.GLIDE)) / FRAME
			if absf(step) > free:
				free = absf(step)
				where = at
			loose = lerpf(loose, goal, 1.0 - exp(-Air.EVERY / Air.GLIDE))
			held = maxf(held, absf(air.noon - last) / Air.EVERY)
			late = maxf(late, absf(air.noon - goal))
	_check("le soleil à %.0f m/s : %.3f °/s au pire si rien ne le retenait (vers %s), %.3f °/s ; retard de %.1f° au plus" % [FASTEST, free, where, held, late],
			held <= Air.SUN_PACE + 0.0001)
	_close(light)


## L'ancienne rive n'a ni cet objet, ni son réglage : le voile y vaut 1, un facteur sans effet.
func _shore() -> void:
	var named := 0
	for path: String in ["res://shore/day_light.gd", "res://shore/shore_stage.gd", "res://shore/landscape_stage.gd", "res://landscape/landscape_proof.gd", "res://landscape/place.gd"]:
		var code := FileAccess.get_file_as_string(path)
		named += int(code.is_empty() or "open_air" in code or "site_dust" in code or "site_ray" in code)
	_check("rien dans l'ancienne rive", named == 0)
	for path: String in ["res://landscape/shaders/sky.gdshader", "res://landscape/shaders/water.gdshader", "res://world/shaders/open_sea.gdshader", "res://world/shaders/open_lake.gdshader"]:
		var shader: Shader = load(path)
		var names := shader.get_shader_uniform_list().map(func(one: Dictionary) -> String: return one.name)
		var plain: Variant = RenderingServer.shader_get_parameter_default(shader.get_rid(), &"site_dust")
		_check("%s lit le voile, %s par défaut" % [path.get_file(), plain], "site_dust" in names and "site_ray" in names and (plain == null or plain == Vector3.ONE))
	var code := FileAccess.get_file_as_string("res://landscape/shaders/sky_baked.gdshaderinc")
	_check("le voile vaut 1 quand personne ne le pose", code.contains("uniform vec3 site_dust = vec3(1.0);") and code.contains("uniform vec3 site_ray = vec3(1.0);"))
