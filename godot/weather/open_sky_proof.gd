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
const OpenLakes := preload("res://world/open_lakes.gd")
## Le bleu de `NIGHT_BODY`, dans ce shader.
const NIGHT_BLUE := 0.0064
const KEYS: Array[StringName] = [
	&"night", &"night_gain", &"moon_dir", &"cloud_day", &"cloud_shade", &"dusk_air",
	&"star_light", &"cloud_turn", &"cloud_hides", &"moon_sun", &"moon_size", &"moon_tone",
	&"moon_light", &"milky_light", &"cloud_moon", &"low_sky", &"star_air", &"dusk_belt", &"cloud_dusk",
	&"rain_lid"
]
## Rangs, dans `KEYS`, de ce qui suit la lune : elle vieillit d'un jour à l'autre, à une heure où rien d'elle ne se voit.
const MOONS: Array[int] = [2, 9, 11, 12, 13]
const SEEDS: Array[int] = [1, 7, 4021]
const NIGHTS := 16
const LUMA := Vector3(0.2126, 0.7152, 0.0722)
## Un côté de nuage au soleil et un à l'ombre, tels que cuits (mesurés sur la cuisson refaite).
const BRIGHT := Vector3(2.7, 2.2, 1.7)
const SHADY := Vector3(0.30, 0.35, 0.39)
## Mesurés sur la voûte de la rive. Celle du monde ouvert est adoucie : un côté à l'ombre y a une clarté de 0,35 au milieu
## au lieu de 0,38 (calcul, 1 685 points opaques). Gardés tels quels, l'image étant acceptée : ils ne servent qu'entre le
## jour et le crépuscule. La nuit, soleil sous -6°, la part qu'ils règlent est nulle (`LIT` et `SHADE`, `open_sky.gd`).
## `DUSK_SHADE` et `CLOUD_SHADED` de `night_sky.gdshaderinc`.
const DUSK_SHADE := Vector3(1.376, 0.927, 0.797)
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
	2.86: [0.2778, 0.2484, 0.3152, 0.1126],
}
## Le soleil au ras de l'horizon : clarté du ciel au ras de la mer sur le côté du soleil, à 152° de lui et à
## l'opposé, bas du ciel rempli (`low_sky`), puis moyenne de la voûte. Calculés à part.
const LOW_HORIZON := {
	1.2: [0.1040, 0.1192, 0.1249, 0.1471],
	1.25: [0.0689, 0.0728, 0.0751, 0.1141],
	1.3: [0.0457, 0.0440, 0.0448, 0.0838],
	2.79: [0.0364, 0.0339, 0.0341, 0.0669],
	2.81: [0.0516, 0.0511, 0.0520, 0.0927],
	2.825: [0.0695, 0.0736, 0.0759, 0.1148],
	2.84: [0.0935, 0.1051, 0.1097, 0.1382],
}
## La mer au bord de sa nappe : part que la brume lui prend, ce que son miroir y rend du ciel, ce que la
## houle en ôte de jour, et ce qu'elle lui ajoute de nuit pour compenser la brume.
const SEA_FOGGED := 0.428
const SEA_FACE := 0.875
const SEA_SWELL := 0.62
const SEA_LIFT := 1.747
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
## Une fougère claire, la litière et un brin d'herbe : ce qu'ils renvoient. Puis la lumière de l'air sous un bois, la
## nuit, et celle de la lune. Calés sur les images du 27/12 (fougère 73, sol 18 sur 255 ; troncs gris pour la teinte).
const FERN := Vector3(0.215, 0.310, 0.100)
const LITTER := Vector3(0.056, 0.050, 0.040)
const BLADE := Vector3(0.100, 0.117, 0.050)
const WOOD_AIR := Vector3(0.0756, 0.1550, 0.3893)
const MOON_AIR := Vector3(0.32, 0.48, 1.0)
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
			plain = plain and now[KEYS.find(&"dusk_belt")] == Vector4.ZERO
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
	_sea_line(land, light)
	_leaves(land, light)
	_belt(land, light)
	_underside(land, light)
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
	var graded: Vector3 = bare._grade.sky_sun
	_check("--night-sky=off : rien n'est écrit, et l'étalonnage lit la lampe", written.is_empty() and graded == Vector3.ZERO)

	var names := PackedStringArray()
	for uniform: Dictionary in LAKE.get_shader_uniform_list():
		names.append(uniform.name)
	var told := KEYS.filter(func(key: StringName) -> bool: return String(key) in names)
	_check("les lacs recopient tout, sauf l'air (%d)" % told.size(), told.size() == KEYS.size() - 1)
	# Sous un nuage noir, à 27 degrés de plongée : le bleu doit passer le seuil où l'écran le met à zéro (0,005).
	var near_glow := OpenLakes.NIGHT_GLOW
	var near_blue := NIGHT_BLUE * near_glow.z * smoothstep(near_glow.x, near_glow.y, 0.454) * (1.0 - 0.16)
	_check("eau proche : %.4f de bleu sous la lune, %.4f sans" % [near_blue, near_blue * 0.6], near_blue > 0.005 and near_blue * 0.6 > 0.003)
	_check("eau proche : le shader seul garde l'eau d'avant", LAKE.code.count("vec4(0.34, 0.60, 1.0, 0.0)") == 2)
	_check("eau proche : ce bleu est bien celui du shader", "NIGHT_BODY = vec3(0.0018, 0.0036, %.4f);" % NIGHT_BLUE in LAKE.code)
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
		var gap: float = (a[i] - b[i]).length() if a[i] is Vector3 or a[i] is Vector4 else absf(a[i] - b[i])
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
## couleur d'ambiance sur sa pente, puis la brume. Aucune lumière directe : l'ombre d'une pente. Le moteur
## multiplie la part du ciel par l'énergie du fond, et la couleur seule par `ambient_light_energy` : `DAWN_KEEP`,
## qui entre dans la seconde, ne touche pas le ciel de jour.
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


## Le soleil au ras de l'horizon, la mer au loin reste sous le ciel qui la touche, sur les côtés et à l'opposé :
## de l'autre côté, le ciel est quatre fois plus clair qu'elle.
func _sea_line(land: Stand, light: Light) -> void:
	for hour: float in LOW_HORIZON:
		light.apply(hour)
		var air := land._environment
		var night: float = land._dome.get_shader_parameter("night")
		var dusk: float = (land._dome.get_shader_parameter("dusk_air") as Vector3).dot(LUMA)
		var haze := air.fog_light_color.srgb_to_linear().get_luminance() * air.fog_light_energy
		haze = lerpf(haze, dusk * FOG_BLUR + float(LOW_HORIZON[hour][3]), air.fog_aerial_perspective)
		var face := SEA_FACE * lerpf(SEA_SWELL, 1.0, night) * lerpf(1.0, SEA_LIFT, night)
		var worst := 0.0
		for side in 3:
			var sky: float = LOW_HORIZON[hour][side]
			worst = maxf(worst, lerpf(sky * face, haze, SEA_FOGGED) / sky)
		_check("mer : h %.3f, %.2f fois le ciel qui la touche au plus" % [hour, worst], worst < 1.0)


## Les feuillages : rien de changé de jour, une fougère bien moins claire la nuit, un feuillage sombre à peine
## moins, et des taches de lune dans les bois seulement.
func _leaves(land: Stand, light: Light) -> void:
	_check("feuillages : le jour ne change pas", OpenSky.leaf_sky(0.0) == Vector4(1.0, 1.0, 1.0, 0.0))
	var night := OpenSky.leaf_sky(1.0)
	var fern := night.y / (1.0 + 8.4 * night.w * 0.27)
	var crown := night.y / (1.0 + 8.4 * night.w * 0.08)
	_check("feuillages : de nuit, %.2f d'une fougère, %.2f d'une couronne" % [fern, crown], fern < 0.4 and crown > 0.6)
	# La fougère claire sous l'air bleu du bois et le sol à côté d'elle, puis le pré, qui ne doit pas s'assombrir.
	var before := _frond(FERN, 0.65, 6.0, 0.0)
	var after := _frond(FERN, 0.65, 6.0, OpenSky.leaf_dull(1.0))
	var ground := (WOOD_AIR * LITTER).dot(LUMA)
	var said := [before.dot(LUMA) / ground, after.dot(LUMA) / ground, _vivid(before), _vivid(after)]
	_check("fougères : %.1f puis %.1f fois le sol, couleur de %.2f à %.2f" % said, said[1] < 3.6 and said[1] > 2.0 and said[3] < said[2] * 0.55)
	var blade := _limb(BLADE, 0.3, 0.0, 1.0)
	var lost := (blade * MOON_AIR).dot(LUMA) / (BLADE * MOON_AIR).dot(LUMA)
	_check("pré sous la lune : %.3f fois sa clarté" % lost, absf(lost - 1.0) < 0.03)
	var early := OpenSky.leaf_dull(1.0 - smoothstep(-6.0, 4.0, -0.6))
	_check("feuillages : leur couleur ne part pas avant la nuit (%.3f)" % early, early == 0.0)
	var sky: Node = light.sky
	var spots := []
	for hour: float in [0.5, 1.5, 2.2]:
		light.apply(hour)
		spots.append(sky._sent[&"moon_gaps"])
	land.ground.shade = Woods.new()
	light.apply(2.2)
	spots.append(sky._sent[&"moon_gaps"])
	light.apply(0.5)
	spots.append(sky._sent[&"moon_gaps"])
	land.ground.shade = null
	light.apply(2.2)
	var kept := OpenSky.GAPS if not OpenSky.closed else 0.0
	_check("taches de lune : %s" % [spots], spots[0] == 0.0 and spots[2] == 0.0 and spots[4] == 0.0 and is_equal_approx(spots[3], kept))


## Une feuille et la nuit : `night_limb`, puis `leaf_glow`, de `cloud_light.gdshaderinc`.
func _limb(limb: Vector3, greyed: float, dimmed: float, dull: float) -> Vector3:
	var luma := limb.dot(LUMA)
	return limb.lerp(Vector3(1.607, 0.884, 0.362) * luma, greyed * dull) / (1.0 + dimmed * dull * maxf(luma - 0.08, 0.0))


func _frond(limb: Vector3, greyed: float, dimmed: float, dull: float) -> Vector3:
	var worn := _limb(limb, greyed, dimmed, dull)
	var night := OpenSky.leaf_sky(1.0)
	var luma := worn.dot(LUMA)
	var glow := worn.lerp(Vector3.ONE * luma, 0.6 * night.w) / (1.0 + 8.4 * night.w * luma)
	return worn * WOOD_AIR + glow * Vector3(0.055, 0.070, 0.095) * Vector3(night.x, night.y, night.z) * 0.8


## Écart entre la plus forte et la plus faible des couleurs, telles que l'écran les montre à peu près.
func _vivid(tone: Vector3) -> float:
	var most := maxf(tone.x, maxf(tone.y, tone.z))
	var least := minf(tone.x, minf(tone.y, tone.z))
	return 1.0 - pow(least / most, 1.0 / 2.2)


## Le côté des nuages à l'ombre, le soir : plus rouge que vert, de la même clarté, et l'aube comme elle était.
func _underside(land: Stand, light: Light) -> void:
	var worn := SHADY * DUSK_SHADE
	var held := worn.dot(LUMA) / SHADY.dot(LUMA)
	_check("dessous des nuages : rouge %.2f fois le vert, clarté %.3f fois" % [worn.x / worn.y, held], worn.x > worn.y * 1.2 and absf(held - 1.0) < 0.01)
	var parts := []
	for hour: float in [0.0, 1.25, 2.75, 2.825, 2.85]:
		light.apply(hour)
		parts.append((land._dome.get_shader_parameter("cloud_dusk") as Vector3).length())
	var full := 0.0 if OpenSky.teal else 1.0
	var good: bool = parts[0] == 0.0 and is_equal_approx(parts[1], full) and parts[2] + parts[3] + parts[4] == 0.0
	_check("dessous des nuages : le soir seul %s" % [parts], good)


## Dos au soleil bas, aube et soir, par pas de 0,01 h : gris-bleu au ras de l'horizon, rose pâle au-dessus, sans
## ocre, et le bas du ciel ne creuse pas.
func _belt(land: Stand, light: Light) -> void:
	for span: Vector2i in [Vector2i(100, 150), Vector2i(265, 300)]:
		var steps := 0
		var ochre := 0.0
		var vivid := 0.0
		var rose := INF
		var shade := 0.0
		var hollow := INF
		var side := 0.0
		for i in range(span.x, span.y + 1):
			light.apply(i * 0.01)
			var high := light.height_at(i * 0.01)
			if high < -1.2 or high > 3.0:
				continue
			steps += 1
			var foot := _behind(land, high, 0.8, -1.0)
			var arch := _behind(land, high, 5.0, -1.0)
			ochre = maxf(ochre, arch.x / arch.z)
			vivid = maxf(vivid, 1.0 - minf(arch.x, minf(arch.y, arch.z)) / maxf(arch.x, maxf(arch.y, arch.z)))
			if high > -0.6 and high < 2.0:
				rose = minf(rose, arch.x / maxf(arch.y, arch.z))
			if high < 0.4:
				shade = maxf(shade, (foot.x / foot.z) / (arch.x / arch.z))
			hollow = minf(hollow, foot.dot(LUMA) / _behind(land, high, 7.5, -1.0).dot(LUMA))
			var belt: Vector4 = land._dome.get_shader_parameter("dusk_belt")
			var seen := _behind(land, high, 5.0, 0.68)
			land._dome.set_shader_parameter("dusk_belt", Vector4.ZERO)
			side = maxf(side, (seen - _behind(land, high, 5.0, 0.68)).length())
			land._dome.set_shader_parameter("dusk_belt", belt)
		var when := "soir" if span.x < 200 else "aube"
		var said := [when, steps, ochre, vivid, rose]
		_check("dos au soleil, %s (%d pas) : rouge à %.2f fois le bleu au plus, couleur %.2f, rose %.2f" % said, steps > 10 and ochre < 1.6 and vivid < 0.45 and rose > 0.95)
		_check("dos au soleil, %s : au ras de l'horizon, %.2f fois moins rose ; clarté %.2f du ciel à 7,5°" % [when, shade, hollow], shade < 0.75 and hollow > 0.9)
		_check("%s : le côté du soleil ne change pas (%.4f)" % [when, side], side == 0.0)


## Le ciel à `tall` degrés, à un cap dont l'écart au soleil a `apart` pour cosinus : `sky.gdshader`, air compris, sans
## nuage ni étoile.
func _behind(land: Stand, high: float, tall: float, apart: float) -> Vector3:
	var up := sin(deg_to_rad(tall))
	var air := _air(up, apart, high)
	var low: float = land._dome.get_shader_parameter("low_sky")
	var mu := up * sin(deg_to_rad(high)) + sqrt(1.0 - up * up) * cos(deg_to_rad(high)) * apart
	var filled := low * (1.0 - smoothstep(0.0, 0.12, up)) * (1.0 - smoothstep(0.55, 0.95, mu)) * 0.8
	air = air.lerp(_air(0.13, apart, high), filled)
	var belt: Vector4 = land._dome.get_shader_parameter("dusk_belt")
	var part := belt.x * (1.0 - smoothstep(-0.35, 0.35, apart)) * (1.0 - smoothstep(0.40, 0.80, up))
	var shaded := belt.z * (1.0 - smoothstep(belt.y * 0.4, belt.y * 1.6 + 0.02, up))
	var hue := Vector3(1.146, 0.958, 0.988).lerp(Vector3(1.444, 0.878, 0.898), belt.w)
	hue = hue.lerp(Vector3(0.890, 1.011, 1.213), shaded).lerp(Vector3(0.891, 1.002, 1.296), smoothstep(0.12, 0.40, up))
	if part > 0.0:
		air = air.lerp(hue * air.dot(LUMA), part)
	var night: float = land._dome.get_shader_parameter("night")
	var dark := Vector3(0.020, 0.034, 0.070).lerp(Vector3(0.002, 0.005, 0.018), pow(up, 0.45))
	return air * land._environment.background_energy_multiplier * (1.0 - night) + dark * night


## `sky_light` d'`atmosphere.gdshaderinc`, longueurs en kilomètres.
func _air(up: float, apart: float, high: float) -> Vector3:
	var sun := deg_to_rad(high)
	var mu := up * sin(sun) + sqrt(1.0 - up * up) * cos(sun) * apart
	var start := 6371.25
	var along := start * maxf(up, 0.004)
	var reach := -along + sqrt(along * along - start * start + 6451.0 * 6451.0)
	var depth := Vector3.ZERO
	var ray := Vector3.ZERO
	var haze := Vector3.ZERO
	for i in 20:
		var from := pow(i / 20.0, 2.0) * reach
		var to := pow((i + 1) / 20.0, 2.0) * reach
		var t := (from + to) * 0.5
		var r := sqrt(start * start + 2.0 * t * along + t * t)
		var thick := _thick(r) * (to - from)
		depth += thick * 0.5
		var lit := _left(depth) * _sunlight(r, start * sin(sun) + t * mu)
		ray += lit * thick.x
		haze += lit * thick.y
		depth += thick * 0.5
	var small := 0.0597 * (1.0 + mu * mu) + 0.035
	var g := 0.78
	var large := 0.1194 * (1.0 - g * g) * (1.0 + mu * mu) / ((2.0 + g * g) * pow(1.0 + g * g - 2.0 * g * mu, 1.5)) + 0.03
	return 20.0 * (ray * Vector3(5.8e-3, 13.5e-3, 33.1e-3) * small + haze * 3.2e-3 * large)


func _thick(r: float) -> Vector3:
	var h := maxf(r - 6371.0, 0.0)
	return Vector3(exp(-h / 8.0), exp(-h / 1.1), maxf(0.0, 1.0 - absf(h - 25.0) / 15.0))


func _left(depth: Vector3) -> Vector3:
	var lost := Vector3(5.8e-3, 13.5e-3, 33.1e-3) * depth.x + Vector3.ONE * 3.52e-3 * depth.y
	lost += Vector3(0.65e-3, 1.88e-3, 0.085e-3) * depth.z
	return Vector3(exp(-lost.x), exp(-lost.y), exp(-lost.z))


## Ce qui arrive du soleil à `r` du centre de la Terre ; `along` : ce rayon projeté vers lui.
func _sunlight(r: float, along: float) -> Vector3:
	var reach := -along + sqrt(maxf(along * along - r * r + 6451.0 * 6451.0, 0.0))
	var depth := Vector3.ZERO
	for i in 6:
		var from := pow(i / 6.0, 2.0) * reach
		var to := pow((i + 1) / 6.0, 2.0) * reach
		var t := (from + to) * 0.5
		depth += _thick(sqrt(maxf(r * r + 2.0 * t * along + t * t, 0.0))) * (to - from)
	return _left(depth)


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
	# Sans éclairage global, à découvert et sans lune, la couleur d'ambiance ne passe pas sous celle d'avant.
	light.day = bare
	light.apply(2.2)
	var air := land._environment
	var colour := (1.0 - air.ambient_light_sky_contribution) * air.ambient_light_energy
	var plain := 0.92 * Light.NIGHT_POWER
	_check("à découvert, sans lune ni éclairage global : air à %.3f, %.3f avant" % [colour, plain], colour >= plain * 0.999)
	# Avec : la lune pleine laisse à sa lampe d'éclairer, et l'air ne double pas quand elle manque.
	land._profile.sdfgi = true
	air.sdfgi_enabled = true
	light.day = full
	light.apply(2.2)
	var moonlit := _under_trees(land)
	light.day = bare
	light.apply(2.2)
	var left := _under_trees(land) / moonlit
	_check("à découvert, à minuit : %.2f fois l'air de la pleine lune sans elle" % left, left > 1.0 and left < 1.6)
	_edge(land, light, full, bare)
	# Sans lune, le sol du premier plan garde un fond : il tombait à un huitième.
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


## De la prairie au bois, à minuit : l'air monte (la carte y est cachée par les couronnes, pas comptées ici)
## sans doubler d'un coup, et ne redescend jamais.
func _edge(land: Stand, light: Light, full: int, bare: int) -> void:
	var woods := Woods.new()
	land.ground.shade = woods
	for day: int in [full, bare]:
		light.day = day
		var first := 0.0
		var last := 0.0
		var step := 0.0
		var back := 0
		for i in 21:
			woods.cover = i * 0.05
			light.apply(2.2)
			var now := _under_trees(land)
			if i == 0:
				first = now
			else:
				step = maxf(step, now / last)
				back += int(now < last * 0.999)
			last = now
		var whole := last / first
		var when := "pleine lune" if day == full else "sans lune"
		_check("lisière, %s : %.2f fois en tout, %.3f par vingtième de couvert" % [when, whole, step], whole < 3.0 and step < 1.15 and back == 0)
	land.ground.shade = null
	light.day = bare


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
