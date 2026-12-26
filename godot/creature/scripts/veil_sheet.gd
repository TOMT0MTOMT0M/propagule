extends MeshInstance3D
## Voiles d'une créature. Les nageoires et palmures restent pondérées sur les os, comme Rust les
## donne (`CreatureBody.veils`). Les ailes sont une étoffe simulée (`locomotion/veil_cloth.gd`) :
## leur maillage fin lit la position des points dans une texture, à chaque image.

const VEIL := preload("res://creature/shaders/veil.gdshader")
const WING := preload("res://creature/shaders/wing.gdshader")
const ROWS := 10
const COLS := 5
## Mailles d'un panneau d'aile : en travers (six plis), puis de l'attache au bord.
const ACROSS := 36
const ALONG := 27
## Nappes d'ailes gardées, la plus anciennement servie sort la première.
const KEPT := 12

## Le maillage plat des ailes, par espèce : il ne dépend que du nombre de panneaux et de leur
## largeur, qui sont sa clé. Image et matière restent propres à chaque bête.
static var _kept := {}
static var _closing := false
static var _watched_exit := false

var _wing: MeshInstance3D
var _paint := ShaderMaterial.new()
var _image: Image
var _texture: ImageTexture
var _panels := 0


## Découpe la nappe de Rust en panneaux. Chacun : `points` rangés par lignes, `across` et `rows`,
## os de ses bords (`start`, `end_pin`, `pins`), et `wing` faux pour une nageoire.
static func blocks(data: Dictionary) -> Array:
	var out := []
	var points: PackedVector3Array = data["vertices"]
	var uv: PackedVector2Array = data["uv"]
	var bones: PackedInt32Array = data["bones"]
	var starts := PackedInt32Array()
	for i in uv.size():
		if uv[i] == Vector2.ZERO:
			starts.append(i)
	for k in starts.size():
		var first := starts[k]
		var last := starts[k + 1] if k + 1 < starts.size() else points.size()
		var across := 1
		while first + across < last and uv[first + across].x > 0.0:
			across += 1
		var rows := (last - first) / across
		var pins := PackedInt32Array()
		for r in rows:
			pins.append(bones[(first + r * across + across - 1) * 4 + 1])
		(
			out
			. append(
				{
					"first": first,
					"points": points.slice(first, last),
					"across": across,
					"rows": rows,
					"start": bones[first * 4],
					"end_pin": pins[0],
					"pins": pins,
					"width": data["panel"][first].x,
					"wing": data["panel"][first].y == 0.0,
				}
			)
		)
	return out


## `look` : l'apparence du corps. Son entrée « veil », si elle existe, règle le shader ; sinon la
## voile prend les couleurs de la peau. `cloths` : les ailes simulées (`veil_rig.gd`).
func dress(data: Dictionary, skeleton: Skeleton3D, look: Dictionary, cloths: Array) -> void:
	custom_aabb = AABB(Vector3(-4, -3, -4), Vector3(8, 7, 8))
	_dress_fins(data, skeleton, look, not cloths.is_empty())
	if not cloths.is_empty():
		_dress_wings(cloths, look)


func _dress_fins(data: Dictionary, skeleton: Skeleton3D, look: Dictionary, winged: bool) -> void:
	var indices: PackedInt32Array = data["indices"]
	if winged:
		var kept := PackedInt32Array()
		var panel: PackedVector2Array = data["panel"]
		for k in range(0, indices.size(), 3):
			if panel[indices[k]].y > 0.0:
				kept.append_array(indices.slice(k, k + 3))
		indices = kept
	if indices.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = data["vertices"]
	arrays[Mesh.ARRAY_NORMAL] = data["normals"]
	arrays[Mesh.ARRAY_TEX_UV] = data["uv"]
	arrays[Mesh.ARRAY_TEX_UV2] = data["panel"]
	arrays[Mesh.ARRAY_BONES] = data["bones"]
	arrays[Mesh.ARRAY_WEIGHTS] = data["weights"]
	arrays[Mesh.ARRAY_INDEX] = indices
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = surface
	skin = skeleton.create_skin_from_rest_transforms()
	self.skeleton = get_path_to(skeleton)
	var paint := ShaderMaterial.new()
	paint.shader = VEIL
	_color(paint, look)
	material_override = paint


func _color(paint: ShaderMaterial, look: Dictionary) -> void:
	var coat: Dictionary = look["skin"]
	paint.set_shader_parameter("root_color", coat.get("color_base", Color(0.1, 0.09, 0.08)))
	paint.set_shader_parameter("edge_color", coat.get("color_belly", Color(0.5, 0.35, 0.3)))
	paint.set_shader_parameter("mark_color", coat.get("color_mark", Color(0.05, 0.04, 0.05)))
	# La peau voisine de l'attache : la voile en part.
	paint.set_shader_parameter("hide_color", coat.get("color_base", Color(0.1, 0.08, 0.06)))
	var own: Dictionary = look.get("veil", {})
	# La toile suit la peau (robe choisie, ou voile sans couleurs à soi) : le shader l'y ramène.
	# Une lignée aux couleurs propres les garde.
	var base: Color = coat.get("color_base", Color(0.1, 0.08, 0.06))
	var root: Color = own.get("root_color", base.darkened(0.2))
	paint.set_shader_parameter(
		"hide_pull", 1.0 if root.is_equal_approx(base.darkened(0.2)) else 0.0
	)
	for key: String in own:
		paint.set_shader_parameter(key, own[key])


func _dress_wings(cloths: Array, look: Dictionary) -> void:
	var widths := PackedFloat32Array()
	for cloth: RefCounted in cloths:
		for p in cloth.panels:
			widths.append(cloth._width[p * ROWS + ROWS - 1])
	_panels = widths.size()
	_wing = MeshInstance3D.new()
	_wing.mesh = _wing_mesh(widths)
	_wing.custom_aabb = custom_aabb
	_paint.shader = WING
	_color(_paint, look)
	_paint.set_shader_parameter("panels", _panels)
	_wing.material_override = _paint
	add_child(_wing)
	_image = Image.create_empty(COLS, _panels * ROWS * 2, false, Image.FORMAT_RGBAF)
	_texture = ImageTexture.create_from_image(_image)
	_paint.set_shader_parameter("cloth", _texture)


## `widths` : largeur au bord de chaque panneau. Le maillage rendu est partagé : ne pas l'écrire.
static func _wing_mesh(widths: PackedFloat32Array) -> ArrayMesh:
	if _kept.has(widths):
		var known: ArrayMesh = _kept[widths]
		_kept.erase(widths)
		_kept[widths] = known
		return known
	var made := _weave(widths)
	if _closing:
		return made
	if not _watched_exit:
		_watched_exit = true
		(Engine.get_main_loop() as SceneTree).root.tree_exiting.connect(_close)
	while _kept.size() >= KEPT:
		_kept.erase(_kept.keys()[0])
	_kept[widths] = made
	return made


static func _close() -> void:
	_closing = true
	_kept.clear()


static func _weave(widths: PackedFloat32Array) -> ArrayMesh:
	var places := PackedVector3Array()
	var uv := PackedVector2Array()
	var panel := PackedVector2Array()
	var indices := PackedInt32Array()
	for p in widths.size():
		var first := places.size()
		for r in ALONG + 1:
			for c in ACROSS + 1:
				places.append(Vector3.ZERO)
				uv.append(Vector2(float(c) / ACROSS, float(r) / ALONG))
				panel.append(Vector2(widths[p], p))
		for r in ALONG:
			for c in ACROSS:
				var at := first + r * (ACROSS + 1) + c
				var under := at + ACROSS + 1
				indices.append_array([at, at + 1, under, at + 1, under + 1, under])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = places
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = panel
	arrays[Mesh.ARRAY_INDEX] = indices
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return surface


## `texels` : positions puis plis (`VeilRig.texels`), relatifs à `origin`, lui-même donné dans le
## repère du corps. `flutter` en mètres, `wet` de 0 à 1.
func drape(texels: PackedVector4Array, origin: Vector3, flutter: float, wet: float) -> void:
	if _wing == null:
		return
	_image.set_data(COLS, _panels * ROWS * 2, false, Image.FORMAT_RGBAF, texels.to_byte_array())
	_texture.update(_image)
	_paint.set_shader_parameter("origin", origin)
	_paint.set_shader_parameter("flutter", flutter)
	_paint.set_shader_parameter("wet", wet)
