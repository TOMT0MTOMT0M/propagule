extends RefCounted
## La partie en cours, une seule. Première ligne : `propagule 1 <sha256 du reste>` ; ensuite un
## objet JSON d'une ligne (`age`, `seed`, `site`, et l'état utile de l'âge).
##
## Écriture dans un fichier temporaire, relu avant de compter, puis deux renommages : la partie
## devient `.bak`, la neuve prend sa place. À chaque instant, l'une des deux se lit. Un fichier
## abîmé est mis de côté et la copie prend le relais ; sans copie saine, il n'y a pas de partie, et
## les deux restent là (`spoiled`) jusqu'à ce qu'une écriture les mette de côté.
## Preuve de panne : `save_safety_proof.gd`.

const HEADER := "propagule 1 "
const AGES: Array[String] = ["cell", "shore"]
const ASIDE := ".ancienne"
## Un fichier qu'un autre programme tient se redemande quelques fois avant de renoncer.
const TRIES := 5
const TRY_WAIT_MS := 40

var path := "user://partie.sav"
## Lit aussi du JSON seul, sans en-tête ni somme, de n'importe quel âge : la vie du monde ouvert
## sans lignée (`open_world.gd`), telle qu'une version d'avant l'écrivait. On écrit la somme.
var bare := false
## Le dernier fichier lu existe mais ne s'ouvre pas : on ne sait pas ce qu'il contient.
var locked := false
## Le dernier `read` a trouvé une partie, mais ni elle ni sa copie ne se lisent.
var spoiled := false
## Le dernier `read` a rendu la copie d'avant : la dernière écriture ne se lit plus.
var older := false
var _ages: Array[String] = []


## `ages` : ceux qu'on accepte de lire ici. La liste d'office ne s'allonge pas : une version d'avant
## mettrait de côté comme illisible une partie d'un âge qu'elle ne connaît pas.
func _init(file_path: String, ages := AGES) -> void:
	path = file_path
	_ages = ages


## Vide s'il n'y a rien à reprendre, ou si un autre programme tient le fichier (`locked`) : sa copie
## d'avant ne prend alors pas sa place en silence.
func read() -> Dictionary:
	locked = false
	spoiled = false
	older = false
	var there := FileAccess.file_exists(path)
	if there:
		var found := _parse(path)
		if locked:
			push_warning("SAVE: %s is held by another program" % path)
		if locked or not found.is_empty():
			return found
	var spare := _parse(path + ".bak")
	if locked:
		return {}
	if not spare.is_empty():
		older = true
		if there:
			_bury(path)
	else:
		spoiled = there or FileAccess.file_exists(path + ".bak")
	return spare


## Une partie est là, mais un autre programme la tient.
func is_busy() -> bool:
	var from := path if FileAccess.file_exists(path) else path + ".bak"
	locked = false
	_bytes(from)
	return locked


## Faux si rien n'a pu être écrit : la partie d'avant est alors toujours là.
func write(data: Dictionary) -> bool:
	locked = false
	var body := JSON.stringify(data)
	var text := HEADER + body.sha256_text() + "\n" + body
	# Récrire la même chose effacerait la copie d'avant.
	if FileAccess.file_exists(path) and _is(path, text):
		return true
	var temp := path + ".tmp"
	if locked or not _put(temp, text) or not _is(temp, text) or _parse(temp).is_empty():
		return _give_up(temp)
	# La copie aussi : le renommage qui suit la recouvrirait.
	if not bury():
		return _give_up(temp)
	var had := FileAccess.file_exists(path)
	if had and not _move(path, path + ".bak"):
		return _give_up(temp)
	if not _move(temp, path):
		if had:
			_move(path + ".bak", path)
		return _give_up(temp)
	print("SAVE: %s, %d bytes" % [data.get("age", "open"), body.length()])
	return true


## Garde une copie de la partie sous un autre nom, relue ; l'original ne bouge pas. Déjà copiée
## telle quelle, ou rien à copier : vrai. Une copie n'en recouvre jamais une autre. `end` : `.bak`
## pour la copie d'avant. Un fichier tenu par un autre programme : faux.
func put_aside(suffix := ASIDE, end := "") -> bool:
	locked = false
	var from := ""
	for name: String in [path + end, path + ".bak"]:
		if from.is_empty() and not _parse(name).is_empty():
			from = name
		if locked:
			return _no_copy(name)
	if from.is_empty():
		return true
	var bytes := _bytes(from)
	if locked:
		return _no_copy(from)
	if _has_twin(bytes, suffix):
		return true
	var aside := _free_name(suffix)
	if _copy(from, aside) and _bytes(aside) == bytes:
		return true
	_drop(aside)
	return _no_copy(from)


## Retire la partie de sa place. Seulement ce dont `put_aside` a une copie, à l'octet près.
func forget(suffix := ASIDE) -> void:
	for from: String in [path, path + ".bak"]:
		locked = false
		var bytes := _bytes(from)
		if not locked and FileAccess.file_exists(from) and _has_twin(bytes, suffix):
			_drop(from)


## Met de côté ce qui ne se lit plus, la partie comme sa copie d'avant. Faux si l'un des deux est
## tenu ou n'a pas pu bouger.
func bury() -> bool:
	for from: String in [path, path + ".bak"]:
		locked = false
		if not FileAccess.file_exists(from) or not _parse(from).is_empty():
			continue
		if locked or not _bury(from):
			return false
	return true


func _has_twin(bytes: PackedByteArray, suffix: String) -> bool:
	var aside := path + suffix
	var number := 2
	while FileAccess.file_exists(aside):
		if _bytes(aside) == bytes:
			return true
		aside = "%s-%d" % [path + suffix, number]
		number += 1
	return false


func _free_name(suffix: String) -> String:
	var aside := path + suffix
	var number := 2
	while FileAccess.file_exists(aside):
		aside = "%s-%d" % [path + suffix, number]
		number += 1
	return aside


func _no_copy(from: String) -> bool:
	push_warning("SAVE: cannot keep a copy of %s" % from)
	return false


# --- Le disque : un seul endroit pour chaque geste, que la preuve de panne coupe où elle veut ---


func _put(to: String, text: String) -> bool:
	var file := FileAccess.open(to, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	file.flush()
	var good := file.get_error() == OK
	file.close()
	return good


func _move(from: String, to: String) -> bool:
	return DirAccess.rename_absolute(from, to) == OK


func _copy(from: String, to: String) -> bool:
	return DirAccess.copy_absolute(from, to) == OK


func _drop(what: String) -> void:
	if FileAccess.file_exists(what):
		DirAccess.remove_absolute(what)


func _is(there: String, text: String) -> bool:
	return _bytes(there) == text.to_utf8_buffer()


func _open(from: String) -> FileAccess:
	return FileAccess.open(from, FileAccess.READ)


## Le contenu d'un fichier ; vide, avec `locked`, s'il est là et ne s'ouvre pas.
func _bytes(from: String) -> PackedByteArray:
	for i in TRIES:
		if not FileAccess.file_exists(from):
			return PackedByteArray()
		var file := _open(from)
		if file != null:
			return file.get_buffer(file.get_length())
		OS.delay_msec(TRY_WAIT_MS)
	locked = true
	return PackedByteArray()


func _give_up(temp: String) -> bool:
	_drop(temp)
	push_warning("SAVE: %s could not be written, the game before it is kept" % path)
	return false


## Un fichier qui ne se lit plus laisse sa place, sous un nom libre.
func _bury(from: String) -> bool:
	var aside := _free_name(".illisible")
	push_warning("SAVE: unreadable game moved to %s" % aside)
	return _move(from, aside)


static func pack(bytes: PackedByteArray) -> String:
	return Marshalls.raw_to_base64(bytes)


static func unpack(data: Dictionary, key: String) -> PackedByteArray:
	return Marshalls.base64_to_raw(str(data.get(key, "")))


func _parse(from: String) -> Dictionary:
	var bytes := _bytes(from)
	if bytes.has(0):
		return {}
	var words := bytes.get_string_from_utf8()
	if bare and not words.begins_with(HEADER):
		# `JSON.parse_string` écrirait une erreur du moteur pour un fichier coupé.
		var plain := JSON.new()
		var good := plain.parse(words) == OK and plain.data is Dictionary
		return plain.data if good else {}
	var cut := words.find("\n")
	if cut < 0 or not words.begins_with(HEADER):
		return {}
	var body := words.substr(cut + 1)
	if words.substr(HEADER.length(), cut - HEADER.length()) != body.sha256_text():
		return {}
	var data: Variant = JSON.parse_string(body)
	if data is not Dictionary or not (bare or _ages.has(data.get("age", ""))):
		return {}
	return data
