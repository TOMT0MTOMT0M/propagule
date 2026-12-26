extends SceneTree
## Preuve du ciel de nuit du monde ouvert (spec 037, étape 1), sans fenêtre et sans charger le monde : la
## vraie lumière (`world/open_light.gd`) sur un paysage de doublure, à des heures écrites.
##
##   godot --headless --path godot --script res://weather/open_sky_proof.gd
##
## Règles 2 (même heure, même ciel), 3 (plus de nuage blanc sous −2°), 10 (le jour ne change pas), puis la
## place de la lune et le passage d'un jour à l'autre. Rend `OPEN-SKY: PASS`.
##
## La règle 3 refait ici le calcul du shader, hors bruit : fond, lune et nuages de `night_sky`, reste du
## ciel de jour et de ses nuages. L'image, elle, se juge en jeu.

const Light := preload("res://world/open_light.gd")
const OpenSky := preload("res://weather/open_sky.gd")
const LAKE := preload("res://world/shaders/open_lake.gdshader")
const KEYS: Array[StringName] = [
	&"night", &"night_gain", &"moon_dir", &"cloud_day", &"cloud_shade", &"dusk_air",
	&"star_light"
]
const LUMA := Vector3(0.2126, 0.7152, 0.0722)
## Un côté de nuage au soleil et un à l'ombre, tels que cuits (mesurés sur la cuisson refaite).
const BRIGHT := Vector3(2.7, 2.2, 1.7)
const SHADY := Vector3(0.30, 0.35, 0.39)
## `CLOUD_SHADED` de `night_sky.gdshaderinc`.
const SHADED := 0.45
## Clarté du ciel de jour à 25° de haut, vers le couchant, vers la lune et à l'opposé, par heure
## (atmosphère du jeu, calculée à part).
const DAY_SKY := {
	1.42: [0.038565, 0.021407, 0.020921],
	1.5: [0.019909, 0.009285, 0.009593],
	1.6: [0.007448, 0.002493, 0.002874],
	1.8: [0.000627, 0.000047, 0.000097],
	2.2: [0.000014, 0.0, 0.0],
	2.6: [0.0, 0.000001, 0.000009],
	2.7: [0.000331, 0.000717, 0.001329],
	2.75: [0.008334, 0.008485, 0.011559],
}
const LIMIT := 3.5
## Une image à 60 par seconde, la nuit, en dormant (huit fois plus vite) : un millième d'heure.
const IMAGE := 0.001

var _bad := 0


class Holder:
	var near_material := ShaderMaterial.new()
	var sun := Vector3.ZERO
	var cloud := 0.0


class Stand:
	extends Node3D
	var _environment := Environment.new()
	var _sun := DirectionalLight3D.new()
	var _dome := ShaderMaterial.new()
	var _water := ShaderMaterial.new()
	var _contact := Holder.new()
	var _grade := Holder.new()
	var ground := Holder.new()

	func _init() -> void:
		_sun.light_energy = 4.4
		add_child(_sun)


func _initialize() -> void:
	var land := Stand.new()
	var light := _light(land, 1)
	# La vie entière, pas à pas, contre la même heure prise d'un coup.
	var steps := 0
	var same := 0
	var leap := 0.0
	var last := []
	for i in 3001:
		var hour := i * IMAGE
		light.apply(hour)
		var now := [0, 4, 6].map(func(at: int) -> float: return _read(land)[at])
		for k in last.size():
			leap = maxf(leap, absf(now[k] - last[k]))
		last = now
		if i % 100 != 0:
			continue
		var fresh := Stand.new()
		_light(fresh, 1).apply(hour)
		steps += 1
		same += int(_read(land) == _read(fresh))
		fresh.free()
	_check("règle 2 : même jour, même heure, même ciel (%d sur %d)" % [same, steps], same == steps)
	_check("règle 11 : pas de saut d'une image à l'autre (%.3f au plus)" % leap, leap < 0.02)
	light.apply(3.0)
	var ends := _read(land)
	light.apply(0.0)
	_check("règle 11 : la fin d'un jour est le début du suivant", _near(ends, _read(land)))

	var days := 0
	var changed := 0
	for i in 301:
		var hour := i * 0.01
		light.apply(hour)
		if light.height_at(hour) >= 14.0:
			days += 1
			var now := _read(land)
			var plain: bool = now[3] == Vector3.ONE and now[4] == 1.0 and now[5] == Vector3.ZERO
			changed += int(now[0] != 0.0 or now[1] != 1.0 or not plain)
	_check("règle 10 : %d heures à 14° et plus, %d changées" % [days, changed], days > 40 and changed == 0)
	light.runs = false
	light.apply(0.0)
	_check("règle 10 : l'heure figée des pilotes non plus", _read(land)[3] == Vector3.ONE and _read(land)[0] == 0.0)
	light.runs = true

	for hour: float in DAY_SKY:
		light.apply(hour)
		var high := light.height_at(hour)
		for side in 3:
			_white(land, hour, high, side)

	var early := 0
	for i in 301:
		light.apply(i * 0.01)
		var stars: float = land._dome.get_shader_parameter("star_light")
		early += int(stars > 0.0 and light.height_at(i * 0.01) >= -2.0)
	light.apply(1.4)
	var held: float = land._environment.ambient_light_energy
	for i in 50:
		light.apply(1.4)
	_check("l'ambiance tenue à la même heure ne dérive pas", land._environment.ambient_light_energy == held)
	light.apply(2.2)
	var full: float = land._dome.get_shader_parameter("star_light")
	_check("règle 4 : aucune étoile avant −2°, toutes à minuit", early == 0 and full == 1.0)
	var moon: Vector3 = land._dome.get_shader_parameter("moon_dir")
	var apart := rad_to_deg(moon.angle_to(land._sun.basis.z))
	_check("règle 5 : la lune du ciel est celle de la lampe (%.2f° d'écart)" % apart, apart < 1.0)

	var bare := Stand.new()
	var off := _light(bare, 1)
	off.sky.free()
	off.sky = null
	off.apply(2.2)
	var written := KEYS.filter(func(key: StringName) -> bool: return bare._dome.get_shader_parameter(key) != null)
	_check("--night-sky=off : rien n'est écrit", written.is_empty())

	var names := PackedStringArray()
	for uniform: Dictionary in LAKE.get_shader_uniform_list():
		names.append(uniform.name)
	var told := KEYS.filter(func(key: StringName) -> bool: return String(key) in names)
	_check("les lacs recopient tout, sauf l'air (%d)" % told.size(), told.size() == KEYS.size() - 1)
	land.free()
	bare.free()
	print("OPEN-SKY: %s" % ("PASS" if _bad == 0 else "FAIL (%d)" % _bad))
	quit(0 if _bad == 0 else 1)


func _light(land: Stand, world_seed: int) -> Light:
	var light := Light.new(land)
	light.take_day()
	light.runs = true
	light.sky = OpenSky.new(world_seed, land._dome, light)
	land.add_child(light.sky)
	return light


func _read(land: Stand) -> Array:
	return KEYS.map(func(key: StringName) -> Variant: return land._dome.get_shader_parameter(key))


func _near(a: Array, b: Array) -> bool:
	for i in a.size():
		var gap: float = (a[i] - b[i]).length() if a[i] is Vector3 else absf(a[i] - b[i])
		if gap > 0.001:
			return false
	return true


## Un nuage épais comparé au ciel juste à côté, à 25° de haut, comme `sky.gdshader` les compose.
func _white(land: Stand, hour: float, high: float, side: int) -> void:
	var night: float = land._dome.get_shader_parameter("night")
	var gain: float = land._dome.get_shader_parameter("night_gain")
	var moon: Vector3 = land._dome.get_shader_parameter("moon_dir")
	var turn: float = [Light.DUSK_TURN, Light.MOON.y, 150.0][side]
	var way := Basis.from_euler(Vector3(deg_to_rad(-25.0), PI + deg_to_rad(turn), 0.0)).z
	var mu := maxf(way.dot(moon), 0.0)
	var worst := 0.0
	var energy := 1.0 / gain
	var plain: float = energy * float(DAY_SKY[hour][side])
	var dark := Vector3(0.020, 0.034, 0.070).lerp(Vector3(0.002, 0.005, 0.018), pow(way.y, 0.45))
	dark += Vector3(0.014, 0.022, 0.040) * pow(mu, 6.0)
	for face: Vector3 in [BRIGHT, SHADY]:
		var clear := face.dot(LUMA)
		var sunny := maxf(1.0 - SHADED / clear, 0.0)
		var shade: float = land._dome.get_shader_parameter("cloud_shade")
		var lit: Vector3 = land._dome.get_shader_parameter("cloud_day")
		var day := (face * (Vector3.ONE * shade + (lit - Vector3.ONE * shade) * sunny)).dot(LUMA) * energy
		var relief := face.dot(Vector3(0.3, 0.5, 0.2)) * 0.6
		var cloud := Vector3(0.001, 0.003, 0.009).lerp(
			Vector3(0.024, 0.033, 0.056), clampf(relief * 2.2 - 0.45, 0.0, 1.0)
		)
		cloud += Vector3(0.11, 0.14, 0.21) * 0.22 * pow(mu, 14.0) * (1.0 - relief * 0.6)
		var thick := smoothstep(0.05, 0.6, 0.35)
		var veiled := dark.lerp(cloud, thick).dot(LUMA)
		var sky := lerpf(plain, dark.dot(LUMA), night)
		worst = maxf(worst, lerpf(day, veiled, night) / sky)
	var where: String = ["le couchant", "la lune", "l'opposé"][side]
	_check("règle 3 : h %.2f, soleil %.1f°, vers %s : nuage %.2f fois le ciel" % [hour, high, where, worst], worst <= LIMIT)


func _check(what: String, good: bool) -> void:
	_bad += int(not good)
	print("OPEN-SKY: %s %s" % ["ok  " if good else "RATÉ", what])
