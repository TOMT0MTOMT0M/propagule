extends "res://world/open_moves_proof.gd"
## Preuve des premiers pas : ce que l'écran dit et montre à la naissance, puis à la reprise.
##
##   godot --path godot --script res://world/open_first_steps_proof.gd --
##     --steps=… --out=<dossier> --peaceful
##
## `small`, `big` : une vie neuve avec un corps de La Trame, petit ou grand (`BODIES`), chacun dans
## son lieu ; la phrase et le repère à la première image, puis la marche jusqu'au repère, une
## bouchée, et le repère de l'eau. `back` : la vie du petit corps reprise assoiffée, affamée,
## puis au soir, et la phrase de chaque autre état. `all` : tout, dans une seule fenêtre. Une image
## par cas. Rend `STEPS: PASS` ; un contrôle qui n'a pas pu se faire est un échec, avec sa raison.
## Une ligne `MOVES:` vient de la preuve du vol, dont celle-ci reprend les mains et la vie d'essai.

## Vies de lignée gardées par un parcours, posées là par `run.sh` : seule la naissance en sert.
const BODIES := {"petit": "user://corps-petit.monde", "grand": "user://corps-grand.monde"}
const NEAR_DEN := "Ton gîte est tout près. Va manger et boire, puis reviens-y avant la nuit."
const THIRSTY := "Tu as soif. Le repère mène à l'eau douce."
const HUNGRY := "Tu as faim. Le repère mène à une plante."
const EVENING := "Le soir approche. Rentre à ton gîte."
## « Tout près » : de la bouche de la règle, le gîte se pose à 25 m au plus de la naissance.
const DEN_WITHIN := 40.0
## Plantes semées à part, pour juger le repère (m).
const LOOK := 64.0
## Le repère d'une vie neuve tombe dans cette part de la largeur de l'écran.
const FRAMED := 0.25
const WALK_PATIENCE := 90.0
## Champs de `wild/save.rs`.
## L'heure, seule, est au pays (`country.rs`) ; ce qui suit, à la vie (`wild/save.rs`).
const CLOCK := 2
const SHELTERED := 7
const RESTING := 8
const HUNGER := 20
const THIRST := 21
const HEAT := 22
const WOUND := 26
## Pas de la règle du matin au crépuscule, et réserve pleine.
const DUSK := 11700
const FULL := 1000000
## Une bête qui n'a rien : chaque cas de `CASES` n'en change que ce qu'il dit.
const CALM := {
	"hour": 0.2,
	"sheltered": false,
	"hunger": 0.9,
	"thirst": 0.9,
	"heat": 1.0,
	"wounded": false,
	"stew": 0.0,
	"sick": false,
	"target": 0,
	"water": 0,
	"late": false,
	"home": 0,
	"resting": false,
	"camping": false,
	"cold_place": false,
	"outlook": -1,
}
## Le soir, trop loin du gîte pour y rentrer.
const FAR := {"late": true, "home": 2}
## État, phrase (`%s` : la touche), repère demandé.
const CASES := [
	[{}, "Rien ne presse. Sois à ton gîte avant la nuit.", ""],
	[{"sheltered": true}, "Rien ne presse. Ton gîte t'abritera cette nuit.", ""],
	[{"thirst": 0.6}, "Rien ne presse. Pense à boire avant la nuit.", ""],
	[{"hunger": 0.6}, "Rien ne presse. Pense à manger avant la nuit.", ""],
	[{"hunger": 0.3, "target": 1}, "Tu as faim. Tiens %s pour manger.", "eat"],
	[{"heat": 0.3}, "Tu as froid. Le jour va te réchauffer.", ""],
	[{"wounded": true, "thirst": 0.3}, "Tu es blessée. Évite les bêtes le temps de guérir.", ""],
	[{"stew": 0.8}, "Tu as trop chaud. Cherche l'ombre ou l'eau.", ""],
	[{"sick": true}, "Tu es malade. Les pousses et le repos soignent.", ""],
	[{"hour": 0.8, "late": true, "home": 1, "thirst": 0.3}, EVENING, ""],
	[{"hour": 0.8, "late": true, "home": 1, "thirst": 0.1}, THIRSTY, "drink"],
	[{"hour": 1.3, "late": true, "home": 1}, "Le soir tombe. Rentre à ton gîte.", ""],
	[{"hour": 2.3, "late": true, "home": 1}, "La nuit est là. Rentre dormir à ton gîte.", ""],
	[
		{"hour": 2.3, "late": true, "home": 1, "heat": 0.3},
		"Tu as froid. Rentre te réchauffer à ton gîte.",
		""
	],
	[
		{"hour": 2.3, "late": true, "sheltered": true, "thirst": 0.1},
		"À l'abri. Tiens %s pour dormir jusqu'à l'aube.",
		""
	],
]
## Les mêmes, `FAR` en plus.
const FAR_CASES := [
	[
		{"hour": 0.8},
		"Ton gîte est trop loin pour ce soir. Mange et bois, tu dormiras dehors.",
		"",
	],
	[{"hour": 0.8, "thirst": 0.1}, THIRSTY, "drink"],
	[{"hour": 1.3}, "Le soir tombe. Couche-toi au sec : tiens %s.", ""],
	[{"hour": 2.3}, "La nuit est là. Couche-toi au sec : tiens %s.", ""],
	[
		{"hour": 2.3, "outlook": 1, "outlook_why": 4},
		"La nuit sera froide ici : cherche un couvert.",
		""
	],
	[{"hour": 2.3, "heat": 0.3}, "Tu as froid. Couche-toi au sec, à couvert si tu peux.", ""],
]


func _run() -> void:
	var asked := str(_options.get("steps", ""))
	if not asked in ["all", "small", "big", "back"]:
		_check("unknown mode '%s', nothing was tried" % asked, false)
	if asked in ["all", "small", "back"]:
		await _birth("petit")
	if asked in ["all", "back"]:
		await _come_back()
	if asked in ["all", "big"]:
		await _birth("grand")
	_let_go()
	print("STEPS: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	quit()


# --- Une vie neuve ---


func _birth(size: String) -> void:
	await _leave()
	if not _able_to("a new life, %s body" % size, _bear(BODIES[size]), "no body to be born in"):
		return
	var world := await _open_life(size)
	if world == null:
		return
	var life: Node3D = world._life
	_see_birth(world, size)
	await _wait(1.0)
	await _shot("naissance-" + size)
	if not await _walk_to_mark(world, size):
		return
	_down("creature_act")
	await _until(func() -> bool: return life.heard.has(0) or life.heard.has(1), 15.0)
	_let_go()
	await _wait(0.5)
	print("STEPS: %s: hunger %.2f, thirst %.2f" % [size, life.now["hunger"], life.now["thirst"]])
	_check("%s: it ate or drank" % size, life.heard.has(0) or life.heard.has(1))
	var left: String = life._hud._goal_words
	# Mangé : le repère passe à l'eau si la soif est le besoin suivant (`open_words_proof.gd`).
	var ate: bool = life.heard.has(0) and life.now["thirst"] < life.now["hunger"]
	var due := "Eau" if life.now["thirst"] < life.DRY or ate else ""
	_check("%s: the next mark is right (now '%s')" % [size, left], left.get_slice(",", 0) == due)
	await _shot("efface-" + size)


## La naissance d'une vie gardée : son corps, sa graine, son lieu, rien de ce qu'elle a vécu.
func _bear(path: String) -> bool:
	var born: Dictionary = _open_world.OpenSave.joined(_open_world.book(path).read())
	if not born.has_all(_open_world.BIRTH):
		return false
	for key: String in ["x_mm", "y_mm", "heading", "life", "day", "country", "others", "species"]:
		born.erase(key)
	born["planet"] = _open_world.planet()
	for end: String in ["", ".bak"]:
		if FileAccess.file_exists(RECORD + end):
			DirAccess.remove_absolute(RECORD + end)
	return _open_world.book(RECORD).write(_open_world.OpenSave.parted(born))


## Les toutes premières images. Ce que l'écran promet est relu dans la règle, à part.
func _see_birth(world: Node3D, size: String) -> void:
	var life: Node3D = world._life
	var here := Vector2(world.place_mm())
	var den := here.distance_to(Vector2(life._sim.call("den"))) / 1000.0
	var nearest := _nearest_sown(world)
	var water: Dictionary = life._sim.call("nearest_water", world.place_mm(), 4000.0)
	var gap: float = water.get("gap", INF)
	var told := [size, den, nearest, gap, life._hud._goal_words]
	print("STEPS: %s: den %.0f m, plant %.0f m, fresh water %.0f m, mark '%s'" % told)
	_check("%s: the words of a birth ('%s')" % [size, _words(life)], _words(life) == NEAR_DEN)
	_check("%s: the den is close" % size, den <= DEN_WITHIN)
	_check("%s: there is food and water to find" % size, is_finite(nearest) and is_finite(gap))
	_see_mark(world, size)
	var kind: String = life._hud._goal_words.get_slice(",", 0)
	var goal: Vector2i = life._goal
	if kind == "Eau":
		_check("%s: water nearer than any plant" % size, goal == water["at"] and gap < nearest)
	else:
		_check("%s: the mark is for food" % size, kind == "À manger")
		var sown: bool = life._places.values().has(goal)
		var far := here.distance_to(Vector2(goal)) / 1000.0
		_check("%s: the nearest plant (%.1f m)" % [size, far], sown and far < nearest + 0.5)
	var at: Vector2 = life._hud._goal / life._root.size
	var framed := at.x > FRAMED and at.x < 1.0 - FRAMED
	_check("%s: the mark is ahead (%.2f, %.2f)" % [size, at.x, at.y], framed)


## Le repère est là, devant l'œil ou au bord, et sa distance est la vraie.
func _see_mark(world: Node3D, what: String) -> void:
	var life: Node3D = world._life
	var words: String = life._hud._goal_words
	var shown: bool = life._hud.visible and life._hud._goal.is_finite()
	if not _able_to("%s: the mark" % what, shown and not words.is_empty(), "none is shown"):
		return
	var area := Rect2(Vector2.ZERO, life._root.size)
	_check("%s: the mark is on the screen" % what, area.has_point(life._hud._goal))
	var far := Vector2(world.place_mm()).distance_to(Vector2(life._goal)) / 1000.0
	var said := words.get_slice(",", 1).to_int()
	_check("%s: '%s' is %.1f m away" % [what, words, far], absf(said - far) <= 1.0)


## La plante la plus proche d'un semis fait à part (m).
func _nearest_sown(world: Node3D) -> float:
	var other: RefCounted = ClassDB.instantiate("WildSim")
	# Une vie neuve mènerait le vrai pays à l'aube : le sien est à part.
	var land: RefCounted = ClassDB.instantiate("CountrySim")
	land.call("open", world._seed, PackedByteArray(), 1, false)
	var source: RefCounted = world.land.ground.source
	other.call("open", source, land, world._life._place, PackedByteArray())
	var here: Vector2i = world.place_mm()
	var gap := INF
	for square: int in other.call("squares", here, LOOK):
		for plant: Dictionary in other.call("plants", square):
			gap = minf(gap, Vector2(here).distance_to(Vector2(plant["at"])) / 1000.0)
	return gap


## Avance vers le repère, l'œil dessus, et contourne ce qui l'arrête.
func _walk_to_mark(world: Node3D, size: String) -> bool:
	var life: Node3D = world._life
	var there := func() -> bool: return int(life.now.get("target", 0)) in [1, 2]
	var since := Time.get_ticks_msec()
	var before: Vector2 = Vector2.INF
	var turn := "swim_left"
	while Time.get_ticks_msec() - since < WALK_PATIENCE * 1000.0:
		if there.call():
			# L'élan peut emporter le corps plus loin.
			_let_go()
			await _wait(0.6)
			if there.call():
				break
		if life._lead == &"":
			break
		var way: Vector2 = life._den.to_local_place(life._goal) - _motor().position
		world._camera.face(atan2(way.x, way.y))
		_down("swim_up")
		await _wait(0.1 if way.length() < 5.0 else 0.4)
		if way.length() >= 5.0 and before.distance_to(_motor().position) < 0.05:
			_down(turn)
			await _wait(1.0)
			_up(turn)
			turn = "swim_right" if turn == "swim_left" else "swim_left"
		before = _motor().position
	_let_go()
	var told := [size, (Time.get_ticks_msec() - since) / 1000.0, life.now["thirst"]]
	print("STEPS: %s: walked for %.0f s, thirst %.2f" % told)
	_check("%s: the mark leads to it" % size, there.call())
	return there.call()


# --- Une vie reprise ---


## Les trois reprises se font au lieu de naissance, à la même place, pour comparer les images.
func _come_back() -> void:
	var dry := {CLOCK: DUSK / 4, HUNGER: FULL * 6 / 10, THIRST: FULL / 5}
	await _return("soif", dry, THIRSTY, "Eau")
	var empty := {CLOCK: DUSK / 4, HUNGER: FULL / 4, THIRST: FULL * 8 / 10}
	await _return("faim", empty, HUNGRY, "À manger")
	var late := {CLOCK: DUSK * 85 / 100, HUNGER: FULL * 8 / 10, THIRST: FULL * 8 / 10}
	var world := await _return("soir", late, EVENING, "Gîte")
	if world != null:
		_every_state(world._life)


func _return(what: String, state: Dictionary, words: String, mark: String) -> Node3D:
	await _leave()
	if not _able_to("back, %s" % what, _forge(state), "there is no life to take up again"):
		return null
	var world := await _open_life(what)
	if world == null:
		return null
	var life: Node3D = world._life
	_check("%s: it says '%s'" % [what, _words(life)], _words(life) == words)
	_see_mark(world, what)
	var shown: String = life._hud._goal_words
	_check("%s: the mark is '%s'" % [what, shown], shown.get_slice(",", 0) == mark)
	await _wait(1.0)
	await _shot("reprise-" + what)
	return world


## Refait la vie gardée dans cet état, au lieu de naissance, éveillée et sans mal.
func _forge(state: Dictionary) -> bool:
	var kept: Dictionary = _open_world.OpenSave.joined(_open_world.book(RECORD).read())
	var fields := _fields(str(kept.get("life", "")))
	if fields.is_empty():
		return false
	var fresh := {SHELTERED: 0, RESTING: 0, HEAT: FULL, WOUND: 0}
	fresh.merge(state, true)
	if fresh.has(CLOCK):
		var around := _fields(str(kept.get("country", "")))
		if around.is_empty():
			return false
		var top: int = around.pop_front()[1]
		around = around.filter(func(pair: Array) -> bool: return pair[0] != CLOCK)
		around.append([CLOCK, fresh[CLOCK]])
		kept["country"] = _sealed(top, around)
		fresh.erase(CLOCK)
	var head: int = fields.pop_front()[1]
	var others := fields.filter(func(pair: Array) -> bool: return not fresh.has(pair[0]))
	for key: int in fresh:
		others.append([key, fresh[key]])
	kept["life"] = _sealed(head, others)
	for key: String in ["x_mm", "y_mm", "heading"]:
		kept.erase(key)
	return _open_world.book(RECORD).write(_open_world.OpenSave.parted(kept))


## La phrase de chaque état, demandée sans l'attendre : la règle n'avance pas ici.
func _every_state(life: Node3D) -> void:
	var real: Dictionary = life.now
	var far := FAR_CASES.map(
		func(case: Array) -> Array: return [case[0].merged(FAR), case[1], case[2]]
	)
	for case: Array in CASES + far:
		life.now = real.merged(CALM, true).merged(case[0], true)
		life.now["need"] = int(life.now["thirst"] < life.now["hunger"])
		var found: Array = life._evening.pressing()
		var words: String = case[1]
		if words.contains("%s"):
			words = words % life._key()
		var good: bool = found[0] == words and str(found[1]) == case[2]
		_check("%s: '%s'" % [case[0], found[0]], good)
	life.now = real


# --- Les octets d'une vie, comme `planet_change_proof.gd` ---


## `[[0, en-tête], [champ, valeur], ...]`, sans la somme.
func _fields(life: String) -> Array:
	var bytes := Marshalls.base64_to_raw(life)
	if bytes.size() < 16:
		return []
	var out := [[0, bytes.decode_s64(0)]]
	for at in range(8, bytes.size() - 8, 16):
		out.append([bytes.decode_s64(at), bytes.decode_s64(at + 8)])
	return out


func _sealed(head: int, fields: Array) -> String:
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


# --- Entrer, sortir, lire ---


## Ouvre la vie gardée et attend les premières images ; nul, et un échec, si elle ne s'ouvre pas.
func _open_life(what: String) -> Node3D:
	_open_world.launch = {"record": RECORD}
	change_scene_to_file(WORLD)
	var there := func() -> bool:
		return current_scene != null and current_scene.get("is_open") == true
	await _until(there, PATIENCE)
	var ruled: bool = there.call() and current_scene._life._sim != null
	if not _able_to(what, ruled, "the open world or its rule did not open"):
		return null
	for i in 3:
		await process_frame
	return current_scene


## Quitte le monde, qui garde sa vie en partant.
func _leave() -> void:
	_let_go()
	if current_scene != null:
		unload_current_scene()
	for i in 3:
		await process_frame


## La phrase affichée ; vide s'il n'y en a pas.
func _words(life: Node3D) -> String:
	var label: Label = life._notice._labels[&"notice"]
	return label.text if label.is_visible_in_tree() else ""


func _check(what: String, good: bool) -> void:
	print("STEPS: %s: %s" % [what, "yes" if good else "NO"])
	if not good:
		_bad.append(what)
