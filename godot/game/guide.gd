extends Node
## Le guide : lit les événements et l'état de la partie, choisit une ligne de `guide_lines.gd`.
##
## Deux sources : les moments (un événement, à dire dans la seconde ou jamais) et les états (dits
## tant qu'ils durent). Une ligne plus importante remplace l'autre sur le champ, et toute ligne
## dont l'état cesse est retirée. Mort et choix d'ébauche font taire le reste.
##
## `--guide-log=<fichier>` : journal horodaté de ce qui s'affiche.

signal spoke(words: String, danger: bool)

const Bindings := preload("res://ui/bindings.gd")
const Lines := preload("res://game/guide_lines.gd")
const World := preload("res://game/game_world.gd")
const SETTINGS := "user://settings.cfg"
const SECONDS := 3.2
## Passé ce délai, un moment est périmé : on ne le dit plus.
const PATIENCE := 0.9
## Silence avant un conseil ou un commentaire.
const PAUSE := 1.0
## Temps de lecture avant qu'un moment de même rang prenne la place.
const READ := 1.6
## Gestes après lesquels un conseil est acquis.
const LEARNED := 3
## Seuils d'affichage, pas des règles.
const LOW_ENERGY := 0.2
const ENERGY_BACK := 0.3
const NEAR_TIER := 0.85
const CLOSE := 0.75
const FAR := 0.4
const FULL_GUT := 0.9
const BURST_HINT := 25.0
## Portée d'une proie « à prendre », en rayons du joueur.
const PREY_REACH := 6.0
## Marge gardée par ce qui est déjà en vue : pas de clignotement au bord.
const EDGE := 1.15
const RISE := 3
const LONG: Array[int] = [12, 25, 50]

var enabled := true:
	set(value):
		if value == enabled:
			return
		enabled = value
		if not value:
			_queue.clear()
			_hush("guide coupé")
		_save()

var _world: World
var _veiled := false
var _pad := false
var _clock := 0.0
var _queue: Array[Dictionary] = []
var _current := {}
var _since := PAUSE
var _said_at := {}
var _times := {}
var _done := {}
var _picked := {}
var _facts := {}
var _fact_since := {}
var _last := {}
var _sisters := {}
var _near := false
var _hungry := false
## Renaissance à saluer quand le voile de mort sera levé : `&""`, ou l'identifiant de la ligne.
var _birth := ""
var _died := false
var _rng := RandomNumberGenerator.new()
var _log: FileAccess


func _init() -> void:
	var settings := ConfigFile.new()
	if settings.load(SETTINGS) == OK:
		enabled = settings.get_value("guide", "enabled", true)


func _ready() -> void:
	_rng.randomize()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--guide-log="):
			var path := argument.trim_prefix("--guide-log=")
			DirAccess.make_dir_recursive_absolute(path.get_base_dir())
			_log = FileAccess.open(path, FileAccess.WRITE)


## Le périphérique qui parle en dernier nomme les touches.
func _input(event: InputEvent) -> void:
	var pad := _pad
	if event is InputEventJoypadButton:
		pad = true
	elif event is InputEventJoypadMotion:
		pad = pad or absf(event.axis_value) > 0.5
	elif event is InputEventKey or event is InputEventMouseButton:
		pad = false
	if pad != _pad:
		_pad = pad
		if not _current.is_empty() and _current["raw"].contains("{"):
			_emit()


## Une fois par image ; `veiled` : l'écran de mort est encore là.
func watch(world: World, veiled: bool) -> void:
	_world = world
	_veiled = veiled


## Propose une ligne. Elle n'est dite que si son tour vient à temps.
func say(id: String, values := {}) -> void:
	var line: Dictionary = Lines.LINES[id]
	if not enabled or _times.get(id, 0) >= line.get("times", 1 << 30):
		return
	var done: int = _done.get(line.get("learned", ""), 0)
	var tip: bool = line.has("tips") and done < LEARNED
	if not tip and not line.has("texts"):
		return
	var gap: float = line.get("gap", 6.0)
	if line.has("tips") or line.has("learned"):
		gap *= pow(2.0, mini(done, LEARNED))
	if _clock - _said_at.get(id, -INF) < gap:
		return
	if (
		_current.get("id", "") == id
		or _queue.any(func(e: Dictionary) -> bool: return e["id"] == id)
	):
		return
	_queue.append({"id": id, "values": values, "tip": tip, "rank": line["rank"], "born": _clock})


func hear(event: Dictionary) -> void:
	if event["type"] != World.ATE:
		_note("événement %d" % event["type"])
	match event["type"]:
		World.ATE:
			_learn("eat")
			var kind: int = event["kind"]
			if kind == World.PREY:
				_learn("prey")
			if event["gained"] < event["value"]:
				say("gut_full")
				_learn("full")
			say("food_%d" % kind)
		World.TIER_UP:
			say("tier_up")
		World.TOUCHED:
			say("touched")
		World.GRAZED:
			say("grazed")
		World.DIVIDED:
			_sisters[event["id"]] = true
			_learn("divide")
			say("divided")
		World.DRAFTED:
			_learn("draft")
			say("drafted")
		World.DIED:
			_queue.clear()
			_hush("mort")
			_died = true
			# Le voile tombe dans la même image, avant notre prochaine lecture.
			_veiled = true
			_birth = ""
			say("died")
		World.BORN:
			if _died:
				_birth = "born_sister" if event["sister"] else "reborn"
		World.REFUSED:
			if event["reason"] == World.NOT_READY:
				say("not_ready")


func _process(delta: float) -> void:
	_clock += delta
	_since += delta
	if _world == null or _world.me.is_empty():
		return
	_read_world()
	var dead: bool = _veiled or _world.me["id"] == 0
	var drafting := _facts.has("drafting")
	if not dead and not _birth.is_empty():
		_died = false
		say(_birth)
		_birth = ""

	# Ce que l'état autorise à l'écran.
	var floor_rank := Lines.DEATH if dead else (Lines.DRAFT if drafting else Lines.AMBIENT)
	if not _current.is_empty():
		var why := ""
		if _current["rank"] < floor_rank:
			why = "écran de mort" if dead else "choix d'ébauche"
		elif _current["rank"] == Lines.DEATH and not dead:
			why = "renaissance"
		elif not _holds(_current):
			why = "état fini"
		elif _since >= SECONDS and _current["rank"] != Lines.DEATH and _current["id"] != "drafts":
			why = "durée"
		if not why.is_empty():
			_hush(why)

	if enabled and not dead:
		for id: String in Lines.LINES:
			var line: Dictionary = Lines.LINES[id]
			if line.get("state", false) and _facts.has(line["while"]):
				say(id, _facts[line["while"]])
	_queue = _queue.filter(_still_wanted.bind(floor_rank))
	if _queue.is_empty():
		return
	var best := _queue[0]
	for entry in _queue:
		if entry["rank"] > best["rank"]:
			best = entry
	if _may_speak(best):
		_speak(best)


func _still_wanted(entry: Dictionary, floor_rank: int) -> bool:
	var line: Dictionary = Lines.LINES[entry["id"]]
	if entry["rank"] < floor_rank:
		return false
	if line.get("state", false) or line.get("waits", false):
		return _holds(entry)
	return _clock - entry["born"] < PATIENCE and _holds(entry)


func _holds(entry: Dictionary) -> bool:
	var line: Dictionary = Lines.LINES[entry["id"]]
	if not line.has("while"):
		return true
	var fact: String = line["while"]
	if not _facts.has(fact):
		return false
	# Une rivale nommée : la ligne ne vaut que pour elle.
	return not line.get("state", false) or _facts[fact] == entry["values"]


func _may_speak(entry: Dictionary) -> bool:
	if _current.is_empty():
		return entry["rank"] >= Lines.EVENT or _since >= PAUSE
	if entry["rank"] != _current["rank"]:
		# Un conseil laisse au commentaire le temps d'être lu ; un moment ou plus, non.
		var cuts: bool = entry["rank"] >= Lines.EVENT or _since >= READ
		return entry["rank"] > _current["rank"] and cuts
	var moment: bool = not Lines.LINES[entry["id"]].get("state", false)
	return (
		moment
		and entry["rank"] >= Lines.EVENT
		and (entry["rank"] == Lines.DANGER or _since >= READ)
	)


func _speak(entry: Dictionary) -> void:
	_queue.erase(entry)
	if not _current.is_empty():
		_note("RETIRE  %-12s après %.2f s (remplacée)" % [_current["id"], _since])
	var id: String = entry["id"]
	var line: Dictionary = Lines.LINES[id]
	var choices: Array = line["tips"] if entry["tip"] else line["texts"]
	var key := "%s%s" % [id, entry["tip"]]
	var index := 0
	if choices.size() > 1:
		index = _rng.randi() % (choices.size() - 1)
		if index >= _picked.get(key, choices.size()):
			index += 1
	_picked[key] = index
	entry["raw"] = tr(choices[index])
	_current = entry
	_since = 0.0
	_said_at[id] = _clock
	_times[id] = _times.get(id, 0) + 1
	_emit()
	var age: float = _clock - entry["born"]
	if line.get("state", false):
		age = _clock - _fact_since.get(line["while"], _clock)
	_note(
		(
			"DIT     %-12s rang %d, %s %.2f s  « %s »"
			% [
				id,
				entry["rank"],
				"état depuis" if line.get("state", false) else "délai",
				age,
				_words(),
			]
		)
	)


func _words() -> String:
	var values := names(_pad)
	values.merge(_current["values"])
	return _current["raw"].format(values)


## Les touches que nomment les lignes, telles que le joueur les a réglées.
static func names(pad: bool) -> Dictionary:
	var said: Callable = Bindings.pad_name if pad else Bindings.key_name
	var picks: Array = ["choose_1", "choose_2", "choose_3"].map(said)
	var cross := picks.all(func(word: String) -> bool: return word.begins_with("Croix"))
	return {
		"burst": said.call("burst"),
		"divide": ("le bouton " if pad else "la touche ") + said.call("divide"),
		"choose": "la croix directionnelle" if cross else "%s, %s ou %s" % picks,
	}


func _emit() -> void:
	spoke.emit(_words(), _current["rank"] == Lines.DANGER)


func _hush(why: String) -> void:
	if _current.is_empty():
		return
	_note("RETIRE  %-12s après %.2f s (%s)" % [_current["id"], _since, why])
	_current = {}
	_since = 0.0
	spoke.emit("", false)


## Ce qui est vrai maintenant : fait -> valeurs à mettre dans la ligne.
func _read_world() -> void:
	var me: Dictionary = _world.me
	var facts := {}
	var before := _last
	_last = me
	if me["id"] != 0:
		_read_body(me, before, facts)
		_read_around(me, facts)
	else:
		_near = false
	for fact: String in facts:
		if not _facts.has(fact):
			_fact_since[fact] = _clock
	_facts = facts


func _read_body(me: Dictionary, before: Dictionary, facts: Dictionary) -> void:
	if me["protected"]:
		facts["protected"] = {}
	if me["drafts_open"] > 0 and not _world.drafts().is_empty():
		facts["drafting"] = {}
	if me["drafts_ready"] >= 3:
		facts["surplus"] = {}
	elif me["drafts_ready"] > 0:
		facts["ripe"] = {}
	elif me["progress"] >= NEAR_TIER:
		facts["tier_near"] = {}
	_hungry = me["energy"] < (ENERGY_BACK if _hungry else LOW_ENERGY)
	if _hungry:
		facts["energy_low"] = {}
	if me["gut"] >= FULL_GUT:
		facts["gut_full"] = {}
	if me["streak"] > 1:
		facts["streak"] = {}
	if me["appetite"]:
		facts["appetite"] = {}
	var ready: bool = not me["bursting"] and me["burst_wait"] <= 0.0
	if ready:
		facts["ready"] = {}
		if _clock > BURST_HINT:
			facts["burst_idle"] = {}
	elif not me["bursting"]:
		facts["recharging"] = {}
	# Deux seuils : pas de bégaiement quand la menace oscille.
	_near = _world.danger > (FAR if _near else CLOSE) and not me["protected"]
	if _near:
		facts["danger"] = {}
		# Dite, l'alerte reste tant que le danger dure, même l'effort lancé.
		if _current.get("id", "") == "threat" or ready:
			facts["threat"] = {}
		elif not me["bursting"]:
			facts["threat_tired"] = {}

	if before.is_empty() or before["id"] == 0:
		return
	# Les moments que seul l'état raconte. Ils attendent que leur fait soit posé.
	if before["protected"] and not me["protected"]:
		say("shield_over")
	if me["bursting"] and not before["bursting"]:
		_learn("burst")
	elif before["bursting"] and not me["bursting"]:
		say("burst_rest")
	if before["burst_wait"] > 0.0 and me["burst_wait"] <= 0.0:
		say("burst_ready")
	if me["appetite"] and not before["appetite"]:
		say("streak")
	if me["streak"] >= RISE and before["streak"] < RISE:
		say("streak_rise")
	for mark in LONG:
		if me["streak"] >= mark and before["streak"] < mark:
			say("streak_long")


## Ce qui est en vue : perle, proie, rivales.
func _read_around(me: Dictionary, facts: Dictionary) -> void:
	var half := _world.view_half()
	var at: Vector2 = me["pos"]
	var source := _world.source()
	var points: PackedVector2Array = source.call("food")
	var kinds: PackedByteArray = source.call("food_kinds")
	var wide := EDGE if _facts.has("pearl") else 0.95
	for i in mini(points.size(), kinds.size()):
		var off := (points[i] - at).abs()
		if kinds[i] == 3 and off.x < half.x * wide and off.y < half.y * wide:
			facts["pearl"] = {}
			break
	var best := {}
	for cell: Dictionary in source.call("cells"):
		var owner: int = cell["owner"]
		var fact := ""
		if owner != 0:
			fact = "rival_big" if cell["threat"] else ("rival_small" if cell["edible"] else "")
		elif cell["edible"] and not _sisters.has(cell["id"]):
			fact = "prey"
		if fact.is_empty():
			continue
		var values := {}
		if owner != 0:
			values = {"name": World.Lineages.title(owner), "owner": owner}
		var held: bool = _facts.has(fact) and _facts[fact] == values
		var margin := EDGE if held else 0.95
		var off: Vector2 = (cell["pos"] - at).abs()
		if off.x > half.x * margin or off.y > half.y * margin:
			continue
		if fact == "prey" and at.distance_to(cell["pos"]) > me["radius"] * PREY_REACH * margin:
			continue
		# La même rivale qu'à l'image d'avant passe devant : son nom ne saute pas.
		var gap: float = -1.0 if held else at.distance_to(cell["pos"])
		if not best.has(fact) or gap < best[fact]:
			best[fact] = gap
			facts[fact] = values


func _learn(what: String) -> void:
	_done[what] = _done.get(what, 0) + 1


func _save() -> void:
	var settings := ConfigFile.new()
	settings.load(SETTINGS)
	settings.set_value("guide", "enabled", enabled)
	settings.save(SETTINGS)


func _note(words: String) -> void:
	if _log != null:
		_log.store_line("%7.2f  %s" % [_clock, words])
		_log.flush()
