extends "res://game/save_safety_proof.gd"
## Preuve du verrou d'une lignée : un seul jeu à la fois la tient, et la rend, même tué. Mêmes
## outils et même verdict que la preuve des parties.
##
##   godot --headless --path godot --script res://game/save_lock_proof.gd [-- --old-bridge]
##
## Le second jeu est `save_lock_holder.gd`, qu'elle lance et tue elle-même.
## `APPDATA` doit être un dossier d'essai. Rend `SAVE SAFETY: PASS`.

const Profile := preload("res://game/progress/profile.gd")
const Friends := preload("res://world/open_friends.gd")
## Une autre lignée, et ce que le second jeu écrit une fois qu'il tient la première.
const OTHER := FOLDER + "/partie-autre.sav"
const Holder := preload("res://game/save_lock_holder.gd")
const HELD := Holder.HELD
## Le second jeu démarre en 1 s ; bien plus sur une machine chargée.
const START_MS := 30000
const ALIVE := Holder.ALIVE
const STRATE := FOLDER + "/strate.cfg"

var _alive: SaveFile


func _parts() -> Dictionary:
	return {"games": [_bridge, _visitor, _one_game, _no_place, _never_taken, _two_games]}


## Les deux classes du pont vont ensemble : une seule est un pont mal compilé, pas un pont d'avant.
func _bridge() -> void:
	var disk := ClassDB.class_exists("SaveDisk")
	_check("the bridge has both classes, or none", disk == ClassDB.class_exists("SaveLock"))


## Un visiteur ne prend aucun verrou et ne touche à aucun fichier, quel que soit le geste.
func _visitor() -> void:
	_lay(false, true)
	_halve(SLOT)
	var before := _all()
	var book: SaveFile = Friends.VisitorBook.new(SLOT)
	var gestures := {
		"hold": [], "read": [], "is_busy": [], "write": [_game(3)], "put_aside": [], "forget": []
	}
	gestures.merge({"bury": [], "release": [], "is_newer": []})
	var real: Script = SaveFile
	for method: Dictionary in real.get_script_method_list():
		var name: String = method["name"]
		if name.begins_with("_") or name in ["pack", "unpack"]:
			continue
		_check("visitor: %s is known here" % name, gestures.has(name))
		if gestures.has(name):
			book.callv(name, gestures[name])
			_check("visitor: %s touches nothing" % name, _all() == before and not _any_lock())


## Le dossier des verrous ne peut pas se créer : dit une fois, et le jeu écrit sans attendre.
func _no_place() -> void:
	if not SaveFile.has_disk:
		return
	_clean()
	var place := FOLDER.path_join(SaveFile.LOCKS)
	DirAccess.remove_absolute(place)
	FileAccess.open(place, FileAccess.WRITE).close()
	var file := SaveFile.new(SLOT)
	_check("no place for a lock: it writes", file.write(_game(1)))
	_check("no place for a lock: said once", SaveFile._no_locks.size() == 1)
	var since := Time.get_ticks_msec()
	_check("no place for a lock: held", file.hold() and file.hold() and file.hold())
	_check("no place for a lock: no wait", Time.get_ticks_msec() - since < SaveFile.TRY_WAIT_MS)
	DirAccess.remove_absolute(place)
	DirAccess.make_dir_absolute(place)
	_taken_since("no place for a lock, then one", file)
	SaveFile._no_locks.clear()
	# Un refus passager : un dossier a pris le nom du verrou.
	var lock := place.path_join(SLOT.get_file() + SaveFile.LOCK)
	DirAccess.make_dir_absolute(lock)
	_check("refused once: it writes", file.write(_game(3)))
	_check("refused once: not for ever", SaveFile._no_locks.is_empty())
	DirAccess.remove_absolute(lock)
	_taken_since("refused once", file)
	_check("refused once: then held", file.hold() and FileAccess.file_exists(lock))


## Un autre jeu prend la lignée : ce jeu, qui n'a pas pu la verrouiller, n'y écrit plus. Un verrou
## que `SaveFile` ne connaît pas vaut celui d'un autre jeu.
func _taken_since(what: String, file: SaveFile) -> void:
	var other: RefCounted = ClassDB.instantiate("SaveLock")
	_check("%s: another takes it" % what, other.call("take", file._lock_place()) == 0)
	_check("%s: not held, said so" % what, not file.hold() and file.locked)
	_check("%s: not written" % what, not file.write(_game(9)))


## Un monde ouvert sur une vie tenue ailleurs ne prend jamais sa place, même rendue.
func _never_taken() -> void:
	_clean()
	_put(_file(true), _life(2))
	var before := _all()
	var world: Node3D = _world()
	world._shut = true
	_check("a life held elsewhere is not replaced", not world._keep(_life(9)))
	_check("not even once given back", _all() == before)
	_drop_world(world)


## Dans un même jeu, personne ne se bloque ; quitter rend la lignée ; une partie d'essai n'a pas de
## verrou, ni rien avec un pont d'avant.
func _one_game() -> void:
	_lay(false, true)
	var lock := FOLDER.path_join(SaveFile.LOCKS).path_join(SLOT.get_file() + SaveFile.LOCK)
	var playing := SaveFile.new(SLOT)
	_check("the lineage is held", playing.hold() and playing.hold())
	_check("by a file aside", FileAccess.file_exists(lock) == SaveFile.has_disk)
	_check("the menu reads it", _tier(false) == 2 and not OpenDoor.is_busy(SLOT))
	_check("its life too", OpenWorld.book(OpenDoor.beside(SLOT)).hold())
	_check("another part of the game writes it", SaveFile.new(SLOT).write(_game(3)))
	var next := SaveFile.new(SLOT)
	next.hold()
	playing.release()
	_check("the next one still holds it", FileAccess.file_exists(lock) == SaveFile.has_disk)
	next = null
	_check("the last one gives it back", not FileAccess.file_exists(lock))
	_put(OpenWorld.book(OpenDoor.beside(SLOT)), _life(2))
	var world: Node3D = _world()
	world._open_record(OpenDoor.beside(SLOT))
	_check("an open world holds its lineage", FileAccess.file_exists(lock) == SaveFile.has_disk)
	_drop_world(world)
	_check("and gives it back", not FileAccess.file_exists(lock))
	var essay := SaveFile.new(FOLDER + "/partie-essai.sav")
	_check("an essay has no lock", essay.write(_game(1)) and not _any_lock())
	# Un jeu tué par une coupure de courant laisse son fichier.
	DirAccess.make_dir_absolute(lock.get_base_dir())
	var left := FileAccess.open(lock, FileAccess.WRITE)
	left.close()
	_check("a lock left behind holds nothing", not SaveFile.new(SLOT).is_busy())
	_check("and it writes", SaveFile.new(SLOT).write(_game(4)))


## Un second jeu, un vrai, tient la lignée : ni l'ouvrir, ni l'écrire, ni la ranger. Une autre
## lignée se joue. Tué, il la rend.
func _two_games() -> void:
	if not SaveFile.has_disk:
		return
	_clean()
	_lay(false, true)
	_put(OpenWorld.book(OpenDoor.beside(SLOT)), _life(2))
	var before := _all()
	_put(OpenWorld.plain(OpenWorld.SAVE), _life(2))
	var alone := FileAccess.get_file_as_bytes(OpenWorld.SAVE)
	var other := _second_game(SLOT)
	_check("another game holds the lineage", FileAccess.file_exists(HELD))
	var file := SaveFile.new(SLOT)
	_check("two games: busy", file.is_busy() and OpenDoor.is_busy(SLOT))
	_check("two games: not read, said so", file.read().is_empty() and file.locked)
	_check("two games: not spoiled", not file.spoiled and not OpenDoor.is_spoiled(SLOT))
	_check("two games: not held", not file.hold() and file.locked)
	_check("two games: not written", not file.write(_game(3)))
	_check("two games: not restarted", not OpenDoor.start_over(SLOT, _game(3, 9)))
	_check("two games: not born again", not OpenDoor.settle(SLOT, _game(3), "brine", {}))
	_check("two games: not set aside", not OpenDoor.set_spoiled_aside(SLOT))
	var stage: Node3D = _world()
	stage._open_record(OpenDoor.beside(SLOT))
	_check("two games: its world stays shut", stage._record.is_empty() and stage._file.locked)
	_check("two games: nor written", not stage._keep(_life(3)))
	_drop_world(stage)
	var strate := Profile.new(STRATE)
	strate.add("games")
	strate.save()
	_check("two games: the profile waits for its turn", not FileAccess.file_exists(STRATE))
	_check("two games: another lineage plays", SaveFile.new(OTHER).write(_game(1)))
	DirAccess.remove_absolute(OTHER)
	_check("two games: nothing has moved", _all() == before)
	_check("two games: a third refuses to open", _third_game() == 1)
	_check("two games: the life is there", FileAccess.get_file_as_bytes(OpenWorld.SAVE) == alone)
	_check("two games: held to the end", OS.is_process_running(other))
	_check("a player's life is there: no proof plays", _refused_here())
	_check("nor touches it", FileAccess.get_file_as_bytes(OpenWorld.SAVE) == alone)
	OS.kill(other)
	# Windows finit de fermer les fichiers d'un jeu tué un peu après l'avoir dit mort.
	var since := Time.get_ticks_msec()
	while OpenDoor.is_busy(SLOT) and Time.get_ticks_msec() - since < 5000:
		OS.delay_msec(20)
	print("SAVE SAFETY: given back %d ms after the kill" % (Time.get_ticks_msec() - since))
	_check("killed, it gives it back", not OpenDoor.is_busy(SLOT) and _tier(false) == 2)
	_check("and the lineage plays", SaveFile.new(SLOT).write(_game(3)) and _tier(false) == 3)
	_alive = null
	for what: String in [HELD, OpenWorld.SAVE, OpenWorld.SAVE + ".bak"]:
		DirAccess.remove_absolute(what)


## Le même Godot, le même projet, le même dossier du joueur. S'il ne tient rien, dit pourquoi :
## mort, trop lent, ou verrou refusé, avec son journal.
func _second_game(slot: String) -> int:
	_alive = SaveFile.new(ALIVE)
	_alive.hold()
	var log_path := ProjectSettings.globalize_path("user://second.log")
	var script := "res://game/save_lock_holder.gd"
	var files := ",".join([slot, STRATE, OpenWorld.SAVE])
	var other := OS.create_process(
		OS.get_executable_path(),
		(
			[
				"--headless",
				"--log-file",
				log_path,
				"--path",
				ProjectSettings.globalize_path("res://")
			]
			+ ["--script", script, "--", "--hold=" + files]
		)
	)
	var since := Time.get_ticks_msec()
	while not FileAccess.file_exists(HELD) and Time.get_ticks_msec() - since < START_MS:
		if not OS.is_process_running(other):
			break
		OS.delay_msec(20)
	var waited := Time.get_ticks_msec() - since
	if FileAccess.file_exists(HELD):
		print("SAVE SAFETY: the second game holds after %d ms" % waited)
		return other
	var why := "too slow"
	if not OS.is_process_running(other):
		var code := OS.get_process_exit_code(other)
		why = "refused the lock" if code == Holder.REFUSED else "dead, code %d" % code
	var now := Time.get_datetime_string_from_system()
	print("SAVE SAFETY: the second game: %s, after %d ms, at %s" % [why, waited, now])
	print(FileAccess.get_file_as_string(log_path))
	return other


## Un vrai jeu ouvert sans le menu, comme `MONDE-OUVERT.cmd` ; rend son code de sortie. Celui qui
## s'ouvre quand même s'arrête seul.
func _third_game() -> int:
	var project := ProjectSettings.globalize_path("res://")
	var asked := ["--headless", "--path", project, "--quit-after", "600", "--", "--world=open"]
	return OS.execute(OS.get_executable_path(), asked)


## Cette même preuve, dans un dossier où il y a une vie : elle refuse. `aucune` : si elle ne
## refusait pas, elle ne jouerait rien.
func _refused_here() -> bool:
	var project := ProjectSettings.globalize_path("res://")
	var script := "res://game/save_lock_proof.gd"
	var asked := ["--headless", "--path", project, "--script", script, "--", "--part=aucune"]
	return OS.execute(OS.get_executable_path(), asked) == 1


func _any_lock() -> bool:
	return not DirAccess.get_files_at(FOLDER.path_join(SaveFile.LOCKS)).is_empty()
