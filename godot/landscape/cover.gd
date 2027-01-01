extends Node3D
## Végétation. Pré, roseaux, fougères et tapis bas : une grille de tuiles par famille, qui suit la caméra ;
## la densité se lit dans les cartes du terrain. Arbres et arbustes : deux niveaux de géométrie, puis une
## carte photographiée (impostors.gd), la même qui peuple les lisières lointaines.

const Shapes := preload("shapes.gd")
const Impostors := preload("impostors.gd")
const Place := preload("place.gd")

enum Shade { NONE, CAST, ONLY }

const MODES := [
	GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
	GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
	GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,
]

const BASE := [
	{"habit": "broad", "layer": 1, "tall": 12.5, "trunk": 0.27, "branches": 28, "first": 0.20, "card": 0.56, "sprigs": 7, "count": 170, "gap": 5.0, "tint": Vector3(0.95, 1.0, 0.92)},
	{"habit": "airy", "layer": 4, "tall": 9.0, "trunk": 0.16, "branches": 24, "first": 0.26, "card": 0.50, "sprigs": 6, "count": 170, "gap": 3.6, "tint": Vector3(1.05, 1.0, 0.86)},
	{"habit": "pine", "layer": 3, "tall": 15.0, "trunk": 0.21, "branches": 46, "first": 0.24, "card": 0.80, "sprigs": 2, "count": 90, "gap": 3.6, "tint": Vector3(1.0, 1.0, 1.0)},
	{"habit": "bush", "layer": 1, "tall": 1.9, "trunk": 0.028, "branches": 30, "first": 0.10, "card": 0.34, "sprigs": 3, "count": 460, "gap": 1.3, "tint": Vector3(0.92, 0.98, 0.92)},
	{"habit": "bush", "layer": 4, "tall": 1.0, "trunk": 0.016, "branches": 24, "first": 0.06, "card": 0.22, "sprigs": 3, "count": 700, "gap": 0.7, "tint": Vector3(1.08, 0.98, 0.80)},
]

## Les espèces du lieu (place.gd), dans l'ordre de `BASE`.
static var KINDS: Array = BASE

## Matières qui suivent la caméra.
var living: Array[ShaderMaterial] = []

## Rayon dégagé devant la caméra : un brin collé à l'objectif cache toute la scène.
var clear := 0.3

## Masque des emprises (pierres, gîte) : 25 cm par pixel sur la carte proche.
const FOOT_RES := 1536
var _footed := false
var _foot_den: Node3D

# Chargés à l'usage : les globaux `wx_*` doivent exister avant leur compilation.
var GRASS: Shader = load("res://landscape/shaders/grass.gdshader")
var FOLIAGE: Shader = load("res://landscape/shaders/foliage.gdshader")
var IMPOSTOR: Shader = load("res://landscape/shaders/impostor.gdshader")

var _ground: Node3D
var _trail: Node
var _plants: Texture2DArray
var _plant_detail: Texture2DArray
var _rng := RandomNumberGenerator.new()
var _beds: Array[Dictionary] = []
var _lods: Array[Dictionary] = []
var _near_cards: ShaderMaterial
var _far_cells: Array[MultiMeshInstance3D] = []
var _density := 1.0
var _reach := 1.0
var _shadows := true
## Géométrie allégée (clés de profil, voir docs/monde/triangles-de-la-rive.md).
var _plant_shade := 0.0
var _grass_shade := 17.0
## Couverture maximale par case de 4 m (pré, roseaux, fougères) : `ground.cover_cells`.
var _cells: Array[PackedFloat32Array] = []

## Familles dont le shader écarte une touffe quand son tirage dépasse la couverture du terrain.
const COVERED := {"micro": 0, "near": 0, "shade": 0, "mid": 0, "far": 0, "sweep": 0, "reeds": 1, "ferns": 2}

## Chaque tuile est coupée en quarts (`SPLIT` par côté) : mêmes touffes aux mêmes places, mais le tri
## par le champ de la caméra, par la portée et par la couverture du terrain se fait quatre fois plus fin.
const SPLIT := 2
const QUARTERS := SPLIT * SPLIT
## Rangs de tirage : une liste ne garde que les touffes dont le tirage ne dépasse pas le sien. Le
## préfixe de densité se compte dans la liste entière du rang, pas dans le quart.
const BASES := [0.25, 0.5, 0.75, 1.0]

## Tri des tuiles (voir `_sift_job`) : marge sur la couverture, tuiles gardées par famille, temps
## donné par image à la pose des listes prêtes (microsecondes).
const SIFT_MARGIN := 0.06
const SIFT_KEEP := 400
const SIFT_BUDGET := 400
var _sift_lock := Mutex.new()
var _sift_done: Array = []
var _sift_tasks: Array[int] = []
var _sift_stop := false
var _meadow := 1.0


func build(ground: Node3D, trail: Node, plants: Texture2DArray, plant_detail: Texture2DArray, bark: ShaderMaterial) -> void:
	_ground = ground
	_trail = trail
	_plants = plants
	_plant_detail = plant_detail
	_rng.seed = 2200
	KINDS = Place.kinds(BASE)
	_meadow = minf(Place.get_value("meadow"), 1.0)
	_cells = _ground.cover_cells(_meadow)
	_blades()
	var state := _rng.state
	_bed("ferns", Shapes.fern(_rng, 11, 6), _foliage(0.0, true, Vector2(26, 38), 0.0), 1.2, Vector4(-1, 0, 26, 38), 12.0, Shade.CAST)
	_beds[-1].material.set_shader_parameter("translucency", 0.45)
	_lighten(Shapes.fern(_again(state), 11, 4))
	_shadow_double(Shapes.fern(_again(state), 11, 3))
	_bed("carpet", Shapes.ground_leaves(_rng, 3), _foliage(5.0, true, Vector2(12, 18), 1.0), 30.0, Vector4(-1, 0, 12, 18), 6.0, Shade.NONE)
	_beds[-1].material.set_shader_parameter("translucency", 0.45)
	await _woods(bark)


## L'herbe et les roseaux, seuls : le monde ouvert (`world/open_cover.gd`) ne pose qu'eux.
func _blades() -> void:
	# Du brin isolé à la touffe d'un seul triangle par brin : chaque rang relaie le précédent.
	var state := _rng.state
	_bed("micro", Shapes.tuft(_rng, 9, 6, 0.30, 0.0050, 0.05), _grass(0.0), 150.0, Vector4(-1, 0, 2.6, 3.8), 2.0, Shade.NONE)
	_lighten(Shapes.tuft(_again(state), 9, 4, 0.30, 0.0050, 0.05))
	state = _rng.state
	_bed("near", Shapes.tuft(_rng, 11, 3, 0.33, 0.0062, 0.07), _grass(0.0), 105.0, Vector4(-1, 0, 7.5, 11.0), 4.0, Shade.NONE)
	_lighten(Shapes.tuft(_again(state), 11, 2, 0.33, 0.0062, 0.07))
	_bed("shade", Shapes.tuft(_rng, 7, 2, 0.33, 0.009, 0.10), _grass(0.0), 24.0, Vector4(-1, 0, 11, 17), 6.0, Shade.ONLY)
	# Au-delà de quelques mètres : moins de brins, plus larges, même couvert.
	state = _rng.state
	_bed("mid", Shapes.tuft(_rng, 9, 2, 0.34, 0.0125, 0.12), _grass(0.0), 34.0, Vector4(6.5, 10.5, 22, 31), 8.0, Shade.NONE)
	_lighten(Shapes.tuft(_again(state), 7, 2, 0.34, 0.016, 0.12))
	state = _rng.state
	_bed("far", Shapes.tuft(_rng, 9, 1, 0.36, 0.030, 0.24), _grass(0.0), 11.0, Vector4(20, 30, 50, 68), 16.0, Shade.NONE)
	_lighten(Shapes.tuft(_again(state), 6, 1, 0.36, 0.044, 0.24))
	state = _rng.state
	_bed("sweep", Shapes.tuft(_rng, 7, 1, 0.40, 0.085, 0.45), _grass(0.0), 2.6, Vector4(46, 66, 120, 165), 32.0, Shade.NONE)
	_lighten(Shapes.tuft(_again(state), 6, 1, 0.40, 0.098, 0.45))
	state = _rng.state
	_bed("reeds", Shapes.tuft(_rng, 7, 3, 0.95, 0.013, 0.07), _grass(1.0), 5.0, Vector4(-1, 0, 45, 62), 16.0, Shade.CAST)
	_shadow_double(Shapes.tuft(_again(state), 7, 2, 0.95, 0.015, 0.07))


## Densité (0 à 1), portée et ombres, pour les profils de qualité.
func set_quality(density: float, reach: float, shadows: bool) -> void:
	_density = density
	_reach = reach
	_shadows = shadows
	_apply()


## Géométrie selon le profil : brins à moins de segments, ombres des plantes hautes portées par un
## double allégé et court (`plant_shade` en mètres ; 0 : la plante projette elle-même, sur toute sa
## portée), fin de l'ombre de l'herbe.
func set_geometry(light_blades: bool, light_litter: bool, plant_shade: float, grass_shade: float) -> void:
	_plant_shade = plant_shade
	_grass_shade = grass_shade
	for bed in _beds:
		if bed.meshes.size() > 1:
			var light: bool = light_litter if bed.litter else light_blades
			for multimesh: MultiMesh in bed.sets:
				multimesh.mesh = bed.meshes[1 if light else 0]
			for parts: Array in bed.sifted.values():
				for list: Dictionary in parts:
					list.mm.mesh = bed.meshes[1 if light else 0]
	_apply()


## Maillage allégé de la dernière famille de brins posée.
func _lighten(light: Mesh) -> void:
	_beds[-1].meshes.append(light)


## Maillage allégé d'une famille du sol (undergrowth.gd) : la dernière posée, ou celle qui porte `full`.
func set_light_mesh(light: Mesh, full: Mesh = null) -> void:
	var bed: Dictionary = _beds[-1]
	for other in _beds:
		if full != null and other.meshes[0] == full:
			bed = other
	bed.meshes.append(light)
	bed.litter = true


## Le même hasard, rejoué pour la version allégée d'un maillage : mêmes brins, moins de segments.
func _again(state: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.state = state
	return rng


## Double d'ombre d'une famille : mêmes plantes aux mêmes places, maillage léger, portée courte.
func _shadow_double(mesh: Mesh) -> void:
	var owner: Dictionary = _beds[-1]
	var sets: Array[MultiMesh] = []
	var lists: Array = []
	for rank: Array in owner.lists:
		var copies: Array = []
		for list: Dictionary in rank:
			var copy := (list.mm as MultiMesh).duplicate() as MultiMesh
			copy.mesh = mesh
			sets.append(copy)
			copies.append({"mm": copy, "picks": list.picks, "base": list.base, "rows": list.rows})
		lists.append(copies)
	var material := owner.material.duplicate() as ShaderMaterial
	living.append(material)
	owner.doubled = true
	var none: Array[MultiMeshInstance3D] = []
	var bed: Dictionary = owner.duplicate()
	bed.merge({"name": owner.name + " ombre", "of": owner.name, "multimesh": sets[-1], "sets": sets, "lists": lists, "lows": PackedVector2Array(), "dry": PackedByteArray(), "index": _beds.size(), "tiles": [], "sifted": {}, "sifting": {}, "meshes": [mesh], "nodes": none, "shade": Shade.ONLY, "material": material, "doubled": false}, true)
	_beds.append(bed)


## Les distances de relais grandissent avec la créature : ce qui compte est la taille à l'écran.
func set_scale_factor(layers: RefCounted) -> void:
	for bed in _beds:
		var title: String = bed.of
		var live: float = layers.weight(title) if layers.has(title) else 1.0
		bed.live = live
		bed.stretch = layers.stretch
		bed.lead = bed.name in ["near", "mid", "far"] and not layers.alive({"near": "micro", "mid": "near", "far": "mid"}[bed.name])
	_far_density(lerpf(0.55, 1.0, layers.weight("canopy")))
	_far_shown(layers.alive("relief"))
	for material in living:
		if material.shader == GRASS:
			material.set_shader_parameter("dew", 0.3 * layers.weight("grain"))
	_apply()


func _apply() -> void:
	for bed in _beds:
		var k: float = _reach * bed.stretch
		var fade: Vector4 = bed.fade * k
		var double: bool = bed.name != bed.of
		if bed.name == "shade":
			fade = Vector4(-1.0, 0.0, _grass_shade * 0.65, _grass_shade) * k
		elif double:
			fade = Vector4(-1.0, 0.0, minf(_plant_shade * 0.7, bed.fade.z), minf(_plant_shade, bed.fade.w)) * k
		if bed.lead:
			fade.x = -1.0
			fade.y = 0.0
		# Préfixe de densité : celui de la liste de base, retrouvé dans chaque quart par le rang d'origine.
		for rank: Array in bed.lists + bed.sifted.values():
			for list: Dictionary in rank:
				list.mm.visible_instance_count = (list.picks as PackedInt32Array).bsearch(int(list.base * _density * bed.live))
		bed.on = bed.live > 0.0 and (_shadows or bed.shade != Shade.ONLY) and (not double or _plant_shade > 0.0)
		bed.span = fade.w
		# Le shader écrase tout brin hors de [x, w], à 12 % près (0,88 à 1,12) : au-delà, la tuile
		# entière peut ne pas être dessinée.
		bed.ring = Vector2(fade.x * 0.89, fade.w * 1.14)
		var material: ShaderMaterial = bed.material
		if material.shader == GRASS:
			material.set_shader_parameter("reach", fade)
		else:
			material.set_shader_parameter("reach", Vector2(fade.z, fade.w))
		_lay(bed)
	for lod in _lods:
		var near: float = lod.near * _reach * lerpf(1.0, _beds[0].stretch, 0.5)
		var far: float = lod.far * _reach * lerpf(1.0, _beds[0].stretch, 0.5)
		lod.fine_skin.set_shader_parameter("reach", Vector2(near * 0.86, near))
		lod.rough_skin.set_shader_parameter("enter", Vector2(near * 0.86, near))
		lod.rough_skin.set_shader_parameter("reach", Vector2(far * 0.85, far))
		for node: GeometryInstance3D in lod.fine:
			node.visibility_range_end = near * 1.10
		for node: GeometryInstance3D in lod.dark:
			node.visibility_range_end = near * 0.76
		for node: GeometryInstance3D in lod.rough:
			node.visibility_range_begin = near * 0.76
			node.visibility_range_end = far * 1.10
		if lod.tall > 4.0:
			_near_cards.set_shader_parameter("enter", Vector2(far * 0.85, far))


## (Re)construit la couronne de tuiles d'une famille : autant de nœuds que sa portée en demande, pas plus.
func _lay(bed: Dictionary) -> void:
	var side := 0
	if bed.on:
		# Impair, et jamais plus que la carte.
		side = mini(ceili(bed.span / bed.size) * 2 + 1, int(_ground.NEAR_SIZE / bed.size) | 1)
	bed.side = side
	var nodes: Array[MultiMeshInstance3D] = bed.nodes
	while nodes.size() > side * side * QUARTERS:
		nodes.pop_back().queue_free()
	while nodes.size() < side * side * QUARTERS:
		var node := MultiMeshInstance3D.new()
		node.multimesh = bed.multimesh
		node.visible = false
		node.material_override = bed.material
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(node)
		nodes.append(node)
	var cast: int = MODES[bed.shade] if _shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if bed.doubled and _plant_shade > 0.0:
		cast = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for node in nodes:
		node.cast_shadow = cast
	var lows: PackedVector2Array = bed.lows
	lows.resize(nodes.size())
	bed.lows = lows
	var dry := PackedByteArray()
	dry.resize(nodes.size())
	bed.dry = dry
	var tiles: Array = []
	tiles.resize(side * side)
	tiles.fill(Vector2i(1 << 20, 0))
	bed.tiles = tiles
	bed.at = Vector2i(1 << 20, 0)
	bed.eye = Vector2(INF, INF)


func follow(eye: Vector3) -> void:
	var lens := _lens_fade(eye)
	for material in living:
		material.set_shader_parameter("focus", eye)
		material.set_shader_parameter("clear", clear)
		material.set_shader_parameter("lens", lens)
	var den: Node3D = get_parent().get("_den")
	if not _footed or den != _foot_den:
		_footed = true
		_foot_den = den
		_footprints(den)
	_sift_collect()
	for bed in _beds:
		if not bed.on:
			continue
		var size: float = bed.size
		var at := Vector2i(floori(eye.x / size), floori(eye.z / size))
		if at == bed.at:
			_trim(bed, Vector2(eye.x, eye.z))
			continue
		var old: Vector2i = bed.at
		bed.at = at
		var side: int = bed.side
		var half := side / 2
		for j in side:
			for i in side:
				# Chaque nœud garde sa colonne modulo le côté : seules les tuiles du bord changent de place.
				var tile := Vector2i(at.x - half + posmod(i - at.x + half, side), at.y - half + posmod(j - at.y + half, side))
				if maxi(absi(tile.x - old.x), absi(tile.y - old.y)) <= half:
					continue
				_settle(bed, (j * side + i) * QUARTERS, tile)
		bed.eye = Vector2(INF, INF)
		_trim(bed, Vector2(eye.x, eye.z))


## Effacement tramé devant l'objectif : début et fin (m), puis hauteur au pied qui reste toujours.
## `clear` suit la taille du joueur ; la borne évite de raser l'herbe au-delà de son corps.
func _lens_fade(eye: Vector3) -> Vector3:
	var end := clear * 3.4
	var walker: Node3D = get_parent().get("walker")
	if walker != null:
		end = clampf(eye.distance_to(walker.global_position) * 0.8, clear * 1.8, end)
	return Vector3(end * 0.72, end, clear * 0.25)


## Aucune touffe sous une grosse pierre ni dans le gîte. Ne fait que réduire la couverture : la table
## `ground.cover_cells` reste un majorant.
func _footprints(den: Node3D) -> void:
	var land := get_parent()
	var remains: Node3D = land.get("_remains")
	if remains == null:
		return
	var mask := PackedByteArray()
	mask.resize(FOOT_RES * FOOT_RES)
	var stones: Array = remains.rocks + remains.pebbles + remains.pieces
	for home: Node3D in [remains, land.get("_features")]:
		if home == null:
			continue
		for child in home.get_children():
			var node := child as MeshInstance3D
			if node != null and node.mesh is ArrayMesh and node.mesh in stones and not node.is_queued_for_deletion():
				_press_stone(mask, node, node.mesh in remains.pieces)
	if den != null:
		_press_den(mask, den)
	var texture := ImageTexture.create_from_image(Image.create_from_data(FOOT_RES, FOOT_RES, false, Image.FORMAT_L8, mask))
	for material in living:
		material.set_shader_parameter("footprint", texture)


func _pixel(at: float) -> int:
	return clampi(floori((at / _ground.NEAR_SIZE + 0.5) * FOOT_RES), 0, FOOT_RES - 1)


func _world(pixel: int) -> float:
	return ((pixel + 0.5) / FOOT_RES - 0.5) * _ground.NEAR_SIZE


## Ellipse (pierre) ou rectangle (dalle, mur) de la boîte du maillage, vu dans le repère de l'objet.
func _press_stone(mask: PackedByteArray, node: MeshInstance3D, slab: bool) -> void:
	var box := node.mesh.get_aabb()
	var frame := node.global_transform
	var scale_ := Vector2(frame.basis.x.length(), frame.basis.z.length())
	var half := Vector2(box.size.x, box.size.z) * 0.5
	# Les cailloux laissent l'herbe pousser autour d'eux.
	if maxf(half.x * scale_.x, half.y * scale_.y) < 0.25:
		return
	var reach := half * (0.95 if slab else 0.85) + Vector2(0.1 / scale_.x, 0.1 / scale_.y)
	var middle := box.get_center()
	var into := frame.affine_inverse()
	var around := frame * box
	for j in range(_pixel(around.position.z - 0.2), _pixel(around.end.z + 0.2) + 1):
		for i in range(_pixel(around.position.x - 0.2), _pixel(around.end.x + 0.2) + 1):
			var local := into * Vector3(_world(i), frame.origin.y, _world(j))
			var u := absf(local.x - middle.x) / reach.x
			var v := absf(local.z - middle.z) / reach.y
			if (maxf(u, v) if slab else Vector2(u, v).length()) <= 1.0:
				mask[j * FOOT_RES + i] = 255


## Le creux du gîte, puis tout ce qui, de ses parois et de ses racines, touche le sol à hauteur d'herbe.
func _press_den(mask: PackedByteArray, den: Node3D) -> void:
	_press_disc(mask, Vector2(den.position.x, den.position.z), 1.9)
	var done := {}
	for child in den.get_children():
		var node := child as MeshInstance3D
		if node == null or node.mesh == null:
			continue
		var frame := node.global_transform
		for surface in node.mesh.get_surface_count():
			var points: PackedVector3Array = node.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for point in points:
				var at := frame * point
				var key := _pixel(at.z) * FOOT_RES + _pixel(at.x)
				if done.has(key):
					continue
				var over: float = at.y - _ground.height(at.x, at.z)
				if over > -0.25 and over < 0.6:
					done[key] = true
					_press_disc(mask, Vector2(at.x, at.z), 0.3)


func _press_disc(mask: PackedByteArray, at: Vector2, radius: float) -> void:
	for j in range(_pixel(at.y - radius), _pixel(at.y + radius) + 1):
		for i in range(_pixel(at.x - radius), _pixel(at.x + radius) + 1):
			if Vector2(_world(i), _world(j)).distance_to(at) <= radius:
				mask[j * FOOT_RES + i] = 255


## La grille est carrée, la portée ronde : les coins (et le centre des rangs lointains) sortent du
## rendu. À plat, depuis la caméra, comme le shader ; refait quand elle a bougé d'un quart de tuile.
func _trim(bed: Dictionary, eye: Vector2) -> void:
	var size: float = bed.size
	var slack := size * 0.25
	if eye.distance_to(bed.eye) < slack:
		return
	bed.eye = eye
	var ring: Vector2 = bed.ring
	var part := Vector2.ONE * (size / SPLIT)
	var nodes: Array[MultiMeshInstance3D] = bed.nodes
	var lows: PackedVector2Array = bed.lows
	var dry: PackedByteArray = bed.dry
	for index in nodes.size():
		if dry[index] == 0:
			continue
		var low := lows[index] - eye
		var high := low + part
		var nearest := low.max(-high).max(Vector2.ZERO).length()
		var farthest := low.abs().max(high.abs()).length()
		nodes[index].visible = nearest <= ring.y + slack and farthest >= ring.x - slack


## Pose les quarts d'une tuile du monde (nœuds `first` à `first + QUARTERS - 1`).
func _settle(bed: Dictionary, first: int, tile: Vector2i) -> void:
	var size: float = bed.size
	var corner := Vector2(tile) * size
	var heights: Vector2 = _ground.span(corner, size)
	var level: float = _ground.water_y(corner.y)
	var wet: bool = heights.y < level + 0.05
	if bed.of == "reeds":
		wet = heights.x > level + 0.6 or heights.y < level - 0.35
	var whole: bool = heights.x <= heights.y and not wet
	var lists: Array = bed.lists
	var ranked: bool = lists.size() > 1
	# Seules les touffes dont le tirage reste sous la couverture de la tuile sont envoyées au GPU.
	var rank: int = lists.size() - 1
	if whole and ranked:
		var most := _most(_cells[COVERED[bed.of]], corner, size)
		whole = most > 0.001
		rank = clampi(ceili((most + 0.1) * 4.0) - 1, 0, 3)
	var part: float = size / SPLIT
	var margin: float = bed.margin
	bed.tiles[first / QUARTERS] = tile
	var source: Array = lists[rank]
	if whole and ranked:
		if bed.sifted.has(tile):
			source = bed.sifted[tile]
		elif not bed.sifting.has(tile):
			bed.sifting[tile] = true
			_sift_tasks.append(WorkerThreadPool.add_task(_sift_job.bind(bed.index, tile, corner, COVERED[bed.of], source)))
	for quarter in QUARTERS:
		var node: MultiMeshInstance3D = bed.nodes[first + quarter]
		var low := corner + Vector2(quarter % SPLIT, quarter / SPLIT) * part
		# Un quart où rien ne peut pousser n'est pas dessiné.
		var dry: bool = whole and (not ranked or _most(_cells[COVERED[bed.of]], low, part) > 0.001)
		var multimesh: MultiMesh = source[quarter].mm
		# Une liste dont rien n'est montré (densité, rang vide) ne vaut pas un appel de dessin.
		dry = dry and multimesh.visible_instance_count != 0
		bed.dry[first + quarter] = 1 if dry else 0
		bed.lows[first + quarter] = low
		node.visible = dry
		if not dry:
			continue
		node.multimesh = multimesh
		node.position = Vector3(corner.x, 0.0, corner.y)
		var span: Vector2 = _ground.span(low, part)
		if span.x > span.y:
			span = heights
		node.custom_aabb = AABB(
			Vector3(low.x - corner.x - margin, span.x - 0.3, low.y - corner.y - margin),
			Vector3(part + margin * 2.0, span.y - span.x + 1.6, part + margin * 2.0)
		)


## Tri d'une tuile. Le shader écarte toute touffe dont le tirage dépasse la couverture du terrain à
## sa place : plus de la moitié des touffes envoyées (comptage du 22/12). Un fil de calcul dresse,
## pour cette tuile du monde, la liste des seules touffes qui peuvent pousser ; la tuile garde la
## liste de son rang tant que la sienne n'est pas prête. Le shader fait toujours le test final, et
## la liste triée est une sous-liste de celle du rang (même préfixe de densité) : même image.
## Dans un fil : ne lit que des tableaux figés (touffes du rang, cartes du sol).
func _sift_job(bed_index: int, tile: Vector2i, corner: Vector2, kind: int, source: Array) -> void:
	var out: Array = []
	for list: Dictionary in source:
		var rows: PackedFloat32Array = list.rows
		var from: PackedInt32Array = list.picks
		var kept := PackedFloat32Array()
		var picks := PackedInt32Array()
		for i in from.size():
			if _sift_stop:
				return
			if rows[i * 16 + 12] <= _cover_most(kind, corner.x + rows[i * 16 + 3], corner.y + rows[i * 16 + 11]) + SIFT_MARGIN:
				kept.append_array(rows.slice(i * 16, i * 16 + 16))
				picks.append(from[i])
		out.append({"rows": kept, "picks": picks, "base": list.base})
	_sift_lock.lock()
	_sift_done.append([bed_index, tile, out])
	_sift_lock.unlock()


## Ce que la couverture d'une famille peut valoir au plus en un point, comme les shaders la
## calculent (`meadow` de ground.gdshaderinc ; grass et foliage pour roseaux et fougères), l'eau
## pouvant monter de 60 cm ou baisser de 30 (mêmes bornes que `ground.cover_cells`). Hors de la
## carte proche, le shader lit le bord de la carte : rien n'est écarté.
func _cover_most(kind: int, x: float, z: float) -> float:
	var size: float = _ground.NEAR_SIZE
	if absf(x) >= size * 0.5 - 1.0 or absf(z) >= size * 0.5 - 1.0:
		return 1.0
	var a: Vector4 = _ground.sample(x, z)
	var b: Vector4 = _ground.sample_extra(x, z)
	var water: float = _ground.water_y(z)
	var over := a.x - water
	if kind == 1:
		return smoothstep(-0.60, -0.35, over) * smoothstep(1.02, 0.72, over) * smoothstep(0.50, 0.62, b.w) * (1.0 - a.w)
	var cover: float = smoothstep(0.30, 0.95, over + 0.3 + (b.w - 0.5) * 0.7) * (1.0 - a.w)
	cover *= lerpf(0.28, 1.0, smoothstep(0.20, 0.38, b.w + a.y * 0.25)) * smoothstep(1.05, 0.55, Vector2(b.x, b.y).length()) * _meadow
	if kind == 2:
		cover *= smoothstep(0.42, 0.72, a.y + (b.w - 0.5) * 0.55)
	return cover


## Sur le fil principal : pose les listes prêtes, dans la limite de `SIFT_BUDGET` par image.
func _sift_collect() -> void:
	if _sift_tasks.is_empty() and _sift_done.is_empty():
		return
	for index in range(_sift_tasks.size() - 1, -1, -1):
		if WorkerThreadPool.is_task_completed(_sift_tasks[index]):
			WorkerThreadPool.wait_for_task_completion(_sift_tasks[index])
			_sift_tasks.remove_at(index)
	var clock := Time.get_ticks_usec()
	while Time.get_ticks_usec() - clock < SIFT_BUDGET:
		_sift_lock.lock()
		var item: Array = _sift_done.pop_back() if not _sift_done.is_empty() else []
		_sift_lock.unlock()
		if item.is_empty():
			break
		var bed: Dictionary = _beds[item[0]]
		var tile: Vector2i = item[1]
		var parts: Array = item[2]
		for list: Dictionary in parts:
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.use_custom_data = true
			multimesh.mesh = bed.sets[0].mesh
			multimesh.instance_count = (list.picks as PackedInt32Array).size()
			if multimesh.instance_count > 0:
				multimesh.buffer = list.rows
			multimesh.visible_instance_count = (list.picks as PackedInt32Array).bsearch(int(list.base * _density * bed.live))
			list.mm = multimesh
			list.erase("rows")
		bed.sifting.erase(tile)
		var tiles: Array = bed.tiles
		if bed.sifted.size() >= SIFT_KEEP:
			var live := {}
			for shown: Vector2i in tiles:
				live[shown] = true
			for old: Vector2i in bed.sifted.keys():
				if not live.has(old):
					bed.sifted.erase(old)
		bed.sifted[tile] = parts
		var slot := tiles.find(tile)
		if slot >= 0:
			_settle(bed, slot * QUARTERS, tile)
			bed.eye = Vector2(INF, INF)


func _exit_tree() -> void:
	_sift_stop = true
	for task in _sift_tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	_sift_tasks.clear()


func _grass(reed: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = GRASS
	_ground.bind(material)
	_trail.bind(material)
	material.set_shader_parameter("reed", reed)
	material.set_shader_parameter("tall_factor", Place.get_value("grass_tall"))
	living.append(material)
	return material


func _foliage(layer: float, scatter: bool, reach := Vector2(1e5, 2e5), niche := 0.0) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = FOLIAGE
	_ground.bind(material)
	material.set_shader_parameter("plants", _plants)
	material.set_shader_parameter("plant_detail", _plant_detail)
	material.set_shader_parameter("layer", layer)
	material.set_shader_parameter("scatter", scatter)
	material.set_shader_parameter("reach", reach)
	material.set_shader_parameter("niche", niche)
	if scatter:
		_trail.bind(material)
	living.append(material)
	return material


## Un même MultiMesh sert à toutes les tuiles d'une famille : le shader lit la hauteur sous chaque plante.
func _bed(title: String, mesh: Mesh, material: ShaderMaterial, per_m2: float, fade: Vector4, size: float, shade: Shade) -> void:
	add_bed(title, mesh, material, per_m2, fade, size, shade)


func add_bed(title: String, mesh: Mesh, material: ShaderMaterial, per_m2: float, fade: Vector4, size: float, shade: int) -> void:
	var thick := 1.0
	if title in ["micro", "near", "shade", "mid", "far", "sweep"]:
		thick = Place.get_value("grass")
	elif title in ["reeds", "ferns", "carpet"]:
		thick = Place.get_value(title)
	var count := maxi(int(per_m2 * thick * size * size), 1)
	var data := PackedFloat32Array()
	data.resize(count * 16)
	for i in count:
		var turn := _rng.randf() * TAU
		var scale_ := _rng.randf_range(0.72, 1.28)
		var c := cos(turn) * scale_
		var s := sin(turn) * scale_
		var row := [c, 0.0, s, _rng.randf() * size, 0.0, scale_, 0.0, 0.0, -s, 0.0, c, _rng.randf() * size]
		for k in 12:
			data[i * 16 + k] = row[k]
		for k in 4:
			data[i * 16 + 12 + k] = _rng.randf()
	var lists := _lists(data, size, mesh, BASES if title in COVERED else [1.0])
	var sets: Array[MultiMesh] = []
	for rank: Array in lists:
		for list: Dictionary in rank:
			sets.append(list.mm)
	# Une touffe déborde de son quart : la boîte de tri la couvre (jamais moins que 30 cm).
	var box := mesh.get_aabb()
	var margin := maxf(0.3, maxf(maxf(absf(box.position.x), absf(box.end.x)), maxf(absf(box.position.z), absf(box.end.z))) * 1.28 + 0.05)
	var nodes: Array[MultiMeshInstance3D] = []
	_beds.append({
		"name": title, "multimesh": sets[-1], "nodes": nodes, "size": size, "shade": shade, "material": material,
		"sets": sets, "lists": lists, "lows": PackedVector2Array(), "dry": PackedByteArray(), "margin": margin,
		"index": _beds.size(), "tiles": [], "sifted": {}, "sifting": {},
		"meshes": [mesh], "of": title, "doubled": false, "litter": false,
		"fade": fade, "at": Vector2i(1 << 20, 0), "eye": Vector2(INF, INF), "ring": Vector2.ZERO, "side": 0, "span": 0.0, "on": false, "live": 1.0, "stretch": 1.0, "lead": false,
	})


## Les listes d'une famille : par rang de tirage (`limits`), puis par quart de tuile, dans l'ordre
## d'origine. Chacune garde le rang de ses touffes dans sa liste de base (`picks`) et la taille de
## cette base (`base`) : de quoi retrouver, quart par quart, le préfixe de densité exact.
func _lists(data: PackedFloat32Array, size: float, mesh: Mesh, limits: Array) -> Array:
	var part := size / SPLIT
	var last := limits.size() - 1
	var rows: Array[PackedFloat32Array] = []
	var picks: Array[PackedInt32Array] = []
	var bases := PackedInt32Array()
	var totals := PackedInt32Array()
	totals.resize(BASES.size())
	for limit: float in limits:
		var base := 0
		while BASES[base] < limit:
			base += 1
		bases.append(base)
		for quarter in QUARTERS:
			rows.append(PackedFloat32Array())
			picks.append(PackedInt32Array())
	for i in data.size() / 16:
		var draw := data[i * 16 + 12]
		var row := data.slice(i * 16, i * 16 + 16)
		var quarter := mini(int(data[i * 16 + 3] / part), SPLIT - 1) + SPLIT * mini(int(data[i * 16 + 11] / part), SPLIT - 1)
		for rank in limits.size():
			if draw <= limits[rank] or rank == last:
				rows[rank * QUARTERS + quarter].append_array(row)
				picks[rank * QUARTERS + quarter].append(totals[bases[rank]])
		for base in BASES.size():
			if draw <= BASES[base] or base == BASES.size() - 1:
				totals[base] += 1
	var out: Array = []
	for rank in limits.size():
		var parts: Array = []
		for quarter in QUARTERS:
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.use_custom_data = true
			multimesh.mesh = mesh
			multimesh.instance_count = picks[rank * QUARTERS + quarter].size()
			if multimesh.instance_count > 0:
				multimesh.buffer = rows[rank * QUARTERS + quarter]
			parts.append({"mm": multimesh, "picks": picks[rank * QUARTERS + quarter], "base": totals[bases[rank]], "rows": rows[rank * QUARTERS + quarter]})
		out.append(parts)
	return out


func _most(cells: PackedFloat32Array, corner: Vector2, size: float) -> float:
	var side := int(_ground.NEAR_SIZE / _ground.CELL)
	var first := Vector2i(((corner / _ground.NEAR_SIZE + Vector2.ONE * 0.5) * side).floor())
	var last := Vector2i((((corner + Vector2.ONE * size) / _ground.NEAR_SIZE + Vector2.ONE * 0.5) * side).ceil())
	var most := 0.0
	for cz in range(clampi(first.y, 0, side - 1), clampi(last.y, 1, side)):
		for cx in range(clampi(first.x, 0, side - 1), clampi(last.x, 1, side)):
			most = maxf(most, cells[cz * side + cx])
	return most


func _woods(bark: ShaderMaterial) -> void:
	var portraits: Array[ArrayMesh] = []
	var spans := PackedFloat32Array()
	var layers := PackedInt32Array()
	var spots: Array[Dictionary] = []
	var row := 0
	for index in KINDS.size():
		var kind: Dictionary = KINDS[index]
		var bushy: bool = kind.habit == "bush"
		var fine_skin := _foliage(kind.layer, false)
		var rough_skin := _foliage(kind.layer, false)
		var dark_skin := _foliage(kind.layer, false)
		for skin: ShaderMaterial in [fine_skin, rough_skin]:
			skin.set_shader_parameter("tint", kind.tint)
		var meshes: Array = [[], []]
		var variants := 2
		for v in variants:
			for rank in 2:
				var mesh := Shapes.tree(7000 + index * 10 + v, kind, rank)
				if not bushy and rank == 0:
					portraits.append(mesh.duplicate())
					var box := mesh.get_aabb()
					spans.append(maxf(box.end.y, 2.0 * maxf(maxf(absf(box.position.x), box.end.x), maxf(absf(box.position.z), box.end.z))) * 1.02)
					layers.append(kind.layer)
				mesh.surface_set_material(0, bark)
				mesh.surface_set_material(1, fine_skin if rank == 0 else rough_skin)
				meshes[rank].append(mesh)
		var lod := {
			"near": 9.0 if bushy else 20.0, "far": 75.0 if bushy else 82.0, "tall": kind.tall, "fine": [], "rough": [], "dark": [],
			"fine_skin": fine_skin, "rough_skin": rough_skin,
		}
		_lods.append(lod)
		var placed := 0
		var tries := 0
		var grove: Array[Vector2] = []
		while placed < kind.count and tries < kind.count * 14:
			tries += 1
			var x := _rng.randf_range(-185, 185)
			var z := _rng.randf_range(-185, 185)
			# Les arbres viennent en bosquets : plus d'un sur deux pousse près d'un aîné.
			var young := false
			if not grove.is_empty() and _rng.randf() < 0.38:
				var near: Vector2 = grove[_rng.randi_range(0, grove.size() - 1)] + Vector2(_rng.randfn(), _rng.randfn()) * kind.gap * 1.1
				x = near.x
				z = near.y
				young = _rng.randf() < 0.4
			if Vector2(x, z).distance_to(_clearing(z)) < 11.0 + kind.gap:
				continue
			var a: Vector4 = _ground.sample(x, z)
			var e: Vector4 = _ground.sample_extra(x, z)
			var over: float = a.x - _ground.water_y(z)
			# Les bois se groupent : même tache de bruit que le reste du couvert.
			var low: float = Place.get_value("tree_floor")
			var wish := smoothstep(0.42, 0.72, e.w) * smoothstep(low, low + 1.0, over) * (1.0 - a.w)
			if kind.habit == "pine":
				wish = smoothstep(0.55, 0.40, e.w) * smoothstep(2.0, 6.0, over)
			if bushy:
				wish = smoothstep(0.36, 0.6, e.w + a.y * 0.2) * smoothstep(minf(low, 0.4), 0.9, over) * (1.0 - a.w * 0.7)
			if _rng.randf() > wish:
				continue
			var size := _rng.randf_range(0.22, 0.45) if young else _rng.randf_range(0.6, 1.25)
			grove.append(Vector2(x, z))
			var yaw := _rng.randf()
			var variant := placed % variants
			# Rang 2 : l'ombre des arbres proches vient de la version allégée, jamais des rameaux pliés.
			for rank in 3:
				var node := MeshInstance3D.new()
				node.mesh = meshes[mini(rank, 1)][variant]
				node.basis = Basis(Vector3.UP, yaw * TAU).scaled(Vector3.ONE * size)
				node.position = Vector3(x, a.x, z)
				node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
				add_child(node)
				lod[["fine", "rough", "dark"][rank]].append(node)
				if rank == 0:
					node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				elif rank == 2:
					node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
					node.set_surface_override_material(1, dark_skin)
			if not bushy:
				spots.append({"at": Vector3(x, a.x - 0.05, z), "size": size * spans[row + variant], "data": Color(yaw, row + variant, _rng.randf(), _rng.randf())})
			placed += 1
		if not bushy:
			row += variants
	var camera := Impostors.new()
	add_child(camera)
	await camera.bake(portraits, spans, layers, _plants, _plant_detail)
	_near_cards = _cards(camera, portraits.size())
	_spread(spots, _near_cards, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	_far_woods(_cards(camera, portraits.size()), spans)
	camera.queue_free()


func _cards(camera: Impostors, rows: int) -> ShaderMaterial:
	var skin := ShaderMaterial.new()
	skin.shader = IMPOSTOR
	skin.set_shader_parameter("tint", Place.get_value("leaf"))
	skin.set_shader_parameter("shots", camera.shots)
	skin.set_shader_parameter("shot_normals", camera.normals)
	skin.set_shader_parameter("grid", Vector2(Impostors.VIEWS, rows))
	living.append(skin)
	return skin


func _spread(spots: Array, skin: ShaderMaterial, shade: int) -> MultiMeshInstance3D:
	if spots.is_empty():
		return null
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = spots.size()
	var box := AABB(spots[0].at, Vector3.ZERO)
	for i in spots.size():
		var spot: Dictionary = spots[i]
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * spot.size), spot.at))
		multimesh.set_instance_custom_data(i, spot.data)
		box = box.expand(spot.at)
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.material_override = skin
	node.custom_aabb = box.grow(20.0)
	node.cast_shadow = shade
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)
	return node


func nearest_tree(at: Vector3) -> Vector3:
	var best := Vector3.ZERO
	for node: Node3D in _lods[0].fine:
		if node.position.distance_to(at) < best.distance_to(at) or best == Vector3.ZERO:
			best = node.position
	return best


## Couloir dégagé le long de l'eau autour du départ, pour garder la vue vers l'aval.
func _clearing(z: float) -> Vector2:
	return Vector2(_ground.river_x(z) + 4.0, z) if absf(z) < 60.0 else Vector2(1e6, 0.0)


## Part des lisières lointaines réellement dessinée.
func _far_density(share: float) -> void:
	for node in _far_cells:
		node.multimesh.visible_instance_count = int(node.multimesh.instance_count * share)


## Sans le relief lointain, les lisières à plus de 1 600 m n'ont plus de sol sous elles.
func _far_shown(relief: bool) -> void:
	for node in _far_cells:
		var box := node.custom_aabb
		var low := Vector2(box.position.x, box.position.z)
		var high := Vector2(box.end.x, box.end.z)
		node.visible = relief or low.max(-high).max(Vector2.ZERO).length() <= 1600.0


func _far_woods(skin: ShaderMaterial, spans: PackedFloat32Array) -> void:
	var cells := {}
	for _try in int(80000.0 * minf(Place.get_value("far_woods"), 1.6)):
		# Tirage plus serré près du joueur : la densité suit la taille à l'écran.
		var radius := 190.0 + 2300.0 * pow(_rng.randf(), 1.7)
		var turn := _rng.randf() * TAU
		var x := cos(turn) * radius
		var z := sin(turn) * radius
		if maxf(absf(x), absf(z)) < 186.0:
			continue
		var a: Vector4 = _ground.sample(x, z)
		var e: Vector4 = _ground.sample_extra(x, z)
		var over: float = a.x - _ground.water_y(z)
		var wish := smoothstep(0.36, 0.6, e.w) * smoothstep(1.0, 3.0, over) * smoothstep(1.0, 0.6, Vector2(e.x, e.y).length())
		if _rng.randf() > wish:
			continue
		var pine := _rng.randf() < smoothstep(20.0, 110.0, over) * 0.9 + 0.08 + float(Place.get_value("far_pine"))
		var row := (4 if pine else 0) + _rng.randi_range(0, 1 if pine else 3)
		var key := Vector2i(floori(x / 400.0), floori(z / 400.0))
		if not cells.has(key):
			cells[key] = []
		cells[key].append({
			"at": Vector3(x, a.x - 0.4, z), "size": spans[row] * _rng.randf_range(0.65, 1.3), "data": Color(_rng.randf(), row, _rng.randf(), _rng.randf()),
		})
	for key: Vector2i in cells:
		_far_cells.append(_spread(cells[key], skin, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF))
