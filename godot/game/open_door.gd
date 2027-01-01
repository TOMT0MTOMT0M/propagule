extends Node
## Du menu au monde ouvert, et retour. Le jeu entier laisse sa place au monde, comme avec
## `--world=open` ; ce nœud reste sous la racine pendant l'attente et porte le rideau.
##
## La vie d'une lignée là-bas tient dans un fichier à côté de sa partie (`beside`), écrit une
## première fois avant d'entrer : `docs/systemes/vivre-dans-le-monde.md`, « Une vie par lignée ».

const LoadingVeil := preload("res://ui/loading_veil.gd")
const OpenWorld := preload("res://world/open_world.gd")
const SaveFile := preload("res://game/save_file.gd")
const WORLD := "res://world/open_world.tscn"
## Le lieu d'une partie qui n'en a pas, comme sur la rive.
const NO_SITE := "low_streets"
## Une phrase par moment de l'attente, dans l'ordre où le monde se prépare.
const WORDS: Array[String] = [
	"Les continents se posent…",
	"La roche prend sa couleur…",
	"Les forêts lèvent…",
	"Les lacs se remplissent…",
	"Quelque chose broute déjà…",
]
const WORDS_EVERY := 6.0
## Le temps que la scène du monde prenne la place de celle du jeu (s).
const ARRIVAL := 30.0


## Y a-t-il une vie à reprendre là-bas ? Un fichier tenu par un autre programme en est une, et une
## vie qui ne se lit plus aussi : le menu le dit au lieu de se taire.
static func is_waiting() -> bool:
	return is_world_busy() or is_world_spoiled() or not OpenWorld.kept().is_empty()


static func is_world_busy() -> bool:
	return OpenWorld.plain(OpenWorld.SAVE).is_busy()


## La vie sans lignée est là, mais ni elle ni ses copies d'avant ne se lisent.
static func is_world_spoiled() -> bool:
	var file := OpenWorld.plain(OpenWorld.SAVE)
	file.read()
	return file.spoiled


## La même chose pour la vie d'une lignée, ou ce qui fait sa naissance y manque.
static func is_spoiled(slot: String) -> bool:
	var file := OpenWorld.book(beside(slot))
	var found := OpenWorld.OpenSave.joined(file.read())
	return file.spoiled or not (found.is_empty() or found.has_all(OpenWorld.BIRTH))


## Ce que « Continuer » rouvrira est une copie d'avant : la dernière sauvegarde ne se lit plus.
static func is_older(slot: String) -> bool:
	for file: SaveFile in [OpenWorld.book(beside(slot)), SaveFile.new(slot)]:
		if not file.read().is_empty():
			return file.older
	return false


static func is_world_older() -> bool:
	var file := OpenWorld.plain(OpenWorld.SAVE)
	return not file.read().is_empty() and file.older


## Le joueur reprend ce qu'il avait avant une vie qui ne se lit plus : elle laisse sa place, et ses
## fichiers restent à côté. Faux si l'un d'eux n'a pas pu bouger.
static func set_spoiled_aside(slot: String) -> bool:
	var world := OpenWorld.book(beside(slot))
	if not world.put_aside() or not world.put_aside(SaveFile.ASIDE, SaveFile.COPY):
		return false
	return world.bury() and world.forget()


## Un autre jeu tient cette lignée, ou un autre programme sa partie ou sa vie : on ne sait pas où
## elle en est.
static func is_busy(slot: String) -> bool:
	return SaveFile.new(slot).is_busy() or OpenWorld.book(beside(slot)).is_busy()


## Sa partie ou sa vie vient d'une version plus récente du jeu : ni l'ouvrir, ni la recommencer.
static func is_newer(slot: String) -> bool:
	return SaveFile.new(slot).is_newer() or OpenWorld.book(beside(slot)).is_newer()


static func is_world_newer() -> bool:
	return OpenWorld.plain(OpenWorld.SAVE).is_newer()


## Le fichier de la vie d'une lignée dans le monde ouvert ; `slot` : celui de sa partie.
static func beside(slot: String) -> String:
	return slot + SaveFile.BESIDE


## Cette vie ; vide s'il n'y en a pas, si elle ne se lit plus, ou si la partie a été recommencée
## depuis par une version du jeu qui ne connaît pas ce fichier (la graine n'est plus la même).
static func life(slot: String) -> Dictionary:
	var found := OpenWorld.lineage_life(beside(slot))
	if found.is_empty():
		return {}
	var cell := SaveFile.new(slot).read()
	if not cell.is_empty() and int(cell.get("seed", 0)) != int(found["seed"]):
		# Celle d'avant `start_over`, si elle n'avait pas pu partir ; sans copie de côté, elle reste.
		var old := OpenWorld.book(beside(slot))
		old.bury()
		old.forget()
		return {}
	return found


## Naissance d'une lignée dans le monde ouvert : son corps et son lieu, sans place ni besoins.
## `state` : ce que la sortie de l'eau rend, ou une partie de rive. Faux si elle n'est pas sur le
## disque, relue : il ne faut alors pas passer la porte. Ce qu'il y avait avant est gardé.
## `game`, `world` : les fichiers, que la preuve de panne remplace.
static func settle(
	slot: String,
	state: Dictionary,
	site: String,
	about: Dictionary,
	game := SaveFile.new(slot),
	world := OpenWorld.book(beside(slot))
) -> bool:
	var body := str(state.get("body", ""))
	if body.is_empty():
		body = SaveFile.pack(CreatureBody.heir(SaveFile.unpack(state, "cell")))
	var born := {
		"age": OpenWorld.AGE,
		"version": OpenWorld.SAVE_VERSION,
		"planet": OpenWorld.planet(),
		"seed": str(state.get("seed", "1")),
		"site": NO_SITE if site.is_empty() else site,
		"cell": state.get("cell", ""),
		# Le corps de départ règle pour toujours la taille des espèces ; l'autre pourra changer.
		"born": body,
		"body": body,
		"trame": state.get("trame", {}),
	}
	born.merge(about)
	if state.get("age", "") == "shore" and not game.put_aside(".rive"):
		return false
	if not world.put_aside() or not world.put_aside(SaveFile.ASIDE, SaveFile.COPY):
		return false
	if not world.write(OpenWorld.OpenSave.parted(born)):
		return false
	var kept := life(slot)
	return kept.get("born", "") == body and kept.get("seed", "") == born["seed"]


## Première écriture d'une lignée recommencée. L'ancienne, partie et vie, est d'abord copiée à
## côté ; si cela échoue, rien n'est écrit et elle reste en place.
static func start_over(
	slot: String,
	data: Dictionary,
	game := SaveFile.new(slot),
	world := OpenWorld.book(beside(slot))
) -> bool:
	for file: SaveFile in [game, world]:
		if not file.put_aside() or not file.put_aside(SaveFile.ASIDE, SaveFile.COPY):
			return false
	if not game.write(data):
		return false
	# Sinon l'ancienne vie reviendrait le jour où la neuve ne se lit plus. La partie neuve est
	# écrite : une vie tenue par un autre programme n'y change rien, `life` la retirera.
	# Ce qui ne se lit pas n'a pas de copie : à côté d'abord, tant que la vie dit encore ce qui est à
	# elle, sinon la neuve passerait pour abîmée, ou pour une version plus récente du jeu.
	world.bury()
	world.forget()
	return true


## De quoi ouvrir la rive avec le corps de cette vie.
static func shore_state(from: Dictionary) -> Dictionary:
	var state := {}
	for key: String in ["seed", "site", "cell", "body", "trame"]:
		state[key] = from[key]
	if state["trame"].is_empty():
		state.erase("trame")
	return state


## La vie d'une lignée, déjà écrite à côté de sa partie.
static func step_through(tree: SceneTree, slot: String) -> void:
	pass_through(tree, {"record": beside(slot)})


## `launch` : `{"seed", "site", "fresh"}` pour une vie neuve, vide pour reprendre.
static func pass_through(tree: SceneTree, launch: Dictionary) -> void:
	OpenWorld.launch = launch
	OpenWorld.launch["menu"] = ""
	var door: Node = new()
	tree.root.add_child(door)
	door._cross()


func _cross() -> void:
	var tree := get_tree()
	var veil := LoadingVeil.new()
	add_child(veil)
	veil.set_label(WORDS[0])
	await veil.drop()
	var before := tree.current_scene.get_instance_id() if tree.current_scene != null else 0
	var since := Time.get_ticks_msec()
	if tree.change_scene_to_file(WORLD) == OK:
		while tree.current_scene == null or tree.current_scene.get_instance_id() == before:
			if Time.get_ticks_msec() - since > ARRIVAL * 1000.0:
				break
			await tree.process_frame
	var came := tree.current_scene
	# Un monde qui refuse aussitôt a déjà rendu la place au menu, avec sa raison.
	var world := came as OpenWorld
	if came == null or came.get_instance_id() == before:
		push_error("OPEN DOOR: the open world is not there")
		OpenWorld.refusal = &"late"
		tree.change_scene_to_file(OpenWorld.GAME)
	# Sans limite ici : le monde s'en va de lui-même s'il ne peut pas s'ouvrir (vie illisible, machine
	# qui ne peut pas le dessiner) ou s'il y met trop longtemps (`PATIENCE` d'`open_world.gd`).
	while is_instance_valid(world) and world.is_inside_tree() and not world.is_open:
		var waited := (Time.get_ticks_msec() - since) / 1000.0
		var word := int(waited / WORDS_EVERY)
		veil.set_label(WORDS[mini(word, WORDS.size() - 1)])
		# La durée varie d'une machine à l'autre : la barre ralentit sans jamais finir seule.
		veil.set_ratio(1.0 - exp(-waited / 20.0))
		await tree.process_frame
	veil.set_ratio(1.0)
	await veil.lift()
	queue_free()
