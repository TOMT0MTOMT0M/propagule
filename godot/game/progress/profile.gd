extends RefCounted
## Le profil de la Strate, en texte, une entrée par ligne :
##
##   strate 1
##   count ate.fibre 143
##   unlocked stripes
##   pref motif stripes
##
## Écriture dans un fichier temporaire puis renommage, copie précédente gardée en `.bak`,
## lignes inconnues conservées, fichier illisible mis de côté plutôt qu'écrasé.

const HEADER := "strate 1"

var path := "user://strate.cfg"
var counts := {}
var unlocked: Array[String] = []
var prefs := {}

var _unknown: PackedStringArray = []


func _init(file_path := "user://strate.cfg") -> void:
	path = file_path


func count(key: String) -> int:
	return counts.get(key, 0)


func add(key: String, amount := 1) -> void:
	counts[key] = count(key) + amount


func raise(key: String, value: int) -> void:
	counts[key] = maxi(count(key), value)


## Un chemin vide : profil en mémoire seulement.
func load_file() -> void:
	if path.is_empty():
		return
	if not FileAccess.file_exists(path):
		# Plantage entre les deux renommages : la copie précédente fait foi.
		if FileAccess.file_exists(path + ".bak"):
			_read(path + ".bak")
		return
	if not _read(path):
		var aside := path + ".illisible"
		DirAccess.rename_absolute(path, aside)
		push_warning("STRATE: unreadable profile moved to %s" % aside)
		if FileAccess.file_exists(path + ".bak"):
			_read(path + ".bak")


func save() -> void:
	if path.is_empty():
		return
	var lines := PackedStringArray([HEADER])
	var keys := counts.keys()
	keys.sort()
	for key: String in keys:
		lines.append("count %s %d" % [key, counts[key]])
	for id in unlocked:
		lines.append("unlocked %s" % id)
	var slots := prefs.keys()
	slots.sort()
	for slot: String in slots:
		lines.append("pref %s %s" % [slot, prefs[slot]])
	lines.append_array(_unknown)
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		push_warning("STRATE: cannot write %s" % temp)
		return
	file.store_string("\n".join(lines) + "\n")
	file.close()
	if FileAccess.file_exists(path):
		DirAccess.copy_absolute(path, path + ".bak")
	DirAccess.rename_absolute(temp, path)


## Faux si le fichier n'est pas un profil ; rien n'est alors retenu.
func _read(from: String) -> bool:
	var bytes := FileAccess.get_file_as_bytes(from)
	if bytes.is_empty() or bytes.has(0):
		return false
	var lines := bytes.get_string_from_utf8().split("\n", false)
	if lines.is_empty() or not lines[0].strip_edges().begins_with("strate "):
		return false
	counts.clear()
	unlocked.clear()
	prefs.clear()
	_unknown = []
	for i in range(1, lines.size()):
		var line := lines[i].strip_edges()
		var words := line.split(" ", false)
		if words.size() == 3 and words[0] == "count" and words[2].is_valid_int():
			counts[words[1]] = maxi(int(words[2]), 0)
		elif words.size() == 2 and words[0] == "unlocked":
			if not unlocked.has(words[1]):
				unlocked.append(words[1])
		elif words.size() == 3 and words[0] == "pref":
			prefs[words[1]] = words[2]
		elif not line.is_empty():
			_unknown.append(line)
	return true
