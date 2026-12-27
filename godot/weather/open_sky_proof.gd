extends SceneTree
## Preuve du ciel de nuit du monde ouvert (spec 037), sans fenêtre et sans charger le monde : la
## vraie lumière (`world/open_light.gd`) sur un paysage de doublure, à des heures écrites.
##
##   godot --headless --path godot --script res://weather/open_sky_proof.gd
##
## Une colline du fond, jamais plus claire que le ciel, est calculée de même. Règles 2 (même heure, même ciel), 3 (plus de nuage blanc sous −2°), 10 (le jour ne change pas), puis la
## place de la lune et le passage d'un jour à l'autre. Rend `OPEN-SKY: PASS`.
##
## La règle 3 refait ici le calcul du shader, hors bruit : fond, lune et nuages de `night_sky`, reste du
## ciel de jour et de ses nuages. L'image, elle, se juge en jeu.

const Light := preload("res://world/open_light.gd")
const OpenSky := preload("res://weather/open_sky.gd")
const Grade := preload("res://landscape/grade.gd")
const LAKE := preload("res://world/shaders/open_lake.gdshader")
const KEYS: Array[StringName] = [
	&"night", &"night_gain", &"moon_dir", &"cloud_day", &"cloud_shade", &"dusk_air",
	&"star_light", &"cloud_turn", &"cloud_hides", &"moon_sun", &"moon_size", &"moon_tone",
	&"moon_light", &"milky_light", &"cloud_moon"
]
## Rangs, dans `KEYS`, de ce qui suit la lune : elle vieillit d'un jour à l'autre, à une heure où rien d'elle ne se voit.
const MOONS: Array[int] = [2, 9, 11, 12, 13]
const SEEDS: Array[int] = [1, 7, 4021]
const NIGHTS := 16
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
	2.636: [0.000331, 0.000717, 0.001329],
	2.713: [0.008334, 0.008485, 0.011559],
}
## Clarté du ciel de jour à l'horizon (3° de haut), mêmes trois côtés, puis sa moyenne sur la voûte.
const HORIZON := {
	1.25: [0.5298, 0.1418, 0.1531, 0.0729],
	1.3: [0.3727, 0.0893, 0.1052, 0.0540],
	1.35: [0.2511, 0.0506, 0.0675, 0.0388],
	1.4: [0.1738, 0.0255, 0.0410, 0.0263],
	1.45: [0.1212, 0.0107, 0.0232, 0.0168],
	1.5: [0.0853, 0.0038, 0.0124, 0.0102],
	1.55: [0.0612, 0.0012, 0.0062, 0.0059],
	1.6: [0.0431, 0.0002, 0.0028, 0.0032],
	2.713: [0.0003, 0.0121, 0.0340, 0.0098],
	2.795: [0.0599, 0.0932, 0.1487, 0.0497],
}
## Une colline du fond : part de lumière qu'elle rend, part que la brume lui prend, ce que la carte très
## floue garde de l'air de nuit, et le peu qui en arrive sur sa pente. Calés sur les images des étapes 1 et 1 bis.
const SLOPE := 0.155
const FOGGED := 0.3
const FOG_BLUR := 0.3
const DOME_SEEN := 0.1
## Sans éclairage global, ce qu'un tronc à couvert reçoit de la carte. Calé sur les images du lot 2 : h 1,5,
## 1,6 et 2,2 sous les mêmes arbres.
const TRUNK_DOME := 0.3
## Part de l'écart clair-sombre d'un gros nuage que l'aube doit garder, par heure.
const RELIEF := {2.795: 0.5, 2.873: 0.8, 2.938: 0.8, 2.98: 0.8}
const LIMIT := 3.5
## Une image à 60 par seconde, la nuit, en dormant (huit fois plus vite) : un millième d'heure.
const IMAGE := 0.001
const ASLEEP := 8.0

var _bad := 0


class Holder:
	var near_material := ShaderMaterial.new()
	var sun := Vector3.ZERO
	var shade: Woods


## Un bois, tel que `open_shade.gd` le dit.
class Woods:
	var eye := Vector2.ZERO
	var cover := 1.0

	func canopy_at(_at: Vector2) -> float:
		return cover


class Stand:
	extends Node3D
	var _environment := Environment.new()
	var _sun := DirectionalLight3D.new()
	var _dome := ShaderMaterial.new()
	var _water := ShaderMaterial.new()
	var _contact := Holder.new()
	var _grade := Grade.new()
	var _profile := {"sdfgi": true}
	var ground := Holder.new()

	func _init() -> void:
		_environment.sdfgi_enabled = true
		_grade._sun = _sun
		_grade._dome = _dome
		add_child(_grade)
		_sun.light_energy = 4.4
		_environment.fog_light_color = Color(0.62, 0.66, 0.72)
		_environment.fog_light_energy = 0.55
		_environment.fog_aerial_perspective = 0.82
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
		# La brume passe d'une couleur à l'autre en deux secondes d'aube : jugée à la vitesse du jeu, pas en dormant.
		var air := land._environment
		now.append_array([air.fog_aerial_perspective / ASLEEP, air.fog_light_energy / ASLEEP])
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
	_moons(land, light)
	_dawn(land, light)
	_notch(land, light)
	_wooded(land, light)

	var days := 0
	var changed := 0
	for i in 301:
		var hour := i * 0.01
		light.apply(hour)
		if light.height_at(hour) >= 14.0:
			days += 1
			var now := _read(land)
			var plain: bool = now[3] == Vector3.ONE and now[4] == 1.0 and now[5] == Vector3.ZERO and now[7] == Vector3.ZERO
			plain = plain and is_equal_approx(land._environment.fog_aerial_perspective, 0.82)
			plain = plain and is_equal_approx(land._environment.fog_light_energy, 0.55)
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

	_hills(land, light)
	var turned := 0
	var baked := PI + deg_to_rad(Light.DUSK_TURN)
	var dusk_way := Vector3(sin(baked), 0.0, cos(baked))
	for i in 301:
		light.apply(i * 0.01)
		var toward: Vector3 = land._dome.get_shader_parameter("cloud_turn")
		var high := light.height_at(i * 0.01)
		if high < 3.0 and toward.length() > 0.0:
			turned += int(rad_to_deg(toward.angle_to(dusk_way)) < 90.0)
		elif high < -0.6 and i >= 230:
			turned += 1
	for hour: float in RELIEF:
		light.apply(hour)
		var least := INF
		for turn: float in [Light.DUSK_TURN, Light.MOON.y, 150.0, Light.DAWN_TURN]:
			var way := Basis.from_euler(Vector3(deg_to_rad(-25.0), PI + deg_to_rad(turn), 0.0)).z
			var now := (_worn(land, BRIGHT, way) - _worn(land, SHADY, way)).dot(LUMA)
			land._dome.set_shader_parameter("cloud_turn", Vector3.ZERO)
			var baked_gap := (_worn(land, BRIGHT, way) - _worn(land, SHADY, way)).dot(LUMA)
			land._dome.set_shader_parameter("cloud_turn", OpenSky.cloud_turn(light.height_at(hour), light._course()))
			least = minf(least, now / baked_gap)
		_check("aube : h %.2f, un gros nuage garde %.0f %% de son relief" % [hour, least * 100.0], least >= RELIEF[hour])
	light.apply(1.1)
	var dusk: Vector3 = land._dome.get_shader_parameter("cloud_turn")
	_check("l'aube teinte les nuages du côté du lever, le soir garde sa cuisson", turned == 0 and dusk == Vector3.ZERO)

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
		if i in MOONS:
			continue
		var gap: float = (a[i] - b[i]).length() if a[i] is Vector3 else absf(a[i] - b[i])
		if gap > 0.001:
			return false
	return true


## Un nuage cuit à `face`, tel que `sky_cover` le rend dans la direction `way`.
func _worn(land: Stand, face: Vector3, way: Vector3) -> Vector3:
	var shade := Vector3.ONE * float(land._dome.get_shader_parameter("cloud_shade"))
	var lit: Vector3 = land._dome.get_shader_parameter("cloud_day")
	var toward: Vector3 = land._dome.get_shader_parameter("cloud_turn")
	var clear := face.dot(LUMA)
	var sunny := maxf(1.0 - SHADED / clear, 0.0)
	var worn := face * (shade + (lit - shade) * sunny)
	var flat := Vector3(way.x, 0.0, way.z).normalized()
	var warm := pow(0.5 + 0.5 * flat.dot(toward.normalized()), 3.0)
	var tint := (Vector3.ONE * lit.dot(LUMA)).lerp(lit, 0.55 + 0.45 * warm)
	var turning := face * (shade + (tint - shade) * sunny * 0.7)
	turning += face * minf(SHADED / clear, 1.0) * lit * 1.2 * warm
	return worn.lerp(turning, toward.length())


## Un nuage épais comparé au ciel juste à côté, à 25° de haut, comme `sky.gdshader` les compose.
func _white(land: Stand, hour: float, high: float, side: int) -> void:
	var night: float = land._dome.get_shader_parameter("night")
	var gain: float = land._dome.get_shader_parameter("night_gain")
	var moon: Vector3 = land._dome.get_shader_parameter("moon_dir")
	# Vers la lune : à 8° d'elle, là où un bord de nuage est le plus clair.
	var turn: float = [Light.DUSK_TURN, 0.0, 150.0][side]
	var way := Basis.from_euler(Vector3(deg_to_rad(-25.0), PI + deg_to_rad(turn), 0.0)).z
	if side == 1:
		way = moon.rotated(moon.cross(Vector3.UP).normalized(), deg_to_rad(8.0))
	var mu := maxf(way.dot(moon), 0.0)
	var away := way.angle_to(moon)
	var shine: float = land._dome.get_shader_parameter("moon_light")
	var worst := 0.0
	var energy := 1.0 / gain
	var plain: float = energy * float(DAY_SKY[hour][side])
	var dark := Vector3(0.020, 0.034, 0.070).lerp(Vector3(0.002, 0.005, 0.018), pow(way.y, 0.45))
	dark *= lerpf(lerpf(1.0, 0.55, sqrt(way.y)), 1.0, shine)
	dark += Vector3(0.014, 0.022, 0.040) * pow(mu, 6.0) * shine
	var behind := dark
	dark += Vector3(0.10, 0.13, 0.20) * exp(-away * 22.0) * shine
	for face: Vector3 in [BRIGHT, SHADY]:
		var worn := _worn(land, face, way)
		var day := worn.dot(LUMA) * energy
		# Un bord clair : aux deux tiers opaque, un peu de nuage encore entre lui et la lune.
		var near := 0.05 + 0.30 * exp(-away * 3.2) + 0.65 * exp(-away * 9.0)
		var clear := face.dot(LUMA)
		var lit := near * exp(-0.7 * 0.6)
		lit += (0.10 + 0.16 * exp(-away * 1.6)) * smoothstep(0.35, 1.9, clear) * exp(-0.7 * 0.5)
		lit *= 0.55 + 0.45 * smoothstep(0.25, 0.9, clear)
		var cloud := behind * 0.42 + Vector3(0.24, 0.285, 0.37) * lit * shine
		var thick := 0.65
		var veiled := dark.lerp(cloud, thick).dot(LUMA)
		var sky := lerpf(plain, dark.dot(LUMA), night)
		worst = maxf(worst, lerpf(day, veiled, night) / sky)
	var where: String = ["le couchant", "la lune", "l'opposé"][side]
	_check("règle 3 : h %.2f, soleil %.1f°, vers %s : nuage %.2f fois le ciel" % [hour, high, where, worst], worst <= LIMIT)


## Une colline du fond et le ciel derrière elle, comme le moteur les compose : l'air de la carte et la
## couleur d'ambiance sur sa pente, puis la brume. Aucune lumière directe : après le coucher seulement.
func _hills(land: Stand, light: Light) -> void:
	var before := INF
	for hour: float in HORIZON:
		light.apply(hour)
		var air := land._environment
		var night: float = land._dome.get_shader_parameter("night")
		var energy := air.background_energy_multiplier
		var from_sky := air.ambient_light_sky_contribution
		var dusk: float = (land._dome.get_shader_parameter("dusk_air") as Vector3).dot(LUMA)
		var dome: float = HORIZON[hour][3]
		var tone := air.ambient_light_color.srgb_to_linear().get_luminance()
		var given := (1.0 - from_sky) * air.ambient_light_energy * tone
		given += from_sky * energy * (dusk * DOME_SEEN + dome)
		var haze := air.fog_light_color.srgb_to_linear().get_luminance() * air.fog_light_energy
		haze = lerpf(haze, dusk * FOG_BLUR + dome, air.fog_aerial_perspective)
		var hill := lerpf(given * SLOPE, haze, FOGGED) * air.tonemap_exposure
		var sky := INF
		for side in 3:
			sky = minf(sky, HORIZON[hour][side] * energy * (1.0 - night) + [0.0261, 0.0369, 0.0261][side] * night)
		sky *= air.tonemap_exposure
		var evening := hour < 2.0
		var fine := hill <= sky * 1.02 and (not evening or hill <= before * 1.05)
		_check("colline : h %.2f, %.3f pour un ciel à %.3f au moins" % [hour, hill, sky], fine)
		before = hill if evening else INF


## Seize nuits de trois graines : règles 2, 5, 6 et 11.
func _moons(land: Stand, light: Light) -> void:
	var sky: Node = light.sky
	for world_seed in SEEDS:
		sky._seed = world_seed
		var fresh := Stand.new()
		var other := _light(fresh, world_seed)
		var same := 0
		var apart := 0.0
		var under := 0
		var wrong := 0
		var leap := 0.0
		var seam := 0.0
		var dark := 0
		for night in NIGHTS:
			light.day = night + 1
			other.day = night + 1
			var age := OpenSky.moon_age(world_seed, night + 1)
			var most := 0.0
			var last := -1.0
			for i in range(950, 3001, 5):
				var hour := i * IMAGE
				light.apply(hour)
				var moon: Vector3 = land._dome.get_shader_parameter("moon_dir")
				var shine: float = land._dome.get_shader_parameter("moon_light")
				var power := land._sun.light_energy
				if light.height_at(hour) < Light.MOON_LAMP:
					apart = maxf(apart, rad_to_deg(moon.angle_to(land._sun.basis.z)))
					under += int(moon.y <= 0.0 and power > 0.0)
					most = maxf(most, shine)
					# Énergie de la lampe, d'un pas de cinq images à l'autre.
					if last >= 0.0:
						leap = maxf(leap, absf(power - last) / 5.0)
					last = power
				else:
					last = -1.0
				under += int(moon.y <= 0.0 and shine > 0.0)
				# Presque pleine, son mince côté sombre ne dit rien. Le soir et le matin, le côté éclairé regarde le soleil du ciel.
				if i in [1000, 1250, 2800] and age > 0.05 and age < 0.95 and moon.y > 0.0 and absf(age - 0.5) > 0.1 and (age < 0.5) == (i < 2000):
					var lit: Vector3 = land._dome.get_shader_parameter("moon_sun")
					var sun: Vector3 = light._way(light.height_at(hour), light._course())
					var side := lit - moon * lit.dot(moon)
					wrong += int(side.normalized().dot((sun - moon * sun.dot(moon)).normalized()) < -0.15)
			dark += int(most < 0.1)
			other.apply(2.2)
			light.apply(2.2)
			same += int(_read(land) == _read(fresh))
			# Le changement de jour : la lune saute, mais rien d'elle ne pèse sur l'image.
			light.apply(3.0)
			seam = maxf(seam, light.night)
			light.day = night + 2
			light.apply(0.0)
			seam = maxf(seam, light.night)
		light.day = 1
		var first := OpenSky.moon_age(world_seed, 1)
		var high := rad_to_deg(asin(OpenSky.moon_way(first, 1.5).y))
		var whole := 0.5 - 0.5 * cos(TAU * first)
		print("OPEN-SKY: graine %d, première lune à %.2f, %.0f %% pleine, à %.0f° de haut" % [world_seed, first, whole * 100.0, high])
		_check("règle 2 : graine %d, %d nuits refaites à l'identique" % [world_seed, same], same == NIGHTS)
		_check("règle 5 : lampe et lune à %.3f° au plus ; %d fois sous l'horizon et allumée ; %d fois éclairée du mauvais côté" % [apart, under, wrong], apart < 1.0 and under == 0 and wrong == 0)
		_check("règle 6 : la première lune est grande et haute", whole > 0.5 and high > 30.0)
		_check("deux ou trois nuits sur huit presque sans lune (%d sur seize)" % dark, dark >= 4 and dark <= 6)
		_check("règle 11 : lampe %.4f par image au plus, la lune change d'âge de jour (nuit %.3f)" % [leap, seam], leap < 0.02 and seam == 0.0)
		fresh.free()
	sky._seed = 1


## L'aube, image par image : le soleil monte sans à-coup, et le ciel le suit de près.
func _dawn(land: Stand, light: Light) -> void:
	var pace := 0.0
	var behind := 0.0
	var before := light.height_at(2.0)
	for i in 9001:
		var hour := 2.0 + i / 9000.0
		light.apply(hour)
		var high := light.height_at(hour)
		pace = maxf(pace, high - before)
		before = high
		if absf(high) < 8.0:
			var sent: Vector3 = land._dome.get_shader_parameter("sun_dir")
			behind = maxf(behind, absf(rad_to_deg(asin(sent.y)) - high))
	_check("aube : %.2f° par seconde au plus, ciel en retard de %.3f°" % [pace * 60.0, behind], pace * 60.0 < 0.2 and behind < 0.05)


## Du coucher à la nuit et de la nuit au lever, à la vitesse du jeu : l'étalonnage ne fait pas de cran quand
## la lampe devient lune. Même calcul que `lift` dans `grade.gd`, qui éclaircit les ombres.
func _notch(land: Stand, light: Light) -> void:
	for span: Vector3 in [Vector3(1.0, 2.0, 3600.0), Vector3(2.0, 3.0, 9000.0)]:
		var worst := 0.0
		var at := 0.0
		var before := -1.0
		var toward := Vector3.ZERO
		var power := 0.0
		var swap := 0.0
		for i in int((span.y - span.x) * span.z):
			var hour := span.x + i / span.z
			light.apply(hour)
			var way: Vector3 = land._sun.basis.z
			if land._grade.has_method(&"sun_way"):
				way = land._grade.call(&"sun_way")
			var day := 1.0 - light.night
			var low := (1.0 - smoothstep(4.0, 16.0, rad_to_deg(asin(clampf(way.y, -1.0, 1.0))))) * day
			var lift := 0.45 * low + 0.18 * (1.0 - low) * day
			if before >= 0.0 and absf(lift - before) > worst:
				worst = absf(lift - before)
				at = hour
			before = lift
			# La lampe change de place d'un coup : elle doit être éteinte avant et après.
			if toward != Vector3.ZERO and toward.angle_to(land._sun.basis.z) > 0.1:
				swap = maxf(swap, maxf(power, land._sun.light_energy))
			toward = land._sun.basis.z
			power = land._sun.light_energy
		var when := "soir" if span.x < 2.0 else "aube"
		_check("%s : l'étalonnage bouge de %.4f par image au plus (h %.3f)" % [when, worst, at], worst < 0.004)
		_check("%s : lampe à %.4f quand elle passe de l'un à l'autre" % [when, swap], swap < 0.01)


## Sous les arbres : l'éclairage global ne se coupe pas, la nuit n'est jamais plus claire que le crépuscule,
## et sans lune elle est plus sombre que sous la pleine lune, sans tomber au noir.
func _wooded(land: Stand, light: Light) -> void:
	var full := 1
	var bare := 1
	for day in range(1, 9):
		var share: float = OpenSky.moon_share(OpenSky.moon_age(1, day))
		full = day if share > OpenSky.moon_share(OpenSky.moon_age(1, full)) else full
		bare = day if share < OpenSky.moon_share(OpenSky.moon_age(1, bare)) else bare
	land.ground.shade = Woods.new()
	for bounced: bool in [true, false]:
		land._profile.sdfgi = bounced
		light.day = full
		light.apply(1.2)
		land._environment.sdfgi_enabled = bounced
		var cut := 0
		var dusk := 0.0
		var worst := 0.0
		var least := INF
		var kept := []
		for day: int in [full, bare]:
			light.day = day
			for i in range(120, 281):
				light.apply(i * 0.01)
				cut += int(land._environment.sdfgi_enabled != bounced)
				if i < 150 or i > 265:
					continue
				var lit := _under_trees(land)
				if day == full and i == 150:
					dusk = lit
				worst = maxf(worst, lit / dusk)
				least = minf(least, lit / dusk)
				if i == 220:
					kept.append(lit / dusk)
		var how := "avec" if bounced else "sans"
		_check("bois %s éclairage global : coupé à %d pas" % [how, cut], cut == 0)
		_check("bois %s : la nuit monte à %.2f fois le crépuscule, et descend à %.2f" % [how, worst, least], worst <= 1.03 and least > 0.6)
		_check("bois %s : à minuit, %.2f sous la pleine lune, %.2f sans lune" % [how, kept[0], kept[1]], kept[1] < kept[0] * 0.95)
	land.ground.shade = null
	# À découvert : sans lune, l'air de nuit tombe de moitié environ ; à l'aube, il ne lâche pas le sol.
	light.day = full
	light.apply(2.2)
	var moonlit := _under_trees(land)
	light.day = bare
	light.apply(2.2)
	var left := _under_trees(land) / moonlit
	_check("à découvert, à minuit : %.2f fois l'air de la pleine lune sans elle" % left, left > 0.4 and left < 0.65)
	# Avec éclairage global, sans lune, le sol du premier plan garde un fond : il tombait à un huitième.
	land._profile.sdfgi = true
	land._environment.sdfgi_enabled = true
	light.apply(1.5)
	var evening := _under_trees(land)
	light.apply(2.2)
	var floor_left := _under_trees(land) / evening
	_check("à découvert, sans lune : %.2f fois l'air de h 1,5 sous l'éclairage global" % floor_left, floor_left > 0.4 and floor_left < 0.65)
	light.apply(2.74)
	var early := _far_ground(land)
	light.apply(2.8)
	var kept_far := _far_ground(land) / early
	_check("aube : le sol garde %.2f de son air de h 2,74 à 2,80" % kept_far, kept_far > 0.75)
	light.day = 1
	land._profile.sdfgi = true
	light.apply(0.0)
	land._environment.sdfgi_enabled = true


## Ce que la couleur d'ambiance donne au sol, hors de portée de l'éclairage global.
func _far_ground(land: Stand) -> float:
	var air := land._environment
	return (1.0 - air.ambient_light_sky_contribution) * air.ambient_light_energy * air.tonemap_exposure


## Ce qu'un tronc reçoit sous un couvert plein, hors lumière directe : par la carte si l'éclairage global
## tourne, sinon par la couleur d'ambiance, que rien ne cache.
func _under_trees(land: Stand) -> float:
	var air := land._environment
	var energy := air.background_energy_multiplier
	var dusk: float = (land._dome.get_shader_parameter("dusk_air") as Vector3).dot(LUMA) * energy
	if air.sdfgi_enabled:
		# Une fois dans la carte, une fois dans l'éclairage global : mesuré sur les images de nuit-2.
		return dusk * energy * air.tonemap_exposure
	var from_sky := air.ambient_light_sky_contribution
	var tone := air.ambient_light_color.srgb_to_linear().get_luminance()
	var given := (1.0 - from_sky) * air.ambient_light_energy * tone + from_sky * dusk * TRUNK_DOME
	return given * air.tonemap_exposure


func _check(what: String, good: bool) -> void:
	_bad += int(not good)
	print("OPEN-SKY: %s %s" % ["ok  " if good else "RATÉ", what])
