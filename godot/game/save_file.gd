extends RefCounted
## La partie en cours, une seule. Première ligne : `propagule 1 <sha256 du reste>` ; ensuite un
## objet JSON d'une ligne (`age`, `seed`, `site`, et l'état utile de l'âge).
##
## Écriture dans un fichier temporaire, jusqu'au disque, relu avant de compter, puis renommages :
## la partie devient `.bak`, la neuve prend sa place. `.bak2` est plus vieille : la `.bak` qui s'en
## va la renouvelle toutes les dix minutes. À chaque instant, l'une des trois se lit. Un fichier
## abîmé est mis de côté et la copie suivante prend le relais ; sans copie saine, il n'y a pas de
## partie, et tous restent là (`spoiled`) jusqu'à ce qu'une écriture les mette de côté.
## Une lignée n'est tenue que par un seul jeu à la fois (`hold`) : le verrou est celui du système,
## et tombe avec le jeu, même planté.
## Avec un pont d'avant (sans `SaveDisk` ni `SaveLock`), Godot écrit comme il sait :
## pas jusqu'au disque, sans verrou.
## Preuve de panne : `save_safety_proof.gd`.

const HEADER := "propagule 1 "
## Le mot et le nombre de l'en-tête : un nombre plus grand vient d'une version plus récente du jeu.
const NAME := "propagule "
const FORMAT := 1
const AGES: Array[String] = ["cell", "shore"]
const ASIDE := ".ancienne"
const COPY := ".bak"
const OLD_COPY := ".bak2"
## Une copie d'une version plus récente du jeu, mise à part (`_is_stray`).
const AHEAD := ".recente"
## L'âge où `.bak2` se renouvelle (s).
const OLD_COPY_LASTS := 600
## Le verrou d'une lignée ; sa partie et sa vie du monde ouvert (`BESIDE`) ont le même. Dans un
## dossier à part : qui parcourt les parties ne tombe pas sur un fichier qui ne se lit pas.
const LOCK := ".verrou"
const LOCKS := "verrous"
const BESIDE := ".monde"
## Les parties d'essai n'ont pas de verrou : le pilote automatique joue parfois à plusieurs dessus.
const ESSAY := "partie-essai"
## Un fichier qu'un autre programme tient se redemande quelques fois avant de renoncer.
const TRIES := 5
const TRY_WAIT_MS := 40
const LOOKS := 3
const LOOK_WAIT_MS := 3

## Le pont a les gestes du disque (`save_disk.rs`). La preuve le met à faux : un pont d'avant.
static var has_disk := ClassDB.class_exists("SaveDisk") and ClassDB.class_exists("SaveLock")
static var _told_no_disk := false
## Les verrous que ce jeu tient, par fichier : une référence faible, le dernier `SaveFile` les rend.
static var _locks := {}
## Ceux dont le dossier ne peut pas se créer : dit une fois, on regarde sans plus les prendre.
static var _no_locks := {}

var path := "user://partie.sav"
## Lit aussi du JSON seul, sans en-tête ni somme, de n'importe quel âge : la vie du monde ouvert
## sans lignée (`open_world.gd`), telle qu'une version d'avant l'écrivait. On écrit la somme.
var bare := false
## Le dernier fichier lu existe mais ne s'ouvre pas, ou un autre jeu tient la lignée : on ne sait
## pas ce qu'il contient.
var locked := false
## Le dernier `read` a trouvé une partie, mais ni elle ni ses copies ne se lisent.
var spoiled := false
## Le dernier `read` a rendu une copie d'avant : la dernière écriture ne se lit plus.
var older := false
## La plus haute `version` qu'on sait lire ici ; 0 : ce fichier n'en porte pas.
var version := 0
## Le dernier fichier lu vient d'une version plus récente du jeu. `locked` est alors vrai aussi : on
## n'y touche pas, et rien ne s'écrit par-dessus.
var newer := false
var _ages: Array[String] = []
## La vie dont on sait qu'aucune copie n'en porte une autre.
var _alone := []
var _lock: RefCounted
## Le dernier fichier demandé à `_bytes` s'ouvre, et ne se lit jamais en entier : un secteur mort.
var _cut_short := false


## `ages` : ceux qu'on accepte de lire ici. La liste d'office ne s'allonge pas : une version d'avant
## mettrait de côté comme illisible une partie d'un âge qu'elle ne connaît pas.
func _init(file_path: String, ages := AGES) -> void:
	path = file_path
	_ages = ages


## Tient la lignée pour ce jeu, jusqu'à `release` ou à la fin de ce `SaveFile`. Dans le même jeu,
## chacun peut la tenir. Faux, et `locked`, si un autre jeu la tient. `read` ne la prend pas.
func hold() -> bool:
	locked = false
	var place := _lock_place()
	if _lock != null or place.is_empty():
		return true
	_lock = _ours(place)
	if _lock != null:
		return true
	if _no_locks.has(place):
		# Un autre jeu a pu la prendre depuis.
		locked = _is_elsewhere()
		return not locked
	DirAccess.make_dir_absolute(place.get_base_dir())
	if not DirAccess.dir_exists_absolute(place.get_base_dir()):
		_no_locks[place] = true
		push_warning("SAVE: %s, no folder for its lock" % path)
		return true
	var lock: RefCounted = ClassDB.instantiate("SaveLock")
	var found := 0
	for i in TRIES:
		found = lock.call("take", place)
		if found == ClassDB.class_get_integer_constant("SaveLock", "TAKEN"):
			_lock = lock
			_locks[place] = weakref(lock)
			return true
		OS.delay_msec(TRY_WAIT_MS)
	locked = found == ClassDB.class_get_integer_constant("SaveLock", "ELSEWHERE")
	push_warning("SAVE: %s, %s" % [path, "another game has it" if locked else "cannot be locked"])
	return not locked


## La partie est quittée : un autre jeu peut l'ouvrir.
func release() -> void:
	_lock = null


## Vide s'il n'y a rien à reprendre, ou si un autre programme tient le fichier (`locked`) : une
## copie d'avant ne prend alors pas sa place en silence.
func read() -> Dictionary:
	locked = false
	newer = false
	spoiled = false
	older = false
	if _is_elsewhere():
		locked = true
		return {}
	var torn: Array[String] = []
	for place in _places():
		if not FileAccess.file_exists(place):
			continue
		var found := _parse(place)
		if locked:
			push_warning("SAVE: %s is held by another program" % place)
			return {}
		if not found.is_empty():
			older = place != path
			for left in torn:
				_bury(left)
			return found
		torn.append(place)
	spoiled = not torn.is_empty()
	return {}


## Un autre jeu tient cette lignée, ou un autre programme sa partie.
func is_busy() -> bool:
	newer = false
	locked = _is_elsewhere()
	if locked:
		return true
	for place in _places():
		# Un fichier abîmé passe la main au suivant, qui peut être tenu.
		if not _parse(place).is_empty() or locked:
			break
	return locked


## La partie vient d'une version plus récente du jeu : on ne sait pas la lire, et on n'y touche pas.
func is_newer() -> bool:
	return is_busy() and newer


## Faux si rien n'a pu être écrit : la partie d'avant est alors toujours là. Tient la lignée.
func write(data: Dictionary) -> bool:
	if not hold():
		return false
	var body := JSON.stringify(data)
	var text := HEADER + body.sha256_text() + "\n" + body
	# Récrire la même chose effacerait la copie d'avant.
	if FileAccess.file_exists(path) and _is(path, text):
		_drop_others(data)
		return true
	var temp := path + ".tmp"
	if (
		locked
		or not _put(temp, text)
		or not _is(temp, text)
		or _told(text.to_utf8_buffer()).is_empty()
	):
		return _give_up(temp)
	# Les copies abîmées partent aussi : le renommage qui suit les recouvrirait.
	if not bury() or not _take_place(temp):
		return _give_up(temp)
	_drop_others(data)
	print("SAVE: %s, %d bytes" % [data.get("age", "open"), body.length()])
	return true


## La neuve prend la place de la partie, qui devient la copie d'avant.
func _take_place(temp: String) -> bool:
	var had := FileAccess.file_exists(path)
	if had and not (_renew_old_copy() and _move(path, path + COPY)):
		return false
	if _move(temp, path):
		return true
	if had:
		_move(path + COPY, path)
	return false


## La copie qui s'en va prend la place de la plus vieille, si celle-ci a fait son temps. Une date
## dans le futur (horloge changée) la garderait pour toujours.
func _renew_old_copy() -> bool:
	if not FileAccess.file_exists(path + COPY):
		return true
	if FileAccess.file_exists(path + OLD_COPY):
		var age := _age(path + OLD_COPY)
		if age >= 0 and age <= OLD_COPY_LASTS:
			return true
	return _move(path + COPY, path + OLD_COPY)


## Garde une copie de la partie sous un autre nom, relue ; l'original ne bouge pas. Déjà copiée
## telle quelle, ou rien à copier : vrai. Une copie n'en recouvre jamais une autre. `end` : `.bak`
## pour les deux copies d'avant. Un fichier tenu par un autre programme : faux.
func put_aside(suffix := ASIDE, end := "") -> bool:
	if not hold():
		return _no_copy(path)
	if end.is_empty():
		return _put_first_aside(_places(), suffix)
	return _put_first_aside([path + COPY], suffix) and _put_first_aside([path + OLD_COPY], suffix)


## Le premier de ces fichiers qui se lit.
func _put_first_aside(places: Array[String], suffix: String) -> bool:
	locked = false
	newer = false
	var from := ""
	for place in places:
		if from.is_empty() and not _parse(place).is_empty():
			from = place
		if _is_stray(place):
			locked = false
			newer = false
			continue
		if locked:
			return _no_copy(place)
	if from.is_empty():
		return true
	var bytes := _bytes(from)
	if locked or _cut_short:
		return _no_copy(from)
	if _has_twin(bytes, suffix):
		return true
	var aside := _free_name(suffix)
	if _copy(from, aside) and _bytes(aside) == bytes:
		return true
	_drop(aside)
	return _no_copy(from)


## Retire la partie et ses copies de leur place. Seulement ce dont `put_aside` a une copie, à
## l'octet près. Faux si l'une d'elles, tenue, est restée.
func forget(suffix := ASIDE) -> bool:
	if not hold():
		return false
	var gone := true
	for place in _places():
		gone = _drop_twin(place, suffix) and gone
	return gone


## Une vie neuve ne laisse pas l'ancienne revenir par ses copies, déjà mises de côté. Une copie
## tenue ne fait pas échouer l'écriture : la suivante recommence, dans ce jeu ou au prochain.
func _drop_others(data: Dictionary) -> void:
	var who := _who(data)
	if _alone == who:
		return
	var gone := true
	for place: String in [path + COPY, path + OLD_COPY]:
		locked = false
		var found := _parse(place)
		if locked:
			gone = false
		elif not found.is_empty() and _who(found) != who:
			gone = _drop_twin(place, ASIDE) and gone
	locked = false
	if gone:
		_alone = who


## De qui est cette partie : sa graine, le nom de sa vie, son corps de départ.
static func _who(data: Dictionary) -> Array:
	var world: Variant = data.get("world")
	var from: Dictionary = world if world is Dictionary else data
	return [float(str(from.get("seed", ""))), str(data.get("id", "")), str(from.get("born", ""))]


## Faux si ce fichier, dont une copie est de côté, n'a pas pu partir, ou si cette copie, tenue, ne
## se compare pas.
func _drop_twin(from: String, suffix: String) -> bool:
	locked = false
	var bytes := _bytes(from)
	if locked:
		return false
	if _cut_short or not FileAccess.file_exists(from):
		return true
	if _has_twin(bytes, suffix):
		_drop(from)
		return not FileAccess.file_exists(from)
	return not locked


## Met de côté ce qui ne se lit plus, la partie comme ses copies d'avant. Faux si l'un d'eux est
## tenu ou n'a pas pu bouger.
func bury() -> bool:
	if not hold():
		return false
	for from in _places():
		locked = false
		newer = false
		if not FileAccess.file_exists(from) or not _parse(from).is_empty():
			continue
		if _is_stray(from):
			if not _move(from, _free_name(AHEAD)):
				return false
			locked = false
			continue
		if locked or not _bury(from):
			return false
	return true


## Dans l'ordre où on les relit.
func _places() -> Array[String]:
	return [path, path + COPY, path + OLD_COPY]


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


## Vide si rien ne se verrouille ici.
func _lock_place() -> String:
	if not has_disk or path.get_file().begins_with(ESSAY):
		return ""
	var slot := _real(path.trim_suffix(BESIDE))
	return slot.get_base_dir().path_join(LOCKS).path_join(slot.get_file() + LOCK)


static func _ours(place: String) -> RefCounted:
	var kept: WeakRef = _locks.get(place)
	return kept.get_ref() if kept != null else null


## Regarder n'est pas prendre : deux menus qui regardent ensemble ne doivent pas se croire occupés.
func _is_elsewhere() -> bool:
	var place := _lock_place()
	if place.is_empty() or _ours(place) != null:
		return false
	var lock: RefCounted = ClassDB.instantiate("SaveLock")
	for i in LOOKS:
		if not lock.call("is_elsewhere", place):
			return false
		OS.delay_msec(LOOK_WAIT_MS)
	return true


# --- Le disque : un seul endroit pour chaque geste, que la preuve de panne coupe où elle veut ---


func _put(to: String, text: String) -> bool:
	return _write_whole(to, text.to_utf8_buffer())


func _move(from: String, to: String) -> bool:
	var disk := _disk()
	if disk == null:
		return DirAccess.rename_absolute(from, to) == OK
	return disk.call("rename", _real(from), _real(to))


func _copy(from: String, to: String) -> bool:
	var bytes := _bytes(from)
	return not locked and not _cut_short and _write_whole(to, bytes)


## Un antivirus peut tenir le fichier un instant.
func _drop(what: String) -> void:
	for i in TRIES:
		if not FileAccess.file_exists(what) or DirAccess.remove_absolute(what) == OK:
			return
		OS.delay_msec(TRY_WAIT_MS)


## Depuis quand ce fichier est écrit (s) ; un renommage n'y change rien.
func _age(what: String) -> int:
	return int(Time.get_unix_time_from_system()) - FileAccess.get_modified_time(what)


## Vrai une fois les octets sur le disque lui-même ; avec un pont d'avant, chez le système.
static func _write_whole(to: String, bytes: PackedByteArray) -> bool:
	var disk := _disk()
	if disk != null:
		return disk.call("write", _real(to), bytes)
	var file := FileAccess.open(to, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.flush()
	var good := file.get_error() == OK
	file.close()
	return good


static func _disk() -> RefCounted:
	if has_disk:
		return ClassDB.instantiate("SaveDisk")
	if not _told_no_disk:
		_told_no_disk = true
		push_warning("SAVE: older bridge, neither flush to the disk nor lock between two games")
	return null


static func _real(what: String) -> String:
	return ProjectSettings.globalize_path(what)


func _is(there: String, text: String) -> bool:
	return _bytes(there) == text.to_utf8_buffer()


func _open(from: String) -> FileAccess:
	return FileAccess.open(from, FileAccess.READ)


func _content(file: FileAccess) -> PackedByteArray:
	return file.get_buffer(file.get_length())


## Le contenu d'un fichier ; vide, avec `locked`, s'il est là et ne s'ouvre pas : on ne sait pas
## s'il est abîmé. Vide, avec `_cut_short`, s'il s'ouvre chaque fois sans se lire en entier.
func _bytes(from: String) -> PackedByteArray:
	_cut_short = false
	var opened := 0
	for i in TRIES:
		if not FileAccess.file_exists(from):
			return PackedByteArray()
		var file := _open(from)
		if file != null:
			opened += 1
			var found := _content(file)
			if found.size() == file.get_length() and file.get_error() == OK:
				return found
		OS.delay_msec(TRY_WAIT_MS)
	_cut_short = opened == TRIES
	locked = locked or not _cut_short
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
	return _told(_bytes(from))


## Ce que ces octets disent ; vide s'ils ne sont pas une partie.
func _told(bytes: PackedByteArray) -> Dictionary:
	if bytes.has(0):
		return {}
	var words := bytes.get_string_from_utf8()
	if _format(words) > FORMAT:
		return _refuse_newer()
	if bare and not words.begins_with(HEADER):
		return _plain(words)
	var cut := words.find("\n")
	if cut < 0 or not words.begins_with(HEADER):
		return {}
	var body := words.substr(cut + 1)
	if words.substr(HEADER.length(), cut - HEADER.length()) != body.sha256_text():
		return {}
	var data: Variant = JSON.parse_string(body)
	if data is Dictionary and _is_ahead(data):
		return _refuse_newer()
	var good: bool = data is Dictionary and (bare or _ages.has(data.get("age", "")))
	return data if good else {}


## Du JSON seul, sans en-tête ni somme.
func _plain(words: String) -> Dictionary:
	# `JSON.parse_string` écrirait une erreur du moteur pour un fichier coupé.
	var plain := JSON.new()
	var good := plain.parse(words) == OK and plain.data is Dictionary
	if good and _is_ahead(plain.data):
		return _refuse_newer()
	return plain.data if good else {}


func _is_ahead(data: Dictionary) -> bool:
	var found: Variant = data.get("version")
	return version > 0 and (found is float or found is int) and found > version


## Le nombre de l'en-tête ; 0 s'il n'y en a pas, ou s'il est abîmé.
static func _format(words: String) -> int:
	var number := words.get_slice(" ", 1) if words.begins_with(NAME) else ""
	return number.to_int() if number.length() < 9 and number.is_valid_int() else 0


## Une copie d'une version plus récente, derrière une partie ou une copie qui se lit : elle ne doit ni
## se perdre, ni empêcher cette partie de s'écrire.
func _is_stray(from: String) -> bool:
	if not newer:
		return false
	for place in _places():
		if place == from:
			break
		if not _parse(place).is_empty():
			return true
	return false


func _refuse_newer() -> Dictionary:
	newer = true
	locked = true
	return {}
