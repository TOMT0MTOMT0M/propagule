extends SceneTree
## Preuve qu'une partie garde ses espèces (spec 018, E7-1c ; `docs/systemes/especes-du-monde.md`).
## `APPDATA` doit être un dossier d'essai.
##
##   godot --headless --path godot --script res://world/species_kept_proof.gd
##
## Sans fenêtre : les vraies fonctions du monde ouvert et des troupeaux, le vrai pont, un vrai
## fichier, de vrais corps ; ni paysage, ni vie, ni joueur qui marche. Rend `SPECIES KEPT: PASS`.
##
##   godot --path godot --script res://world/species_kept_proof.gd -- --real --out=<dossier>
##
## Dans une petite fenêtre : le vrai monde ouvert, quitté et rouvert, sur la partie sans lignée.
##
## Une bête n'est tenue pour relue que si elle porte une robe écrite à la main dans sa fiche,
## qu'aucun tirage ne rend. `--unread` y change aussi la graine demandée : la fiche ne sert plus, et
## la preuve doit rendre `FAIL`.
##
## Seule ligne `ERROR:` attendue : « cannot write », pendant l'essai d'une copie impossible.

const SaveFile := preload("res://game/save_file.gd")
const LIFE := "user://essai-especes.sav.monde"
const PLAIN := "user://essai-especes.sav"
const SCENE := "res://world/open_world.tscn"
## Écrit par cette preuve : la partie de ce dossier est à elle.
const MARK := "user://essai-especes"
const SITE := "meltwater_pool"
const SEED := 1
## Le corps du joueur d'essai (`open_world.gd`), et un autre.
const HERO := 4
const OTHER := 3
## Espèces prises pour vivre dans la première séance, puis dans la seconde.
const MET := [0, 3, 7]
const MET_LATER := 11
const PATIENCE := 120.0
const DYE := [12, 200, 31]
## Places dans le livre et dans la fiche (`sheet/book.rs`, `sheet.rs`).
const HEAD := 41
const ASKED := 16
const BASE := 69
const STATURE := 104
const BREED := 105
const MASS := 112
const RECIPE := 145
const SPRAWLED := 13
const SPIDER := 29


## Un disque où aucune copie ne réussit, tant que `stuck`.
class Stuck:
	extends SaveFile
	var stuck := true

	func _copy(from: String, to: String) -> bool:
		return not stuck and super(from, to)


var _bad: Array[String] = []
var _args := {}
var _world: GDScript
var _herds: GDScript
var _land: Node3D
## Le corps du joueur d'aujourd'hui, par numéro.
var _heroes := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_args[parts[0]] = parts[1] if parts.size() > 1 else ""
	# Chargés à l'exécution : un `--script` se compile avant les classes du projet.
	_world = load("res://world/open_world.gd")
	_herds = load("res://world/open_herds.gd")
	if _args.has("real"):
		await _play_for_real()
	else:
		await _play_blind()
	print("SPECIES KEPT: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	quit()


# --- Sans fenêtre : ce que fait `open_world.gd`, sans le paysage ---


func _play_blind() -> void:
	for path: String in [LIFE, PLAIN]:
		_wipe(path)
	var ground: Object = ClassDB.instantiate("WorldGround")
	ground.call("configure", SEED)
	while not ground.call("is_ready"):
		await process_frame
	var open_land: GDScript = load("res://world/open_land.gd")
	_land = open_land.new()
	_land.ground = open_land.OpenGround.new()
	_land.ground.source = ground
	for kind: int in [HERO, OTHER]:
		var hero: Node3D = load("res://locomotion/creature.gd").new()
		hero.grow(CreatureBody.sample(kind), _looks().walker(kind))
		while not hero.is_grown():
			await process_frame
		root.add_child(hero)
		hero.setup(Vector2.ZERO, 0.0)
		_heroes[kind] = hero
	for path: String in [LIFE, PLAIN]:
		await _live_twice(path)
	_tempers()
	await _spider()
	_spoil()
	_wear_out()
	_bad_country()
	_newer()
	_no_copy()
	_without_beasts()
	for hero: Node in _heroes.values():
		hero.free()
	# Les mondes et leurs corps ne sont jamais entrés dans l'arbre : personne ne les libère.
	for id: int in Node.get_orphan_node_ids():
		var node := instance_from_id(id) as Node
		if node != null and node.get_parent() == null:
			node.free()


func _looks() -> GDScript:
	return load("res://creature/scripts/skin_presets.gd")


func _file(path: String) -> RefCounted:
	return _world.plain(path) if path in [PLAIN, _world.SAVE] else _world.book(path)


func _put(path: String, life: Dictionary) -> bool:
	return _file(path).write(_world.OpenSave.parted(life))


func _read(path: String) -> Dictionary:
	return _world.lineage_life(path) if path == LIFE else _world.kept(path)


## Ouvre la partie de ce fichier. `hero` : le corps du joueur aujourd'hui ; `build` : ce que la Trame
## lui a donné, allure comprise.
func _begin(
	path: String, hero := HERO, herds := true, file: RefCounted = null, build := {}
) -> Node3D:
	var world: Node3D = _world.new()
	world._save = path
	world._file = file if file != null else _file(path)
	world._seed = SEED
	world._open_country(_read(path))
	if herds:
		world._site = SITE
		world.land = _land
		world.player.free()
		world.player = _heroes[hero]
		world.build = build
		world._open_herds(CreatureBody.sample(hero))
		_check("a fauna", world._herds._sim != null)
	return world


## L'allure de la vie (`build`) arrive aux règles des bêtes par la vraie ouverture ; sans lignée, sans
## la clé ou hors de 0 à 2, c'est Vive. Le bloc des espèces n'en dépend pas : une partie se rouvre
## à une autre allure avec les mêmes bêtes.
func _tempers() -> void:
	var block := ""
	for told: Array in [
		[{}, 1],
		[{"senses": {}}, 1],
		[{"temper": 0}, 0],
		[{"temper": 1}, 1],
		[{"temper": 2}, 2],
		[{"temper": 7}, 1],
		[{"temper": -1}, 1],
	]:
		var world := _begin(LIFE, HERO, true, null, told[0])
		var got: int = world._herds._sim.call("temper")
		print("TEMPER: %s opens the herds at %d" % [told[0], got])
		_check("temper %s" % [told[0]], got == told[1])
		_check("temper %s: read again" % [told[0]], world._herds.recalled() == _herds.READ)
		block = world._herds.kept() if block.is_empty() else block
		_check("temper %s: the same block" % [told[0]], world._herds.kept() == block)


func _grow(world: Node3D, numbers: Array) -> void:
	for number: int in numbers:
		world._herds._grow_kind(number)
		var kind: RefCounted = world._herds._kinds[number]
		var since := Time.get_ticks_msec()
		while kind.first != null and not kind.first.is_grown():
			if Time.get_ticks_msec() - since > PATIENCE * 1000.0:
				_check("species %d grows" % number, false)
				return
			await process_frame


## Ce que `_write` ajoute à la place et à la vie, qui demandent le paysage.
func _write(world: Node3D, path: String) -> bool:
	var told := _read(path)
	if told.is_empty():
		told = {"version": _world.SAVE_VERSION, "seed": SEED, "site": SITE, "life": "dmll"}
		told["planet"] = _world.planet()
		if path == LIFE:
			var body := Marshalls.raw_to_base64(CreatureBody.sample(HERO))
			told.merge({"age": _world.AGE, "cell": "Y2VsbA==", "trame": {}})
			told.merge({"born": body, "body": body})
	return world._keep(world._kept.told(told, false, world._herds.kept()))


## Une partie d'avant, sans le bloc ; puis jouée, gardée, rouverte, regardée, gardée encore.
func _live_twice(path: String) -> void:
	var what := "a lineage" if path == LIFE else "a life without lineage"
	var before := _begin(path)
	before._herds._sim = null
	_check("%s: a save without species" % what, _write(before, path) and not _has(path))

	var first := _begin(path)
	_check("%s: nothing to read again" % what, first._herds.recalled() == _herds.NOTHING)
	# Le menu de debug regarde un corps : la partie ne le garde pas.
	var bare: String = first._herds.kept()
	first._herds._sim.call("body", 1)
	_check("%s: a look keeps nothing" % what, first._herds.kept() == bare)
	await _grow(first, MET)
	_check("%s: drawn" % what, _origins(first, MET) == [_herds.DRAWN])
	_check("%s: written" % what, _write(first, path) and _has(path))
	var block := str(_read(path)["species"])
	print("SPECIES KEPT: %d species in %d characters" % [MET.size(), block.length()])

	# Le joueur a changé de corps : la référence figée tient quand même, et la peau aussi.
	var again := _begin(path, OTHER)
	await _grow(again, MET)
	_check("%s: read again" % what, _origins(again, MET) == [_herds.KEPT])
	for number: int in MET:
		var was: RefCounted = first._herds._kinds[number]
		var now: RefCounted = again._herds._kinds[number]
		var same := var_to_bytes(was.entry) == var_to_bytes(now.entry)
		_check("%s: species %d is the same" % [what, number], same and not now.entry.is_empty())
		_check("%s: its skin too" % what, var_to_bytes(was.look) == var_to_bytes(now.look))
		_check("%s: its body too" % what, _shape(was.first) == _shape(now.first))
	_check("%s: the block did not move" % what, again._herds.kept() == block)

	_check("%s: dyed sheets written" % what, _dye(path))
	block = str(_read(path)["species"])
	var dyed := _begin(path)
	await _grow(dyed, MET)
	_see_dye(what, dyed, MET, first)
	_check("%s: the dyed block did not move" % what, dyed._herds.kept() == block)
	await _grow(dyed, [MET_LATER])
	_check("%s: one more" % what, _write(dyed, path) and str(_read(path)["species"]) != block)
	_check("%s: the life around it stays" % what, _read(path)["life"] == "dmll")


## Les os et ce que le corps sait faire.
func _shape(body: Node3D) -> PackedByteArray:
	var bones := []
	for bone: RefCounted in body.plan.bones:
		bones.append([bone.head, bone.tail])
	return var_to_bytes([bones, body.body.capabilities()])


## Un arthropode, fermé au tirage : il ne peut venir que de sa fiche, et son corps pousse.
func _spider() -> void:
	var good := _read(LIFE)
	var forged := good.duplicate()
	forged["species"] = _with_spider(good["species"], MET[0])
	_check("a spider: written", _file(LIFE).write(forged))
	var world := _begin(LIFE)
	await _grow(world, [MET[0]])
	var kind: RefCounted = world._herds._kinds[MET[0]]
	_check("a spider: read again", _origins(world, [MET[0]]) == [_herds.KEPT])
	_check("a spider: eight legs", int(kind.entry["legs"]) == 8)
	_check("a spider: its body stands", kind.first != null and kind.first.is_grown())
	_check("a spider: put back", _file(LIFE).write(good))


func _spoil() -> void:
	var good := _read(LIFE)
	var bytes := Marshalls.base64_to_raw(good["species"])
	var turned := bytes.duplicate()
	turned[80] ^= 4
	var cases := {
		"truncated": Marshalls.raw_to_base64(bytes.slice(0, bytes.size() / 2)),
		"turned": Marshalls.raw_to_base64(turned),
		"alien": Marshalls.raw_to_base64("not a block at all".to_utf8_buffer()),
		"not base64": "ceci n'est pas du base64 !",
	}
	for title: String in cases:
		var bad := good.duplicate()
		bad["species"] = cases[title]
		_check("%s: forged" % title, _file(LIFE).write(bad))
		var world := _begin(LIFE)
		_check("%s: seen" % title, world._herds.recalled() == _herds.DAMAGED)
		world._herds._grow_kind(MET[0])
		var alive: bool = not world._herds._kinds[MET[0]].entry.is_empty()
		_check("%s: the beasts are drawn again" % title, alive)
		_check("%s: the life writes" % title, _write(world, LIFE))
		_check("%s: the life is whole" % title, _read(LIFE)["life"] == good["life"])
		_check("%s: a new block" % title, _begin(LIFE)._herds.recalled() == _herds.READ)
		_check("%s: the bad one is aside" % title, _is_aside(".abimee", bad["species"]))
	_check("put back", _file(LIFE).write(good))


## Une seule fiche abîmée dans un bloc sain : copiée à côté, puis remplacée ; les autres restent.
func _wear_out() -> void:
	var good := _read(LIFE)
	var worn := good.duplicate()
	var cut := func(number: int, sheet: PackedByteArray) -> PackedByteArray:
		return sheet.slice(0, 90) if number == MET[0] else sheet
	worn["species"] = _rewrite(good["species"], cut)
	_check("worn: forged", _file(LIFE).write(worn))
	var world := _begin(LIFE)
	var seen: bool = world._herds.recalled() == _herds.WORN
	_check("worn: named", seen and Array(world._herds.worn()) == [MET[0]])
	for number: int in [MET[0], MET[1]]:
		world._herds._grow_kind(number)
	_check("worn: replaced", _origins(world, [MET[0]]) == [_herds.REPLACED])
	_check("worn: the others stay", _origins(world, [MET[1]]) == [_herds.KEPT])
	_check("worn: the life writes", _write(world, LIFE))
	_check("worn: the old block is aside", _is_aside(".abimee", worn["species"]))
	_check("worn: sound again", _begin(LIFE)._herds.recalled() == _herds.READ)
	_check("worn: put back", _file(LIFE).write(good))


## Le pays ne se lit plus : la vie reste entière, le jour aussi, et rien d'avant ne se perd.
func _bad_country() -> void:
	var good := _read(LIFE)
	var one: RefCounted = ClassDB.instantiate("CountrySim")
	one.call("open", SEED, PackedByteArray(), 9, false)
	var bytes: PackedByteArray = one.call("save")
	bytes[20] ^= 4
	var bad := good.merged({"country": Marshalls.raw_to_base64(bytes), "day": 9}, true)
	_check("country: forged", _put(LIFE, bad.merged({"day": 8}, true)) and _put(LIFE, bad))
	var spare := FileAccess.get_file_as_bytes(LIFE + ".bak")
	var world := _begin(LIFE)
	_check("country: a new one, the same day", world.country.call("day") == 9)
	_check("country: the bad one is aside", _is_aside(".abimee", bad["country"]))
	_check("country: .bak has not moved", FileAccess.get_file_as_bytes(LIFE + ".bak") == spare)
	var told: Dictionary = world._kept.told(_read(LIFE), true, world._herds.kept())
	var again: bool = world._keep(told) and world._keep(told.merged({"day": 10}, true))
	_check("country: the life writes", again)
	var kept := false
	for name in _beside(LIFE):
		kept = kept or (".abimee" in name and FileAccess.get_file_as_bytes(name) == spare)
	_check("country: the .bak of before is aside too", kept)
	var now := _read(LIFE)
	var whole: bool = now["life"] == good["life"] and now["body"] == good["body"]
	_check("country: the life is whole", whole)
	var next := _begin(LIFE)
	_check("country: sound again", next.country.call("day") == 9 and not next._crowded)
	_check("country: put back", _put(LIFE, good))


## D'un jeu plus récent : la partie s'ouvre, et le bloc ressort à l'octet près.
func _newer() -> void:
	var good := _read(LIFE)
	var bytes := Marshalls.base64_to_raw(good["species"])
	bytes.encode_u16(4, bytes.decode_u16(4) + 1)
	var newer := good.duplicate()
	newer["species"] = Marshalls.raw_to_base64(_sealed(bytes.slice(0, bytes.size() - 8)))
	_check("newer: forged", _file(LIFE).write(newer))
	var world := _begin(LIFE)
	_check("newer: seen", world._herds.recalled() == _herds.NEWER)
	world._herds._grow_kind(MET[0])
	_check("newer: the beasts live", not world._herds._kinds[MET[0]].entry.is_empty())
	_check("newer: the life writes", _write(world, LIFE))
	_check("newer: the block is untouched", _read(LIFE)["species"] == newer["species"])
	_check("newer: put back", _file(LIFE).write(good))


## Un bloc illisible, et aucune copie possible : rien ne s'écrit par-dessus. La copie redevenue
## possible, la partie s'écrit, et le bloc est à côté.
func _no_copy() -> void:
	var good := _read(LIFE)
	var bad := good.duplicate()
	bad["species"] = Marshalls.raw_to_base64("no copy of this one".to_utf8_buffer())
	_check("no copy: forged", _file(LIFE).write(bad))
	var before := FileAccess.get_file_as_bytes(LIFE)
	var file := Stuck.new(LIFE, [_world.AGE] as Array[String])
	var world := _begin(LIFE, HERO, true, file)
	world._herds._grow_kind(MET[0])
	_check("no copy: the life refuses to write", not _write(world, LIFE))
	_check("no copy: the block is still there", FileAccess.get_file_as_bytes(LIFE) == before)
	file.stuck = false
	_check("no copy: then it writes", _write(world, LIFE))
	_check("no copy: the block is aside", _is_aside(".ancienne", bad["species"]))
	_check("no copy: put back", _file(LIFE).write(good))


## `--no-herds`, ou un pont sans troupeaux : le bloc ne se perd pas.
func _without_beasts() -> void:
	var was := str(_read(PLAIN)["species"])
	var world := _begin(PLAIN, HERO, false)
	_check("no herds: the block stays", _write(world, PLAIN) and _read(PLAIN)["species"] == was)


# --- Dans une petite fenêtre : le vrai monde, ouvert et quitté comme par un joueur ---


func _play_for_real() -> void:
	var path: String = _world.SAVE
	if not _beside(path).is_empty() and not FileAccess.file_exists(MARK):
		_check("this folder holds the life of a player, nothing was touched", false)
		return
	FileAccess.open(MARK, FileAccess.WRITE).close()
	_wipe(path)
	var first := await _enter()
	if first == null:
		return
	var met: Array = await _met(first)
	_check("real: beasts were met", not met.is_empty())
	_check("real: drawn", _origins(first, met) == [_herds.DRAWN])
	await _leave()
	_check("real: leaving wrote the species", _has(path))
	if met.is_empty() or not _has(path):
		return

	_check("real: dyed sheets written", _dye(path))
	var saved := _read(path)
	saved["species"] = _with_spider(saved["species"], met[0])
	_check("real: a spider written", _file(path).write(saved))
	var again := await _enter()
	if again == null:
		return
	_check("real: the block was read", again._herds.recalled() == _herds.READ)
	# Le joueur est revenu à sa place : les mêmes groupes, et l'araignée devant lui.
	var ahead := Vector2(sin(again.player.motor.heading), cos(again.player.motor.heading))
	var spot: Vector2i = again._herds._to_world(again.player.motor.position + ahead * 9.0)
	_check("real: a group ahead", again._herds._sim.call("summon", met[0], spot, 3))
	again._herds.at_once = PATIENCE
	await _until(func() -> bool: return _placed(again, met[0]) != null, PATIENCE)
	var beast: Node3D = _placed(again, met[0])
	_check("real: the spider stands in the world", beast != null)
	_see_dye("real", again, [met[0]])
	var kind: RefCounted = again._herds._kinds.get(met[0])
	_check("real: eight legs", kind != null and int(kind.entry["legs"]) == 8)
	if beast != null:
		await _picture(again, beast)
	await _leave()
	# Le livre a pu gagner une espèce croisée depuis ; cette fiche-là n'a pas bougé d'un octet.
	var was := _sheets(saved["species"])
	_check("real: leaving kept its sheet", _sheets(_read(path)["species"])[met[0]] == was[met[0]])
	await _bad_life(path)


## Une vie illisible et aucune copie possible, dans le vrai `open_life.gd`.
func _bad_life(path: String) -> void:
	var bad := _read(path)
	bad["life"] = Marshalls.raw_to_base64("not a life at all, but long enough".to_utf8_buffer())
	_check("bad life: forged", _file(path).write(bad))
	var file := Stuck.new(path)
	file.bare = true
	var world := await _enter(file)
	if world == null:
		return
	var before := FileAccess.get_file_as_bytes(path)
	_check("bad life: refuses to write", not world._write())
	_check("bad life: still there", FileAccess.get_file_as_bytes(path) == before)
	file.stuck = false
	_check("bad life: then it writes", world._write())
	_check("bad life: it is aside", _is_aside(".ancienne", bad["life"], path))
	await _leave()


func _enter(file: RefCounted = null) -> Node3D:
	_world.launch = {"seed": SEED, "site": SITE, "quality": "0", "no-music": ""}
	change_scene_to_file(SCENE)
	await _until(func() -> bool: return current_scene != null, 10.0)
	if file != null:
		current_scene._file = file
	await _until(func() -> bool: return current_scene.is_open, PATIENCE * 2.0)
	var there: bool = current_scene.is_open and current_scene._herds._sim != null
	_check("real: the world opened", there)
	return current_scene if there else null


func _leave() -> void:
	unload_current_scene()
	for i in 3:
		await process_frame


## Les espèces que le monde a bâties de lui-même autour de la naissance, une fois prêtes.
func _met(world: Node3D) -> Array:
	var ready := func() -> bool:
		var kinds: Array = world._herds._kinds.values()
		return kinds.any(func(kind: RefCounted) -> bool: return kind.ready)
	await _until(ready, PATIENCE)
	var all: Array = world._herds._kinds.keys()
	return all.filter(func(k: int) -> bool: return world._herds._kinds[k].ready)


func _placed(world: Node3D, species: int) -> Node3D:
	for beast: RefCounted in world._herds._beasts.values():
		if beast.placed and not beast.unseen and int(beast.told.get("species", -1)) == species:
			return beast.body
	return null


func _picture(world: Node3D, beast: Node3D) -> void:
	var way: Vector2 = beast.motor.position - world.player.motor.position
	world._camera.face(atan2(way.x, way.y))
	await create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	var to := str(_args.get("out", "user://")).path_join("araignee-gardee.png")
	root.get_texture().get_image().save_png(to)
	print("SPECIES KEPT: image %s, beast %.1f m away" % [to, way.length()])


func _until(done: Callable, patience: float) -> void:
	var since := Time.get_ticks_msec()
	while not done.call() and Time.get_ticks_msec() - since < patience * 1000.0:
		await process_frame


# --- Écrire dans une fiche ---


## Récrit chaque fiche d'un bloc par `change(numéro, octets)`, longueurs et somme refaites.
func _rewrite(block: String, change: Callable) -> String:
	var bytes := Marshalls.base64_to_raw(block)
	var out := bytes.slice(0, HEAD)
	var at := HEAD
	while at < bytes.size() - 8:
		var length := bytes.decode_u32(at + 4)
		var sheet: PackedByteArray = change.call(
			bytes.decode_u32(at), bytes.slice(at + 8, at + 8 + length)
		)
		var title := bytes.slice(at, at + 8)
		title.encode_u32(4, sheet.size())
		out.append_array(title)
		out.append_array(sheet)
		at += 8 + length
	return Marshalls.raw_to_base64(_sealed(out))


## Les octets de chaque fiche d'un bloc, par numéro.
func _sheets(block: String) -> Dictionary:
	var out := {}
	var note := func(number: int, sheet: PackedByteArray) -> PackedByteArray:
		out[number] = sheet
		return sheet
	_rewrite(block, note)
	return out


## Ajoute la somme du livre : FNV-1a sur 64 bits, dont le produit déborde comme en Rust.
func _sealed(bytes: PackedByteArray) -> PackedByteArray:
	var sum := -0x340D631B7BDDDCDB
	for byte in bytes:
		sum = (sum ^ byte) * 0x100000001B3
	var out := bytes.duplicate()
	out.resize(bytes.size() + 8)
	out.encode_s64(bytes.size(), sum)
	return out


## Teint le fond de la robe de toutes les fiches gardées dans ce fichier.
func _dye(path: String) -> bool:
	var life := _read(path)
	var dye := func(_number: int, sheet: PackedByteArray) -> PackedByteArray:
		for k in 3:
			sheet[BASE + k] = DYE[k]
		if _args.has("unread"):
			sheet[ASKED] ^= 1
		return sheet
	life["species"] = _rewrite(life["species"], dye)
	return _put(path, life)


func _see_dye(what: String, world: Node3D, numbers: Array, before: Node3D = null) -> void:
	_check("%s: from its sheet" % what, _origins(world, numbers) == [_herds.KEPT])
	for number: int in numbers:
		var kind: RefCounted = world._herds._kinds.get(number)
		var worn: bool = kind != null and Array(kind.entry["hide"]["base"]) == DYE
		_check("%s: species %d wears the dye" % [what, number], worn)
		if before != null:
			var was: Color = before._herds._kinds[number].look["skin"]["color_base"]
			_check("%s: on its skin" % what, kind.look["skin"]["color_base"] != was)


## Met une araignée dans la fiche de cette espèce.
func _with_spider(block: String, species: int) -> String:
	var traits := {"size": 10, "speed": 20, "defence": 20, "tempo": 10, "flesh": 40, "light": 50}
	var climate := {"habitat": 5, "fat": 1, "fur": 1, "limbs": 1}
	var born := CreatureBody.sample(HERO)
	var made: Dictionary = FaunaSim.species_of("spider", 1, traits, climate, -1, born)
	_check("a spider to keep", not made.is_empty())
	var wear := func(number: int, sheet: PackedByteArray) -> PackedByteArray:
		if number != species:
			return sheet
		var recipe: PackedByteArray = made["recipe"]
		var out := sheet.slice(0, RECIPE + 2)
		out[STATURE] = SPRAWLED
		out[BREED] = SPIDER
		out.encode_s64(MASS, int(made["mass_g"]))
		out.encode_u16(RECIPE, recipe.size())
		out.append_array(recipe)
		return out
	return _rewrite(block, wear)


# --- Outils ---


func _origins(world: Node3D, numbers: Array) -> Array:
	var out := []
	for number: int in numbers:
		var origin: int = world._herds._sim.call("origin", number)
		if not origin in out:
			out.append(origin)
	return out


func _has(path: String) -> bool:
	return not str(_read(path).get("species", "")).is_empty()


func _is_aside(suffix: String, words: String, path := LIFE) -> bool:
	for name: String in _beside(path):
		if suffix in name and words in FileAccess.get_file_as_string(name):
			return true
	return false


func _beside(path: String) -> Array[String]:
	var out: Array[String] = []
	for name: String in DirAccess.get_files_at(path.get_base_dir()):
		if name.begins_with(path.get_file()) and (path == LIFE or not ".monde" in name):
			out.append(path.get_base_dir().path_join(name))
	return out


## Les restes de l'essai d'avant.
func _wipe(path: String) -> void:
	for name: String in _beside(path):
		DirAccess.remove_absolute(name)


func _check(what: String, good: bool) -> void:
	print("SPECIES KEPT: %s: %s" % [what, "yes" if good else "NO"])
	if not good:
		_bad.append(what)
