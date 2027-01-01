extends SceneTree
## Preuve qu'une vie d'une autre planète s'ouvre bien ici, par le vrai monde et le vrai pont. La vie
## gardée est refaite : une autre planète, une place, un gîte et une plante vidée à des kilomètres.
## Le monde s'ouvre ensuite comme pour un joueur ; un pont qui ignore `moved` doit échouer.
##
##   godot --path godot --script res://world/planet_change_proof.gd -- --world=open --into=<dossier>
##
## Avec `--record=<fichier>`, la vie d'une lignée ; avec `--dead`, une vie morte sous une bête.
## `APPDATA` doit être un dossier d'essai où une vie a déjà été gardée. Rend `PLANET CHANGE: PASS`.

const OpenWorld := preload("res://world/open_world.gd")
const OpenLife := preload("res://world/open_life.gd")
const SCENE := "res://world/open_world.tscn"
## La vie refaite : jour, pas depuis l'aube (100 s), faim et soif (sur un million), plante vidée.
const DAY := 5
const CLOCK := 3000
const HUNGER := 700000
const THIRST := 650000
const PLANT := 5
## De combien sa place et son gîte s'éloignent vers l'est (mm).
const AWAY := 5000000
## À cette distance au plus du lieu de naissance, on y est (m) : un tronc peut décaler le corps.
const AT_HOME := 15.0
const PATIENCE := 220.0
## Champs de `country.rs`, puis de `wild/save.rs`.
const LAND := {"time": 2, "day": 3, "emptied": 4}
const KEYS := {
	"place": 3,
	"place_y": 4,
	"den": 5,
	"sheltered": 7,
	"resting": 8,
	"cause": 13,
	"killer": 14,
	"hunger": 20,
	"thirst": 21,
}
const BEAST := 10

var _bad: Array[String] = []
var _args := {}


func _initialize() -> void:
	_play.call_deferred()


func _play() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_args[parts[0]] = parts[1] if parts.size() > 1 else ""
	var path := str(_args.get("record", OpenWorld.SAVE))
	var file := OpenWorld.book(path) if _args.has("record") else OpenWorld.plain(path)
	var old := OpenWorld.OpenSave.joined(file.read())
	if _fields(str(old.get("country", ""))).is_empty():
		_end("no country of this version to move in " + path)
		return
	if str(old.get("life", "")).is_empty():
		_end("no life to move in " + path)
		return
	var den := _move_away(old)
	if not file.write(OpenWorld.OpenSave.parted(old)):
		_end("the forged life was not written")
		return
	var before := FileAccess.get_file_as_bytes(path)
	var world: Node3D = load(SCENE).instantiate()
	root.add_child(world)
	var since := Time.get_ticks_msec()
	while not world.is_open:
		if Time.get_ticks_msec() - since > PATIENCE * 1000.0:
			_end("the world did not open")
			return
		await process_frame
	await create_timer(1.5).timeout
	await _picture()
	_look(world, old, den)
	_check("it writes", world._write())
	_reread(path, before, world)
	_end("")


## Refait la vie de `old` ailleurs ; rend son gîte.
func _move_away(old: Dictionary) -> Vector2i:
	old["planet"] = OpenWorld.planet() - 1
	old["x_mm"] = int(old["x_mm"]) + AWAY
	old["day"] = DAY
	var around := _fields(str(old["country"]))
	var top: int = around.pop_front()[1]
	var changes := func(pair: Array) -> bool: return not LAND.values().has(pair[0])
	around = around.filter(changes)
	around.append_array([[LAND["time"], CLOCK], [LAND["day"], DAY]])
	around.append([LAND["emptied"], (DAY << 32) | PLANT])
	old["country"] = _sealed(top, around)
	var fields := _fields(str(old["life"]))
	var head: int = fields.pop_front()[1]
	var gone := ["sheltered", "resting", "cause", "killer", "hunger", "thirst"]
	var codes := gone.map(func(key: String) -> int: return KEYS[key])
	var den := Vector2i.ZERO
	var kept := []
	for pair: Array in fields:
		if codes.has(pair[0]):
			continue
		if pair[0] == KEYS["den"]:
			pair[1] += AWAY
			den.x = pair[1]
		elif pair[0] == KEYS["den"] + 1:
			den.y = pair[1]
		elif pair[0] == KEYS["place"]:
			pair[1] += AWAY
		kept.append(pair)
	kept.append_array([[KEYS["sheltered"], 1], [KEYS["resting"], 1]])
	kept.append_array([[KEYS["hunger"], HUNGER], [KEYS["thirst"], THIRST]])
	if _args.has("dead"):
		kept.append_array([[KEYS["cause"], BEAST], [KEYS["killer"], 7]])
	old["life"] = _sealed(head, kept)
	return den


func _look(world: Node3D, old: Dictionary, den: Vector2i) -> void:
	var life: Node3D = world._life
	if life._sim == null:
		_bad.append("the rule did not open")
		return
	var home: Vector2i = world.land.ground.source.call("home_mm", world._site)
	var here: Vector2i = world.place_mm()
	var far := Vector2(here - home).length() / 1000.0
	var known: Vector2i = life._sim.call("den")
	print("PLANET CHANGE: home %s, here %s, %.1f m from it" % [home, here, far])
	print("PLANET CHANGE: den %s, the new one %s, the old one %s" % [known, life._site["at"], den])
	_check("at the birthplace", far <= AT_HOME)
	_check("the old place is far", absi(int(old["x_mm"]) - home.x) > AWAY / 2)
	_check("the rule knows the new den", known == life._site["at"] and known != den)
	_check("the same day", life._sim.call("day") == DAY)
	var now: Dictionary = life._sim.call("state")
	print("PLANET CHANGE: %s" % now)
	_check("the same hour", absf(now["hour"] - CLOCK / 11700.0) < 0.05)
	_check("the same hunger", absf(now["hunger"] - HUNGER / 1000000.0) < 0.04)
	_check("the same thirst", absf(now["thirst"] - THIRST / 1000000.0) < 0.04)
	_check("awake", not now["resting"])
	_check("dead or alive as before", now["over"] == _args.has("dead"))
	_check("a respite", now["respite"] > 15.0)
	_check("no killer from the old planet", now["killer"] == -1)
	_check("the player is told", _is_told(world))


## La phrase est à l'écran, dans la bulle ou sous le voile.
func _is_told(world: Node3D) -> bool:
	for node in world.find_children("*", "Label", true, false):
		if node.is_visible_in_tree() and OpenLife.MOVED in node.text:
			return true
	return false


func _reread(path: String, before: PackedByteArray, world: Node3D) -> void:
	var file := OpenWorld.book(path) if _args.has("record") else OpenWorld.plain(path)
	var now := OpenWorld.OpenSave.joined(file.read())
	var marked: bool = int(now.get("planet", 0)) == OpenWorld.planet() and not now.has("moved")
	_check("the save says this planet", marked)
	var at := Vector2i(int(now.get("x_mm", 0)), int(now.get("y_mm", 0)))
	_check("the save says this place", Vector2(at - world.place_mm()).length() < 5000.0)
	var emptied := func(pair: Array) -> bool:
		return pair[0] == LAND["emptied"] and pair[1] & 0xFFFFFFFF == PLANT
	_check("the plants are whole", not _fields(str(now.get("country", ""))).any(emptied))
	var aside := false
	for name: String in DirAccess.get_files_at(path.get_base_dir()):
		if name.begins_with(path.get_file() + ".ancienne"):
			var there := FileAccess.get_file_as_bytes(path.get_base_dir().path_join(name))
			aside = aside or there == before
	_check("the old life is aside, byte for byte", aside)


# --- Les octets d'une vie (`wild/save.rs`) ---


## `[[0, en-tête], [champ, valeur], ...]`, sans la somme.
static func _fields(life: String) -> Array:
	var bytes := Marshalls.base64_to_raw(life)
	if bytes.size() < 16:
		return []
	var out := [[0, bytes.decode_s64(0)]]
	for at in range(8, bytes.size() - 8, 16):
		out.append([bytes.decode_s64(at), bytes.decode_s64(at + 8)])
	return out


static func _sealed(head: int, fields: Array) -> String:
	var bytes := PackedByteArray()
	bytes.resize(16 + fields.size() * 16)
	bytes.encode_s64(0, head)
	for k in fields.size():
		bytes.encode_s64(8 + k * 16, fields[k][0])
		bytes.encode_s64(16 + k * 16, fields[k][1])
	# FNV-1a sur 64 bits (`shore::checksum`) ; le produit déborde comme en Rust.
	var sum := -0x340D631B7BDDDCDB
	for k in bytes.size() - 8:
		sum = (sum ^ bytes[k]) * 0x100000001B3
	bytes.encode_s64(bytes.size() - 8, sum)
	return Marshalls.raw_to_base64(bytes)


# --- Outils ---


func _picture() -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var kind := "lignee" if _args.has("record") else ("morte" if _args.has("dead") else "vie")
	var to := str(_args.get("into", "user://")).path_join("planete-%s.png" % kind)
	root.get_texture().get_image().save_png(to)


func _check(what: String, good: bool) -> void:
	print("PLANET CHANGE: %s: %s" % [what, "yes" if good else "NO"])
	if not good:
		_bad.append(what)


func _end(trouble: String) -> void:
	if not trouble.is_empty():
		_bad.append(trouble)
	print("PLANET CHANGE: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	quit()
