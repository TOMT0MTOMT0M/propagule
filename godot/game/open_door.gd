extends Node
## Du menu au monde ouvert, et retour. Le jeu entier laisse sa place au monde, comme avec
## `--world=open` ; ce nœud reste sous la racine pendant l'attente et porte le rideau.

const LoadingVeil := preload("res://ui/loading_veil.gd")
const OpenWorld := preload("res://world/open_world.gd")
const WORLD := "res://world/open_world.tscn"
## Une phrase par moment de l'attente, dans l'ordre où le monde se prépare.
const WORDS: Array[String] = [
	"Les continents se posent…",
	"La roche prend sa couleur…",
	"Les forêts lèvent…",
	"Les lacs se remplissent…",
	"Quelque chose broute déjà…",
]
const WORDS_EVERY := 6.0
## Au-delà, le monde ne s'ouvrira plus : le rideau se lève sur ce qu'il y a.
const PATIENCE := 240.0


## Y a-t-il une vie à reprendre là-bas ?
static func is_waiting() -> bool:
	return not OpenWorld.kept().is_empty()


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
	tree.change_scene_to_file(WORLD)
	while not tree.current_scene is OpenWorld:
		await tree.process_frame
	var world: OpenWorld = tree.current_scene
	var since := Time.get_ticks_msec()
	while is_instance_valid(world) and not world.is_open:
		var waited := (Time.get_ticks_msec() - since) / 1000.0
		if waited > PATIENCE:
			push_error("OPEN DOOR: the open world did not open")
			break
		var word := int(waited / WORDS_EVERY)
		veil.set_label(WORDS[mini(word, WORDS.size() - 1)])
		# La durée varie d'une machine à l'autre : la barre ralentit sans jamais finir seule.
		veil.set_ratio(1.0 - exp(-waited / 20.0))
		await tree.process_frame
	veil.set_ratio(1.0)
	await veil.lift()
	queue_free()
