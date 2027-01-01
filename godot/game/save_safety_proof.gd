extends SceneTree
## Preuve de panne des sauvegardes, sans affichage, avec ou sans pont. Chaque geste du disque passe
## par `SaveFile` (`_put`, `_move`, `_copy`, `_drop`) : ici, on le coupe à chaque étape, puis on
## relit avec un fichier neuf. La partie d'avant, ou la neuve entière, doit toujours être là.
##
##   godot --headless --path godot --script res://game/save_safety_proof.gd [-- --old-bridge]
##
## `--part=files`, `lineages` ou `lives` : une seule partie, à lancer de front, chacune avec son
## dossier du joueur. Deux jeux à la fois : `save_lock_proof.gd` ; le profil de la Strate :
## `progress/profile_proof.gd`.
## `--old-bridge` : comme avec un pont qui n'a pas encore les gestes du disque.
## `APPDATA` doit être un dossier d'essai : s'il porte une partie, rien ne se joue ni ne se touche,
## et c'est un échec (code 1). Rend `SAVE SAFETY: PASS`.

const SaveFile := preload("res://game/save_file.gd")
const OpenDoor := preload("res://game/open_door.gd")
const OpenWorld := preload("res://world/open_world.gd")
const GAME := "res://game/game.gd"
const SHORE := "res://shore/shore_stage.gd"
const FOLDER := "user://panne"
const SLOT := FOLDER + "/partie.sav"
## Plus de gestes qu'aucune écriture n'en fait.
const MOST := 12
const MOST_BOTH := 32


## Les gestes qui restent avant la coupure ; partagés par la partie et la vie d'une même lignée.
class Hand:
	var left := 1000


## Le courant saute après `hand.left` gestes : plus rien ne se fait ensuite.
class Cut:
	extends SaveFile
	var hand := Hand.new()
	## Le disque est plein : le fichier temporaire ne reçoit que sa moitié, et l'écriture dit oui.
	var full := false
	## Les fichiers qu'un autre programme tient ; ceux dont la lecture s'arrête en route ; ceux qui
	## se lisent et ne s'effacent pas.
	var held: Array[String] = []
	var short: Array[String] = []
	var stuck: Array[String] = []
	## `.bak2` a fait son temps ; `.bak2` porte une date dans le futur.
	var aged := false
	var ahead := false
	var _opened := ""

	func _on() -> bool:
		hand.left -= 1
		return hand.left >= 0

	func _open(from: String) -> FileAccess:
		_opened = from
		return null if held.has(from) else super(from)

	func _content(file: FileAccess) -> PackedByteArray:
		var found := super(file)
		return found.slice(0, found.size() / 2) if short.has(_opened) else found

	func _put(to: String, text: String) -> bool:
		if full or hand.left == 0:
			super(to, text.left(text.length() / 2))
			hand.left -= 1
			return full
		return _on() and super(to, text)

	func _move(from: String, to: String) -> bool:
		return _on() and super(from, to)

	func _copy(from: String, to: String) -> bool:
		if full or hand.left == 0:
			var file := FileAccess.open(to, FileAccess.WRITE)
			file.store_string("moitié")
			file.close()
			hand.left -= 1
			return full
		return _on() and super(from, to)

	func _drop(what: String) -> void:
		if not stuck.has(what) and _on():
			super(what)

	func _age(what: String) -> int:
		if ahead:
			return -60
		return OLD_COPY_LASTS + 1 if aged else super(what)


var _part := ""
var _bad := 0
var _count := 0


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--part="):
			_part = argument.trim_prefix("--part=")
	var players := _players()
	if not players.is_empty():
		var there := [ProjectSettings.globalize_path("user://"), ", ".join(players)]
		print("SAVE SAFETY: FAIL, nothing touched: %s has a player's games: %s" % there)
		quit(1)
		return
	SaveFile.has_disk = SaveFile.has_disk and not "--old-bridge" in OS.get_cmdline_user_args()
	print("SAVE SAFETY: bridge %s" % ("with the disk" if SaveFile.has_disk else "without the disk"))
	DirAccess.make_dir_recursive_absolute(FOLDER)
	_play()
	DirAccess.remove_absolute(FOLDER.path_join(SaveFile.LOCKS))
	DirAccess.remove_absolute(FOLDER)
	print("SAVE SAFETY: %d cases, %s" % [_count, "all parts" if _part.is_empty() else _part])
	# Une partie que personne ne connaît ne joue rien : ce n'est pas une réussite.
	var good := _bad == 0 and _count > 0
	var mode := "" if SaveFile.has_disk else " (sans verrou ni vidage, pont d'avant)"
	print("SAVE SAFETY: %s%s" % ["PASS" if good else "FAIL (%d)" % _bad, mode])
	quit()


## Les parties du joueur et leurs copies : la preuve du verrou écrit à la place de l'une d'elles.
func _players() -> PackedStringArray:
	var found := PackedStringArray()
	for name: String in DirAccess.get_files_at("user://"):
		if name.begins_with("partie") or name.begins_with("strate"):
			found.append(name)
	return found


func _play() -> void:
	# Celle des vies écrites ici sans le dire, quelle que soit la vraie.
	OpenWorld.planet_now = OpenWorld.UNMARKED_PLANET
	var parts := _parts()
	for part: String in parts:
		if _part.is_empty() or _part == part:
			for case: Callable in parts[part]:
				case.call()


## Ce que la preuve joue, en parties indépendantes : sans `--part`, toutes.
func _parts() -> Dictionary:
	var files: Array[Callable] = []
	for bare: bool in [false, true]:
		for case: Callable in [
			_writes, _torn, _all_torn, _three, _three_torn, _held, _sick, _asides
		]:
			files.append(case.bind(bare))
	return {
		"files": files + ([_old_format, _empty] as Array[Callable]),
		"lineages":
		[
			_restarts,
			_restarts_cut,
			_no_ghost,
			_stuck,
			_spoiled_lives,
			_settles_cut,
			_locked,
			_really_locked
		],
		"lives":
		[
			_other_life,
			_turned,
			_before_the_sum,
			_others_stay,
			_world_full,
			_shore_loading,
			_versions,
			_ahead,
			_planets,
			_planets_cut,
			_planets_torn
		],
	}


## Coupure à chaque geste d'une écriture, avec et sans copie d'avant.
func _writes(bare: bool) -> void:
	for with_bak: bool in [false, true]:
		for left in MOST:
			_lay(bare, with_bak)
			var file := _cut(bare, left)
			var said := file.write(_game(3))
			var tier := _tier(bare)
			_check(
				"cut at %d, bak %s, bare %s: tier %d" % [left, with_bak, bare, tier], tier in [2, 3]
			)
			_check("cut at %d: a yes is the new game" % left, not said or tier == 3)
			# Relancé, le jeu écrit de nouveau.
			_check("cut at %d: the next write works" % left, _file(bare).write(_game(4)))
			_check("cut at %d: and reads" % left, _tier(bare) == 4)
	_lay(bare, true)
	_cut(bare, 1000).write(_game(3))
	_check("a whole write", _tier(bare) == 3 and _file(bare, ".bak").read().get("tier", 0) == 2)


## Fichiers abîmés, puis disque plein.
func _torn(bare: bool) -> void:
	for with_bak: bool in [false, true]:
		_lay(bare, with_bak)
		_halve(SLOT)
		var torn := FileAccess.get_file_as_bytes(SLOT)
		_check("torn main, bak %s" % with_bak, _tier(bare) == (1 if with_bak else 0))
		# Sans copie saine, il attend à sa place que le jeu le dise ; une écriture le mettra à côté.
		var place := SLOT + (".illisible" if with_bak else "")
		_check("torn main kept", FileAccess.get_file_as_bytes(place) == torn)
		_lay(bare, with_bak)
		_halve(SLOT)
		_check("torn main, a write works", _file(bare).write(_game(3)) and _tier(bare) == 3)
		var bak: int = _file(bare, ".bak").read().get("tier", 0)
		_check("torn main never becomes the copy", bak == (1 if with_bak else 0))
		_lay(bare, with_bak)
		var file := _cut(bare, 1000)
		file.full = true
		_check("full disk, bak %s: refused" % with_bak, not file.write(_game(3)))
		_check("full disk: the game before", _tier(bare) == 2)
		var before: int = 1 if with_bak else 0
		_check("full disk: the copy too", _file(bare, ".bak").read().get("tier", 0) == before)


## La copie d'avant ne se lit plus, seule ou avec la partie : rien ne la détruit, où que l'écriture
## soit coupée, ni celles qui suivent ; et la lecture dit que tout est abîmé, ou que c'est la copie.
func _all_torn(bare: bool) -> void:
	for both: bool in [false, true]:
		for left: int in range(MOST) + [1000]:
			_lay(bare, true)
			_halve(SLOT + ".bak")
			if both:
				_halve(SLOT)
			var before := _all()
			var file := _cut(bare, left)
			_check("torn copy, both %s: read" % both, file.read().is_empty() == both)
			_check("torn copy, both %s: said so" % both, file.spoiled == both and not file.older)
			_check("torn copy, both %s: nothing moved" % both, _all() == before)
			var said := file.write(_game(3))
			_check("torn copy, whole, it writes", said or left < 1000)
			for tier in [4, 5]:
				_check("torn copy, then it writes", _file(bare).write(_game(tier)))
			_check("torn copy, and reads", _tier(bare) == 5)
			for name: String in before:
				var good: bool = name == SLOT.get_file() and not both
				var kept: bool = good or _all().values().has(before[name])
				_check("torn copy, both %s, cut at %d: %s is kept" % [both, left, name], kept)
	_lay(bare, true)
	_halve(SLOT)
	var sound := _file(bare)
	for again in 2:
		_check("the copy says it is one", sound.read()["tier"] == 1 and sound.older)
	sound.write(_game(3))
	_check("no more, once written", sound.read()["tier"] == 3 and not sound.older)


## Une vie de lignée dont rien ne se lit plus : dite telle, puis mise à côté par le joueur qui
## reprend sa cellule, ou par la lignée qui recommence.
func _spoiled_lives() -> void:
	for way: String in ["cell", "restart"]:
		for torn: bool in [true, false]:
			_lay(false, false)
			var world := OpenWorld.book(OpenDoor.beside(SLOT))
			for day in [1, 2, 3]:
				var life := _life(day)
				if not torn:
					life.erase("born")
				_put(world, life)
			_check("%s: a whole life is not spoiled" % way, OpenDoor.is_spoiled(SLOT) != torn)
			if torn:
				for end: String in ["", ".bak", ".bak2"]:
					_halve(world.path + end)
			var before := _all()
			for again in 2:
				_check("%s: spoiled, and no life" % way, OpenDoor.is_spoiled(SLOT))
				_check("%s: no life made up" % way, OpenDoor.life(SLOT).is_empty())
			_check("%s: looking moves nothing" % way, _all() == before)
			if way == "cell":
				_check("%s: its files leave" % way, OpenDoor.set_spoiled_aside(SLOT))
				_check("%s: the cell is there" % way, _tier(false) == 2)
			else:
				_check("%s: it restarts" % way, OpenDoor.start_over(SLOT, _game(3, 9)))
				_check("%s: the new game" % way, _tier(false) == 3)
			_check("%s: no longer spoiled" % way, not OpenDoor.is_spoiled(SLOT))
			for name: String in before:
				_check("%s: %s is kept" % [way, name], _all().values().has(before[name]))
			_check("%s: a new life can come" % way, _put(world, _life(1)))
			_check("%s: and reads" % way, OpenWorld.lineage_life(world.path).get("day", 0) == 1)


## La plus vieille copie ne se renouvelle qu'à son heure, avec la copie qui s'en va ; et où que
## l'écriture soit coupée, une partie se lit et aucune copie saine n'est perdue pour rien.
func _three(bare: bool) -> void:
	_lay_three(bare)
	_check("three games", _tiers(bare) == [3, 2, 1])
	_file(bare).write(_game(4))
	_check("a young old copy stays", _tiers(bare) == [4, 3, 1])
	for why: String in ["aged", "ahead"]:
		_lay_three(bare)
		var file := _cut(bare, 1000)
		file.set(why, true)
		file.write(_game(4))
		_check("%s, the old copy follows" % why, _tiers(bare) == [4, 3, 2])
		for left in MOST:
			_lay_three(bare)
			file = _cut(bare, left)
			file.set(why, true)
			var said := file.write(_game(4))
			var tier := _tier(bare)
			_check(
				"%s, cut at %d: tier %d" % [why, left, tier], tier == 4 or (tier == 3 and not said)
			)
			_check("%s, cut at %d: then it writes" % [why, left], _file(bare).write(_game(5)))
			_check("%s, cut at %d: with a copy" % [why, left], _tiers(bare)[1] in [3, 4])
	var age := _file(bare)._age(SLOT)
	_check("a fresh file is %d s old" % age, age >= 0 and age <= 5)


## Les trois fichiers abîmés, tour à tour et ensemble : le premier qui se lit prend le relais, et
## l'abîmé est gardé à l'octet, à côté.
func _three_torn(bare: bool) -> void:
	var ends: Array[String] = ["", ".bak", ".bak2"]
	for mask in range(1, 8):
		_lay_three(bare)
		var torn := []
		var expected := 0
		for i in 3:
			if mask & (1 << i):
				_halve(SLOT + ends[i])
				torn.append(FileAccess.get_file_as_bytes(SLOT + ends[i]))
			elif expected == 0:
				expected = 3 - i
		var before := _all()
		var file := _file(bare)
		var tier: int = file.read().get("tier", 0)
		_check("torn %d: tier %d" % [mask, tier], tier == expected)
		_check("torn %d: said so" % mask, file.spoiled == (mask == 7))
		_check("torn %d: older" % mask, file.older == (expected in [1, 2]))
		_check("torn %d: nothing leaves while none reads" % mask, mask != 7 or _all() == before)
		_check("torn %d: it writes" % mask, _file(bare).write(_game(4)) and _tier(bare) == 4)
		for bytes: PackedByteArray in torn:
			_check("torn %d: kept aside" % mask, _all().values().has(bytes))
		for end in ends:
			var place := SLOT + end
			var good := (
				not FileAccess.file_exists(place) or not _file(bare)._parse(place).is_empty()
			)
			_check("torn %d: '%s' reads or has left" % [mask, end], good)


## Une lignée recommencée, puis une vie sans lignée : ses fichiers abîmés ensuite, l'ancienne ne
## revient jamais. Elle est gardée à côté, avec ses copies.
func _no_ghost() -> void:
	_lay_three(false)
	var world := OpenWorld.book(OpenDoor.beside(SLOT))
	for day in [1, 2, 3]:
		_put(world, _life(day))
	var before := _all()
	_check("a lineage with its copies restarts", OpenDoor.start_over(SLOT, _game(7, 9)))
	for name: String in before:
		_check("%s is aside" % name, _all().values().has(before[name]))
	_halve(SLOT)
	var file := _file(false)
	_check("restarted, then torn: no ghost", file.read().is_empty() and file.spoiled)
	_check("nor its life", OpenDoor.life(SLOT).is_empty())
	_clean()
	for day in [1, 2, 3]:
		_put(_file(true), _life(day).merged({"id": "a"}))
	var stage: Node3D = _world()
	stage._know({})
	var told := _life(9).merged({"id": stage._id, "seed": "8"}, true)
	_check("another life takes the place", stage._keep(told))
	_check("the three before are aside", _all().size() == 4)
	_halve(SLOT)
	_check("then torn: no ghost either", OpenWorld.kept(SLOT).is_empty())
	_drop_world(stage)


## Les fichiers de la lignée d'avant ne s'effacent pas : la neuve s'écrit quand même, et l'écriture
## ou l'ouverture qui suit les retire.
func _stuck() -> void:
	for whole: bool in [true, false]:
		_lay_three(false)
		var pair := _pair(1000)
		for day in [1, 2, 3]:
			_put(pair[1], _life(day))
		for file: Cut in pair:
			for end: String in ["", ".bak", ".bak2"]:
				file.stuck.append(file.path + end)
		_check("stuck: it restarts", OpenDoor.start_over(SLOT, _game(7, 9), pair[0], pair[1]))
		_check("stuck: the new game", _tier(false) == 7)
		if whole:
			_check("stuck: no life", OpenDoor.life(SLOT).is_empty())
			_file(false).write(_game(8, 9))
			_check("stuck: gone at the next write", _tiers(false) == [8, 7, 0])
			for end: String in ["", ".bak"]:
				_halve(SLOT + end)
			_check("stuck: no ghost", _file(false).read().is_empty())
			_check("stuck: nor its life", OpenDoor.life(SLOT).is_empty())
			continue
		var world := OpenDoor.beside(SLOT)
		var born := {"age": "shore", "seed": "9", "body": "bmV1Zg==", "cell": "YQ=="}
		var life := Cut.new(world, [OpenWorld.AGE] as Array[String])
		life.stuck = [world + ".bak", world + ".bak2"]
		_check("stuck: a new life", OpenDoor.settle(SLOT, born, "brine", {}, _file(false), life))
		_put(OpenWorld.book(world), _life(4).merged({"seed": "9", "born": "bmV1Zg=="}, true))
		for end: String in ["", ".bak"]:
			_halve(world + end)
		_check("stuck: the life before stays aside", OpenWorld.lineage_life(world).is_empty())


## Un autre programme tient un des fichiers ouverts : Windows refuse alors de le renommer.
func _held(bare: bool) -> void:
	for end: String in ["", ".bak"]:
		_lay(bare, true)
		var hand := FileAccess.open(SLOT + end, FileAccess.READ)
		var refused := DirAccess.rename_absolute(SLOT + end, SLOT + ".essai") != OK
		_check("%s is really held" % SLOT.get_file() + end, refused)
		var said := _file(bare).write(_game(3))
		hand.close()
		_check("held %s: refused" % end, not said)
		_check("held %s: the game before" % end, _tier(bare) == 2)
		_check("held %s: then it writes" % end, _file(bare).write(_game(3)) and _tier(bare) == 3)


## La partie s'ouvre et ne se lit jamais en entier (secteur mort) : sa copie prend le relais, et
## rien ne l'efface ni ne la recouvre.
func _sick(bare: bool) -> void:
	_lay(bare, true)
	var before := _all()
	var file := _cut(bare, 1000)
	file.short = [SLOT]
	_check("sick: not busy", not file.is_busy())
	var hand := FileAccess.open(SLOT, FileAccess.READ)
	_check("sick, cannot move: no write, said so", not file.write(_game(3)) and _all() == before)
	_check("sick, cannot move: the copy", file.read().get("tier", 0) == 1 and file.older)
	hand.close()
	_check("sick: its copy goes aside", file.put_aside() and _aside_tier("") == 1)
	file.short.append(SLOT + ".ancienne")
	file.forget()
	_check("sick, its copy too: not erased", _all().get("partie.sav") == before["partie.sav"])
	_check("sick: then it writes", file.write(_game(3)) and _tier(bare) == 3)
	_check("sick: kept aside", _all().get("partie.sav.illisible") == before["partie.sav"])


## Une copie de côté ne recouvre rien, ne se répète pas, et l'original ne bouge pas.
func _asides(bare: bool) -> void:
	for left in MOST:
		_lay(bare, true)
		var said := _cut(bare, left).put_aside()
		_check("aside cut at %d: the game is there" % left, _tier(bare) == 2)
		var kept: int = _file(bare, ".ancienne").read().get("tier", 0)
		_check("aside cut at %d: a yes is a copy" % left, not said or kept == 2)
	_lay(bare, true)
	for again in 3:
		_check("aside", _file(bare).put_aside())
	_check("one copy of the same game", not FileAccess.file_exists(SLOT + ".ancienne-2"))
	_file(bare).write(_game(3))
	_file(bare).put_aside()
	_check("the first copy stays", _file(bare, ".ancienne").read().get("tier", 0) == 2)
	_check("the second has its name", _file(bare, ".ancienne-2").read().get("tier", 0) == 3)


## Le fichier d'une version d'avant, à l'octet : lu, et récrit pareil.
func _old_format() -> void:
	_clean()
	var body := JSON.stringify(_game(5))
	var text := SaveFile.HEADER + body.sha256_text() + "\n" + body
	var file := FileAccess.open(SLOT, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	_check("the old format reads", _tier(false) == 5)
	SaveFile.new(SLOT).write(_game(5))
	_check("and is written the same", FileAccess.get_file_as_string(SLOT) == text)


## Recommencer une lignée : la partie et la vie d'avant, coupées partout.
func _restarts() -> void:
	for held: String in ["", ".monde"]:
		_lay(false, false)
		_put(OpenWorld.book(OpenDoor.beside(SLOT)), _life(2))
		# Une copie qui ne peut pas se faire : son nom est pris par un dossier.
		DirAccess.make_dir_absolute(SLOT + held + ".ancienne")
		var said := OpenDoor.start_over(SLOT, _game(3, 9))
		DirAccess.remove_absolute(SLOT + held + ".ancienne")
		_check("restart without a copy of '%s': refused" % held, not said)
		_check("the lineage before is there", OpenDoor.life(SLOT).get("day", 0) == 2)
		_check("and its game", _tier(false) == 2)
		_check("then it restarts", OpenDoor.start_over(SLOT, _game(3, 9)))
		_check("the new game", _tier(false) == 3 and OpenDoor.life(SLOT).is_empty())
		_check("the old life has left", not FileAccess.file_exists(OpenDoor.beside(SLOT)))
		_check("the old game aside", _file(false, ".ancienne").read().get("tier", 0) == 2)
		var world := OpenWorld.book(SLOT + ".monde.ancienne")
		_check("the old life aside", _day(world) == 2)


## La partie et la vie d'avant, coupées à chaque geste de la première écriture de la neuve.
func _restarts_cut() -> void:
	for left in MOST_BOTH:
		_lay(false, false)
		_put(OpenWorld.book(OpenDoor.beside(SLOT)), _life(2))
		var pair := _pair(left)
		var said := OpenDoor.start_over(SLOT, _game(3, 9), pair[0], pair[1])
		var tier := _tier(false)
		_check("restart cut at %d: tier %d" % [left, tier], tier in [2, 3])
		if tier == 2:
			_check("restart cut at %d: the old life" % left, OpenDoor.life(SLOT).get("day", 0) == 2)
		else:
			_check(
				"restart cut at %d: no old life in the new" % left, OpenDoor.life(SLOT).is_empty()
			)
			_check("restart cut at %d: old game aside" % left, _aside_tier("") == 2)
			_check("restart cut at %d: old life aside" % left, _aside_day() == 2)
		_check("restart cut at %d: a yes is the new game" % left, not said or tier == 3)


## La naissance dans le monde ouvert, depuis une partie de rive, coupée partout.
func _settles_cut() -> void:
	for left in MOST_BOTH:
		_clean()
		var shore := _game(2)
		shore.merge({"age": "shore", "body": "Y29ycHM=", "cell": "Y2VsbHVsZQ==", "trame": {}}, true)
		SaveFile.new(SLOT).write(shore)
		var before := FileAccess.get_file_as_bytes(SLOT)
		var pair := _pair(left)
		var said := OpenDoor.settle(SLOT, shore, "brine", {}, pair[0], pair[1])
		var life := OpenDoor.life(SLOT)
		_check("door cut at %d: yes only with a life" % left, not said or not life.is_empty())
		_check(
			"door cut at %d: the shore game" % left, FileAccess.get_file_as_bytes(SLOT) == before
		)
		if said:
			var kept := FileAccess.get_file_as_bytes(SLOT + ".rive")
			_check("door cut at %d: its copy" % left, kept == before)
		var again := OpenDoor.settle(SLOT, shore, "brine", {})
		_check("door cut at %d: a second try works" % left, again)
		_check("door cut at %d: then the body" % left, OpenDoor.life(SLOT)["born"] == "Y29ycHM=")


## Un fichier tenu n'est ni abîmé ni absent.
func _locked() -> void:
	for bare: bool in [false, true]:
		_lay(bare, true)
		var before := _all()
		var file := _cut(bare, 1000)
		file.held = [SLOT]
		_check("locked: no older game instead", file.read().is_empty() and file.locked)
		_check("locked: busy", file.is_busy())
		_check("locked: no write", not file.write(_game(3)))
		_check("locked: no copy, said so", not file.put_aside())
		file.forget()
		_check("locked: nothing moved", _all() == before)
		file.held = []
		_check("unlocked: the game", file.read().get("tier", 0) == 2 and not file.locked)
		file.forget()
		_check("forget without a copy keeps all", _all() == before)
		_halve(SLOT)
		file.held = [SLOT + ".bak"]
		_check("torn, its copy locked: busy", file.is_busy())
		_check("torn, its copy locked: said so", file.read().is_empty() and not file.spoiled)
		_lay(bare, true)
		file.put_aside()
		file.held = [SLOT + ".ancienne"]
		_check("its twin locked: not gone, said so", not file.forget() and _tier(bare) == 2)
		file.held = []
		_check("its twin free: gone", file.forget() and not FileAccess.file_exists(SLOT))
	_lay(false, true)
	_put(OpenWorld.book(OpenDoor.beside(SLOT)), _life(2))
	for number in 2:
		var kept := _all()
		var pair := _pair(1000)
		pair[number].held.append(pair[number].path)
		var said := OpenDoor.start_over(SLOT, _game(3, 9), pair[0], pair[1])
		_check("restart, file %d locked: refused" % number, not said)
		var now := _all()
		for name: String in kept:
			_check("restart, file %d locked: %s" % [number, name], now.get(name) == kept[name])


## Un vrai programme, sans partage : Windows refuse l'ouverture.
func _really_locked() -> void:
	if OS.get_name() != "Windows":
		return
	_lay(false, true)
	var before := _all()
	var flag := ProjectSettings.globalize_path(FOLDER + "/tenu")
	var enough := ProjectSettings.globalize_path(FOLDER + "/assez")
	# Il rend le fichier au signal ; si cette preuve est coupée, dès qu'elle n'est plus là.
	var order := (
		(
			"$f=[IO.File]::Open('%s','Open','Read','None'); [IO.File]::WriteAllText('%s','x'); "
			+ "$end=(Get-Date).AddSeconds(120); while ((Get-Date) -lt $end -and -not (Test-Path '%s')"
			+ " -and (Get-Process -Id %d -ErrorAction SilentlyContinue)) { Start-Sleep -Milliseconds 100 }"
			+ "; $f.Close()"
		)
		% [ProjectSettings.globalize_path(SLOT), flag, enough, OS.get_process_id()]
	)
	var other := OS.create_process("powershell.exe", ["-NoProfile", "-Command", order])
	var since := Time.get_ticks_msec()
	while not FileAccess.file_exists(flag) and Time.get_ticks_msec() - since < 60000:
		if not OS.is_process_running(other):
			break
		OS.delay_msec(50)
	_check("another program holds the game", FileAccess.file_exists(flag))
	var file := SaveFile.new(SLOT)
	_check("really locked: said so", file.read().is_empty() and file.locked)
	_check("really locked: no write", not file.write(_game(3)))
	_check("really locked: the lineage is busy", OpenDoor.is_busy(SLOT))
	_check("really locked: held to the end", OS.is_process_running(other))
	FileAccess.open(enough, FileAccess.WRITE).close()
	while OS.is_process_running(other):
		OS.delay_msec(50)
	for what: String in [flag, enough]:
		DirAccess.remove_absolute(what)
	_check("then nothing has moved", _all() == before)
	_check("then the game", _tier(false) == 2 and not OpenDoor.is_busy(SLOT))


## Vie sans lignée : une version d'avant en a écrit une autre par-dessus, et `.bak` porte encore
## la nôtre.
func _other_life() -> void:
	_clean()
	var now := OpenWorld.SAVE_VERSION
	_plain(SLOT, {"version": now, "seed": 8, "day": 1})
	_plain(SLOT + ".bak", {"version": now, "seed": 5, "id": "a", "day": 9})
	var world: Node3D = _world()
	world._know(OpenWorld.kept(SLOT))
	_check("the other life is written", world._keep({"version": now, "seed": 8, "id": world._id}))
	world._keep({"version": now, "seed": 8, "id": world._id, "day": 2})
	world._keep({"version": now, "seed": 8, "id": world._id, "day": 3})
	var days := []
	for name: String in _all():
		days.append(_day(_file(true, name.trim_prefix("partie.sav"))))
	_check("ours has its copy, among %s" % [days], days.has(9) and days.has(1) and days.has(3))
	var count := _all().size()
	var next: Node3D = _world()
	next._know(OpenWorld.kept(SLOT))
	next._keep({"version": now, "seed": 8, "id": next._id, "day": 4})
	_check("the same life makes no more copies", _all().size() == count)
	_drop_world(world)
	_drop_world(next)


## Un seul caractère changé dans un bloc laisse un JSON juste : la somme le voit, la copie d'avant
## prend le relais, et rien ne la recouvre.
func _turned() -> void:
	for bare: bool in [true, false]:
		_clean()
		var file := _file(true) if bare else OpenWorld.book(SLOT)
		for day in [1, 2]:
			_put(file, _life(day))
		var text := FileAccess.get_file_as_string(SLOT)
		var shaped := text.contains('"world":') and "CCCC" in text
		_check("bare %s: the blocks are parted" % bare, shaped)
		var out := FileAccess.open(SLOT, FileAccess.WRITE)
		out.store_string(text.replace("CCCC", "CCCD"))
		out.close()
		var found := OpenWorld.kept(SLOT) if bare else OpenWorld.lineage_life(SLOT)
		var good: bool = found.get("day", 0) == 1 and found.get("country", "") == "CCCC"
		_check("one letter turned, bare %s: the copy" % bare, good)
		_put(file, _life(3))
		_check("one letter turned, bare %s: the copy stays" % bare, _day(_file(true, ".bak")) == 1)


## Une vie d'avant la somme et le pays à part : on n'en reprend rien, et rien ne s'en perd.
func _before_the_sum() -> void:
	_clean()
	_plain(SLOT, {"version": 3, "seed": 8, "id": "a", "day": 5})
	var before := FileAccess.get_file_as_bytes(SLOT)
	_check("a life of version 3: not taken up", OpenWorld.kept(SLOT).is_empty())
	_check("a life of version 3: left in place", FileAccess.get_file_as_bytes(SLOT) == before)
	var world: Node3D = _world()
	world._know(OpenWorld.kept(SLOT))
	var told := {"version": OpenWorld.SAVE_VERSION, "seed": 8, "id": world._id, "day": 1}
	_check("a life of version 3: the new one writes", world._keep(told))
	_check("a life of version 3: aside", FileAccess.get_file_as_bytes(SLOT + ".ancienne") == before)
	_check("the new one reads", OpenWorld.kept(SLOT).get("day", 0) == 1)
	_file(true).write(OpenWorld.OpenSave.parted({"version": OpenWorld.SAVE_VERSION, "day": 4}))
	_check("a life without a seed is no life", OpenWorld.kept(SLOT).is_empty())
	_drop_world(world)


## Les autres vies du même monde ressortent comme elles sont entrées ; le jour n'est qu'au monde.
func _others_stay() -> void:
	for bare: bool in [true, false]:
		_clean()
		var file := _file(true) if bare else OpenWorld.book(SLOT)
		var told := OpenWorld.OpenSave.parted(_life(6))
		told["id"] = "a"
		told["lives"].append({"life": "BBBB", "x_mm": 7, "name": "autre"})
		file.write(told)
		var world: Node3D = _world()
		world._file = file
		world._seed = 5
		world._open_country(OpenWorld.kept(SLOT) if bare else OpenWorld.lineage_life(SLOT))
		var mine := {"age": "world", "version": OpenWorld.SAVE_VERSION, "seed": "5", "life": "DDDD"}
		var written: bool = world._keep(world._kept.told(mine, false, ""))
		_check("bare %s: with another life, it writes" % bare, written)
		var now := file.read()
		var other: Dictionary = now["lives"][1] if now["lives"].size() == 2 else {}
		var same: bool = other.get("life", "") == "BBBB" and other.get("x_mm", 0) == 7
		_check("bare %s: the other life stays" % bare, same and other.get("name", "") == "autre")
		_check("bare %s: mine is new" % bare, now["lives"][0]["life"] == "DDDD")
		var day: bool = now["world"].get("day", 0) == 6 and not now["lives"][0].has("day")
		_check("bare %s: the day is the world's, and kept" % bare, day)
		_drop_world(world)


## Le disque plein pendant qu'on vit dans le monde ouvert, avec et sans lignée.
func _world_full() -> void:
	for bare: bool in [true, false]:
		_clean()
		var file := _cut(bare, 1000)
		file._ages = [OpenWorld.AGE]
		_put(file, _life(2))
		var world: Node3D = _world()
		world._file = file
		file.full = true
		for crowded: bool in [false, true]:
			world._crowded = crowded
			_check("world, full disk: refused", not world._keep(_life(3)))
			_check("world, full disk: the life before", _day(file) == 2)
		file.full = false
		_check("world, room again", world._keep(_life(3)) and _day(file) == 3)
		_drop_world(world)


## La fenêtre fermée pendant que la rive se construit : rien ne s'écrit.
func _shore_loading() -> void:
	for fresh: bool in [false, true]:
		_lay(false, true)
		_put(OpenWorld.book(OpenDoor.beside(SLOT)), _life(2))
		var before := _all()
		var game: Node = load(GAME).new()
		game._save = SaveFile.new(SLOT)
		game._fresh = fresh
		game._shore = load(SHORE).new()
		_check("shore loading: free to leave", game._may_leave())
		_check("shore loading: nothing written", _all() == before)
		game._shore.free()
		game._shore = null
		game.free()


func _world() -> Node3D:
	var world := OpenWorld.new()
	world._save = SLOT
	world._file = _file(true)
	world._seed = 8
	return world


## Jamais entré dans l'arbre : ses morceaux se libèrent à la main.
func _drop_world(world: Node3D) -> void:
	for part: Variant in [world._den, world._life, world._sea, world.player, world._herds]:
		if part is Node:
			part.free()
	world.free()


## Une vie d'une version plus récente : rien ne l'ouvre, ne l'écrit ni ne la recommence. Une copie plus
## récente, à côté d'une partie qui se lit, va de côté et ne bloque rien.
func _ahead() -> void:
	var place := OpenDoor.beside(SLOT)
	var life := _life(9)
	life["version"] = OpenWorld.SAVE_VERSION + 1
	for format: int in [1, 2]:
		_lay(false, false)
		_lay_raw(place, format, life)
		var before := _all()
		_check("format %d ahead: told" % format, OpenDoor.is_newer(SLOT))
		_check("format %d ahead: no life" % format, OpenDoor.life(SLOT).is_empty())
		_check("format %d ahead: not written" % format, not OpenWorld.book(place).write(_life(3)))
		var over := OpenDoor.start_over(SLOT, {"age": "cell", "seed": "6"})
		_check("format %d ahead: not started over" % format, not over)
		_check("format %d ahead: not spoiled" % format, not OpenDoor.is_spoiled(SLOT))
		for name: String in before:
			_check(
				"format %d ahead: %s to the byte" % [format, name], _all().get(name) == before[name]
			)
		var world: Node3D = _world()
		world._open_record(place)
		_check("format %d ahead: the world says why" % format, world._held() == &"newer")
		_check("format %d ahead: and opens nothing" % format, world._record.is_empty())
		_drop_world(world)
	for end: String in [".bak", ".bak2"]:
		for again: bool in [false, true]:
			_lay(false, false)
			_put(OpenWorld.book(place), _life(2))
			_lay_raw(place + end, 2, life)
			var kept := FileAccess.get_file_as_bytes(place + end)
			if again:
				var over := OpenDoor.start_over(SLOT, {"age": "cell", "seed": "6"})
				_check("%s ahead: started over" % end, over and OpenDoor.life(SLOT).is_empty())
				_check("%s ahead: the new one opens" % end, not OpenDoor.is_newer(SLOT))
				var born := {"age": "cell", "seed": "6", "body": "Y29ycHM=", "cell": "Y2VsbHVsZQ=="}
				_check(
					"%s ahead: and leaves the water" % end, OpenDoor.settle(SLOT, born, "brine", {})
				)
			else:
				_check("%s ahead: the game writes" % end, OpenWorld.book(place).write(_life(3)))
				_check("%s ahead: and reads" % end, _day(OpenWorld.book(place)) == 3)
			_check("%s ahead: kept aside" % end, _all().values().has(kept))
	# La partie ne se lit plus, sa copie si, et la plus vieille est plus récente que ce jeu.
	_lay(false, false)
	for day: int in [2, 3]:
		_put(OpenWorld.book(place), _life(day))
	_lay_raw(place + ".bak2", 2, life)
	_halve(place)
	_check("only the copy reads", _day(OpenWorld.book(place)) == 2)
	_check("and the game still writes", OpenWorld.book(place).write(_life(4)))
	_check("and reads again", _day(OpenWorld.book(place)) == 4 and not OpenDoor.is_newer(SLOT))
	# Un en-tête abîmé n'est pas une version.
	_lay(false, false)
	var file := FileAccess.open(place, FileAccess.WRITE)
	file.store_string("propagule 1x%s\n{}" % "7".repeat(64))
	file.close()
	_check("a broken header is spoiled, not ahead", OpenDoor.is_spoiled(SLOT))
	_check("and not ahead", not OpenDoor.is_newer(SLOT))


func _lay_raw(path: String, format: int, data: Dictionary) -> void:
	var body := JSON.stringify(data)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("propagule %d %s\n%s" % [format, body.sha256_text(), body])
	file.close()


## Une version plus ancienne de la vie : la naissance reste.
func _versions() -> void:
	for version: int in [1, OpenWorld.SAVE_VERSION - 1]:
		_lay(false, false)
		var life := _life(7)
		life["version"] = version
		_put(OpenWorld.book(OpenDoor.beside(SLOT)), life)
		var found := OpenDoor.life(SLOT)
		_check("version %d: the birth" % version, found.get("born", "") == "corps")
		_check("version %d: its robe" % version, found.get("trame", {}).get("robe", 0) == 4)
		var held := func(key: String) -> bool: return found.has(key)
		var gone := not ["x_mm", "life", "day", "country"].any(held)
		_check("version %d: neither place nor needs" % version, gone)


## La planète a changé, ou pas, sous une vie de lignée et sous une vie sans lignée.
func _planets() -> void:
	# Celle d'aujourd'hui, celle que dit la vie (0 : elle n'en dit rien), et si c'est la même.
	for case: Array in [
		[7, 0, true], [7, 7, true], [8, 8, true], [8, 0, false], [8, 7, false], [7, 8, false]
	]:
		OpenWorld.planet_now = case[0]
		for bare: bool in [false, true]:
			var life := _life(7)
			if case[1] > 0:
				life["planet"] = case[1]
			_clean()
			if bare:
				_put(_file(true), life)
			else:
				_put(OpenWorld.book(OpenDoor.beside(SLOT)), life)
			var found := OpenWorld.kept(SLOT) if bare else OpenDoor.life(SLOT)
			var what := "planet %d, life of %d, bare %s" % [case[0], case[1], bare]
			var place := found.has("x_mm") and found.has("y_mm") and found.has("heading")
			_check("%s: its place" % what, place == case[2])
			_check("%s: no place at all" % what, case[2] or not found.has("x_mm"))
			_check("%s: says it moved" % what, found.has("moved") != case[2])
			var same: bool = found.get("life", "") == "AAAA" and found.get("day", 0) == 7
			_check("%s: its days, needs and body" % what, same and found.get("body", "") == "corps")
	_clean()
	OpenWorld.planet_now = 8
	var born := {"age": "cell", "seed": "5", "body": "Y29ycHM=", "cell": "Y2VsbHVsZQ=="}
	_check("born on planet 8", OpenDoor.settle(SLOT, born, "brine", {}))
	var fresh := OpenDoor.life(SLOT)
	_check("and at home there", fresh.get("planet", 0) == 8 and not fresh.has("moved"))
	OpenWorld.planet_now = OpenWorld.UNMARKED_PLANET


## La vie de cette planète est abîmée : sa copie, d'une autre, prend le relais sans sa place, et
## reste là après l'écriture.
func _planets_torn() -> void:
	OpenWorld.planet_now = 8
	for bare: bool in [false, true]:
		_clean()
		var mine := _file(true) if bare else OpenWorld.book(SLOT)
		for day in [1, 2]:
			var old := _life(day)
			old.merge({"id": "a", "planet": 6 + day}, true)
			_put(mine, old)
		var before := FileAccess.get_file_as_bytes(SLOT + ".bak")
		_halve(SLOT)
		var found := OpenWorld.kept(SLOT) if bare else OpenWorld.lineage_life(SLOT)
		var good: bool = found.get("day", 0) == 1 and found.get("moved", 0) == 7
		_check("torn, bare %s: the copy, without its place" % bare, good and not found.has("x_mm"))
		var world: Node3D = _world()
		world._seed = 5
		if bare:
			world._know(OpenWorld.kept(SLOT))
		else:
			world._open_record(SLOT)
		_check("torn, bare %s: a copy first" % bare, world._crowded)
		var told: Dictionary = world._marked("BBBB", {"x_mm": 3, "y_mm": 4, "heading": 0.0})
		var said: bool = world._keep(_life(3).merged(told, true))
		var now := OpenWorld.kept(SLOT) if bare else OpenWorld.lineage_life(SLOT)
		_check("torn, bare %s: it writes" % bare, said and now.get("x_mm", 0) == 3)
		_check("torn, bare %s: the copy is still there" % bare, _all().values().has(before))
		_drop_world(world)
	OpenWorld.planet_now = OpenWorld.UNMARKED_PLANET


## La première écriture sur la planète neuve, coupée partout : le fichier de l'ancienne et sa copie
## restent là, à l'octet.
func _planets_cut() -> void:
	OpenWorld.planet_now = 8
	for bare: bool in [false, true]:
		var world: Node3D = _world()
		# La graine et le numéro de cette vie : seule la planète la distingue.
		world._seed = 5
		for left: int in range(MOST_BOTH) + [1000]:
			_clean()
			var mine := _file(true) if bare else OpenWorld.book(SLOT)
			for day in [1, 2]:
				var old := _life(day)
				old["id"] = "a"
				_put(mine, old)
			var before := _all()
			if bare:
				world._know(OpenWorld.kept(SLOT))
			else:
				world._open_record(SLOT)
			_check("moved, bare %s: a copy first" % bare, world._crowded)
			# Posé par `_ready`, que seul le vrai monde joue : `world/planet_change_proof.gd`.
			world._moved = 7
			world._file = _cut(bare, left)
			world._file._ages = mine._ages
			var place := {"x_mm": 3, "y_mm": 4, "heading": 0.0}
			var told: Dictionary = world._marked("BBBB", place)
			var here: bool = told["planet"] == 8 and told.get("x_mm", 0) == 3
			_check("the new planet is told, and the place", here and not told.has("moved"))
			var closed: Dictionary = world._marked("", place)
			var stays: bool = closed["planet"] == 7 and not closed.has("x_mm")
			_check("a life that did not open stays there, without a place", stays)
			told.merge(_life(3), true)
			told["id"] = world._id
			var said: bool = world._keep(told)
			var there := _all().values()
			for name: String in before:
				var what := "moved, bare %s, cut at %d: %s" % [bare, left, name]
				_check(what, there.has(before[name]))
			var now := OpenWorld.kept(SLOT) if bare else OpenWorld.lineage_life(SLOT)
			var done: bool = now.get("day", 0) == 3 and now.has("x_mm") and not now.has("moved")
			_check("moved, bare %s, cut at %d: a yes is written" % [bare, left], done or not said)
			_check("moved, bare %s: whole, it is written" % bare, said or left < 1000)
		_drop_world(world)
	OpenWorld.planet_now = OpenWorld.UNMARKED_PLANET


func _empty() -> void:
	_clean()
	_check("nothing to read", _tier(false) == 0 and OpenDoor.life(SLOT).is_empty())
	_check("nothing to copy is no failure", _file(false).put_aside())
	_clean()


# --- Outils ---


func _game(tier: int, seed := 5) -> Dictionary:
	return {
		"age": "cell", "seed": str(seed), "site": "brine", "tier": tier, "note": "é".repeat(200)
	}


func _life(day: int) -> Dictionary:
	var life := {"age": "world", "version": OpenWorld.SAVE_VERSION, "seed": "5", "site": "brine"}
	life.merge({"cell": "cellule", "born": "corps", "body": "corps", "trame": {"robe": 4}})
	life.merge({"x_mm": 1, "y_mm": 2, "heading": 0.5, "life": "AAAA", "day": day})
	life["country"] = "CCCC"
	return life


## Écrit une vie comme le jeu : le monde d'un côté, les vies de l'autre.
func _put(file: SaveFile, life: Dictionary) -> bool:
	return file.write(OpenWorld.OpenSave.parted(life))


## Le jour de la partie que porte ce fichier.
func _day(file: SaveFile) -> int:
	return int(OpenWorld.OpenSave.joined(file.read()).get("day", 0))


func _file(bare: bool, end := "") -> SaveFile:
	var file := SaveFile.new(SLOT + end)
	file.bare = bare
	return file


func _cut(bare: bool, left: int) -> Cut:
	var file := Cut.new(SLOT)
	file.bare = bare
	file.hand.left = left
	return file


func _pair(left: int) -> Array[Cut]:
	var game := Cut.new(SLOT)
	var world := Cut.new(OpenDoor.beside(SLOT), [OpenWorld.AGE] as Array[String])
	game.hand.left = left
	world.hand = game.hand
	return [game, world]


func _aside_tier(end: String) -> int:
	return SaveFile.new(SLOT + end + SaveFile.ASIDE).read().get("tier", 0)


func _aside_day() -> int:
	return _day(OpenWorld.book(OpenDoor.beside(SLOT) + SaveFile.ASIDE))


func _plain(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()


## Tout ce que le dossier contient, à l'octet.
func _all() -> Dictionary:
	var found := {}
	for name: String in DirAccess.get_files_at(FOLDER):
		found[name] = FileAccess.get_file_as_bytes(FOLDER.path_join(name))
	return found


func _tier(bare: bool) -> int:
	return _file(bare).read().get("tier", 0)


## Les paliers de la partie et de ses deux copies ; 0 : absente ou illisible.
func _tiers(bare: bool) -> Array:
	return ["", ".bak", ".bak2"].map(
		func(end: String) -> int: return _file(bare)._parse(SLOT + end).get("tier", 0)
	)


## Une partie au palier 3, et ses copies aux paliers 2 et 1.
func _lay_three(bare: bool) -> void:
	_clean()
	for tier in [1, 2, 3]:
		_file(bare).write(_game(tier))


## Une partie au palier 2, et sa copie d'avant au palier 1.
func _lay(bare: bool, with_bak: bool) -> void:
	_clean()
	if with_bak:
		_file(bare).write(_game(1))
	_file(bare).write(_game(2))


func _clean() -> void:
	for name: String in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER.path_join(name))


func _halve(path: String) -> void:
	var bytes := FileAccess.get_file_as_bytes(path)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes.slice(0, bytes.size() / 2))
	file.close()


func _check(what: String, good: bool) -> void:
	_count += 1
	if not good:
		_bad += 1
		print("SAVE SAFETY: NO: %s" % what)
