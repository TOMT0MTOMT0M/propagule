extends MeshInstance3D
## La mer du monde ouvert : un plan au niveau 0, jusqu'à l'horizon. Hors du sol dessiné, elle est peinte
## en terre, à plat, où la carte du monde en a. Ni vagues, ni lacs, ni rivières : ils viendront avec l'eau de la carte.
## `--far-sea=off` : le carré de 3 072 m d'avant, dont on voit le coin d'une hauteur.
## `--sea-sky=off` : le ciel d'avant dans la mer, sans
## nuages ni nuit. `--sea-absorb=off` : le corps et le fond sous un voile gris-vert, comme avant.

const OpenGround := preload("res://world/open_ground.gd")
const SHADER := preload("res://world/shaders/open_sea.gdshader")
## La plus grande part de sol visible autour du joueur, plus un pas du plan (m).
const HALF := 1536.0
const STRIDE := 48.0
## Le lointain : demi-côtés de ses anneaux carrés (m), et parts de chaque côté. Le dernier est à l'infini pour
## l'œil : du plus haut relief, il reste moins d'un dixième de degré sous l'horizon. Avec huit
## parts, la brume ne varie que de 2 % d'un cap à l'autre ; avec moins, elle dessinerait le carré.
const RINGS: Array[float] = [HALF, 2200.0, 3200.0, 4600.0, 8000.0, 20000.0, 800000.0]
const PARTS := 8
## Réglages du ciel que la mer reçoit déjà de la lumière du jour et de la cuisson.
const OWN: Array[StringName] = [&"sun_dir", &"sky_baked", &"sky_ray", &"sky_haze"]

var _matter: ShaderMaterial
var _dome: ShaderMaterial
## La matière du ciel, même quand la mer ne le reflète pas (`--sea-sky=off`) : elle s'y efface à l'horizon.
var _sky: ShaderMaterial
## Réglages que la mer partage avec le ciel, recopiés à chaque image.
var _shared: Array[StringName] = []
var _stir: Node3D
var _stirred: Shader
## Le sol, qui sait où il est dessiné et porte la carte des côtes ; nul, la mer reste un carré.
var _ground: Node3D
## Sans fond de mer dessiné autour du joueur : la variante qui ne lit ni l'image ni la profondeur.
var _bare: Shader
## Part du fond qu'on voit (`sea_thin`), et quand elle a été réglée (ms).
var _thin := 1.0
var _told := 0
## Morceaux moyens dont le sol a été vu posé en entier ; ils le restent tant qu'ils sont là.
var _laid := {}
## Morceau moyen -> la carte y voit la mer.
var _wet := {}


## `matter` : celle où la lumière du jour et la météo écrivent. `dome` : la matière du ciel, à refléter.
func wear(matter: ShaderMaterial, dome: ShaderMaterial = null) -> void:
	_matter = matter
	_sky = dome
	if "--far-sea=off" in OS.get_cmdline_user_args():
		var sheet := PlaneMesh.new()
		sheet.size = Vector2.ONE * HALF * 2.0
		mesh = sheet
	else:
		mesh = _wide_sheet()
		# Le shader ramène tout à moins de 5 000 m de l'œil.
		custom_aabb = AABB(Vector3(-7000.0, -100.0, -7000.0), Vector3(14000.0, 200.0, 14000.0))
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	gi_mode = GI_MODE_DISABLED
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.022
	noise.fractal_octaves = 3
	var ripples := NoiseTexture2D.new()
	ripples.width = 256
	ripples.height = 256
	ripples.noise = noise
	ripples.seamless = true
	ripples.as_normal_map = true
	ripples.bump_strength = 6.0
	ripples.generate_mipmaps = true
	matter.shader = SHADER
	matter.set_shader_parameter("ripples", ripples)
	matter.set_shader_parameter("sea_absorbs", not "--sea-absorb=off" in OS.get_cmdline_user_args())
	material_override = matter
	if dome == null or "--sea-sky=off" in OS.get_cmdline_user_args():
		return
	_dome = dome
	matter.set_shader_parameter("sea_sky", 1.0)
	matter.set_shader_parameter("sea_star_light", 0.0)
	var mine := {}
	for uniform: Dictionary in SHADER.get_shader_uniform_list():
		mine[StringName(uniform.name)] = true
	for uniform: Dictionary in dome.shader.get_shader_uniform_list():
		var key := StringName(uniform.name)
		if mine.has(key) and not key in OWN:
			_shared.append(key)


## Jusqu'à l'horizon, dès que la carte des côtes de `ground` est prête.
func reach(ground: Node3D) -> void:
	if not "--far-sea=off" in OS.get_cmdline_user_args():
		_ground = ground
		_bare = Shader.new()
		_bare.code = SHADER.code.replace("shader_type spatial;", "shader_type spatial;\n#define BARE")


## Le carré d'avant, puis les anneaux du lointain, à une hauteur de -1 que le shader lit et remet à zéro. Des
## places et des indices seulement, comme un lac : `under_water.gd` a déjà compilé ce format.
static func _wide_sheet() -> ArrayMesh:
	var places := PackedVector3Array()
	var order := PackedInt32Array()
	var side := PARTS + 1
	for j in side:
		for i in side:
			places.append(Vector3(2.0 * i / PARTS - 1.0, 0.0, 2.0 * j / PARTS - 1.0) * HALF)
	for j in PARTS:
		for i in PARTS:
			var at := j * side + i
			order.append_array(PackedInt32Array([at, at + 1, at + side, at + 1, at + side + 1, at + side]))
	# Le tour d'un carré, d'un demi-côté de 1 ; le premier anneau part des sommets mêmes du carré d'avant.
	var corners: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	var turn: Array[Vector2] = []
	for k in 4:
		for i in PARTS:
			turn.append(corners[k] + (corners[(k + 1) % 4] - corners[k]) * (float(i) / PARTS))
	var first := places.size()
	for half in RINGS:
		for one in turn:
			places.append(Vector3(one.x * half, -1.0, one.y * half))
	for ring in RINGS.size() - 1:
		for i in turn.size():
			var a := first + ring * turn.size() + i
			var b := first + ring * turn.size() + (i + 1) % turn.size()
			var c := a + turn.size()
			var d := b + turn.size()
			order.append_array(PackedInt32Array([a, c, d, a, d, b]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = places
	arrays[Mesh.ARRAY_INDEX] = order
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return made


## Les ondes des corps (`landscape/water_stir.gd`), comme `open_lakes.gd`. Après `wear`, et avant
## `under_water.gd`, qui tire sa variante de celle que porte la matière.
func wear_stir(stir: Node3D) -> void:
	_stir = stir
	_stirred = Shader.new()
	_stirred.code = SHADER.code.replace("shader_type spatial;", "shader_type spatial;\n#define STIR")
	_matter.shader = _stirred
	stir.bind(_matter)


## Au chargement : toutes les variantes, pour que l'une prenne la place de l'autre sans attendre.
func warm(warmup: Node) -> void:
	for shader: Shader in [SHADER, _stirred, _bare]:
		if shader != null:
			var matter := ShaderMaterial.new()
			matter.shader = shader
			warmup.add(mesh, matter)


## Suit le joueur par pas entiers, dans le repère de Godot : le motif, lui, tient au monde. Après le sol, dans la
## même image : sa fenêtre vient peut-être d'avancer.
func follow(eye: Vector2) -> void:
	var at := (eye / STRIDE).round() * STRIDE
	if position.x != at.x or position.z != at.y:
		position = Vector3(at.x, 0.0, at.y)
	if _ground != null:
		_tell_land()
	for key in _shared:
		var value: Variant = _dome.get_shader_parameter(key)
		if value != null and value != _matter.get_shader_parameter(key):
			_matter.set_shader_parameter(key, value)
	# Sous l'eau, la matière porte la variante d'`under_water.gd` : on n'y touche pas.
	if _matter.shader in [SHADER, _stirred, _bare]:
		var wanted: Shader = _stirred if _stir != null and _stir.awake else SHADER
		if _bare != null and _hides_floor():
			wanted = _bare
		if _matter.shader != wanted:
			_matter.shader = wanted


## Vrai une fois le fond de mer effacé, quand aucun morceau de sol dessiné ne descend sous la mer. Le fond
## revient à 768 m au moins, en une seconde et demie.
func _hides_floor() -> bool:
	var dry := _is_dry()
	var now := Time.get_ticks_msec()
	_thin = move_toward(_thin, 0.0 if dry else 1.0, (now - _told) / 1500.0)
	_told = now
	_matter.set_shader_parameter("sea_thin", _thin)
	return dry and _thin == 0.0


func _is_dry() -> bool:
	if _ground._middle[OpenGround.WIDE] == Vector2i.MAX:
		return false
	for index in _window():
		if _is_wet(index):
			return false
	return true


## Les neuf morceaux moyens autour du joueur, dans l'ordre où le shader les lit.
func _window() -> Array[Vector2i]:
	var middle: Vector2i = _ground._middle[OpenGround.WIDE]
	var around: int = OpenGround.KEPT[OpenGround.WIDE] >> 1
	var out: Array[Vector2i] = []
	for y in range(-around, around + 1):
		for x in range(-around, around + 1):
			out.append(middle + Vector2i(x, y))
	return out


## Le morceau descend-il sous la mer ? Pas encore là, la carte des côtes le dit : le compter comme de la mer
## faisait relire l'image à chaque passage, loin de toute côte.
func _is_wet(index: Vector2i) -> bool:
	var chunk: Variant = _ground.chunks[OpenGround.WIDE].get(index)
	if chunk != null:
		return float(chunk["low"]) < 0.5
	if _ground.soil_maps.coast == null:
		return true
	if not _wet.has(index):
		if _wet.size() > 64:
			_wet.clear()
		var side: float = OpenGround.SIDE[OpenGround.WIDE]
		_wet[index] = _ground.soil_maps.meets_sea(Vector2(index) * side, side)
	return _wet[index]


## Pour chaque morceau : 1 si son sol est à l'écran et dit où est l'eau. La fenêtre du sol avance avant que ses
## morceaux arrivent, et un morceau montré s'habille en plusieurs images : on attend la dernière. Au sec, 0 pour de
## bon : la terre peinte est au niveau de la mer, donc sous le vrai sol, et rien ne change quand il arrive.
func _floors() -> PackedInt32Array:
	var settled: bool = _ground._stale.is_empty() and not _ground._choice_stale
	var laid := {}
	var table := PackedInt32Array()
	for index in _window():
		if _ground._shown(OpenGround.WIDE, index) and (settled or _laid.has(index)):
			laid[index] = true
		table.append(int(laid.has(index) and _is_wet(index)))
	_laid = laid
	return table


## Où est la terre : la carte des côtes, sa place, et la part de sol dessinée, qui la remplace de près.
func _tell_land() -> void:
	var middle: Vector2i = _ground._middle[OpenGround.WIDE]
	var coast: ImageTexture = _ground.soil_maps.coast
	if coast == null or middle == Vector2i.MAX:
		return
	_matter.set_shader_parameter("sea_floor_at", _floors())
	var first := middle - Vector2i.ONE * (OpenGround.KEPT[OpenGround.WIDE] >> 1)
	var corner: Vector2i = first - _ground.anchor * OpenGround.PER_STEP[OpenGround.WIDE]
	_matter.set_shader_parameter("sea_window", Vector2(corner) * OpenGround.SIDE[OpenGround.WIDE])
	_matter.set_shader_parameter("sea_home", _ground.world_at(Vector2.ZERO))
	# L'ambiance du moteur, à sa façon : la nappe la coupe, et sa part de terre la refait.
	var air: Environment = get_parent().get("_environment")
	if air != null:
		var tone := air.ambient_light_color.srgb_to_linear()
		var power := air.ambient_light_energy
		var plain := power * (1.0 - air.ambient_light_sky_contribution)
		var from_sky := power * air.ambient_light_sky_contribution
		_matter.set_shader_parameter("land_air", Vector4(tone.r * plain, tone.g * plain, tone.b * plain, from_sky))
	if _matter.get_shader_parameter("sea_map") != coast:
		_matter.set_shader_parameter("sea_map", coast)
		_matter.set_shader_parameter("land_soil", _ground.soil_maps.earth)
		_matter.set_shader_parameter("land_grass", _ground.soil_maps.lawn)
		_matter.set_shader_parameter("sea_reach", 1.0)
		if _sky != null:
			_sky.set_shader_parameter("sky_rim", 1.0)
