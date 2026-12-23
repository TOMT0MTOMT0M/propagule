extends "res://landscape/landscape_proof.gd"
## Le paysage, tel quel, sans sa doublure ni ses touches d'essai, avec de quoi y vivre : un sol et
## une eau que les rayons de la créature touchent, un niveau d'eau, des obstacles rangés.

const HULL := 0.95
const CASE := 8.0
## Part du houppier qui arrête un corps : le feuillage du bord plie.
const DENSE := 0.72

var _cases := {}
## Obstacles du décor rangés dans les cases à `settle`, pour retirer ensuite ceux qu'on a dégagés.
var _filed: Array[Vector3] = []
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
	for block: Vector3 in _remains.blockers:
		_file(block)
	_filed = _remains.blockers.duplicate()
	_file_crowns()
	for lod: Dictionary in _cover._lods:
		if lod.near > 10.0:
			for tree: Node3D in lod.fine:
				var trunk := 0.24 * tree.scale.x
				_file(Vector3(tree.position.x, tree.position.z, trunk))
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


## À appeler quand le décor a été dégagé après `settle` (pierres retirées pour le gîte) : leurs
## cercles d'arrêt quittent les cases, sinon il reste des murs invisibles.
func drop_cleared() -> void:
	var kept := {}
	for block: Vector3 in _remains.blockers:
		kept[block] = true
	for block: Vector3 in _filed:
		if kept.has(block):
			continue
		var reach := Vector2.ONE * (block.z + 1.0)
		var low := _case_of(Vector2(block.x, block.y) - reach)
		var high := _case_of(Vector2(block.x, block.y) + reach)
		for x in range(low.x, high.x + 1):
			for y in range(low.y, high.y + 1):
				(_cases.get(Vector2i(x, y), []) as Array).erase(block)
	_filed = _remains.blockers.duplicate()


func add_block(at: Vector2, radius: float) -> void:
	_file(Vector3(at.x, at.y, radius))


## Sort `at` des obstacles et garde le corps dans la vallée.
func clear_of(at: Vector2, radius: float) -> Vector2:
	var limit: float = ground.NEAR_SIZE * 0.5 - 30.0
	at = at.clamp(-Vector2.ONE * limit, Vector2.ONE * limit)
	for block: Vector3 in _cases.get(_case_of(at), []):
		var away := at - Vector2(block.x, block.y)
		var need := block.z + radius
		if away.length_squared() < need * need and away.length_squared() > 0.0001:
			at = Vector2(block.x, block.y) + away.normalized() * need
	return at


func _case_of(at: Vector2) -> Vector2i:
	return Vector2i((at / CASE).floor())


## Un obstacle est rangé dans toutes les cases qu'un corps peut occuper en le touchant.
func _file(block: Vector3) -> void:
	var reach := Vector2.ONE * (block.z + 1.0)
	var low := _case_of(Vector2(block.x, block.y) - reach)
	var high := _case_of(Vector2(block.x, block.y) + reach)
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			_cases.get_or_add(Vector2i(x, y), []).append(block)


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
