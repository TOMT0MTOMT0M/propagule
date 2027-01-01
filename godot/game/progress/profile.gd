extends RefCounted
## Le profil de la Strate, commun à toutes les lignées : compteurs, dépôts obtenus, choix portés.
## Il s'écrit comme une partie (`save_file.gd`), à l'âge `strate`. Preuve : `profile_proof.gd`.
##
## Deux jeux ouverts partagent ce fichier : avant d'écrire, on relit et on réunit. Un dépôt ne se
## perd jamais, un compteur ne recule jamais. Le verrou ne sert que le temps de ce geste. Ce que
## cette version ne connaît pas est gardé. Un fichier tenu par un autre programme n'est ni mis de
## côté ni recouvert : le profil reste en mémoire, et s'écrira la fois d'après.

const SaveFile := preload("res://game/save_file.gd")
const AGE := "strate"

var path := "user://strate.cfg"
var counts := {}
var unlocked: Array[String] = []
var prefs := {}

## Ce que le fichier disait la dernière fois, en entier.
var _known := {}
## Compté ici depuis la dernière écriture.
var _added := {}
## Porté d'office au premier dépôt : le joueur n'a rien choisi.
var _offered := {}


## Un chemin vide : profil en mémoire seulement.
func _init(file_path := "user://strate.cfg") -> void:
	path = file_path


func count(key: String) -> int:
	return counts.get(key, 0)


func add(key: String, amount := 1) -> void:
	counts[key] = count(key) + amount
	_added[key] = _added.get(key, 0) + amount


func raise(key: String, value: int) -> void:
	counts[key] = maxi(count(key), value)


## Porte ce dépôt si la place est libre. Un choix écrit par un autre jeu l'emporte.
func offer(slot: String, id: String) -> void:
	if not prefs.has(slot):
		prefs[slot] = id
		_offered[slot] = id


## Porte ce que le joueur a choisi de sa main : plus rien d'office à cette place.
func choose(slot: String, id: String) -> void:
	prefs[slot] = id
	_offered.erase(slot)


func load_file() -> void:
	if path.is_empty():
		return
	var file := _file()
	if file.hold():
		_join(file.read(), file.older)


func save() -> void:
	if path.is_empty():
		return
	var file := _file()
	if not file.hold():
		return
	var found := file.read()
	if file.locked:
		push_warning("STRATE: the profile stays in memory for now")
		return
	_join(found, file.older)
	var told := _known.duplicate()
	told.merge({"age": AGE, "counts": counts, "unlocked": unlocked, "prefs": prefs}, true)
	if file.write(told):
		_known = told.duplicate(true)
		_added.clear()
		_offered.clear()


func _file() -> SaveFile:
	return SaveFile.new(path, [AGE] as Array[String])


## Réunit ce profil et celui du fichier, où un autre jeu a pu écrire : ce qui est compté ici depuis
## la dernière écriture s'y ajoute. Un choix changé ici depuis la dernière lecture l'emporte ;
## sinon, celui du fichier. `older` : une copie d'avant ne reprend aucun choix.
func _join(found: Dictionary, older: bool) -> void:
	if found.is_empty():
		return
	# JSON rend des nombres à virgule.
	var there: Dictionary = found.get("counts", {})
	for key: String in there:
		raise(key, int(there[key]) + _added.get(key, 0))
	for id: String in found.get("unlocked", []):
		if not unlocked.has(id):
			unlocked.append(id)
	var before: Dictionary = _known.get("prefs", {})
	var chosen: Dictionary = found.get("prefs", {})
	for slot: String in chosen:
		var ours: Variant = prefs.get(slot)
		var free: bool = ours == before.get(slot) or ours == _offered.get(slot)
		if ours == null or free and not older:
			prefs[slot] = chosen[slot]
	_known = found
