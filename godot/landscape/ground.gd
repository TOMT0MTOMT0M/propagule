extends Node3D
## Terrain : une carte lointaine (montagnes) et une carte proche (jouable), affichées par dalles.

const Place := preload("place.gd")
const NEAR_SIZE := 384.0
const NEAR_RES := 1024
const FAR_SIZE := 6144.0
const FAR_RES := 1024
const CHUNK := 48.0
const CELL := 4.0

## Terre accumulée au pied des vestiges : x, z, rayon, hauteur. À remplir avant `build`.
var mounds: Array[Vector4] = []

## Hauts-fonds caillouteux (z du centre) : le lit remonte, l'eau accélère.
const RIFFLES: Array[float] = [1.5, -17.0, 27.0, -52.0, 58.0]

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
var _lows := PackedFloat32Array()
var _highs := PackedFloat32Array()
var _distant: Array[GeometryInstance3D] = []


static func river_x(z: float) -> float:
	var a: Vector3 = Place.get_value("meander")
	return a.x * sin(z * 0.0023) + a.y * sin(z * 0.023 + 0.6) + a.z * sin(z * 0.057 + 1.7)


## Demi-largeur de l'eau : le lit, ses élargissements loin du passage, et le lac rond s'il y en a un.
static func river_half(z: float) -> float:
	var width: Vector2 = Place.get_value("width")
	var half := width.x + width.y * sin(z * 0.041)
	half += float(Place.get_value("open_down")) * smoothstep(16.0, 60.0, z)
	half += float(Place.get_value("open_up")) * smoothstep(-84.0, -128.0, z)
	var lake: Vector2 = Place.get_value("round")
	return maxf(half, sqrt(maxf(lake.x * lake.x - (z - lake.y) * (z - lake.y), 0.0)))


static func water_y(z: float) -> float:
	return 0.003 * z


## `pause` (facultatif, coroutine) est appelé trois fois, entre les gros morceaux, pour que
## l'écran de chargement vive ; sans lui, tout se fait d'un bloc.
func build(bake: RefCounted, layers: Texture2DArray, detail: Texture2DArray, pause := Callable()) -> void:
	var far: Array = bake.terrain(FAR_RES, FAR_SIZE, 1400, 0.02, 0.11, PackedByteArray(), 1, 1.0)
	if pause.is_valid():
		await pause.call()
	var near: Array = bake.terrain(NEAR_RES, NEAR_SIZE, 420, 0.00009, 0.0, far[0], FAR_RES, FAR_SIZE)
	if pause.is_valid():
		await pause.call()
	_far = far[0].to_float32_array()
	_far_extra = far[1].to_float32_array()
	_near = near[0].to_float32_array()
	_near_extra = near[1].to_float32_array()
	for mound in mounds:
		_heap(mound)
	for riffle in RIFFLES:
		_shallow(riffle)
	_measure_cells()
	far_a = _texture(far[0], FAR_RES)
	far_b = _texture(far[1], FAR_RES)
	near_a = _texture(_near.to_byte_array(), NEAR_RES)
	near_b = _texture(_near_extra.to_byte_array(), NEAR_RES)
	near_material = _material(near_a, near_b, NEAR_SIZE, layers, detail)
	far_material = _material(far_a, far_b, FAR_SIZE, layers, detail)
	far_material.set_shader_parameter("far_ground", true)
	far_material.set_shader_parameter("hole_half", NEAR_SIZE * 0.5)
	if pause.is_valid():
		await pause.call()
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


## Bosse douce et irrégulière, pentes recalculées, sol plus humide et sans roche.
func _heap(mound: Vector4) -> void:
	var step := NEAR_SIZE / NEAR_RES
	var reach := ceili(mound.z / step) + 2
	var ci := int((mound.x / NEAR_SIZE + 0.5) * NEAR_RES)
	var cj := int((mound.y / NEAR_SIZE + 0.5) * NEAR_RES)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.45
	for j in range(cj - reach, cj + reach + 1):
		for i in range(ci - reach, ci + reach + 1):
			var at := (j * NEAR_RES + i) * 4
			var x := (i + 0.5) * step - NEAR_SIZE * 0.5
			var z := (j + 0.5) * step - NEAR_SIZE * 0.5
			var far := Vector2(x - mound.x, z - mound.y).length() / mound.z
			var rise := smoothstep(1.0, 0.25, far + noise.get_noise_2d(x, z) * 0.35)
			_near[at] += rise * mound.w * (1.0 + 0.5 * noise.get_noise_2d(x * 2.3, z * 2.3))
			_near[at + 1] = minf(_near[at + 1] + rise * 0.18, 1.0)
			_near[at + 3] *= 1.0 - rise
	for j in range(cj - reach, cj + reach + 1):
		for i in range(ci - reach, ci + reach + 1):
			var at := (j * NEAR_RES + i) * 4
			_near_extra[at] = (_near[at + 4] - _near[at - 4]) / (2.0 * step)
			_near_extra[at + 1] = (_near[at + NEAR_RES * 4] - _near[at - NEAR_RES * 4]) / (2.0 * step)


## Radier : le lit remonte jusqu'à une dizaine de centimètres sous l'eau, de façon irrégulière.
func _shallow(at_z: float) -> void:
	var step := NEAR_SIZE / NEAR_RES
	var noise := FastNoiseLite.new()
	noise.frequency = 0.8
	var first := int((at_z - 5.0 + NEAR_SIZE * 0.5) / step)
	for j in range(first, first + int(10.0 / step) + 1):
		var z := (j + 0.5) * step - NEAR_SIZE * 0.5
		var long := smoothstep(4.5, 1.0, absf(z - at_z))
		var mid := int((river_x(z) + NEAR_SIZE * 0.5) / step)
		var reach := int(river_half(z) / step) + 2
		for i in range(mid - reach, mid + reach + 1):
			var x := (i + 0.5) * step - NEAR_SIZE * 0.5
			var at := (j * NEAR_RES + i) * 4
			var bar := water_y(z) - 0.11 + noise.get_noise_2d(x, z) * 0.10
			if _near[at] < bar:
				_near[at] = lerpf(_near[at], bar, long * smoothstep(1.05, 0.75, absf(x - river_x(z)) / river_half(z)))


## Bornes de hauteur par case de 4 m, pour placer sans calcul les tuiles qui suivent la caméra.
func _measure_cells() -> void:
	var side := int(NEAR_SIZE / CELL)
	_lows.resize(side * side)
	_highs.resize(side * side)
	var span := NEAR_RES * CELL / NEAR_SIZE
	for cz in side:
		for cx in side:
			var low := INF
			var high := -INF
			for j in 5:
				for i in 5:
					var x := mini(int((cx + i / 4.0) * span), NEAR_RES - 1)
					var z := mini(int((cz + j / 4.0) * span), NEAR_RES - 1)
					var h := _near[(z * NEAR_RES + x) * 4]
					low = minf(low, h)
					high = maxf(high, h)
			_lows[cz * side + cx] = low
			_highs[cz * side + cx] = high


## Hauteurs extrêmes d'un carré (coin, côté) ; x > y si le carré est hors de la carte proche.
func span(corner: Vector2, size: float) -> Vector2:
	var side := int(NEAR_SIZE / CELL)
	var first := Vector2i(((corner / NEAR_SIZE + Vector2.ONE * 0.5) * side).floor())
	var last := Vector2i((((corner + Vector2.ONE * size) / NEAR_SIZE + Vector2.ONE * 0.5) * side).ceil())
	var out := Vector2(INF, -INF)
	for cz in range(maxi(first.y, 0), mini(last.y, side)):
		for cx in range(maxi(first.x, 0), mini(last.x, side)):
			out.x = minf(out.x, _lows[cz * side + cx])
			out.y = maxf(out.y, _highs[cz * side + cx])
	return out


## Les montagnes ne sont dessinées que si la créature est assez haute pour les voir.
func show_distant(on: bool) -> void:
	for node in _distant:
		node.visible = on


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
	Place.bind(material)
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
	material.shader = load("res://landscape/shaders/terrain.gdshader")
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
	if size > 100.0 and (corner + Vector2.ONE * size * 0.5).length() > 1600.0:
		_distant.append(node)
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
