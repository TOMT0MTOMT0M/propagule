extends RefCounted
## Calculs GPU hors écran (terrain, textures, champs de distance) sur un RenderingDevice local.

const TerrainGlsl := preload("glsl_terrain.gd")
const TextureGlsl := preload("glsl_textures.gd")
const SolidGlsl := preload("glsl_solids.gd")
const CloudGlsl := preload("glsl_clouds.gd")
const SoftCloudGlsl := preload("res://weather/open_clouds_glsl.gd")
const Place := preload("place.gd")
## Lues comme de simples fichiers (dossier ignoré par l'import) : à inclure dans un futur export.
const TEXTURES := "res://landscape/textures/"

## Couches de la pile des matières, au moins : le monde ouvert en demande plus que la rive.
static var least_mats := 0

var _rd: RenderingDevice
var _owned: Array[RID] = []


func _init() -> void:
	_rd = RenderingServer.create_local_rendering_device()


func is_ready() -> bool:
	return _rd != null


## Ce qui, côté matériel, peut changer le résultat d'un calcul : carte et version du pilote.
func device_mark() -> String:
	return _rd.get_device_name() + " " + _rd.get_device_pipeline_cache_uuid()


func dispose() -> void:
	if not is_instance_valid(_rd):
		return
	for index in range(_owned.size() - 1, -1, -1):
		if _owned[index].is_valid():
			_rd.free_rid(_owned[index])
	_owned.clear()
	_rd.free()
	_rd = null


## Rend deux cartes RGBAF : hauteur, humidité, ruissellement, roche ; pente x, pente z, occlusion, taches.
func terrain(
	res: int, size: float, iterations: int, erosion: float, uplift: float, macro: PackedByteArray, macro_res: int, macro_size: float
) -> Array[PackedByteArray]:
	var shader := _compile(TerrainGlsl.source())
	var pipeline := _own(_rd.compute_pipeline_create(shader))
	var bytes := res * res * 16
	var a := _own(_rd.storage_buffer_create(bytes))
	var b := _own(_rd.storage_buffer_create(bytes))
	var extra := _own(_rd.storage_buffer_create(bytes))
	var guide_bytes := macro
	if guide_bytes.is_empty():
		guide_bytes = PackedByteArray()
		guide_bytes.resize(64)
	var guide := _own(_rd.storage_buffer_create(guide_bytes.size(), guide_bytes))
	var sets: Array[RID] = [_buffers(shader, [a, b, guide, extra]), _buffers(shader, [b, a, guide, extra])]
	var modes := PackedInt32Array([0 if macro.is_empty() else 1])
	for _i in iterations:
		modes.append(2)
	modes.append_array(PackedInt32Array([3, 4]))
	var groups := ceili(res / 8.0)
	var flip := 0
	var done := 0
	while done < modes.size():
		var list := _rd.compute_list_begin()
		_rd.compute_list_bind_compute_pipeline(list, pipeline)
		# Par lots : une soumission trop longue ferait redémarrer le pilote.
		for _i in mini(200, modes.size() - done):
			var push := PackedByteArray()
			push.resize(32)
			push.encode_s32(0, modes[done])
			push.encode_s32(4, res)
			push.encode_float(8, size)
			push.encode_s32(12, macro_res)
			push.encode_float(16, macro_size)
			push.encode_float(20, erosion)
			push.encode_float(24, uplift)
			_rd.compute_list_bind_uniform_set(list, sets[flip], 0)
			_rd.compute_list_set_push_constant(list, push, push.size())
			_rd.compute_list_dispatch(list, groups, groups, 1)
			_rd.compute_list_add_barrier(list)
			flip = 1 - flip
			done += 1
		_rd.compute_list_end()
		_rd.submit()
		_rd.sync()
	return [_rd.buffer_get_data(a if flip == 0 else b), _rd.buffer_get_data(extra)]


## Rend deux Texture2DArray (couleur + hauteur ou alpha ; normale + rugosité + occlusion ou finesse).
## `scans` : couches lues dans `textures/` (préfixe donné) ; les autres sont calculées.
## Le résultat est gardé dans `user://`, avec l'empreinte de ce qui l'a produit.
func texture_arrays(first_kind: int, count: int, res: int, prefix: String, scans: Array) -> Array[Texture2DArray]:
	# Les matières calculées propres à un lieu (`ground_kit`) sont ajoutées à la pile des matières
	# seulement quand il les demande : ailleurs, elles ne coûtent ni mémoire ni temps.
	if prefix == "mat":
		count = maxi(count, least_mats)
		for entry: Array in (Place.get_value("ground_kit") as Dictionary).values():
			count = maxi(count, int(entry[0]) + 1)
	var mark := TextureGlsl.SOURCE
	for layer: int in scans:
		for part: String in ["c", "d"]:
			mark += FileAccess.get_md5(TEXTURES + "%s_%d_%s.webp" % [prefix, layer, part])
	if prefix == "leaf":
		mark += "sprigs-3"
	var name := "user://landscape_%s_%d_%d_%d.bin" % [mark.md5_text().left(10), first_kind, count, res]
	var images := _load_images(name, count * 2, res)
	if images.is_empty():
		images = _bake_images(first_kind, count, res, prefix, scans)
		_forget("_%d_%d_%d.bin" % [first_kind, count, res])
		var file := FileAccess.open(name, FileAccess.WRITE)
		if is_instance_valid(file):
			for image in images:
				file.store_buffer(image.get_data())
	var out: Array[Texture2DArray] = [Texture2DArray.new(), Texture2DArray.new()]
	out[0].create_from_images(images.slice(0, count))
	out[1].create_from_images(images.slice(count))
	return out


## Un seul cache par sujet : l'ancien ne sert plus dès que le code ou les fichiers changent.
func _forget(ending: String) -> void:
	for old in DirAccess.get_files_at("user://"):
		if old.begins_with("landscape_") and old.ends_with(ending):
			DirAccess.remove_absolute("user://" + old)


## Le texte de la voûte fixe : celle de la rive, ou celle du monde ouvert (`soft`), aux ombres et à la base adoucies.
static func cloud_source(soft: bool) -> String:
	return SoftCloudGlsl.source(false) if soft else CloudGlsl.source()


## La fin de son fichier. Une par voûte : `_forget` n'efface que les anciennes de la même, et l'on passe de la rive au
## monde ouvert sans rien recalculer.
static func cloud_ending(soft: bool) -> String:
	return "_clouds_open.bin" if soft else "_clouds.bin"


## Où elle est gardée : son texte, son soleil et sa taille font son empreinte.
static func cloud_file(res: int, sun: Vector3, soft: bool) -> String:
	return "user://landscape_%s%s" % [(cloud_source(soft) + str(sun) + str(res)).md5_text().left(10), cloud_ending(soft)]


## Un fichier gardé, s'il a la taille attendue. Vide sinon : le jeu a été tué pendant l'écriture, on recalcule.
static func read_whole(path: String, size: int) -> PackedByteArray:
	var data := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
	return data if data.size() == size else PackedByteArray()


## Garde `data` d'un coup : un fichier provisoire, qui ne prend son nom qu'une fois complet.
static func write_whole(path: String, data: PackedByteArray) -> void:
	var draft := path + ".part"
	var file := FileAccess.open(draft, FileAccess.WRITE)
	if file == null:
		return
	var good := file.store_buffer(data)
	file.close()
	if good:
		DirAccess.rename_absolute(draft, path)
	else:
		DirAccess.remove_absolute(draft)


## Voûte de nuages en demi-octaèdre : lumière (rgb) et transmission (a), calculée une fois pour toutes.
func clouds(res: int, sun: Vector3, soft := false) -> ImageTexture:
	var source := cloud_source(soft)
	var name := cloud_file(res, sun, soft)
	var data := read_whole(name, res * res * 8)
	if data.is_empty():
		var shader := _compile(source)
		var pipeline := _own(_rd.compute_pipeline_create(shader))
		var buffer := _own(_rd.storage_buffer_create(res * res * 8))
		var uniform_set := _buffers(shader, [buffer])
		# Une bande de lignes par envoi : trop long, un envoi ferait redémarrer le pilote.
		var rows := 8
		var slowest := 0
		var began := Time.get_ticks_usec()
		for start in range(0, res, rows):
			var sent := Time.get_ticks_usec()
			var push := PackedByteArray()
			push.resize(32)
			push.encode_float(0, sun.x)
			push.encode_float(4, sun.y)
			push.encode_float(8, sun.z)
			push.encode_s32(12, res)
			push.encode_s32(16, start)
			var list := _rd.compute_list_begin()
			_rd.compute_list_bind_compute_pipeline(list, pipeline)
			_rd.compute_list_bind_uniform_set(list, uniform_set, 0)
			_rd.compute_list_set_push_constant(list, push, push.size())
			_rd.compute_list_dispatch(list, ceili(res / 8.0), rows / 8, 1)
			_rd.compute_list_end()
			_rd.submit()
			_rd.sync()
			slowest = maxi(slowest, Time.get_ticks_usec() - sent)
		var took := (Time.get_ticks_usec() - began) / 1000.0
		print("LANDSCAPE: cloud dome %.0f ms, %d bands, longest %.1f ms" % [took, ceili(float(res) / rows), slowest / 1000.0])
		data = _rd.buffer_get_data(buffer)
		_forget(cloud_ending(soft))
		_forget(cloud_ending(soft) + ".part")
		write_whole(name, data)
	return ImageTexture.create_from_image(Image.create_from_data(res, res, false, Image.FORMAT_RGBAH, data))


func _load_images(path: String, count: int, res: int) -> Array[Image]:
	var images: Array[Image] = []
	var file := FileAccess.open(path, FileAccess.READ)
	if not is_instance_valid(file):
		return images
	var size := Image.create_empty(res, res, true, Image.FORMAT_RGBA8).get_data().size()
	if file.get_length() != size * count:
		return images
	for _i in count:
		images.append(Image.create_from_data(res, res, true, Image.FORMAT_RGBA8, file.get_buffer(size)))
	return images


func _bake_images(first_kind: int, count: int, res: int, prefix: String, scans: Array) -> Array[Image]:
	var shader := _compile(TextureGlsl.SOURCE)
	var pipeline := _own(_rd.compute_pipeline_create(shader))
	var color := _own(_rd.storage_buffer_create(res * res * 4))
	var detail := _own(_rd.storage_buffer_create(res * res * 4))
	var uniform_set := _buffers(shader, [color, detail])
	var colors: Array[Image] = []
	var details: Array[Image] = []
	for layer in count:
		if layer in scans:
			for pair: Array in [["c", colors], ["d", details]]:
				var scan := Image.new()
				var path := TEXTURES + "%s_%d_%s.webp" % [prefix, layer, pair[0]]
				if scan.load_webp_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
					push_error("landscape: cannot read " + path)
					scan = Image.create_empty(res, res, false, Image.FORMAT_RGBA8)
				scan.convert(Image.FORMAT_RGBA8)
				if scan.get_width() != res:
					scan.resize(res, res, Image.INTERPOLATE_LANCZOS)
				scan.generate_mipmaps()
				pair[1].append(scan)
			continue
		var push := PackedByteArray()
		push.resize(16)
		push.encode_s32(0, first_kind + layer)
		push.encode_s32(4, res)
		var list := _rd.compute_list_begin()
		_rd.compute_list_bind_compute_pipeline(list, pipeline)
		_rd.compute_list_bind_uniform_set(list, uniform_set, 0)
		_rd.compute_list_set_push_constant(list, push, push.size())
		_rd.compute_list_dispatch(list, ceili(res / 8.0), ceili(res / 8.0), 1)
		_rd.compute_list_end()
		_rd.submit()
		_rd.sync()
		for pair: Array in [[color, colors], [detail, details]]:
			var image := Image.create_from_data(res, res, false, Image.FORMAT_RGBA8, _rd.buffer_get_data(pair[0]))
			image.generate_mipmaps()
			pair[1].append(image)
	if prefix == "leaf":
		for layer: int in [1, 3, 4]:
			_sprigs(colors, details, layer)
	return colors + details


## Un grand rameau scanné devient un bouquet de cinq petits : l'échelle des feuilles est divisée par deux
## sans un triangle de plus. x, y : attache (fraction de l'image), z : angle, w : taille.
func _sprigs(colors: Array[Image], details: Array[Image], layer: int) -> void:
	var res := colors[layer].get_width()
	var size := res / 2
	var small: Array[PackedByteArray] = []
	var whole: Array[PackedByteArray] = []
	for image: Image in [colors[layer], details[layer]]:
		var copy := Image.create_from_data(res, res, false, Image.FORMAT_RGBA8, image.get_data().slice(0, res * res * 4))
		copy.resize(size, size, Image.INTERPOLATE_LANCZOS)
		small.append(copy.get_data())
		var blank := Image.create_empty(res, res, false, Image.FORMAT_RGBA8)
		blank.fill(Color(0.16, 0.2, 0.06, 0.0) if whole.is_empty() else Color(0.5, 0.5, 0.8, 0.5))
		whole.append(blank.get_data())
	# Rameau central : la tige qui porte les cinq autres.
	for y in range(int(res * 0.30), res):
		var x := int(res * 0.5 + sin(y * 0.012) * res * 0.012)
		for dx in range(-3, 4):
			var at := (y * res + x + dx) * 4
			whole[0][at] = 66
			whole[0][at + 1] = 52
			whole[0][at + 2] = 30
			whole[0][at + 3] = 255
	for spot: Array in [[0.50, 0.86, -1.05, 0.92], [0.50, 0.74, 1.00, 0.95], [0.49, 0.58, -0.70, 0.90], [0.51, 0.50, 0.66, 0.86], [0.50, 0.37, 0.05, 0.86], [0.50, 0.66, -0.20, 0.82], [0.50, 0.80, 0.35, 0.80], [0.50, 0.44, -1.25, 0.70], [0.50, 0.62, 1.45, 0.70]]:
		var root := Vector2(spot[0], spot[1]) * res
		var c := cos(spot[2])
		var s := sin(spot[2])
		var scale_: float = spot[3]
		var reach := int(size * scale_) + 2
		for y in range(maxi(int(root.y) - reach, 0), mini(int(root.y) + reach / 2, res)):
			for x in range(maxi(int(root.x) - reach, 0), mini(int(root.x) + reach, res)):
				var dx := (x - root.x) / scale_
				var dy := (y - root.y) / scale_
				var u := int(dx * c + dy * s + size * 0.5)
				var v := int(-dx * s + dy * c + size * 0.99)
				if u < 0 or v < 0 or u >= size or v >= size:
					continue
				var from := (v * size + u) * 4
				if small[0][from + 3] < 100:
					continue
				var to := (y * res + x) * 4
				for k in 4:
					whole[0][to + k] = small[0][from + k]
					whole[1][to + k] = small[1][from + k]
	for pair: Array in [[colors, 0], [details, 1]]:
		var image := Image.create_from_data(res, res, false, Image.FORMAT_RGBA8, whole[pair[1]])
		image.generate_mipmaps()
		pair[0][layer] = image


## Champ de distance d'une forme, échantillonné aux nœuds d'une grille centrée.
func solid(kind: int, seed_value: float, dims: Vector3i, cell: Vector3) -> PackedFloat32Array:
	var shader := _compile(SolidGlsl.SOURCE)
	var pipeline := _own(_rd.compute_pipeline_create(shader))
	var field := _own(_rd.storage_buffer_create(dims.x * dims.y * dims.z * 4))
	var push := PackedByteArray()
	push.resize(32)
	push.encode_s32(0, dims.x)
	push.encode_s32(4, dims.y)
	push.encode_s32(8, dims.z)
	push.encode_s32(12, kind)
	push.encode_float(16, cell.x)
	push.encode_float(20, cell.y)
	push.encode_float(24, cell.z)
	push.encode_float(28, seed_value)
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, pipeline)
	_rd.compute_list_bind_uniform_set(list, _buffers(shader, [field]), 0)
	_rd.compute_list_set_push_constant(list, push, push.size())
	_rd.compute_list_dispatch(list, ceili(dims.x / 4.0), ceili(dims.y / 4.0), ceili(dims.z / 4.0))
	_rd.compute_list_end()
	_rd.submit()
	_rd.sync()
	return _rd.buffer_get_data(field).to_float32_array()


var _shaders := {}


func _compile(source: String) -> RID:
	if _shaders.has(source):
		return _shaders[source]
	var text := RDShaderSource.new()
	text.source_compute = source
	var spirv := _rd.shader_compile_spirv_from_source(text)
	if not spirv.compile_error_compute.is_empty():
		push_error("landscape compute: " + spirv.compile_error_compute)
	var shader := _own(_rd.shader_create_from_spirv(spirv))
	_shaders[source] = shader
	return shader


func _buffers(shader: RID, buffers: Array) -> RID:
	var uniforms: Array[RDUniform] = []
	for index in buffers.size():
		var entry := RDUniform.new()
		entry.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		entry.binding = index
		entry.add_id(buffers[index])
		uniforms.append(entry)
	return _own(_rd.uniform_set_create(uniforms, shader, 0))


func _own(rid: RID) -> RID:
	_owned.append(rid)
	return rid
