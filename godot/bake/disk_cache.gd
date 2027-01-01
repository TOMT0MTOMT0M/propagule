class_name DiskCache
extends RefCounted
## Cache disque commun du jeu (user://cache/) : produits de précalcul, jamais de sauvegardes.
##
## Que des fonctions statiques, aucun accès à l'arbre de scène : utilisable depuis un fil
## de WorkerThreadPool. Les chemins passés aux fonctions sont les clés rendues par key()
## (relatives au cache) ou des chemins complets sous le cache ; tout autre chemin est refusé.
##
## En-tête (32 octets, petit-boutiste) : magie "PGCH", version du format (u16), drapeaux (u16),
## longueur stockée (u64), longueur brute (u64), somme de contrôle (u32), réservé (u32).
## La somme est hash() sur les octets stockés : calculée par le moteur (MurmurHash3), elle
## reste rapide sur 64 Mo, ce qu'un CRC32 écrit en GDScript ne permet pas. Elle détecte
## la corruption accidentelle, pas la falsification.
##
## purge_tmp(), keep_sites() et clear() se lancent quand aucun fil n'écrit.

const ROOT := "user://cache/"

const _MAGIC := 0x48434750  # "PGCH"
const _FORMAT := 1
const _HEADER_SIZE := 32
const _FLAG_ZSTD := 1
const _HASH_LENGTH := 20
const _SITES_DIR := "_sites"
const _MARK_EXT := ".used"

static var _root := ROOT


## Nom stable d'une entrée : <subject>/[<site>/]<empreinte>.bin.
## L'ordre des clés d'un dictionnaire ne change pas l'empreinte. Pas d'objets dans parts.
static func key(subject: String, parts: Array, version: int, site: String = "") -> String:
	var text := var_to_str([version, _canonical(parts)])
	var name := text.sha1_text().left(_HASH_LENGTH) + ".bin"
	if site.is_empty():
		return _segment(subject).path_join(name)
	return _segment(subject).path_join(_segment(site)).path_join(name)


## Vrai si l'entrée existe avec un en-tête et une longueur cohérents (somme non relue).
static func has(path: String) -> bool:
	var full := _resolve(path)
	if full.is_empty():
		return false
	var file := FileAccess.open(full, FileAccess.READ)
	if file == null:
		return false
	var header := _read_header(file)
	file.close()
	if header.is_empty():
		DirAccess.remove_absolute(full)
		return false
	return true


## Octets de l'entrée, ou tableau vide si absente ou invalide (elle est alors supprimée).
static func load_bytes(path: String) -> PackedByteArray:
	var full := _resolve(path)
	if full.is_empty():
		return PackedByteArray()
	var file := FileAccess.open(full, FileAccess.READ)
	if not is_instance_valid(file):
		return PackedByteArray()
	var header := _read_header(file)
	var data := PackedByteArray()
	var valid := not header.is_empty()
	# Typés avant tout calcul, et pas d'objet comparé à null : docs/technique/gdscript-et-fils.md.
	var flags := 0
	var raw := 0
	if valid:
		var stored: int = header.stored
		var checksum: int = header.checksum
		flags = header.flags
		raw = header.raw
		data = file.get_buffer(stored)
		valid = data.size() == stored and hash(data) == checksum
	file.close()
	if valid and (flags & _FLAG_ZSTD) != 0:
		data = data.decompress(raw, FileAccess.COMPRESSION_ZSTD)
		valid = data.size() == raw
	if not valid:
		DirAccess.remove_absolute(full)
		return PackedByteArray()
	_touch_path(full)
	return data


## Écrit dans un .tmp puis renomme : l'entrée est complète ou absente.
static func store_bytes(path: String, bytes: PackedByteArray, compress: bool = false) -> bool:
	var full := _resolve(path)
	if full.is_empty():
		push_warning("DiskCache: path outside the cache: %s" % path)
		return false
	if DirAccess.make_dir_recursive_absolute(full.get_base_dir()) != OK:
		return false
	var flags := 0
	var data := bytes
	if compress and not bytes.is_empty():
		data = bytes.compress(FileAccess.COMPRESSION_ZSTD)
		flags = _FLAG_ZSTD
	# Le numéro de fil évite que deux fils écrivant la même clé partagent un .tmp.
	var tmp := "%s.%d.tmp" % [full, OS.get_thread_caller_id()]
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if not is_instance_valid(file):
		return false
	file.store_32(_MAGIC)
	file.store_16(_FORMAT)
	file.store_16(flags)
	file.store_64(data.size())
	file.store_64(bytes.size())
	file.store_32(hash(data))
	file.store_32(0)
	if not data.is_empty():
		file.store_buffer(data)
	file.flush()
	var written := file.get_error() == OK and file.get_position() == _HEADER_SIZE + data.size()
	file.close()
	if not written or DirAccess.rename_absolute(tmp, full) != OK:
		DirAccess.remove_absolute(tmp)
		return false
	_touch_path(full)
	return true


## Garde le format, la taille, les mipmaps et les données brutes.
static func store_image(path: String, image: Image, compress: bool = false) -> bool:
	if image == null or image.is_empty():
		return false
	var record := [
		image.get_width(),
		image.get_height(),
		image.has_mipmaps(),
		image.get_format(),
		image.get_data(),
	]
	return store_bytes(path, var_to_bytes(record), compress)


## Image, ou null si absente ou invalide.
static func load_image(path: String) -> Image:
	var record: Variant = load_var(path)
	if not (record is Array and record.size() == 5 and record[4] is PackedByteArray):
		return null
	return Image.create_from_data(record[0], record[1], record[2], record[3], record[4])


## Variant sans objets (ni Callable, Signal, RID) ; refusé sinon.
static func store_var(path: String, value: Variant, compress: bool = false) -> bool:
	if not _is_plain(value):
		push_warning("DiskCache: objects cannot be cached: %s" % path)
		return false
	return store_bytes(path, var_to_bytes(value), compress)


## Valeur enregistrée, ou fallback si absente ou invalide.
static func load_var(path: String, fallback: Variant = null) -> Variant:
	var bytes := load_bytes(path)
	if bytes.size() < 4:
		return fallback
	return bytes_to_var(bytes)


## Supprime les écritures interrompues. À appeler au démarrage.
static func purge_tmp() -> void:
	for file in _list_files(_root):
		if file.ends_with(".tmp"):
			DirAccess.remove_absolute(file)


## Ne garde que les count sites utilisés le plus récemment, tous sujets confondus.
static func keep_sites(count: int = 3) -> void:
	var used := {}
	var folders := {}
	for subject in _list_dirs(_root):
		if subject == _SITES_DIR:
			continue
		var subject_dir := _root.path_join(subject)
		for site in _list_dirs(subject_dir):
			var folder := subject_dir.path_join(site)
			if not folders.has(site):
				folders[site] = []
				used[site] = _marked_time(site)
			folders[site].append(folder)
			# Sans marqueur, la date des fichiers fait foi.
			if not FileAccess.file_exists(_mark_path(site)):
				for file in _list_files(folder):
					used[site] = maxf(used[site], float(FileAccess.get_modified_time(file)))
	var sites := folders.keys()
	sites.sort_custom(func(a: String, b: String) -> bool: return used[a] > used[b])
	for i in range(maxi(count, 0), sites.size()):
		for folder: String in folders[sites[i]]:
			_remove_tree(folder)
		DirAccess.remove_absolute(_mark_path(sites[i]))


static func size_bytes() -> int:
	var total := 0
	for path in _list_files(_root):
		var file := FileAccess.open(path, FileAccess.READ)
		if file != null:
			total += file.get_length()
			file.close()
	return total


## Vide le contenu du cache, et rien d'autre.
static func clear() -> void:
	var dir := _open(_root)
	if dir == null:
		return
	for file in dir.get_files():
		dir.remove(file)
	for sub in dir.get_directories():
		_remove_tree(_root.path_join(sub))


## Pour les tests : limite le cache à un sous-dossier de ROOT ("" revient à ROOT).
static func set_test_subdir(name: String) -> void:
	_root = ROOT if name.is_empty() else ROOT.path_join(_segment(name)) + "/"


# Chemin complet sous le cache, ou "" s'il en sort (la lecture supprime les fichiers invalides).
static func _resolve(path: String) -> String:
	var full := path if path.contains("://") or path.is_absolute_path() else _root.path_join(path)
	full = full.simplify_path()
	if not full.begins_with(_root) or full.length() <= _root.length():
		return ""
	return full


# Un seul segment de chemin, sûr ; "_" et "." en tête sont réservés.
static func _segment(name: String) -> String:
	var safe := name.validate_filename()
	if safe.is_empty() or safe.begins_with(".") or safe.begins_with("_"):
		safe = "x" + safe
	return safe


static func _canonical(value: Variant) -> Variant:
	if value is Dictionary:
		var keys: Array = value.keys()
		keys.sort_custom(func(a: Variant, b: Variant) -> bool: return var_to_str(a) < var_to_str(b))
		var pairs := []
		for k: Variant in keys:
			pairs.append([_canonical(k), _canonical(value[k])])
		return {"dict": pairs}
	if value is Array:
		var items := []
		for item: Variant in value:
			items.append(_canonical(item))
		return items
	# "rive" et &"rive" désignent la même chose.
	if value is StringName:
		return String(value)
	assert(_is_plain(value), "DiskCache: key parts cannot hold objects")
	return value


static func _is_plain(value: Variant) -> bool:
	match typeof(value):
		TYPE_OBJECT, TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			return false
		TYPE_ARRAY:
			for item: Variant in value:
				if not _is_plain(item):
					return false
		TYPE_DICTIONARY:
			for k: Variant in value:
				if not _is_plain(k) or not _is_plain(value[k]):
					return false
	return true


# En-tête validé contre la longueur du fichier ; vide si incohérent.
static func _read_header(file: FileAccess) -> Dictionary:
	var length := file.get_length()
	if length < _HEADER_SIZE or file.get_32() != _MAGIC or file.get_16() != _FORMAT:
		return {}
	var flags := file.get_16()
	var stored := file.get_64()
	var raw := file.get_64()
	var checksum := file.get_32()
	file.get_32()
	if stored != length - _HEADER_SIZE or raw < 0 or (flags & ~_FLAG_ZSTD) != 0:
		return {}
	if flags == 0 and raw != stored:
		return {}
	return {"flags": flags, "stored": stored, "raw": raw, "checksum": checksum}


static func _mark_path(site: String) -> String:
	return _root.path_join(_SITES_DIR).path_join(site + _MARK_EXT)


# Le site est le segment du milieu de <subject>/<site>/<fichier>.
static func _touch_path(full: String) -> void:
	var segments := full.trim_prefix(_root).split("/")
	if segments.size() != 3:
		return
	var mark := _mark_path(segments[1])
	DirAccess.make_dir_recursive_absolute(mark.get_base_dir())
	var file := FileAccess.open(mark, FileAccess.WRITE)
	if is_instance_valid(file):
		# L'heure est écrite dedans : la date de modification n'a qu'une seconde de précision.
		file.store_double(Time.get_unix_time_from_system())
		file.close()


static func _marked_time(site: String) -> float:
	var file := FileAccess.open(_mark_path(site), FileAccess.READ)
	if file == null or file.get_length() < 8:
		return 0.0
	return file.get_double()


static func _open(path: String) -> DirAccess:
	var dir := DirAccess.open(path)
	if dir != null:
		dir.include_hidden = true
	return dir


# Sous-dossiers réels : les liens ne sont jamais suivis.
static func _list_dirs(path: String) -> PackedStringArray:
	var found := PackedStringArray()
	var dir := _open(path)
	if dir == null:
		return found
	for sub in dir.get_directories():
		if not dir.is_link(sub):
			found.append(sub)
	return found


static func _list_files(path: String) -> PackedStringArray:
	var found := PackedStringArray()
	var dir := _open(path)
	if dir == null:
		return found
	for file in dir.get_files():
		found.append(path.path_join(file))
	for sub in _list_dirs(path):
		found.append_array(_list_files(path.path_join(sub)))
	return found


static func _remove_tree(path: String) -> void:
	var dir := _open(path)
	if dir == null:
		return
	for file in dir.get_files():
		dir.remove(file)
	for sub in dir.get_directories():
		if dir.is_link(sub):
			dir.remove(sub)
		else:
			_remove_tree(path.path_join(sub))
	DirAccess.remove_absolute(path)
