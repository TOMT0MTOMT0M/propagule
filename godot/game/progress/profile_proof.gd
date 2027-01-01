extends "res://game/save_safety_proof.gd"
## Preuve de panne du profil de la Strate (`profile.gd`) : coupé, abîmé, tenu, et réuni quand deux
## jeux l'écrivent. Mêmes outils et même verdict que la preuve des parties.
##
##   godot --headless --path godot --script res://game/progress/profile_proof.gd [-- --old-bridge]
##
## `APPDATA` doit être un dossier d'essai. Rend `SAVE SAFETY: PASS`.

const Profile := preload("res://game/progress/profile.gd")
const Tracker := preload("res://game/progress/tracker.gd")
const Catalog := preload("res://game/progress/catalog.gd")
const STRATE := FOLDER + "/strate.cfg"


## Le profil de la Strate, sur un disque qu'on coupe.
class CutProfile:
	extends Profile
	var disk := Cut.new(STRATE, [AGE] as Array[String])

	func _file() -> SaveFile:
		disk.release()
		return disk


func _parts() -> Dictionary:
	return {"strate": [_strate, _strate_cut, _strate_held, _strate_joined, _strate_choices]}


## Le profil de la Strate : écrit, relu en nombres entiers, avec ce qu'une version d'après y a mis ;
## celui d'une version d'avant est mis de côté, et le profil repart neuf.
func _strate() -> void:
	_clean()
	var profile := Profile.new(STRATE)
	profile.load_file()
	_fill(profile, 2)
	profile.save()
	var next := _strate_now()
	_check("strate: the counts", next.counts == {"ate.fibre": 2, "best.tier": 2})
	_check("strate: whole numbers", typeof(next.counts["ate.fibre"]) == TYPE_INT)
	_check("strate: the rest", next.unlocked == ["d2"] and next.prefs == {"motif": "d2"})
	var locks := DirAccess.get_files_at(FOLDER.path_join(SaveFile.LOCKS))
	_check("strate: gives the lock back", locks.is_empty())
	var file := SaveFile.new(STRATE, [Profile.AGE] as Array[String])
	var newer := file.read()
	newer["pieces"] = ["fin"]
	newer["counts"]["later"] = 7
	file.write(newer)
	file.release()
	_fill(next, 3)
	next.save()
	var told := file.read()
	_check("strate: what is not known stays", told.get("pieces", []) == ["fin"])
	_check("strate: nor lost among the counts", int(told["counts"].get("later", 0)) == 7)
	_clean()
	var old := FileAccess.open(STRATE, FileAccess.WRITE)
	old.store_string("strate 1\ncount ate.fibre 143\nunlocked stripes\n")
	old.close()
	var before := FileAccess.get_file_as_bytes(STRATE)
	next = _strate_now()
	_check("strate, old text: starts new", next.counts.is_empty() and next.unlocked.is_empty())
	_fill(next, 1)
	next.save()
	_check("strate, old text: written new", _strate_now().count("ate.fibre") == 1)
	_check("strate, old text: aside", _all().values().has(before))
	var memory := Profile.new("")
	_fill(memory, 1)
	memory.save()
	memory.load_file()
	_check("strate: in memory only", memory.count("ate.fibre") == 1 and _all().size() == 2)


## Coupé à chaque geste, disque plein, puis abîmé : le profil d'avant ou le neuf.
func _strate_cut() -> void:
	for left in MOST + 1:
		var full := left == MOST
		_lay_strate()
		var cut := CutProfile.new(STRATE)
		cut.load_file()
		cut.disk.hand.left = 1000 if full else left
		cut.disk.full = full
		_fill(cut, 3)
		cut.save()
		var next := _strate_now()
		var fibre := next.count("ate.fibre")
		_check("strate cut at %d: fibre %d" % [left, fibre], fibre in ([2] if full else [2, 3]))
		_check("strate cut at %d: its deposits" % left, next.unlocked.has("d%d" % fibre))
		_fill(next, 4)
		next.save()
		_check("strate cut at %d: then it writes" % left, _strate_now().count("ate.fibre") == 4)
	for ends: Array in [[""], ["", ".bak"]]:
		_lay_strate()
		for end: String in ends:
			_halve(STRATE + end)
		var expected := 1 if ends.size() == 1 else 0
		_check("strate torn %s: the copy" % [ends], _strate_now().count("ate.fibre") == expected)


## Tenu par un autre programme : ni pris pour abîmé, ni recouvert ; rien ne se perd en mémoire.
func _strate_held() -> void:
	_lay_strate()
	var before := _all()
	var held := CutProfile.new(STRATE)
	held.disk.held = [STRATE]
	held.load_file()
	held.add("ate.fibre", 9)
	held.unlocked.append("d9")
	held.save()
	_check("strate held: nothing moved", _all() == before)
	held.disk.held = []
	held.save()
	var next := _strate_now()
	next.unlocked.sort()
	_check("strate held, then free: joined", next.unlocked == ["d1", "d2", "d9"])
	_check("strate held, then free: counts", next.counts == {"ate.fibre": 11, "best.tier": 2})
	held.save()
	_check("strate held, then free: counted once", _strate_now().count("ate.fibre") == 11)
	_strate_failed()


## Une écriture ratée, puis réussie par le même profil, pendant qu'un autre jeu compte aussi : rien
## n'est compté deux fois, rien n'est oublié.
func _strate_failed() -> void:
	for left in MOST:
		_lay_strate()
		var profile := CutProfile.new(STRATE)
		profile.load_file()
		profile.add("ate.fibre", 9)
		profile.disk.hand.left = left
		profile.save()
		var failed := not profile._added.is_empty()
		_check(
			"strate failed at %d: said so" % left,
			failed == (_strate_now().counts["ate.fibre"] < 11)
		)
		profile.disk.hand.left = 1000
		var other := _strate_now()
		other.add("ate.fibre")
		other.save()
		for again in 2:
			profile.save()
			var now := _strate_now().count("ate.fibre")
			_check("strate failed at %d: counted once, %d" % [left, now], now == 12)


## Deux jeux ouverts sur le même profil, qui écrivent tour à tour.
func _strate_joined() -> void:
	_lay_strate()
	var one := _strate_now()
	var two := _strate_now()
	one.add("ate.fibre", 5)
	one.unlocked.append("one")
	one.prefs["motif"] = "none"
	two.add("ate.fibre", 1)
	two.add("drafts")
	two.unlocked.append("two")
	two.prefs["glow"] = "two"
	for profile: Profile in [one, two, one]:
		profile.save()
	for profile: Profile in [_strate_now(), one]:
		var good: bool = ["d1", "d2", "one", "two"].all(profile.unlocked.has)
		_check("strate, two games: every deposit", good and profile.unlocked.size() == 4)
		var counts := {"ate.fibre": 8, "best.tier": 2, "drafts": 1}
		_check("strate, two games: no count goes back", profile.counts == counts)
		_check("strate, two games: choices", profile.prefs == {"motif": "none", "glow": "two"})
	_clean()


## Une parure mise d'office ne prend pas la place d'un choix fait dans l'autre jeu, et une copie
## d'avant ne reprend pas un choix plus récent.
func _strate_choices() -> void:
	_lay_strate()
	var chooser := _strate_now()
	var lucky := Tracker.new(_strate_now())
	var deposit: Dictionary = Catalog.DEPOSITS[0]
	chooser.prefs[deposit["slot"]] = "none"
	chooser.prefs["title"] = "chosen"
	chooser.save()
	lucky.profile.prefs.erase(deposit["slot"])
	lucky.profile._known["prefs"].erase(deposit["slot"])
	lucky._deposit(deposit)
	_check("strate: worn on its own, a choice wins", lucky.profile.prefs[deposit["slot"]] == "none")
	_check("strate: and in the file", _strate_now().prefs[deposit["slot"]] == "none")
	_check("strate: the title too", _strate_now().prefs["title"] == "chosen")
	_check("strate: the deposit is there", _strate_now().unlocked.has(deposit["id"]))
	_lay_strate()
	var player := _strate_now()
	player.prefs["motif"] = "newest"
	player.save()
	_halve(STRATE)
	player.save()
	_check("strate torn in play: the choice stays", _strate_now().prefs["motif"] == "newest")
	_clean()
	player.offer("glow", "d1")
	_check("strate: a free place is worn", player.prefs["glow"] == "d1")
	# Mise d'office, puis choisie de la main, sans qu'une écriture ait réussi entre les deux.
	_lay_strate()
	for by_hand: bool in [false, true]:
		player = _strate_now()
		player.offer("sheen", "d1")
		if by_hand:
			player.choose("sheen", "none")
			player.choose("sheen", "d1")
		chooser = _strate_now()
		chooser.choose("sheen", "d2")
		chooser.save()
		player.save()
		var expected := "d1" if by_hand else "d2"
		_check("strate: by hand %s" % by_hand, _strate_now().prefs["sheen"] == expected)
		_lay_strate()
	_clean()


# --- Outils ---


func _strate_now() -> Profile:
	var profile := Profile.new(STRATE)
	profile.load_file()
	return profile


## Un profil à 2, et sa copie d'avant à 1.
func _lay_strate() -> void:
	_clean()
	var profile := Profile.new(STRATE)
	for level in [1, 2]:
		_fill(profile, level)
		profile.save()


func _fill(profile: Profile, level: int) -> void:
	profile.counts["ate.fibre"] = level
	profile.raise("best.tier", mini(level, 2))
	if not profile.unlocked.has("d%d" % level):
		profile.unlocked.append("d%d" % level)
	profile.prefs["motif"] = "d%d" % level
