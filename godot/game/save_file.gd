extends RefCounted
## La partie en cours, une seule. Première ligne : `propagule 1 <sha256 du reste>` ; ensuite un
## objet JSON d'une ligne (`age`, `seed`, `site`, et l'état utile de l'âge).
##
## Écriture dans un fichier temporaire puis renommage, copie précédente en `.bak`. Un fichier
## abîmé est mis de côté et la copie prend le relais ; sans copie saine, il n'y a pas de partie.

const HEADER := "propagule 1 "
const AGES: Array[String] = ["cell", "shore"]

var path := "user://partie.sav"


func _init(file_path: String) -> void:
	path = file_path


## Vide s'il n'y a rien à reprendre.
func read() -> Dictionary:
	if FileAccess.file_exists(path):
		var found := _parse(path)
		if not found.is_empty():
			return found
		var aside := path + ".illisible"
		DirAccess.rename_absolute(path, aside)
		push_warning("SAVE: unreadable game moved to %s" % aside)
	if FileAccess.file_exists(path + ".bak"):
		return _parse(path + ".bak")
	return {}


func write(data: Dictionary) -> void:
	var body := JSON.stringify(data)
	var head := HEADER + body.sha256_text() + "\n"
	if _holds(head, body):
		return
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		push_warning("SAVE: cannot write %s" % temp)
		return
	file.store_string(head + body)
	file.close()
	if FileAccess.file_exists(path):
		DirAccess.copy_absolute(path, path + ".bak")
	DirAccess.rename_absolute(temp, path)
	print("SAVE: %s, %d bytes" % [data["age"], body.length()])


## Le fichier porte-t-il déjà ce contenu ? Récrire la même chose effacerait la copie d'avant.
func _holds(head: String, body: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() != head.length() + body.to_utf8_buffer().size():
		return false
	return file.get_buffer(head.length()).get_string_from_ascii() == head


static func pack(bytes: PackedByteArray) -> String:
	return Marshalls.raw_to_base64(bytes)


static func unpack(data: Dictionary, key: String) -> PackedByteArray:
	return Marshalls.base64_to_raw(str(data.get(key, "")))


func _parse(from: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(from)
	if bytes.has(0):
		return {}
	var words := bytes.get_string_from_utf8()
	var cut := words.find("\n")
	if cut < 0 or not words.begins_with(HEADER):
		return {}
	var body := words.substr(cut + 1)
	if words.substr(HEADER.length(), cut - HEADER.length()) != body.sha256_text():
		return {}
	var data: Variant = JSON.parse_string(body)
	if data is not Dictionary or not AGES.has(data.get("age", "")):
		return {}
	return data
