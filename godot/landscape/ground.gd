extends Node3D
## Terrain : une carte lointaine (montagnes) et une carte proche (jouable), affichées par dalles.

const NEAR_SIZE := 384.0
const NEAR_RES := 1024
const FAR_SIZE := 6144.0
const FAR_RES := 1024
const CHUNK := 48.0

var near_material: ShaderMaterial
var far_material: ShaderMaterial
var near_a: ImageTexture
var near_b: ImageTexture
var far_a: ImageTexture
var far_b: ImageTexture

var _near: PackedFloat32Array
var _near_extra: PackedFloat32Array
var _far: PackedFloat32Array
var _far_extra: PackedFloat32Array


static func river_x(z: float) -> float:
	return 110.0 * sin(z * 0.0023) + 13.0 * sin(z * 0.023 + 0.6) + 5.0 * sin(z * 0.057 + 1.7)


static func river_half(z: float) -> float:
	return 5.2 + 1.6 * sin(z * 0.041)


static func water_y(z: float) -> float:
	return 0.003 * z


func build(bake: RefCounted, layers: Texture2DArray, detail: Texture2DArray) -> void:
	var far: Array = bake.terrain(FAR_RES, FAR_SIZE, 1400, 0.02, 0.11, PackedByteArray(), 1, 1.0)
	var near: Array = bake.terrain(NEAR_RES, NEAR_SIZE, 420, 0.00009, 0.0, far[0], FAR_RES, FAR_SIZE)
	_far = far[0].to_float32_array()
	_far_extra = far[1].to_float32_array()
	_near = near[0].to_float32_array()
	_near_extra = near[1].to_float32_array()
	far_a = _texture(far[0], FAR_RES)
	far_b = _texture(far[1], FAR_RES)
	near_a = _texture(near[0], NEAR_RES)
	near_b = _texture(near[1], NEAR_RES)
	near_material = _material(near_a, near_b, NEAR_SIZE, layers, detail)
	far_material = _material(far_a, far_b, FAR_SIZE, layers, detail)
	far_material.set_shader_parameter("far_ground", true)
	far_material.set_shader_parameter("hole_half", NEAR_SIZE * 0.5)
	var fine := _grid(CHUNK, 128, 0.6)
	var coarse := _grid(CHUNK, 32, 1.5)
	var count := int(NEAR_SIZE / CHUNK)
	for z in count:
		for x in count:
			var corner := Vector2(x, z) * CHUNK - Vector2.ONE * NEAR_SIZE * 0.5
			_tile(fine, corner, CHUNK, near_material, 0.0, 78.0)
			_tile(coarse, corner, CHUNK, near_material, 78.0, 0.0)
	var far_chunk := FAR_SIZE / 8.0
	var wide := _grid(far_chunk, 128, 12.0)
	for z in 8:
		for x in 8:
			_tile(wide, Vector2(x, z) * far_chunk - Vector2.ONE * FAR_SIZE * 0.5, far_chunk, far_material, 0.0, 0.0)


func height(x: float, z: float) -> float:
	return sample(x, z).x


## Hauteur, humidité, ruissellement, roche.
func sample(x: float, z: float) -> Vector4:
	if absf(x) < NEAR_SIZE * 0.5 - 1.0 and absf(z) < NEAR_SIZE * 0.5 - 1.0:
		return _bilinear(_near, NEAR_RES, NEAR_SIZE, x, z)
	return _bilinear(_far, FAR_RES, FAR_SIZE, x, z)


## Pente x, pente z, occlusion, taches.
func sample_extra(x: float, z: float) -> Vector4:
	if absf(x) < NEAR_SIZE * 0.5 - 1.0 and absf(z) < NEAR_SIZE * 0.5 - 1.0:
		return _bilinear(_near_extra, NEAR_RES, NEAR_SIZE, x, z)
	return _bilinear(_far_extra, FAR_RES, FAR_SIZE, x, z)


func normal(x: float, z: float) -> Vector3:
	var e := sample_extra(x, z)
	return Vector3(-e.x, 1.0, -e.y).normalized()


func height_range(center: Vector2, half: float) -> Vector2:
	var low := INF
	var high := -INF
	for j in 9:
		for i in 9:
			var h := height(center.x + (i / 4.0 - 1.0) * half, center.y + (j / 4.0 - 1.0) * half)
			low = minf(low, h)
			high = maxf(high, h)
	return Vector2(low, high)


func bind(material: ShaderMaterial) -> void:
	material.set_shader_parameter("map_a", near_a)
	material.set_shader_parameter("map_b", near_b)
	material.set_shader_parameter("map_size", NEAR_SIZE)


func _bilinear(data: PackedFloat32Array, res: int, size: float, x: float, z: float) -> Vector4:
	var u := clampf((x / size + 0.5) * res - 0.5, 0.0, res - 1.001)
	var v := clampf((z / size + 0.5) * res - 0.5, 0.0, res - 1.001)
	var i := int(u)
	var j := int(v)
	var out := Vector4.ZERO
	for k in 4:
		var ox := k & 1
		var oz := k >> 1
		var w := (u - i if ox == 1 else 1.0 - u + i) * (v - j if oz == 1 else 1.0 - v + j)
		var at := ((j + oz) * res + i + ox) * 4
		out += Vector4(data[at], data[at + 1], data[at + 2], data[at + 3]) * w
	return out


func _texture(bytes: PackedByteArray, res: int) -> ImageTexture:
	return ImageTexture.create_from_image(Image.create_from_data(res, res, false, Image.FORMAT_RGBAF, bytes))


func _material(a: Texture2D, b: Texture2D, size: float, layers: Texture2DArray, detail: Texture2DArray) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("shaders/terrain.gdshader")
	material.set_shader_parameter("map_a", a)
	material.set_shader_parameter("map_b", b)
	material.set_shader_parameter("map_size", size)
	material.set_shader_parameter("layers", layers)
	material.set_shader_parameter("layer_detail", detail)
	return material


func _tile(mesh: Mesh, corner: Vector2, size: float, material: Material, from: float, to: float) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = Vector3(corner.x, 0.0, corner.y)
	var range_y := height_range(corner + Vector2.ONE * size * 0.5, size * 0.5)
	var pad := 60.0 if size > 100.0 else 4.0
	node.custom_aabb = AABB(Vector3(0.0, range_y.x - pad, 0.0), Vector3(size, range_y.y - range_y.x + pad * 2.0, size))
	node.visibility_range_begin = from
	node.visibility_range_end = to
	if size > 100.0:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_STATIC if size < 100.0 else GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)


## Grille plate avec jupe : la hauteur vient du shader, la jupe (UV2.x) cache les raccords.
func _grid(size: float, cells: int, skirt: float) -> ArrayMesh:
	var side := cells + 3
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var drops := PackedVector2Array()
	var indices := PackedInt32Array()
	for j in side:
		for i in side:
			var rim := i == 0 or j == 0 or i == side - 1 or j == side - 1
			vertices.append(Vector3(clampi(i - 1, 0, cells), 0.0, clampi(j - 1, 0, cells)) * size / cells)
			normals.append(Vector3.UP)
			drops.append(Vector2(skirt if rim else 0.0, 0.0))
	for j in side - 1:
		for i in side - 1:
			var a := j * side + i
			indices.append_array([a, a + 1, a + side, a + 1, a + side + 1, a + side])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV2] = drops
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
