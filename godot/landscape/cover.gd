extends Node3D
## Végétation : pré, roseaux, fougères et tapis bas posés par le GPU (la densité se lit dans les cartes
## du terrain) ; arbustes, arbres et lisières lointaines posés une fois au chargement.

const Shapes := preload("shapes.gd")
const GRASS := preload("shaders/grass.gdshader")
const FOLIAGE := preload("shaders/foliage.gdshader")
const TILE := 12.0

enum Shade { NONE, CAST, ONLY }

const MODES := [
	GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
	GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
	GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,
]

## Matières qui suivent la caméra et la créature.
var living: Array[ShaderMaterial] = []

var _ground: Node3D
var _plants: Texture2DArray
var _plant_detail: Texture2DArray
var _rng := RandomNumberGenerator.new()
var _beds: Array[Dictionary] = []


func build(ground: Node3D, plants: Texture2DArray, plant_detail: Texture2DArray, bark: ShaderMaterial) -> void:
	_ground = ground
	_plants = plants
	_plant_detail = plant_detail
	_rng.seed = 2200
	# Trois tailles de touffes selon la distance ; l'ombre vient d'une version allégée du premier rang.
	_bed(Shapes.tuft(_rng, 10, 3, 0.33, 0.0082, 0.06), _grass(Vector4(-1, 0, 8, 13), 0.0), 95.0, 13.0, 6.0, Shade.NONE)
	_bed(Shapes.tuft(_rng, 7, 1, 0.33, 0.020, 0.10), _grass(Vector4(-1, 0, 12, 19), 0.0), 22.0, 19.0, 6.0, Shade.ONLY)
	_bed(Shapes.tuft(_rng, 7, 2, 0.34, 0.020, 0.12), _grass(Vector4(7, 12, 30, 42), 0.0), 26.0, 42.0, TILE, Shade.NONE)
	_bed(Shapes.tuft(_rng, 7, 1, 0.36, 0.055, 0.28), _grass(Vector4(27, 41, 100, 135), 0.0), 6.0, 135.0, TILE * 2.0, Shade.NONE)
	_bed(Shapes.tuft(_rng, 7, 3, 0.95, 0.013, 0.07), _grass(Vector4(-1, 0, 45, 65), 1.0), 5.0, 65.0, TILE, Shade.CAST, true)
	_bed(Shapes.fern(_rng, 9, 5), _foliage(0.0, true, Vector2(26, 38), 0.0), 1.1, 38.0, TILE, Shade.CAST)
	_bed(Shapes.ground_leaves(_rng, 3), _foliage(5.0, true, Vector2(12, 20), 1.0), 30.0, 20.0, 6.0, Shade.NONE)
	_woods(bark)
	_far_woods()


## Densité (0 à 1) et portée, pour les profils de qualité.
func set_quality(density: float, reach: float, shadows: bool) -> void:
	for bed in _beds:
		bed.multimesh.visible_instance_count = int(bed.multimesh.instance_count * density)
		for node: GeometryInstance3D in bed.nodes:
			node.visibility_range_end = bed.reach * reach + bed.size * 0.75
			node.visible = shadows or bed.shade != Shade.ONLY
			node.cast_shadow = MODES[bed.shade] if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material: ShaderMaterial = bed.material
		material.set_shader_parameter("reach", bed.fade * reach)


func follow(eye: Vector3, walker: Vector4) -> void:
	for material in living:
		material.set_shader_parameter("focus", eye)
		material.set_shader_parameter("walker", walker)


func _grass(reach: Vector4, reed: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = GRASS
	_ground.bind(material)
	material.set_shader_parameter("reach", reach)
	material.set_shader_parameter("reed", reed)
	living.append(material)
	return material


func _foliage(layer: float, scatter: bool, reach := Vector2(40, 55), niche := 0.0) -> ShaderMaterial:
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
		living.append(material)
	return material


## Un même MultiMesh sert à toutes les dalles : le shader lit la hauteur sous chaque plante.
func _bed(mesh: Mesh, material: ShaderMaterial, per_m2: float, reach: float, size: float, shade: Shade, shore_only := false) -> void:
	var count := int(per_m2 * size * size)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = mesh
	multimesh.instance_count = count
	var data := PackedFloat32Array()
	data.resize(count * 16)
	for i in count:
		var turn := _rng.randf() * TAU
		var scale_ := _rng.randf_range(0.75, 1.25)
		var c := cos(turn) * scale_
		var s := sin(turn) * scale_
		var row := [c, 0.0, s, _rng.randf() * size, 0.0, scale_, 0.0, 0.0, -s, 0.0, c, _rng.randf() * size]
		for k in 12:
			data[i * 16 + k] = row[k]
		for k in 4:
			data[i * 16 + 12 + k] = _rng.randf()
	multimesh.buffer = data
	var nodes: Array[GeometryInstance3D] = []
	var span: float = _ground.NEAR_SIZE
	var tiles := int(span / size)
	for z in tiles:
		for x in tiles:
			var corner := Vector2(x, z) * size - Vector2.ONE * span * 0.5
			var heights: Vector2 = _ground.height_range(corner + Vector2.ONE * size * 0.5, size * 0.5)
			if heights.y < _ground.water_y(corner.y) - 0.6:
				continue
			if shore_only and (heights.x > _ground.water_y(corner.y) + 0.5 or heights.y < _ground.water_y(corner.y) - 0.35):
				continue
			var node := MultiMeshInstance3D.new()
			node.multimesh = multimesh
			node.material_override = material
			node.position = Vector3(corner.x, 0.0, corner.y)
			node.custom_aabb = AABB(Vector3(-0.5, heights.x - 1.0, -0.5), Vector3(size + 1.0, heights.y - heights.x + 3.0, size + 1.0))
			node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			add_child(node)
			nodes.append(node)
	_beds.append({
		"multimesh": multimesh, "nodes": nodes, "reach": reach, "size": size, "shade": shade,
		"material": material, "fade": material.get_shader_parameter("reach"),
	})


func _woods(bark: ShaderMaterial) -> void:
	var kinds := [
		{"tall": 11.0, "trunk": 0.24, "branches": 26, "first": 0.28, "card": 0.86, "bushy": false, "count": 210, "gap": 4.2, "tint": Color(0.92, 0.95, 0.85)},
		{"tall": 7.5, "trunk": 0.13, "branches": 20, "first": 0.22, "card": 0.7, "bushy": false, "count": 190, "gap": 3.0, "tint": Color(1.0, 0.98, 0.80)},
		{"tall": 1.7, "trunk": 0.03, "branches": 22, "first": 0.15, "card": 0.30, "bushy": true, "count": 420, "gap": 1.3, "tint": Color(0.90, 0.95, 0.9)},
		{"tall": 0.9, "trunk": 0.014, "branches": 16, "first": 0.1, "card": 0.19, "bushy": true, "count": 700, "gap": 0.7, "tint": Color(1.0, 0.93, 0.78)},
	]
	for kind: Dictionary in kinds:
		var leaves := _foliage(1.0, false)
		leaves.set_shader_parameter("tint", kind.tint)
		var meshes: Array[ArrayMesh] = []
		for _v in 3:
			var mesh := Shapes.tree(_rng, kind.tall, kind.trunk, kind.branches, kind.first, kind.card, kind.bushy)
			mesh.surface_set_material(0, bark)
			mesh.surface_set_material(1, leaves)
			meshes.append(mesh)
		var placed := 0
		var tries := 0
		while placed < kind.count and tries < kind.count * 14:
			tries += 1
			var x := _rng.randf_range(-185, 185)
			var z := _rng.randf_range(-185, 185)
			if Vector2(x, z).distance_to(_clearing(z)) < 13.0 + kind.gap:
				continue
			var a: Vector4 = _ground.sample(x, z)
			var e: Vector4 = _ground.sample_extra(x, z)
			var over: float = a.x - _ground.water_y(z)
			# Les bois se groupent : même tache de bruit que le reste du couvert.
			var wish := smoothstep(0.42, 0.72, e.w) * smoothstep(0.6, 1.6, over) * (1.0 - a.w)
			if kind.bushy:
				wish = smoothstep(0.36, 0.6, e.w + a.y * 0.2) * smoothstep(0.4, 0.9, over) * (1.0 - a.w)
			if _rng.randf() > wish:
				continue
			var node := MeshInstance3D.new()
			node.mesh = meshes[placed % 3]
			var size := _rng.randf_range(0.65, 1.25)
			node.basis = Basis.from_euler(Vector3(_rng.randf_range(-0.06, 0.06), _rng.randf() * TAU, _rng.randf_range(-0.06, 0.06))).scaled(Vector3.ONE * size)
			node.position = Vector3(x, a.x, z)
			node.visibility_range_end = 0.0 if not kind.bushy else (110.0 if kind.tall > 1.0 else 60.0)
			node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			add_child(node)
			placed += 1


## Couloir dégagé le long de l'eau autour du départ, pour garder la vue vers l'aval.
func _clearing(z: float) -> Vector2:
	return Vector2(_ground.river_x(z) + 4.0, z) if absf(z) < 60.0 else Vector2(1e6, 0.0)


func _far_woods() -> void:
	for kind in 2:
		var mesh := Shapes.cross_card(6.5 if kind == 0 else 11.0, 15.0 if kind == 0 else 11.0)
		var material := _foliage(3.0 + kind, false)
		material.set_shader_parameter("sway", 0.0)
		material.set_shader_parameter("translucency", 0.35)
		mesh.surface_set_material(0, material)
		var cells := {}
		var wanted := 15000 if kind == 0 else 13000
		for _try in wanted * 3:
			# Tirage plus serré près du joueur : la densité suit la taille à l'écran.
			var radius := 190.0 + 2300.0 * pow(_rng.randf(), 1.7)
			var turn := _rng.randf() * TAU
			var x := cos(turn) * radius
			var z := sin(turn) * radius
			if maxf(absf(x), absf(z)) < 180.0:
				continue
			var a: Vector4 = _ground.sample(x, z)
			var e: Vector4 = _ground.sample_extra(x, z)
			var over: float = a.x - _ground.water_y(z)
			var wish := smoothstep(0.36, 0.6, e.w) * smoothstep(1.0, 3.0, over) * smoothstep(1.0, 0.6, Vector2(e.x, e.y).length())
			wish *= smoothstep(20.0, 90.0, over) + 0.12 if kind == 0 else 1.0 - 0.85 * smoothstep(40.0, 130.0, over)
			if _rng.randf() > wish:
				continue
			var size := _rng.randf_range(0.6, 1.3)
			var key := Vector2i(floori(x / 400.0), floori(z / 400.0))
			if not cells.has(key):
				cells[key] = []
			cells[key].append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(size, size * _rng.randf_range(0.85, 1.2), size)), Vector3(x, a.x - 0.4, z)))
		for key: Vector2i in cells:
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.mesh = mesh
			multimesh.instance_count = cells[key].size()
			for i in cells[key].size():
				multimesh.set_instance_transform(i, cells[key][i])
			var node := MultiMeshInstance3D.new()
			node.multimesh = multimesh
			node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)
