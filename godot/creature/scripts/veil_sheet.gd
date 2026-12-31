extends MeshInstance3D
## Voiles d'une créature. Les nageoires et palmures restent pondérées sur les os, comme Rust les
## donne (`CreatureBody.veils`). Les ailes sont une étoffe simulée (`locomotion/veil_cloth.gd`) :
## leur maillage fin lit la position des points dans une texture, à chaque image.

const VEIL := preload("res://creature/shaders/veil.gdshader")
const WING := preload("res://creature/shaders/wing.gdshader")
const Tones := preload("res://creature/scripts/coat_tones.gd")
const LivingSkin := preload("res://creature/scripts/living_skin.gd")
## Boîte de tri quand la peau n'a pas laissé la sienne sur le squelette.
const FIXED := AABB(Vector3(-4, -3, -4), Vector3(8, 7, 8))
## Ce que l'étoffe dépasse des rayons : plis et frémissement en hauteurs de hanche (`_write` de
## `veil_cloth.gd`, `wing.gdshader`), puis gonflement en part du plus large panneau.
const BILLOW := Vector2(0.2, 0.25)
const ROWS := 10
const COLS := 5
## Mailles d'un panneau d'aile : en travers (six plis), puis de l'attache au bord.
const ACROSS := 36
const ALONG := 27
## Nappes d'ailes gardées, la plus anciennement servie sort la première.
const KEPT := 12
## Panneaux tissés d'avance : seize chez l'éventail, le plus fourni connu.
const READY := 16

## Le maillage plat des ailes, par espèce : il ne dépend que du nombre de panneaux et de leur
## largeur, qui sont sa clé. Image et matière restent propres à chaque bête.
static var _kept := {}
## Ce que chaque os porte des nageoires et palmures (`LivingSkin.held_by`), par espèce.
static var _held := {}
## Coins et triangles des `_woven` premiers panneaux, les mêmes pour toute aile.
static var _uv := PackedVector2Array()
static var _corners := PackedInt32Array()
static var _woven := 0
static var _closing := false
static var _watched_exit := false

var _wing: MeshInstance3D
var _paint := ShaderMaterial.new()
var _image: Image
var _texture: ImageTexture
var _panels := 0


## Au chargement du script, pour que la première ailée n'ait à payer ni la trame, ni la lecture des
## deux shaders (`get_rid` la force).
static func _static_init() -> void:
	_weave_more(READY)
	WING.get_rid()
	VEIL.get_rid()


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
	custom_aabb = _room(data, skeleton)
	_dress_fins(data, skeleton, look, not cloths.is_empty())
	if not cloths.is_empty():
		_dress_wings(cloths, look)


## La boîte de la peau, laissée sur le squelette par `LivingSkin.dress`, et celle de cette nappe.
static func _room(data: Dictionary, skeleton: Skeleton3D) -> AABB:
	if not skeleton.has_meta(LivingSkin.ROOM):
		return FIXED
	var room: AABB = skeleton.get_meta(LivingSkin.ROOM)
	var key := [hash(data["vertices"]), hash(data["bones"]), hash(data["weights"])]
	if not _held.has(key):
		_watch_exit()
		while _held.size() >= KEPT:
			_held.erase(_held.keys()[0])
		_held[key] = LivingSkin.held_by(data["vertices"], data["bones"], data["weights"])
	var held: Dictionary = _held[key]
	var frame: Dictionary = skeleton.get_meta(LivingSkin.FRAME)
	# Les corps d'une espèce partagent le même `frame`.
	if not is_same(held.get("frame"), frame):
		held["frame"] = frame
		held["room"] = LivingSkin.box_of(frame, held)
	return room.merge(held["room"])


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
	var worn := Tones.legible(look)
	var coat: Dictionary = worn["skin"]
	paint.set_shader_parameter("root_color", coat.get("color_base", Color(0.1, 0.09, 0.08)))
	paint.set_shader_parameter("edge_color", coat.get("color_belly", Color(0.5, 0.35, 0.3)))
	paint.set_shader_parameter("mark_color", coat.get("color_mark", Color(0.05, 0.04, 0.05)))
	# La peau voisine de l'attache : la voile en part.
	paint.set_shader_parameter("hide_color", coat.get("color_base", Color(0.1, 0.08, 0.06)))
	var own: Dictionary = worn.get("veil", {})
	# La toile suit la peau (robe choisie, ou voile sans couleurs à soi) : le shader l'y ramène.
	# Une lignée aux couleurs propres les garde. Lu avant le plancher, qui remonte les deux à part.
	var base: Color = look["skin"].get("color_base", Color(0.1, 0.08, 0.06))
	var root: Color = look.get("veil", {}).get("root_color", base.darkened(0.2))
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
	var widest := 0.0
	var hip := 0.0
	for cloth: RefCounted in cloths:
		hip = cloth._scale
		for width: float in cloth._width:
			widest = maxf(widest, width)
	_wing.custom_aabb = custom_aabb.grow(BILLOW.x * hip + BILLOW.y * widest)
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
	_watch_exit()
	while _kept.size() >= KEPT:
		_kept.erase(_kept.keys()[0])
	_kept[widths] = made
	return made


static func _watch_exit() -> void:
	if not _watched_exit:
		_watched_exit = true
		(Engine.get_main_loop() as SceneTree).root.tree_exiting.connect(_close)


static func _close() -> void:
	_closing = true
	_kept.clear()
	_held.clear()


## Taille les panneaux dans la trame. Les places sont nulles : le shader lit celles de l'étoffe.
static func _weave(widths: PackedFloat32Array) -> ArrayMesh:
	if _woven < widths.size():
		_weave_more(widths.size())
	var each := (ALONG + 1) * (ACROSS + 1)
	var places := PackedVector3Array()
	places.resize(widths.size() * each)
	places.fill(Vector3.ZERO)
	var panel := PackedVector2Array()
	var one := PackedVector2Array()
	one.resize(each)
	for p in widths.size():
		one.fill(Vector2(widths[p], p))
		panel.append_array(one)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = places
	arrays[Mesh.ARRAY_TEX_UV] = _uv.slice(0, places.size())
	arrays[Mesh.ARRAY_TEX_UV2] = panel
	arrays[Mesh.ARRAY_INDEX] = _corners.slice(0, widths.size() * ALONG * ACROSS * 6)
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return surface


## Allonge la trame jusqu'à `panels` panneaux.
static func _weave_more(panels: int) -> void:
	var one := PackedVector2Array()
	for r in ALONG + 1:
		for c in ACROSS + 1:
			one.append(Vector2(float(c) / ACROSS, float(r) / ALONG))
	var n := _corners.size()
	_corners.resize(panels * ALONG * ACROSS * 6)
	for p in range(_woven, panels):
		_uv.append_array(one)
		for r in ALONG:
			for c in ACROSS:
				var at := p * one.size() + r * (ACROSS + 1) + c
				var under := at + ACROSS + 1
				_corners[n] = at
				_corners[n + 1] = at + 1
				_corners[n + 2] = under
				_corners[n + 3] = at + 1
				_corners[n + 4] = under + 1
				_corners[n + 5] = under
				n += 6
	_woven = panels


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
