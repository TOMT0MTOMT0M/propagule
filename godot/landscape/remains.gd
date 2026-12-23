extends Node3D
## Rochers et vestiges : formes sorties de champs de distance, enfoncées dans le sol et envahies.
## À la date du jeu l'acier exposé a disparu : il n'en reste que des vides et de la rouille dans le béton.

const BakeCache := preload("bake_cache.gd")
const Shapes := preload("shapes.gd")
const SolidGlsl := preload("glsl_solids.gd")
const Ground := preload("ground.gd")
const Place := preload("place.gd")
const Obstacles := preload("obstacles.gd")
const PropsBake := preload("res://props/_sow_bake.gd")
const RUIN_Z := -9.0

## Rayon à partir duquel une pierre reçoit un double d'ombre.
const BIG_STONE := 0.3

var _stones: Array[MeshInstance3D] = []
## Les solides du décor : ovales et hauteurs (`obstacles.gd`).
var obstacles := Obstacles.new()
## Les mêmes en cercles (x, z, rayon), dérivés : le même tableau que `obstacles.circles`.
var blockers: Array[Vector3] = obstacles.circles
var ruin_spot := Vector3.ZERO
## Maillages des petits objets, préparés à part dès maintenant et repris par `props_sow.gd`.
var props_bake := PropsBake.new()

var SOLID: Shader = load("res://landscape/shaders/solid.gdshader")
## Béton (couche 5) et tôle rouillée ont leur matière à eux.
var RUIN: Shader = load("res://landscape/shaders/ruin.gdshader")
var _dice: ImageTexture3D
var RUST: Shader = load("res://landscape/shaders/rust.gdshader")
var FOLIAGE: Shader = load("res://landscape/shaders/foliage.gdshader")
## Formes de roche, réutilisées dans le lit de la rivière.
var rocks: Array[ArrayMesh] = []
## Dalle, socle, mur : pour bâtir d'autres ruines.
var pieces: Array[ArrayMesh] = []
## Galets roulés, pour tout ce qui est plus petit qu'un bloc.
var pebbles: Array[ArrayMesh] = []

var _ground: Node3D
var _layers: Texture2DArray
var _detail: Texture2DArray
var _ivy: ShaderMaterial
var _concrete: Array[ShaderMaterial] = []
var _rng := RandomNumberGenerator.new()
var _fields: Array = []
var _built: Array = []
## Emprises au sol, par case de 4 m : [Vector3(x, z, rayon), pierre à retirer ou null].
var _taken := {}
## Place que chaque gros bloc tient pour les suivants (x, z, rayon) : sert à la pose, pas aux arrêts.
var _berths: Array[Vector3] = []
## Par maillage : le plus grand contour de sa moitié basse, secteur par secteur.
var _waists := {}


func material(layer: int, tiles: float, moss: float, stains: float, bury: float, relief: float) -> ShaderMaterial:
	var out := _bound(RUIN if layer == 5 else SOLID)
	out.set_shader_parameter("layer", layer)
	out.set_shader_parameter("tiles", tiles)
	out.set_shader_parameter("moss", moss)
	out.set_shader_parameter("stains", stains)
	out.set_shader_parameter("bury", bury)
	out.set_shader_parameter("relief", relief)
	return out


## Tôle et fer rouillés ; `wear` de 0 (peinture presque entière) à 1 (rouille et métal nu).
func metal(tiles: float, moss: float, wear: float) -> ShaderMaterial:
	var out := _bound(RUST)
	out.set_shader_parameter("tiles", tiles)
	out.set_shader_parameter("moss", moss)
	out.set_shader_parameter("wear", wear)
	return out


func _bound(shader: Shader) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = shader
	out.render_priority = 1  # après l'herbe, avant le sol (voir `ground.gd`, `_material`)
	_ground.bind(out)
	out.set_shader_parameter("layers", _layers)
	out.set_shader_parameter("layer_detail", _detail)
	if shader != SOLID:
		out.set_shader_parameter("dice", dice())
	return out


## Le volume de tirages, fabriqué à la première demande ; les parois des gîtes le lisent aussi.
func dice() -> ImageTexture3D:
	if _dice == null:
		_dice = _roll()
	return _dice


## Volume de tirages au hasard, 32 cases de côté : le bruit du béton et de la rouille s'y lit.
static func _roll() -> ImageTexture3D:
	const SIDE := 32
	var rng := RandomNumberGenerator.new()
	rng.seed = 6300
	var slices: Array[Image] = []
	for z in SIDE:
		var data := PackedByteArray()
		data.resize(SIDE * SIDE * 4)
		for i in data.size():
			data[i] = rng.randi() & 255
		slices.append(Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RGBA8, data))
	var out := ImageTexture3D.new()
	out.create(Image.FORMAT_RGBA8, SIDE, SIDE, SIDE, false, slices)
	return out


func setup(ground: Node3D, layers: Texture2DArray, detail: Texture2DArray) -> void:
	_ground = ground
	_layers = layers
	_detail = detail
	_rng.seed = 6200
	obstacles.setup(ground)
	props_bake.start(Place.id)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		props_bake.stop()


## Pied des vestiges, à remonter en terre avant de cuire le terrain : x, z, rayon, hauteur.
static func mounds() -> Array[Vector4]:
	if not Place.get_value("ruins"):
		return []
	var o := _origin()
	return [
		Vector4(o.x + 2.6, o.y - 2.1, 3.4, 0.42),
		Vector4(o.x - 0.4, o.y - 0.4, 2.2, 0.22),
		Vector4(o.x + 7.5, o.y - 9.0, 3.6, 0.40),
		Vector4(o.x + 10.5, o.y - 4.5, 3.0, 0.55),
	]


static func _origin() -> Vector2:
	return Vector2(Ground.river_x(RUIN_Z) + Ground.river_half(RUIN_Z) + 3.6, RUIN_Z)


func build(bake: RefCounted, plants: Texture2DArray, plant_detail: Texture2DArray) -> void:
	_ivy = ShaderMaterial.new()
	_ivy.shader = FOLIAGE
	_ground.bind(_ivy)
	_ivy.set_shader_parameter("plants", plants)
	_ivy.set_shader_parameter("plant_detail", plant_detail)
	_ivy.set_shader_parameter("layer", 2.0)
	_ivy.set_shader_parameter("sway", 0.35)
	_ivy.set_shader_parameter("translucency", 0.7)
	_ivy.set_shader_parameter("variation", 0.5)
	_ivy.set_shader_parameter("reach", Vector2(1e5, 2e5))
	for imprint in [1, 2, 3]:
		var skin := material(5, 0.62, 0.74, 0.8, 0.26, 0.8)
		skin.set_shader_parameter("imprint", imprint)
		# Le socle a des arêtes obliques en marches de maillage : normales lisses, sans facettes.
		skin.set_shader_parameter("facets", 0.0 if imprint == 2 else 0.6)
		_concrete.append(skin)
	var plan := [
		[0, 1.0, Vector3i(64, 56, 64), Vector3.ONE * 0.036],
		[0, 2.0, Vector3i(64, 56, 64), Vector3.ONE * 0.036],
		[0, 3.0, Vector3i(64, 56, 64), Vector3.ONE * 0.036],
		[0, 4.0, Vector3i(64, 56, 64), Vector3.ONE * 0.036],
		[1, 1.0, Vector3i(192, 28, 138), Vector3(0.0225, 0.0165, 0.0225)],
		[2, 1.0, Vector3i(140, 52, 52), Vector3(0.0190, 0.0190, 0.0190)],
		[3, 1.0, Vector3i(196, 144, 28), Vector3(0.0225, 0.0225, 0.0165)],
		[4, 5.0, Vector3i(40, 28, 36), Vector3.ONE * 0.055],
		[4, 6.0, Vector3i(40, 28, 36), Vector3.ONE * 0.055],
		[4, 7.0, Vector3i(40, 28, 36), Vector3.ONE * 0.055],
	]
	var mark := (SolidGlsl.SOURCE + str(plan) + "v2").md5_text().left(10)
	var path := "user://landscape_%s_solids.bin" % mark
	var kept: Variant = null
	if FileAccess.file_exists(path):
		kept = FileAccess.open(path, FileAccess.READ).get_var()
	if kept is Array and kept.size() == plan.size():
		for arrays: Array in kept:
			var builder := Shapes.Builder.new()
			builder.vertices = arrays[0]
			builder.normals = arrays[1]
			builder.colors = arrays[2]
			builder.indices = arrays[3]
			builder.uvs.resize(builder.vertices.size())
			_built.append(builder)
	else:
		for item: Array in plan:
			_fields.append([bake.solid(item[0], item[1], item[2], item[3]), item[2], item[3]])
			_built.append(null)
		var task := WorkerThreadPool.add_group_task(_extract, plan.size())
		WorkerThreadPool.wait_for_group_task_completion(task)
		var store := []
		for builder: Shapes.Builder in _built:
			store.append([builder.vertices, builder.normals, builder.colors, builder.indices])
		for old in DirAccess.get_files_at("user://"):
			if old.begins_with("landscape_") and old.ends_with("_solids.bin"):
				DirAccess.remove_absolute("user://" + old)
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file != null:
			file.store_var(store)
	_fields.clear()
	var meshes: Array[ArrayMesh] = []
	for index in plan.size():
		meshes.append(_with_lods(_built[index]))
	_built.clear()
	pieces.assign(meshes.slice(4, 7))
	rocks.assign(meshes.slice(0, 4))
	pebbles.assign(meshes.slice(7, 10))
	_place_ruins(meshes[4], meshes[5], meshes[6])
	_scatter_rocks(rocks)
	_scatter_rubble(pebbles)
	obstacles.flush()


func _extract(index: int) -> void:
	_built[index] = Shapes.surface(_fields[index][0], _fields[index][1], _fields[index][2])[0]


func _case(at: Vector2) -> Vector2i:
	return Vector2i((at / 4.0).floor())


func _near(at: Vector2, radius: float) -> Array:
	var out := []
	var reach := Vector2.ONE * (radius + 4.0)
	var low := _case(at - reach)
	var high := _case(at + reach)
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			for entry: Array in _taken.get(Vector2i(x, y), []):
				var spot: Vector3 = entry[0]
				if at.distance_to(Vector2(spot.x, spot.y)) < (radius + spot.z) * 0.9:
					out.append(entry)
	return out


func _mark(at: Vector2, radius: float, node: Node3D = null) -> void:
	_taken.get_or_add(_case(at), []).append([Vector3(at.x, at.y, radius), node])


func _drop(entry: Array) -> void:
	var spot: Vector3 = entry[0]
	(_taken[_case(Vector2(spot.x, spot.y))] as Array).erase(entry)
	var node: Node3D = entry[1]
	obstacles.drop(node)
	node.queue_free()


## Réserve une emprise pour un gros objet : les petites pierres dessous s'en vont ; faux si un
## autre gros objet y est déjà.
func claim(at: Vector2, radius: float) -> bool:
	var under := _near(at, radius)
	for entry: Array in under:
		if entry[1] == null or (entry[0] as Vector3).z > radius * 0.6:
			return false
	for entry: Array in under:
		_drop(entry)
	_mark(at, radius)
	return true


## Vide la place (gîte et son entrée).
func clear(at: Vector2, radius: float) -> void:
	for entry: Array in _near(at, radius):
		if entry[1] != null:
			_drop(entry)


## Assise d'un objet de rayon `size` sur le relief : basis penchée comme le sol (part `follow`)
## et hauteur du plan le plus bas sous son emprise.
func seat(at: Vector2, size: float, follow := 0.8) -> Transform3D:
	var up: Vector3 = Vector3.UP.slerp(_ground.normal(at.x, at.y), follow).normalized()
	var high: float = _ground.height(at.x, at.y)
	var low := 0.0
	for k in 8:
		var off := Vector2.from_angle(TAU * k / 8.0) * size * 0.85
		var plane := -(up.x * off.x + up.z * off.y) / up.y
		low = minf(low, _ground.height(at.x + off.x, at.y + off.y) - high - plane)
	return Transform3D(Basis(Quaternion(Vector3.UP, up)), Vector3(at.x, high + low, at.y))


func _waist(mesh: Mesh) -> PackedVector3Array:
	if _waists.has(mesh):
		return _waists[mesh]
	var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	obstacles.learn(mesh, points)
	var middle := mesh.get_aabb().get_center()
	var best := {}
	for p in points:
		if p.y > middle.y:
			continue
		var out := Vector2(p.x - middle.x, p.z - middle.z)
		var sector := int(floorf((out.angle() + PI) / TAU * 20.0))
		if not best.has(sector) or out.length_squared() > (best[sector] as Array)[0]:
			best[sector] = [out.length_squared(), p]
	var found := PackedVector3Array()
	for entry: Array in best.values():
		found.append(entry[1])
	_waists[mesh] = found
	return found


## De combien descendre un bloc posé en `frame` (repère du monde) pour qu'aucun jour ne passe
## dessous : tout son plus grand contour bas doit être sous terre, sur n'importe quelle pente.
func daylight(mesh: Mesh, frame: Transform3D, margin: float) -> float:
	var drop := 0.0
	for p in _waist(mesh):
		var world := frame * p
		drop = maxf(drop, world.y - _ground.height(world.x, world.z) + margin)
	return drop


## Descend une pièce posée de travers jusqu'à ce que l'essentiel de son dessous touche terre.
func settle_piece(node: MeshInstance3D, share := 0.7) -> void:
	var points: PackedVector3Array = node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var frame := node.global_transform
	var lowest := {}
	for i in range(0, points.size(), 5):
		var world := frame * points[i]
		var key := Vector2i(floori(world.x / 0.3), floori(world.z / 0.3))
		if not lowest.has(key) or world.y < (lowest[key] as Vector3).y:
			lowest[key] = world
	var gaps: Array[float] = []
	for world: Vector3 in lowest.values():
		gaps.append(world.y - _ground.height(world.x, world.z))
	gaps.sort()
	if gaps.is_empty():
		return
	var gap: float = gaps[int((gaps.size() - 1) * share)]
	if gap > -0.04:
		node.global_position.y -= gap + 0.04


func _with_lods(builder: Shapes.Builder) -> ArrayMesh:
	var raw := builder.commit(ArrayMesh.new())
	var arrays := raw.surface_get_arrays(0)
	var parts := [BakeCache.digest(var_to_bytes(arrays)), 60.0, 0.0]
	var kept: Array = BakeCache.value("rock_lods", parts, "", "rock_lods", _simplify.bind(arrays))
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, kept[0], [], kept[1])
	var out := importer.get_mesh()
	obstacles.learn(out, builder.vertices)
	return out


## Sommets et niveaux de détail d'une surface, en données pures.
func _simplify(arrays: Array) -> Array:
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	importer.generate_lods(60.0, 0.0, [])
	var lods := {}
	for i in importer.get_surface_lod_count(0):
		lods[importer.get_surface_lod_size(0, i)] = importer.get_surface_lod_indices(0, i)
	return [importer.get_surface_arrays(0), lods]


## Géométrie selon le profil : les blocs et les pièces de béton confient leur ombre à un double
## allégé (`shadow_proxy`) ; les pierres plus petites que `caster_min` n'en projettent pas.
func set_geometry(shadow_proxy: bool, caster_min: float) -> void:
	for i in _stones.size():
		# Un gîte ou un lieu a pu retirer la pierre depuis.
		if not is_instance_valid(_stones[i]):
			continue
		var node: MeshInstance3D = _stones[i]
		if node.basis.x.length() < BIG_STONE:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if node.basis.x.length() < caster_min else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for child in get_children():
		var node := child as MeshInstance3D
		if node != null and (node.mesh in pieces or (node.mesh in rocks and node.basis.x.length() >= BIG_STONE)):
			shadow_double(node, shadow_proxy)


## Le même maillage en ombre seule, à un niveau de détail bien plus grossier ; fils du nœud, il
## part avec lui.
func shadow_double(node: MeshInstance3D, on: bool) -> void:
	var twin := node.get_node_or_null(^"ombre") as MeshInstance3D
	if twin == null:
		if not on or node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			return
		twin = MeshInstance3D.new()
		twin.name = "ombre"
		twin.mesh = node.mesh
		twin.material_override = node.material_override
		twin.lod_bias = 0.25
		twin.visibility_range_end = node.visibility_range_end
		twin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		twin.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		node.add_child(twin)
	twin.visible = on
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if on else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _scatter_rocks(rocks: Array[ArrayMesh]) -> void:
	var stone := material(2, 0.5, 0.50, 0.35, 0.22, 0.9)
	var spots: Array = []
	# Gros blocs refusés là où ils sont tombés : assis après coup, sans déplacer les autres pierres.
	var fallen: Array = []
	# Landmark boulders first, without drawing from the shared generator: the random layout around
	# them does not move, and stones that would overlap them are refused.
	for boulder: Vector4 in Place.get_value("bank_boulders"):
		var z := boulder.x
		var at := Vector2(_ground.river_x(z) + _ground.river_half(z) + boulder.y, z)
		var size := boulder.z
		var frame := seat(at, size, 1.0)
		var lean := Basis.from_euler(Vector3(0.08, boulder.w, -0.06))
		var basis := frame.basis * lean.scaled(Vector3(1.0, 0.8, 1.0) * size)
		var mesh: ArrayMesh = rocks[1]
		var spot := Transform3D(basis, frame.origin)
		spot.origin.y -= daylight(mesh, spot, 0.02 + 0.05 * size)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		spots.append([node, spot])
		_mark(at, size * 0.9, node)
		obstacles.stone(mesh, spot, node, true)
		_berths.append(Vector3(at.x, at.y, basis.x.length() * 0.9))
	for i in int(2600.0 * float(Place.get_value("rocks"))):
		var z := _rng.randf_range(-180, 180)
		var side := -1.0 if _rng.randf() < 0.5 else 1.0
		var e := _rng.randfn(0.6, 3.2) if i % 5 else _rng.randf_range(4.0, 90.0)
		var x: float = _ground.river_x(z) + side * (_ground.river_half(z) + e)
		if absf(x) > 185.0:
			continue
		var a: Vector4 = _ground.sample(x, z)
		var patch: float = _ground.sample_extra(x, z).w
		if _rng.randf() > smoothstep(0.35, 0.6, patch) + a.w:
			continue
		var size := 0.05 + 0.13 * -log(maxf(_rng.randf(), 0.002)) * (1.0 + 1.4 * a.w)
		if i % 71 == 0:
			size = _rng.randf_range(0.8, 1.6)
		size *= float(Place.get_value("rock_size"))
		if size > 0.22 and Vector2(x, z).distance_to(Vector2(ruin_spot.x, ruin_spot.z)) < 6.0:
			size *= 0.3
		var tip := Vector2(_rng.randf_range(-0.35, 0.35), _rng.randf_range(-0.35, 0.35))
		var turn := _rng.randf() * TAU
		var tall := _rng.randf_range(0.65, 1.0)
		var buried := _rng.randf()
		var at := Vector2(x, z)
		# Pas de pierres l'une dans l'autre : seuls les cailloux se serrent.
		var footprint := size * (0.9 if size > 0.14 else 0.6)
		if not _near(at, footprint).is_empty():
			continue
		var pebble := size < 0.16 or (size < 0.3 and i % 3 == 0)
		var basis := Basis.from_euler(Vector3(tip.x * 0.45, turn, tip.y * 0.45))
		basis = basis.scaled(Vector3(1.0, tall, 1.0) * size)
		var frame := seat(at, size, 1.0 if size > 0.3 else 0.8)
		basis = frame.basis * basis
		# Un quart à un tiers du volume sous terre.
		# Les gros blocs se sont enfoncés davantage.
		var lift := size * tall * (lerpf(0.04, 0.20, buried) - 0.08 * smoothstep(0.4, 1.0, size))
		var spot := Transform3D(basis, frame.origin + Vector3.UP * lift)
		var mesh: ArrayMesh = pebbles[i % 3] if pebble else rocks[i % 4]
		# Un gros bloc ne tient pas sur une paroi : il aurait roulé en bas.
		if size > 0.45 and _ground.normal(at.x, at.y).y < 0.80:
			fallen.append([at, size, tall, lift, Basis.from_euler(Vector3(tip.x * 0.45, turn, tip.y * 0.45)), mesh])
			continue
		var drop := daylight(mesh, spot, 0.02 + 0.05 * size)
		# Au bord d'un ressaut il disparaîtrait presque : autant ne pas le poser.
		if drop > size * tall * 0.75:
			if size > 0.45:
				fallen.append([at, size, tall, lift, Basis.from_euler(Vector3(tip.x * 0.45, turn, tip.y * 0.45)), mesh])
			continue
		spot.origin.y -= drop
		var node := MeshInstance3D.new()
		node.mesh = mesh
		spots.append([node, spot])
		_mark(at, footprint, node)
		obstacles.stone(mesh, spot, node, size > 0.3)
		if size > 0.3:
			_berths.append(Vector3(x, z, basis.x.length() * 0.9))
	for block: Array in fallen:
		var spot: Variant = _seat_block(block)
		if spot == null:
			continue
		var node := MeshInstance3D.new()
		node.mesh = block[5]
		spots.append([node, spot])
		var at := Vector2((spot as Transform3D).origin.x, (spot as Transform3D).origin.z)
		var size: float = block[1]
		_mark(at, size * 0.9, node)
		obstacles.stone(node.mesh, spot, node, true)
		_berths.append(Vector3(at.x, at.y, (spot as Transform3D).basis.x.length() * 0.9))
	# Un nœud par pierre : chacune garde son niveau de détail et disparaît quand elle devient minuscule.
	for entry: Array in spots:
		var node: MeshInstance3D = entry[0]
		var spot: Transform3D = entry[1]
		node.material_override = stone
		node.transform = spot
		var size := spot.basis.x.length()
		_stones.append(node)
		node.lod_bias = 0.8 if size > 0.4 else 0.6
		node.visibility_range_end = clampf(size * 260.0, 18.0, 400.0)
		if size < 0.12:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)


## Assise d'un gros bloc de berge : sur place si son contour bas entre en terre sans qu'il
## disparaisse, sinon il a roulé jusqu'au pied de la pente. `null` s'il n'y trouve pas de place.
func _seat_block(block: Array) -> Variant:
	var at: Vector2 = block[0]
	var size: float = block[1]
	var tall: float = block[2]
	for step in 40:
		var normal: Vector3 = _ground.normal(at.x, at.y)
		var frame := seat(at, size, 1.0)
		var basis: Basis = frame.basis * (block[4] as Basis).scaled(Vector3(1.0, tall, 1.0) * size)
		var spot := Transform3D(basis, frame.origin + Vector3.UP * float(block[3]))
		var drop := daylight(block[5], spot, 0.02 + 0.05 * size)
		if normal.y >= 0.72 and drop <= size * tall * 0.75:
			for other in _berths:
				if Vector2(other.x, other.y).distance_to(at) < (other.z + size) * 0.7:
					return null
			spot.origin.y -= drop
			return spot
		var down := Vector2(normal.x, normal.z)
		if down.length() < 0.02:
			break
		at += down.normalized() * 0.2
	return null


## Débris de béton au pied des pièces : ce qui est tombé en dernier.
func _scatter_rubble(rocks: Array[ArrayMesh]) -> void:
	var skins: Array[ShaderMaterial] = []
	for variant in 3:
		var one := material(5, 0.9, 0.6, 0.3, 0.05, 0.9)
		one.set_shader_parameter("facets", 0.8)
		one.set_shader_parameter("variant", variant)
		skins.append(one)
	for mound in mounds():
		for i in 46:
			var turn := _rng.randf() * TAU
			var far := sqrt(_rng.randf()) * mound.z * 1.05
			var x := mound.x + cos(turn) * far
			var z := mound.y + sin(turn) * far
			var size := 0.022 + 0.05 * -log(maxf(_rng.randf(), 0.01)) * 0.6
			var node := MeshInstance3D.new()
			node.mesh = rocks[i % rocks.size()]
			# Surtout du béton, de la brique et du mortier mêlés, sans toucher au tirage.
			node.material_override = skins[[0, 0, 1, 0, 2, 0, 0, 1][i % 8]]
			node.basis = Basis.from_euler(Vector3(_rng.randf() * TAU, _rng.randf() * TAU, 0.0)).scaled(Vector3(size, size * 0.7, size * 1.1))
			node.position = Vector3(x, _ground.height(x, z) + size * 0.15, z)
			node.position.y -= daylight(node.mesh, node.transform, 0.012)
			node.lod_bias = 0.4
			node.visibility_range_end = 26.0
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)
			obstacles.stone(node.mesh, node.transform, node)


func _place_ruins(slab: ArrayMesh, footing: ArrayMesh, wall: ArrayMesh) -> void:
	# Un ancien angle de bâtiment, au bord de l'eau : les pièces gardent un reste d'alignement.
	var origin := _origin()
	ruin_spot = Vector3(origin.x, _ground.height(origin.x, origin.y), origin.y)
	if not Place.get_value("ruins"):
		return
	_piece(wall, 2, origin + Vector2(2.6, -2.1), Vector3(-0.10, -0.95, 0.06), 0.62, 1.0, 5200)
	_piece(slab, 0, origin + Vector2(-1.4, 1.0), Vector3(0.13, 0.35, 0.20), -0.06, 1.0, 1500)
	_piece(footing, 1, origin + Vector2(2.1, 1.9), Vector3(0.10, 0.55, 0.10), 0.16, 1.0, 150)
	# Les mêmes formes, plus loin et plus enfouies.
	_piece(slab, 0, origin + Vector2(7.5, -9.0), Vector3(-0.32, 1.9, 0.12), 0.0, 1.15, 2600)
	_piece(wall, 2, origin + Vector2(10.5, -4.5), Vector3(0.55, 0.95, -0.12), -0.15, 0.95, 4200)
	_piece(slab, 0, Vector2(_ground.river_x(-31.0) - _ground.river_half(-31.0) + 0.6, -31.0), Vector3(0.12, 0.5, -0.42), 0.05, 1.2, 160)


func _piece(mesh: ArrayMesh, skin: int, at: Vector2, tilt: Vector3, lift: float, size: float, leaves: int) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _concrete[skin]
	var lie := Basis(Quaternion(Vector3.UP, _ground.normal(at.x, at.y)))
	node.basis = lie * Basis.from_euler(tilt).scaled(Vector3.ONE * size)
	node.position = Vector3(at.x, _ground.height(at.x, at.y) + lift, at.y)
	add_child(node)
	settle_piece(node, 0.92)
	obstacles.piece(mesh, node.transform, node, true)
	_berths.append(Vector3(at.x, at.y, (0.75 if skin == 1 else 1.5) * size))
	_mark(at, (1.0 if skin == 1 else 1.8) * size)
	_creepers(node, mesh, leaves)


## Lierre : des tiges partent du pied et montent de proche en proche. Les pousses anciennes portent un
## matelas de feuilles sur plusieurs couches, les jeunes restent plaquées : le volume suit l'âge.
func _creepers(node: MeshInstance3D, mesh: ArrayMesh, count: int) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var cells := {}
	for i in points.size():
		var key := Vector3i((points[i] / 0.10).floor())
		if not cells.has(key):
			cells[key] = i
	var b := Shapes.Builder.new()
	var stems := Shapes.Builder.new()
	var frame := node.global_transform if node.is_inside_tree() else node.transform
	var up := frame.basis.inverse() * Vector3.UP
	var made := 0
	var guard := 0
	# Quelques souches seulement : le lierre vient par nappes, pas en semis.
	var roots: Array[int] = []
	while roots.size() < 5 and guard < 4000:
		guard += 1
		var i := _rng.randi_range(0, points.size() - 1)
		var world := frame * points[i]
		if absf(world.y - _ground.height(world.x, world.z)) < 0.25:
			roots.append(i)
	guard = 0
	while made < count and guard < 700 and not roots.is_empty():
		guard += 1
		var i: int = roots[guard % roots.size()]
		var heading := (up + Vector3(_rng.randfn(), _rng.randfn() * 0.4, _rng.randfn()) * 0.9).normalized()
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		var steps := _rng.randi_range(10, 42)
		for step in steps:
			var n := normals[i]
			var here := points[i] + n * 0.010
			var world := frame * here
			path.append(here)
			radii.append(0.0075 * (1.0 - float(step) / 46.0))
			var age := 1.0 - float(step) / steps
			if world.y > _ground.height(world.x, world.z) - 0.03:
				for _leaf in (3 if step > 1 else 1):
					if made >= count:
						break
					var layer := _rng.randf() * age
					var face := (n * 0.9 + up * 0.35 + Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()) * 0.34).normalized()
					var side := face.cross(up).normalized().rotated(face, _rng.randfn() * 0.7)
					var down := side.cross(face).normalized()
					if down.dot(up) > 0.0:
						down = -down
						side = -side
					var size := _rng.randf_range(0.030, 0.062) * (0.75 + 0.5 * age)
					var center := here + n * (0.012 + 0.06 * layer) + side * _rng.randfn() * 0.035 + down * _rng.randfn() * 0.035
					_ivy_leaf(b, center, side * size, down * size, face, Color(clampf(0.25 + layer * 1.1, 0.2, 1.0), 0.6, _rng.randf(), _rng.randf()))
					made += 1
			heading = (heading + up * 0.18 + Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()) * 0.34).normalized()
			var next := Vector3i(((points[i] + (heading - n * heading.dot(n)).normalized() * 0.11) / 0.10).floor())
			if not cells.has(next) or cells[next] == i:
				break
			i = cells[next]
		if path.size() > 2:
			Shapes.tube(stems, path, radii, 4)
			if guard % 4 == 0 and roots.size() < 14:
				roots.append(i)
	if made == 0:
		return
	var leaves := MeshInstance3D.new()
	leaves.mesh = b.commit(ArrayMesh.new())
	leaves.material_override = _ivy
	leaves.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	leaves.visibility_range_end = 90.0
	node.add_child(leaves)
	if stems.vertices.size() > 0:
		var wood := MeshInstance3D.new()
		wood.mesh = stems.commit(ArrayMesh.new())
		wood.material_override = material(7, 2.0, 0.0, 0.0, 0.05, 0.4)
		wood.visibility_range_end = 40.0
		node.add_child(wood)


## Une vraie feuille par carte (six scans), pliée sur sa nervure.
func _ivy_leaf(b: Shapes.Builder, center: Vector3, side: Vector3, down: Vector3, face: Vector3, color: Color) -> void:
	var cell := _rng.randi_range(0, 5)
	var corner := Vector2(cell % 3, cell / 3) / Vector2(3, 2)
	var first := b.vertices.size()
	for j in 2:
		for i in 3:
			var u := i / 2.0
			var at := center + side * (i - 1.0) + down * (j * 2.0 - 1.0) * 1.05 + face * side.length() * (0.30 if i == 1 else 0.0)
			var n := (face + side.normalized() * (i - 1.0) * 0.35).normalized()
			b.point(at, n, corner + Vector2(lerpf(0.02, 0.98, u) / 3.0, lerpf(0.02, 0.99, j) / 2.0), color)
	for i in 2:
		b.triangle(first + i, first + i + 1, first + i + 3)
		b.triangle(first + i + 1, first + i + 4, first + i + 3)
