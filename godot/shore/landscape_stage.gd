extends "res://landscape/landscape_proof.gd"
## Le paysage, tel quel, sans sa doublure ni ses touches d'essai, avec de quoi y vivre : un sol et
## une eau que les rayons de la créature touchent, un niveau d'eau, des obstacles rangés.

const Obstacles := preload("res://landscape/obstacles.gd")
const HULL := 0.95
const CASE := 8.0
## Part du houppier qui arrête un corps : le feuillage du bord plie.
const DENSE := 0.72
## Un cercle déborde un peu de l'ovale qu'il remplace (m) ; au-delà de tant, un pied est un fût.
const SPILL := 0.3
const POST := 2.0

## Le temps de placer la caméra : `clear_of` ignore les solides dont le dessus est plus bas.
var sight_floor := -INF

## Emprises rondes du gîte (x, z, rayon), une quinzaine au plus.
var _blocks: Array[Vector3] = []
var _trees := PackedVector2Array()
var _surface: StaticBody3D
## Masses qu'un corps en vol heurte : {at, wide, tall} (ellipsoïde), rangées par case.
var _crowns := {}
var _float_depth := 0.5


func _begin_shots() -> void:
	pass


func _unhandled_key_input(_event: InputEvent) -> void:
	pass


## La construction prend plusieurs secondes et s'étale sur quelques images.
func is_built() -> bool:
	return not _profile.is_empty()


## À appeler une fois construit. `leg` : hauteur de hanche du joueur ; `length` : sa longueur.
func settle(leg: float, length: float) -> void:
	walker.stand_aside()
	weather.set_process_unhandled_key_input(false)
	set_creature_scale(clampf(log(length / 0.06) / log(200.0), 0.0, 1.0))
	_float_depth = leg * HULL
	_add_floor()
	_add_surface()
	_file_crowns()
	for lod: Dictionary in _cover._lods:
		if lod.near > 10.0:
			for tree: Node3D in lod.fine:
				_trees.append(Vector2(tree.position.x, tree.position.z))


## La masse d'arbre la plus enfoncée dans la boule (`at`, `girth`) : de combien et par où en
## sortir, à l'horizontale ; nul si la boule est libre.
func crown_push(at: Vector3, girth: float) -> Vector2:
	var flat := Vector2(at.x, at.z)
	var push := Vector2.ZERO
	for crown: Dictionary in _crowns.get(_case_of(flat), []):
		var centre: Vector3 = crown.at
		var up: float = (at.y - centre.y) / (crown.tall + girth * 0.5)
		if absf(up) >= 1.0:
			continue
		var need: float = crown.wide * sqrt(1.0 - up * up) + girth
		var away := flat - Vector2(centre.x, centre.z)
		var far := away.length()
		if far < need and need - far > push.length():
			push = (away / far if far > 0.01 else Vector2.RIGHT) * (need - far)
	return push


## Troncs et houppiers des arbres, d'après les espèces du couvert.
func _file_crowns() -> void:
	for i in _cover._lods.size():
		var kind: Dictionary = Cover.KINDS[i]
		if kind.habit == "bush":
			continue
		var pine: bool = kind.habit == "pine"
		var first: float = kind.first
		for tree: Node3D in _cover._lods[i].fine:
			var size: float = tree.basis.get_scale().x
			var tall: float = kind.tall * size
			var high := Vector3.UP * tall * lerpf(first, 1.0, 0.5)
			var wide := tall * (0.20 if pine else 0.36) * DENSE
			_file_crown(tree.position + high, wide, tall * (1.0 - first) * 0.52)
			var trunk: float = kind.trunk * size * 1.2
			_file_crown(tree.position + high * 0.5, trunk, high.y * 0.55)


func _file_crown(at: Vector3, wide: float, tall: float) -> void:
	var flat := Vector2(at.x, at.z)
	var reach := Vector2.ONE * (wide + 3.0)
	var low := _case_of(flat - reach)
	var high := _case_of(flat + reach)
	var crown := {"at": at, "wide": wide, "tall": tall}
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			_crowns.get_or_add(Vector2i(x, y), []).append(crown)


## Niveau de l'eau, crue comprise.
func water_level(z: float) -> float:
	return ground.water_y(z) + river.rise


func depth_at(at: Vector2) -> float:
	return maxf(water_level(at.y) - ground.height(at.x, at.y), 0.0)


func current_at(at: Vector2) -> Vector2:
	var flow := flow_at(Vector3(at.x, ground.water_y(at.y), at.y))
	return Vector2(flow.x, flow.z)


## Distance à la rive la plus proche, 0 dans l'eau.
func shore_gap(at: Vector2) -> float:
	return maxf(absf(at.x - ground.river_x(at.y)) - ground.river_half(at.y), 0.0)


func tree_gap(at: Vector2) -> float:
	var gap := INF
	for tree in _trees:
		gap = minf(gap, at.distance_to(tree))
	return gap


## Retire les buissons autour d'un point. Les nœuds restent dans les listes du couvert.
func clear_brush(at: Vector2, reach: float) -> void:
	for lod: Dictionary in _cover._lods:
		if lod.near > 10.0:
			continue
		for list: String in ["fine", "rough", "dark"]:
			for bush: Node3D in lod[list]:
				if Vector2(bush.position.x, bush.position.z).distance_to(at) < reach:
					bush.scale = Vector3.ONE * 0.001


## À appeler quand le gîte est bâti : finit les mesures en attente. Si sa paroi n'a pas pu être
## mesurée, ses cercles deviennent des solides ; sinon ils ne serviraient que de murs invisibles.
func drop_cleared() -> void:
	var solids: RefCounted = _remains.obstacles
	for solid: RefCounted in solids.all():
		if solid.kind == &"gite":
			return
	for block in _blocks:
		var level: float = ground.height(block.x, block.y)
		solids.add(
			Vector2(block.x, block.y),
			Vector2.ONE * block.z,
			0.0,
			level,
			level + block.z * 2.4,
			0.0,
			&"pierre"
		)


## Une emprise ronde du gîte : pour `clear_of`, donc la caméra et les places.
func add_block(at: Vector2, radius: float) -> void:
	_blocks.append(Vector3(at.x, at.y, radius))


## Sort `at` des gros obstacles et le garde dans la vallée. Ne dépend pas du corps : pour choisir
## une place ou loger la caméra. Un corps qui marche passe par `obstacle_walk.gd`.
func clear_of(at: Vector2, radius: float) -> Vector2:
	var limit: float = ground.NEAR_SIZE * 0.5 - 30.0
	at = at.clamp(-Vector2.ONE * limit, Vector2.ONE * limit)
	var solids := solids_by(at, radius + SPILL)
	if solids.size() > 1:
		solids.sort_custom(func(a: RefCounted, b: RefCounted) -> bool: return a.id < b.id)
	var rounds := PackedVector3Array()
	for solid: RefCounted in solids:
		if solid.top < sight_floor:
			continue
		if solid.circles.is_empty() and solid.top - solid.base > POST and solid.hollow <= 0.0:
			rounds.append(Vector3(solid.at.x, solid.at.y, solid.half.x))
		else:
			rounds.append_array(solid.circles)
	rounds.append_array(PackedVector3Array(_blocks))
	for block in rounds:
		var away := at - Vector2(block.x, block.y)
		var need := block.z + radius
		if away.length_squared() < need * need and away.length_squared() > 0.0001:
			at = Vector2(block.x, block.y) + away.normalized() * need
	return at


## Les solides dont le grand cercle touche le disque, sans mesurer leur bord ni écarter les
## doublons : pour qui en demande souvent (`near` suit la paroi d'un gîte par arcs).
func solids_by(at: Vector2, reach: float) -> Array:
	var cases: Dictionary = _remains.obstacles._cases
	var low := Vector2i(((at - Vector2.ONE * reach) / Obstacles.CASE).floor())
	var high := Vector2i(((at + Vector2.ONE * reach) / Obstacles.CASE).floor())
	var out := []
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			for solid: Obstacles.Solid in cases.get(Vector2i(x, y), []):
				var room := solid.reach + reach
				if at.distance_squared_to(solid.at) < room * room:
					out.append(solid)
	return out


## Rien de solide, même bas, à moins de `radius`.
func is_free(at: Vector2, radius: float) -> bool:
	return _remains.obstacles.near(at, radius).is_empty()


## La place dégagée la plus proche de `at`, sur la même rive et au sec ; `at` s'il n'y en a pas.
func free_near(at: Vector2, radius: float) -> Vector2:
	if is_free(at, radius):
		return at
	for ring in range(1, 25):
		for k in 12:
			var spot := at + Vector2.from_angle(TAU * k / 12.0) * ring * 0.4
			if depth_at(spot) <= maxf(depth_at(at), 0.0) and is_free(spot, radius):
				return spot
	return at


func _case_of(at: Vector2) -> Vector2i:
	return Vector2i((at / CASE).floor())


## Même grille de hauteurs que `ground.height`. L'échelle du corps doit être uniforme : la
## hauteur est donc divisée d'autant.
func _add_floor() -> void:
	var side: int = ground.NEAR_RES
	var pitch: float = ground.NEAR_SIZE / side
	var bytes: PackedByteArray = ground._near.to_byte_array()
	var image := Image.create_from_data(side, side, false, Image.FORMAT_RGBAF, bytes)
	image.convert(Image.FORMAT_RF)
	var field := HeightMapShape3D.new()
	field.map_width = side
	field.map_depth = side
	field.update_map_data_from_image(image, 0.0, 1.0 / pitch)
	_body(field).scale = Vector3.ONE * pitch


## Plan incliné sous la surface : au-delà de cette profondeur, le corps flotte.
func _add_surface() -> void:
	var slab := BoxShape3D.new()
	slab.size = Vector3(ground.NEAR_SIZE, 1.0, ground.NEAR_SIZE)
	_surface = _body(slab)
	_surface.rotation.x = -atan(0.003)


func _body(shape: Shape3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	var node := CollisionShape3D.new()
	node.shape = shape
	body.add_child(node)
	add_child(body)
	return body


func _process(delta: float) -> void:
	super(delta)
	if _surface != null:
		_surface.position.y = river.rise - _float_depth - 0.5
