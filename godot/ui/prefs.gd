extends RefCounted
## Les deux petits fichiers du joueur, lus et écrits d'ici seulement : ses réglages (`SETTINGS`) et
## ce que le jeu retient de lui (`MEMORY`).
##
## Absent : tout est d'origine, sans un mot. Abîmé : pareil, le fichier est mis de côté sous un nom
## libre, et le menu le dit une fois (`take_news`). Tenu par un autre programme : on ne sait pas ce
## qu'il contient, donc ni mis de côté ni récrit. On écrit à côté, on relit, puis on renomme, comme
## `game/save_file.gd`. Preuve : `game/cell_keep_proof.gd`, `--only=files`.

const SETTINGS := "user://settings.cfg"
const MEMORY := "user://memory.cfg"
const ASIDE := ".illisible"
## Le fichier d'avant, le temps du renommage : ne reste que si le jeu est coupé juste là.
const SPARE := ".bak"
const NEWS := {
	SETTINGS: "Tes réglages étaient abîmés : ceux d'origine sont revenus.",
	MEMORY: "Le jeu a oublié quelle lignée tu jouais en dernier. Tes parties sont là.",
}
## Un fichier tenu se redemande quelques fois, puis plus pendant un moment : les réglages se lisent
## souvent, et le jeu ne doit pas se figer à chaque fois.
const TRIES := 5
const TRY_WAIT_MS := 40
const CALM_MS := 2000

static var _news := PackedStringArray()
## Jusqu'à quand un fichier tenu ne se redemande qu'une fois (ms).
static var _calm := {}


## Le contenu ; vide s'il est absent, abîmé ou tenu.
static func read(path: String) -> ConfigFile:
	var file := ConfigFile.new()
	_read(path, file)
	return file


## Une valeur, ou `fallback` si elle manque ou n'est pas du même genre.
static func value(path: String, section: String, key: String, fallback: Variant) -> Variant:
	return fit(read(path).get_value(section, key, fallback), fallback)


## `found` s'il est du genre de `fallback`, sinon `fallback`.
static func fit(found: Variant, fallback: Variant) -> Variant:
	return type_convert(found, typeof(fallback)) if fits(found, fallback) else fallback


## Un nombre fini vaut pour un nombre, entier ou non.
static func fits(found: Variant, like: Variant) -> bool:
	if like is float or like is int:
		return (found is float or found is int) and is_finite(found)
	return typeof(found) == typeof(like)


static func put(path: String, section: String, key: String, wanted: Variant) -> bool:
	return change(path, func(file: ConfigFile) -> void: file.set_value(section, key, wanted))


## Relit, change par `edit(file)`, récrit : le reste du fichier est gardé. Faux si rien n'est écrit.
static func change(path: String, edit: Callable) -> bool:
	var file := ConfigFile.new()
	if not _read(path, file):
		push_warning("PREFS: %s is held by another program, nothing written" % path)
		return false
	edit.call(file)
	return _write(path, file.encode_to_text().to_utf8_buffer())


## Ce que le joueur doit savoir, une seule fois.
static func take_news() -> PackedStringArray:
	var told := _news
	_news = PackedStringArray()
	return told


## Faux si un fichier est là sans qu'on sache ce qu'il contient, ou n'a pas pu être mis de côté.
static func _read(path: String, file: ConfigFile) -> bool:
	for from: String in [path, path + SPARE]:
		if not FileAccess.file_exists(from):
			continue
		var bytes: Variant = _bytes(from)
		if bytes == null:
			return false
		if _parse(bytes, file):
			return true
		file.clear()
		if not _set_aside(path, from):
			return false
	return true


## Abîmé : des octets nuls (coupure de courant), ou un texte sans une seule section.
static func _parse(bytes: PackedByteArray, file: ConfigFile) -> bool:
	if bytes.is_empty():
		return true
	if bytes.has(0):
		return false
	return file.parse(bytes.get_string_from_utf8()) == OK and not file.get_sections().is_empty()


static func _set_aside(path: String, from: String) -> bool:
	var aside := path + ASIDE
	var number := 2
	while FileAccess.file_exists(aside):
		aside = "%s-%d" % [path + ASIDE, number]
		number += 1
	if DirAccess.rename_absolute(from, aside) != OK:
		return false
	push_warning("PREFS: unreadable %s moved to %s" % [from, aside])
	if NEWS.has(path) and not _news.has(NEWS[path]):
		_news.append(NEWS[path])
	return true


## Le contenu, ou `null` si le fichier ne s'ouvre pas.
static func _bytes(from: String) -> Variant:
	var tries := 1 if Time.get_ticks_msec() < _calm.get(from, 0) else TRIES
	for i in tries:
		var file := FileAccess.open(from, FileAccess.READ)
		if file != null:
			_calm.erase(from)
			return file.get_buffer(file.get_length())
		if i < tries - 1:
			OS.delay_msec(TRY_WAIT_MS)
	if tries > 1:
		_calm[from] = Time.get_ticks_msec() + CALM_MS
	return null


static func _write(path: String, bytes: PackedByteArray) -> bool:
	var had := FileAccess.file_exists(path)
	if had and _bytes(path) == bytes:
		return true
	var temp := path + ".tmp"
	if not _put_down(temp, bytes):
		return _give_up(path)
	if had and DirAccess.rename_absolute(path, path + SPARE) != OK:
		return _give_up(path)
	if DirAccess.rename_absolute(temp, path) != OK:
		if had:
			DirAccess.rename_absolute(path + SPARE, path)
		return _give_up(path)
	_drop(path + SPARE)
	return true


static func _put_down(to: String, bytes: PackedByteArray) -> bool:
	var file := FileAccess.open(to, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.flush()
	var good := file.get_error() == OK
	file.close()
	return good and _bytes(to) == bytes


static func _give_up(path: String) -> bool:
	_drop(path + ".tmp")
	push_warning("PREFS: %s could not be written, the one before it is kept" % path)
	return false


static func _drop(what: String) -> void:
	if FileAccess.file_exists(what):
		DirAccess.remove_absolute(what)
