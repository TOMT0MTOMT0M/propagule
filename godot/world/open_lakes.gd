extends Node3D
## Les lacs du monde ouvert : une nappe par lac de la carte, à son niveau, posée à une place fixe du
## monde. Les nappes viennent du pont (`WorldGround.lakes`, `request_lake`, `poll_lake`), qui les
## bâtit sur les hauteurs vraies ; chacune n'est demandée qu'une fois, puis gardée.
##
## Les vasques, elles, viennent avec leur morceau moyen de sol (`open_ground.gd`, `chunks`, clé `pools`) :
## un seul maillage par morceau, même matière que les lacs, posé et retiré avec lui.
##
## Le corps et la caméra lisent le même niveau que l'image : `level_at`.

const SHADER := preload("res://world/shaders/open_lake.gdshader")
const OpenBanks := preload("res://world/open_banks.gd")
const OpenGround := preload("res://world/open_ground.gd")
## Ce que l'eau proche rend la nuit : plongée où cela commence, où c'est entier, force, part du fond (`drawn_night_glow`).
const NIGHT_GLOW := Vector4(0.18, 0.46, 1.4, 1.0)
const CELL := 48
## Tour du monde, en mètres : la carte s'y referme d'est en ouest.
const TURN := 64512
## Corps que l'eau reflète d'un bloc, et jusqu'où (m) : plus loin, le pas à pas du shader suffit.
const MIRRORED := 4
const MIRROR_FAR := 60.0
## Un lac est demandé quand le joueur est à cette distance de son bord : le sol dessiné, et de quoi
## bâtir la nappe avant qu'il n'y entre (m).
const ASK := 3000.0
## Le plus loin que l'on voie le sol, donc un lac (m).
const SEEN := 1600.0
const NONE := -10000.0
## Case où l'on cherche une vasque (m) : divise le pas de recentrage.
const NOOK := 16.0
## Clarté de la terre du pays où une vasque prend un bord net et un filet de lumière au fond : rien sous la
## première, tout au-dessus de la seconde. Les bornes d'`open_bed` (`open_ground.gdshaderinc`).
const PALE := Vector2(0.09, 0.24)


class Lake:
	var number := 0
	var level := 0.0
	## Coin nord-ouest dans le monde et étendue (m).
	var corner := Vector2i.ZERO
	var size := Vector2.ZERO
	var asked := false
	var pitch := 1.0
	var wide := 0
	var surface := PackedFloat32Array()
	var node: MeshInstance3D
	## Coin dans le repère de Godot, au tour du monde le plus proche du joueur.
	var at := Vector2.INF


var lakes: Array[Lake] = []
## Ceux qui ont leur nappe : `level_at` ne parcourt qu'eux, à chaque image et pour chaque bête.
var _laid: Array[Lake] = []
var _ground: OpenGround
## Celles de la mer et du ciel : la lumière du jour et la météo n'écrivent que là.
var _sources: Array[ShaderMaterial] = []
var _matter := ShaderMaterial.new()
## Ce que le shader sait des corps à refléter : leur nombre.
var _mirrored := 0
## Faux avec `--water-stir=off` : l'eau d'avant la spec 032.
var _whole := not "--water-stir=off" in OS.get_cmdline_user_args()
## L'eau que les corps remuent, et la variante du shader qui la montre ; nuls avec `--water-stir=off`.
var _stir: Node3D
var _stirred: Shader
var _shared := PackedStringArray()
var _window := PackedInt32Array()
var _corner := Vector2.INF
## Le corps, pour son onde : sa place d'avant, et sa vitesse lissée (m/s).
var _body := Vector2.INF
var _speed := Vector2.ZERO
## Vasques des morceaux moyens posés : indice du morceau -> son maillage.
var _pools := {}
## Case de `NOOK` m du monde -> les vasques qui la touchent : milieu depuis le coin de la case, niveau et
## portée de la nappe (m). Un recentrage n'y change rien.
var _nooks := {}
## Les touffes du bord des vasques ; `null` sans herbe (`--no-grass`).
var _banks: OpenBanks
## Faux avec `--pool-water=off` : les vasques du désert comme avant.
var _pale_pools := not "--pool-water=off" in OS.get_cmdline_user_args()


## `cover` : l'herbe du monde ouvert, ou un nœud vide.
func _init(ground: OpenGround, sources: Array[ShaderMaterial], cover: Node3D) -> void:
	_ground = ground
	if cover.has_method("_grass"):
		_banks = OpenBanks.new(cover)
	_sources = sources
	_matter.shader = SHADER
	for uniform: Dictionary in SHADER.get_shader_uniform_list():
		if not uniform.name.begins_with("drawn_"):
			_shared.append(uniform.name)
	_matter.set_shader_parameter("drawn_whole", _whole)
	var asked := OS.get_cmdline_user_args()
	# Le ciel là où un corps cache la berge, comme avant.
	_matter.set_shader_parameter("drawn_bank", not "--bank-mirror=off" in asked)
	# Cette berge coupée net contre le ciel, comme avant.
	_matter.set_shader_parameter("drawn_fade", not "--bank-fade=off" in asked)
	# L'eau proche toute noire la nuit, comme avant.
	_matter.set_shader_parameter("drawn_night_body", 0.0 if "--night-body=off" in asked else 1.0)
	# Un trou noir là où un nuage sombre s'y reflète, comme avant (réglage d'origine du shader).
	if not "--night-water=off" in asked:
		_matter.set_shader_parameter("drawn_night_glow", NIGHT_GLOW)
	# Le disque de la lune en plus de son chemin, comme avant (`MOON_SIZE` d'`open_sky.gd`) ; négatif : aucun disque.
	_matter.set_shader_parameter("drawn_moon_size", 0.625 if "--lake-moon=on" in asked else -1.0)
	# Le soleil sur l'eau en rubans, comme avant.
	_matter.set_shader_parameter("drawn_facets", not "--sun-path=off" in asked)
	# Le peigne au bord du reflet des joncs, comme avant.
	_matter.set_shader_parameter("drawn_thin", not "--thin-mirror=off" in asked)
	# Les étoiles dans l'eau, éteintes : cassées par les rides, elles faisaient des miettes.
	_matter.set_shader_parameter("drawn_star_light", 1.0 if "--lake-stars=on" in asked else 0.0)


## Les ondes des corps (`landscape/water_stir.gd`). À appeler avant `under_water.gd`, qui tire sa
## variante de celle que porte la matière : la surface remuée se voit aussi d'en dessous.
func wear(stir: Node3D) -> void:
	_stir = stir
	_stirred = Shader.new()
	_stirred.code = SHADER.code.replace("shader_type spatial;", "shader_type spatial;\n#define STIR")
	_matter.shader = _stirred
	stir.bind(_matter)


## Au chargement : les deux variantes, pour que l'une prenne la place de l'autre sans attendre.
func warm(warmup: Node) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.BACK])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	var plain := ArrayMesh.new()
	plain.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	for shader: Shader in [SHADER, _stirred]:
		var matter := ShaderMaterial.new()
		matter.shader = shader
		warmup.add(plain, matter)


## Une image, après le sol. `eye` : le joueur vu de dessus, dans le repère de Godot.
func follow(eye: Vector2) -> void:
	if lakes.is_empty():
		_read()
	place(eye)
	for lake in lakes:
		var gap := _gap(lake, eye)
		if gap < ASK and not lake.asked:
			lake.asked = true
			_ground.source.call("request_lake", lake.number)
		if lake.node != null and lake.node.visible != (gap < SEEN):
			lake.node.visible = gap < SEEN
	_take()
	_tell_body(eye)
	_change()
	_mirror_bodies()
	for key in _shared:
		var value: Variant = null
		for source in _sources:
			if value == null:
				value = source.get_shader_parameter(key)
		if value != null and value != _matter.get_shader_parameter(key):
			_matter.set_shader_parameter(key, value)


## Repose chaque nappe dans le repère de Godot, au tour du monde le plus proche. À appeler dans
## l'image même d'un recentrage.
func place(eye: Vector2) -> void:
	for lake in lakes:
		var origin := lake.corner - _ground.anchor * int(OpenGround.STEP)
		var turns := roundi((eye.x - origin.x - lake.size.x * 0.5) / TURN)
		var at := Vector2(origin + Vector2i(turns * TURN, 0))
		if at == lake.at:
			continue
		lake.at = at
		if lake.node != null:
			lake.node.position = Vector3(at.x, lake.level, at.y)
	for index: Vector2i in _pools:
		_pools[index].position = _pool_corner(index)
	_tell_window()


## Les lacs à portée de vue sont tous là.
func is_settled(eye: Vector2) -> bool:
	for lake in lakes:
		if lake.node == null and _gap(lake, eye) < SEEN:
			return false
	return not lakes.is_empty()


## Surface de l'eau d'un lac ou d'une vasque à cette place, sur le triangle dessiné ; `-INF` sans nappe.
## Il y a de l'eau là où le sol est dessous.
func level_at(at: Vector2) -> float:
	var out := _pool_level(at)
	for lake in _laid:
		var cell := (at - lake.at) / lake.pitch
		var tall := lake.surface.size() / lake.wide
		var i := floori(cell.x)
		var j := floori(cell.y)
		if i < 0 or j < 0 or i >= lake.wide - 1 or j >= tall - 1:
			continue
		var u := cell.x - i
		var v := cell.y - j
		var from := j * lake.wide + i
		var right := lake.surface[from + 1]
		var down := lake.surface[from + lake.wide]
		var tip := lake.surface[from]
		var over := tip + (right - tip) * u + (down - tip) * v
		if u + v > 1.0:
			tip = lake.surface[from + lake.wide + 1]
			over = tip + (down - tip) * (1.0 - u) + (right - tip) * (1.0 - v)
		if minf(tip, minf(right, down)) > NONE:
			out = maxf(out, lake.level + over)
	return out


## Du joueur au bord de l'étendue du lac, vu de dessus.
func _gap(lake: Lake, eye: Vector2) -> float:
	var half := lake.size * 0.5
	return ((eye - lake.at - half).abs() - half).max(Vector2.ZERO).length()


func _read() -> void:
	for found: Dictionary in _ground.source.call("lakes"):
		var lake := Lake.new()
		lake.number = lakes.size()
		lake.level = found.level
		lake.corner = found.corner * CELL
		lake.size = Vector2(found.size * CELL)
		lakes.append(lake)


func _take() -> void:
	var made: Dictionary = _ground.source.call("poll_lake")
	if made.is_empty():
		return
	var lake := lakes[made.number]
	lake.pitch = made.pitch
	lake.wide = made.wide
	lake.surface = made.surface
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = made.vertices
	arrays[Mesh.ARRAY_INDEX] = made.indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	lake.node = _sheet(mesh)
	lake.node.position = Vector3(lake.at.x, lake.level, lake.at.y)
	_laid.append(lake)


## Personne dans l'eau ni juste au-dessus : la nappe d'avant. Sous l'eau, la matière porte un autre
## shader, qui n'est pas à nous : on attend qu'il s'en aille.
func _change() -> void:
	if _stir == null or not _matter.shader in [SHADER, _stirred]:
		return
	var wanted: Shader = _stirred if _stir.awake else SHADER
	if _matter.shader != wanted:
		_matter.shader = wanted


## L'eau s'ouvre autour du corps : sa place, sa vitesse, et ce qu'il a d'eau sous lui.
func _tell_body(at: Vector2) -> void:
	var delta := get_process_delta_time()
	var gone := at - _body
	_body = at
	# Un saut est un recentrage ou un voyage, pas une nage.
	if delta > 0.0 and gone.length() < 1.0:
		_speed = _speed.lerp(gone / delta, 1.0 - exp(-delta * 6.0))
	var deep := maxf(level_at(at) - _ground.height(at.x, at.y), 0.0)
	_matter.set_shader_parameter("drawn_body", at)
	_matter.set_shader_parameter("drawn_body_speed", _speed)
	var stir := lerpf(0.2, 1.0, smoothstep(0.1, 1.5, _speed.length()))
	_matter.set_shader_parameter("drawn_body_wave", smoothstep(0.05, 0.4, deep) * stir)


## Les corps que l'eau reflète, une image, après leur pose et la caméra : parmi ceux qui laissent des
## traces (joueur et bêtes), les plus proches de l'œil qui ont une nappe devant eux. Le shader lit
## chacun sur un panneau debout (`body_mirror`).
func _mirror_bodies() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not _whole:
		return
	var eye := camera.global_position
	var near: Array[Array] = []
	for body: Node3D in get_parent().trail.bodies():
		if not body.is_inside_tree() or not body.visible or body.rig.pose.is_empty():
			continue
		var away := body.global_position.distance_to(eye)
		if away < MIRROR_FAR and _faces_water(body.global_position, eye):
			near.append([away, body])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var balls := PackedVector4Array()
	var panels := PackedVector3Array()
	for i in mini(near.size(), MIRRORED):
		_stand_panel(near[i][1], eye, balls, panels)
	if balls.size() != _mirrored:
		_mirrored = balls.size()
		_matter.set_shader_parameter("drawn_bodies", _mirrored)
	if _mirrored > 0:
		balls.resize(MIRRORED)
		panels.resize(MIRRORED)
		_matter.set_shader_parameter("drawn_ball", balls)
		_matter.set_shader_parameter("drawn_panel", panels)


## Une nappe sous le corps, ou à quelques pas vers l'œil : c'est là que se voit son reflet.
func _faces_water(at: Vector3, eye: Vector3) -> bool:
	var here := Vector2(at.x, at.z)
	var way := (Vector2(eye.x, eye.z) - here).limit_length(1.0)
	for step: float in [0.0, 2.5, 6.0]:
		if level_at(here + way * step) > -INF:
			return true
	return false


## Le plan debout qui passe au plus près des os, vu d'ici : une tête plus proche que la queue reste à sa
## place dans le reflet. Vu de dos ou de face, il se redresse vers l'œil au lieu de se mettre de profil.
func _stand_panel(
	body: Node3D, eye: Vector3, balls: PackedVector4Array, panels: PackedVector3Array
) -> void:
	# Les deux bouts de chaque os : sans le second, une longue queue sort du panneau et coule en colonnes.
	var ends := PackedVector3Array()
	for i in body.rig.pose.size():
		var bone: Transform3D = body.rig.pose[i]
		var built: RefCounted = body.plan.bones[i]
		ends.append(bone.origin)
		ends.append(bone.origin + bone.basis.y * built.head.distance_to(built.tail))
	var box := AABB(ends[0], Vector3.ZERO)
	for end in ends:
		box = box.expand(end)
	var middle := box.get_center()
	var ahead := Vector2(middle.x - eye.x, middle.z - eye.z).normalized()
	var side := ahead.orthogonal()
	var wide := 0.001
	var tilt := 0.0
	for end in ends:
		var off := Vector2(end.x - middle.x, end.z - middle.z)
		var deep := off.dot(ahead)
		# Amorti : sans lui, un corps vu dans son axe fait pivoter le panneau au moindre tour de caméra.
		wide += off.dot(side) ** 2 + 0.3 * deep * deep
		tilt += off.dot(side) * deep
	var face := (ahead - side * (tilt / wide)).normalized()
	var thick := 0.0
	for end in ends:
		var off := Vector2(end.x - middle.x, end.z - middle.z)
		thick = maxf(thick, absf(off.dot(face)))
	# La chair, les palmes et les nageoires débordent des os.
	var flesh: float = 0.15 + 0.4 * body.plan.hip_height
	balls.append(Vector4(middle.x, middle.y, middle.z, box.size.length() * 0.5 + flesh))
	panels.append(Vector3(face.x, face.y, thick + flesh))


## Une nappe s'arrête où s'arrête le sol dessiné : sans fond, elle flotterait dans le vide.
func _tell_window() -> void:
	var ring := OpenGround.WIDE
	var kept := OpenGround.KEPT[ring]
	var first: Vector2i = _ground._middle[ring] - Vector2i.ONE * (kept >> 1)
	var table := PackedInt32Array()
	for y in kept:
		for x in kept:
			table.append(int(_ground._shown(ring, first + Vector2i(x, y))))
	var corner := (
		Vector2(first - _ground.anchor * OpenGround.PER_STEP[ring]) * OpenGround.SIDE[ring]
	)
	if table != _window or corner != _corner:
		_lay_pools()
		_window = table
		_corner = corner
		_matter.set_shader_parameter("drawn_at", table)
		_matter.set_shader_parameter("drawn_corner", corner)


# --- Vasques ---


## Coin d'un morceau moyen dans le repère de Godot.
func _pool_corner(index: Vector2i) -> Vector3:
	var local := index - _ground.anchor * OpenGround.PER_STEP[OpenGround.WIDE]
	return Vector3(local.x, 0.0, local.y) * OpenGround.SIDE[OpenGround.WIDE]


## Les nappes suivent les morceaux moyens posés : ni une de plus, ni une de moins.
func _lay_pools() -> void:
	var ring := OpenGround.WIDE
	var chunks: Dictionary = _ground.chunks[ring]
	for index: Vector2i in _pools.keys():
		if not _ground._shown(ring, index):
			_pools[index].queue_free()
			_pools.erase(index)
			_mark(index, PackedVector4Array())
	for index: Vector2i in chunks:
		if _pools.has(index) or not chunks[index].has("pools") or not _ground._shown(ring, index):
			continue
		var made: Array = chunks[index]["pools"]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = made[1]
		arrays[Mesh.ARRAY_INDEX] = made[2]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var node := _sheet(mesh)
		node.position = _pool_corner(index)
		_pools[index] = node
		if _pale_pools and not made[0].is_empty():
			node.set_instance_shader_parameter("drawn_pool", _paleness(node.position, made[0][0]))
		_mark(index, made[0])
		if _banks != null:
			_banks.lay(node, made[0], made[3], made[4])


## La terre d'un morceau, de 0 (sombre) à 1 (sable pâle), lue à sa première vasque : elles suivent la même rivière.
func _paleness(corner: Vector3, place: Vector4) -> float:
	var home: Vector2 = _ground.world_at(Vector2(corner.x + place.x, corner.z + place.y))
	var earth: Vector4 = _ground.soil_maps.read_one(home, 3)
	return smoothstep(PALE.x, PALE.y, earth.x * 0.2126 + earth.y * 0.7152 + earth.z * 0.0722)


## Range les vasques d'un morceau dans leurs cases ; sans aucune, oublie celles qu'il avait.
func _mark(index: Vector2i, places: PackedVector4Array) -> void:
	for key: Vector2i in _nooks.keys():
		_nooks[key] = _nooks[key].filter(func(pool: Array) -> bool: return pool[0] != index)
		if _nooks[key].is_empty():
			_nooks.erase(key)
	var side: float = OpenGround.SIDE[OpenGround.WIDE]
	var first := index * int(side / NOOK)
	for place in places:
		var at := Vector2(place.x, place.y)
		var reach := Vector2.ONE * place.w
		var low := Vector2i(((at - reach) / NOOK).floor())
		var high := Vector2i(((at + reach) / NOOK).floor())
		for y in range(low.y, high.y + 1):
			for x in range(low.x, high.x + 1):
				var key := first + Vector2i(x, y)
				var from := at - Vector2(x, y) * NOOK
				if not _nooks.has(key):
					_nooks[key] = []
				_nooks[key].append([index, from, place.z, place.w])


func _pool_level(at: Vector2) -> float:
	var cell := (at / NOOK).floor()
	var key := Vector2i(cell) + _ground.anchor * int(OpenGround.STEP / NOOK)
	for pool: Array in _nooks.get(key, []):
		if (at - cell * NOOK).distance_to(pool[1]) <= pool[3]:
			return pool[2]
	return -INF


func _sheet(mesh: ArrayMesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _matter
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)
	return node
