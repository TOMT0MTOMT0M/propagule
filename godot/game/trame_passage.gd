extends CanvasLayer
## La Trame dans le parcours (spec 011) : ouvre l'écran entre l'Étiage et la rive, attend le corps
## composé, et range ce que la rive relira. Aucune règle ici : les chiffres viennent du pont.
##
## Essais : `--trame=devant|grand|petit|garder|annuler` fait jouer l'écran tout seul (`--autoplay`
## seul : « garder »), `--robe=<teinte>.<motif>[.<iris>]` choisit la robe et, avec
## `--shots`, photographie la Trame puis le corps sur la rive.

signal finished(choices: Dictionary)
signal shot_wanted(title: String, wait: float)

const Trame := preload("res://editor/trame.gd")
const Rules := preload("res://editor/trame_rules.gd")
const Steps := preload("res://editor/trame_steps.gd")
const Stage := preload("res://editor/trame_stage.gd")
const Robe := preload("res://editor/trame_robe.gd")
const Creature := preload("res://locomotion/creature.gd")
## Essais : des corps qui se reconnaissent de loin, os puis chair.
const FORMS := {
	"petit": [{"size": 1, "legs": 1}, {"brawn": 1, "flesh": 1}],
	"grand": [{"size": 3, "legs": 3}, {"flesh": 3}],
}

var _trame: Trame
var _life := {}
var _site := ""
var _answered := false
## Le corps hérité dont la peau pousse en avance, et sa recette.
var _ahead: Creature
var _ahead_recipe := PackedByteArray()


func _init() -> void:
	# Au-dessus de l'Étiage (90), sous le rideau (100).
	layer = 95


static func _screen() -> CanvasLayer:
	return load("res://game/trame_passage.gd").new()


## La cellule qui sort de l'eau : ses chiffres et sa recette (`cell`).
static func life_of(source: Object, lineage: Dictionary) -> Dictionary:
	var life: Dictionary = source.call("cell_life")
	life["cell"] = lineage["recipe"]
	return life


## L'écran pas encore ouvert, dont le corps hérité pousse déjà dans un fil : à demander pendant que
## l'Étiage joue, puis à donner à `between`.
static func ahead(life: Dictionary, site: String) -> CanvasLayer:
	var screen := _screen()
	screen.foresee(life, site)
	return screen


func foresee(life: Dictionary, site: String) -> void:
	if not ClassDB.class_exists("TrameSim") or life.get("cell", PackedByteArray()).is_empty():
		return
	# Pas dans l'image qui monte déjà l'Étiage.
	await (Engine.get_main_loop() as SceneTree).process_frame
	var choices := Rules.new(life, site).fresh_choices()
	var made := Rules.composed_body(life["cell"], choices)
	if made.is_empty():
		return
	var coat := coat_of(life["cell"], {})
	_ahead = Creature.new()
	_ahead_recipe = made["recipe"]
	if not _ahead.grow(_ahead_recipe, coat):
		Stage._drop(_ahead)
		_ahead = null


## L'apparence d'un corps venu de cette cellule, avec la robe choisie.
static func coat_of(cell: PackedByteArray, robe: Dictionary) -> Dictionary:
	var stage := Stage.new()
	stage.robe = robe
	var coat: Dictionary = stage.coat_of(cell)
	stage.camera.free()
	stage.shadow.free()
	stage.free()
	return coat


func _notification(what: int) -> void:
	# Jamais remis à la scène : à libérer à la main.
	if what == NOTIFICATION_PREDELETE and _ahead != null:
		Stage._drop(_ahead)


## Depuis `game.gd`, derrière son rideau : ferme la partie de la cellule, ouvre l'écran et range le
## corps composé dans `state` (`body`, `trame`), qui part vers la rive.
static func between(
	game: Node, state: Dictionary, life: Dictionary, ebb: Node, screen: CanvasLayer = null
) -> void:
	await game._draw_curtain(1.0, 0.6)
	if ebb != null:
		ebb.hide()
		ebb.process_mode = Node.PROCESS_MODE_DISABLED
	# Le monde de l'eau s'en va (sinon il repartirait sous la rive), le son reste.
	if game._world != null:
		game._progress.leave()
		game._ui.close_drafts()
		game._ui.pause_menu().leave.hide()
		game._world.queue_free()
		game._world = null
		# L'eau s'en va dans son image, l'écran se monte dans les suivantes.
		await game.get_tree().process_frame
	if screen == null:
		screen = _screen()
	screen.shot_wanted.connect(game._shoot)
	game.add_child(screen)
	if await screen.open(life, str(game._site), game._options):
		# L'écran se monte sous le rideau encore noir : ses images longues ne se voient pas.
		await screen.ready_to_show()
		game._draw_curtain(0.0, 0.8)
		var choices: Dictionary = await screen.finished
		if not choices.is_empty():
			state["body"] = Marshalls.raw_to_base64(choices["recipe"])
			state["trame"] = screen.record(choices)
		await game._draw_curtain(1.0, 0.6)
	screen.queue_free()
	if ebb != null:
		ebb.process_mode = Node.PROCESS_MODE_INHERIT
		ebb.show()
	await game._draw_curtain(0.0, 0.5)


## `--start=trame` : la sortie de l'eau sans jouer la cellule, avec une partie de départ.
static func from_the_bank(game: Node) -> void:
	var bridge: RefCounted = ClassDB.instantiate("PropaguleBridge")
	bridge.start_game({})
	var life: Dictionary = bridge.cell_life()
	life["cell"] = bridge.lineage()["recipe"]
	if game._site == &"":
		game._site = StringName(game.Sites.ALL[0]["id"])
	var seed_text: String = game._options.get("seed", "7")
	var state := {"seed": seed_text, "cell": Marshalls.raw_to_base64(life["cell"])}
	# La partie d'essai d'où cette vie sort : même graine, pour que « Continuer » la retrouve.
	var cell := {"age": "cell", "lineage": game._lineage, "site": str(game._site)}
	cell.merge({"seed": seed_text, "recipe": state["cell"], "tier": int(game.TOP_TIER)})
	game._save.write(cell)
	game._changing = true
	await between(game, state, life, null)
	game._enter_world(state)


## Faux si l'écran ne peut pas s'ouvrir : le joueur garde alors le corps hérité.
func open(life: Dictionary, site: String, options: Dictionary) -> bool:
	if not ClassDB.class_exists("TrameSim"):
		return false
	_life = life
	_site = site
	_trame = Trame.new()
	_trame.staged = true
	add_child(_trame)
	_trame.composed.connect(_answer)
	_trame.cancelled.connect(_on_cancelled)
	await _trame.build()
	if _ahead != null:
		_trame.adopt(_ahead_recipe, _ahead)
		_ahead = null
	_trame.warming = true
	_trame.open(life, site)
	if not _trame.visible:
		return false
	if options.has("trame") or options.has("autoplay"):
		_drive(str(options.get("trame", "garder")), str(options.get("robe", "2.3")))
	return true


func ready_to_show() -> void:
	await _trame.warm_up()


## Ce que la partie garde de la composition, sous la clé `trame` : des données seules.
func record(choices: Dictionary) -> Dictionary:
	var rules := Rules.new(_life, _site)
	var life := _life.duplicate()
	life.erase("cell")
	# Les choix seuls : l'écran y ajoute la recette et la robe, que le pont refuserait.
	var asked := {}
	for key: String in rules.fresh_choices():
		if choices.has(key):
			asked[key] = choices[key]
	return {
		"bytes": Marshalls.raw_to_base64(choices["bytes"]),
		"budget": rules.budget(),
		"price": rules.price(asked),
		"upkeep": rules.upkeep(asked),
		"leanings": rules.leanings(),
		"life": life,
		"robe": Robe.clean(choices.get("robe")),
	}


## Écran refermé sans composer : le corps hérité, avec le régime que la cellule offre.
func _on_cancelled() -> void:
	_answer(_inherited())


func _inherited() -> Dictionary:
	var rules := Rules.new(_life, _site)
	var choices := {"diet": int(rules.leanings()["diet"])}
	var bytes: PackedByteArray = ClassDB.class_call_static("TrameSim", "choice_bytes", choices)
	var made: Dictionary = ClassDB.class_call_static("TrameSim", "compose", _life["cell"], bytes)
	if made.is_empty():
		return {}
	choices.merge({"bytes": bytes, "recipe": made["recipe"]})
	return choices


func _answer(choices: Dictionary) -> void:
	if _answered:
		return
	_answered = true
	print("GAME: trame composed, %d bytes of body" % choices.get("recipe", []).size())
	finished.emit(choices)


# --- Après la composition : ce que la rive et le monde ouvert appliquent ---


## Les sens aiguisés par la cellule et le surcoût en faim du corps composé, tels que le pont les
## veut ; vide sans composition. Le JSON de la sauvegarde rend des flottants : ici, des entiers.
static func build_of(trame: Dictionary, senses: Dictionary) -> Dictionary:
	if trame.is_empty() or senses.is_empty():
		return {}
	var kept: Dictionary = trame["leanings"]
	var leanings := {
		"diet": int(kept["diet"]),
		"easy_mouth": bool(kept["easy_mouth"]),
		"night": int(kept["night"]),
		"gift": int(kept["gift"]),
	}
	return {
		"senses": ClassDB.class_call_static("TrameSim", "sharpen", leanings, senses),
		"upkeep": int(trame["upkeep"]),
	}


## À appeler après chaque `ShoreSim.begin`. `fresh` : premier matin d'une partie neuve.
static func apply(
	sim: Object, trame: Dictionary, senses: Dictionary, fresh: bool, carrion := PackedVector2Array()
) -> void:
	var build := build_of(trame, senses)
	if build.is_empty() or not sim.has_method("set_build"):
		return
	build.merge({"nests": PackedVector2Array(), "carrion": carrion})
	if not sim.set_build(build):
		push_error("SHORE: set_build refused")
	else:
		print("SHORE: trame build applied, upkeep %d%%, fresh %s" % [build["upkeep"], fresh])
		var kept_bytes := Marshalls.base64_to_raw(str(trame.get("bytes", "")))
		var said: Dictionary = ClassDB.class_call_static("TrameSim", "choices", kept_bytes)
		print("SHORE: trame frame %s" % [Rules.frame_of(said)])
	if fresh and sim.has_method("stock") and ClassDB.class_has_method("TrameSim", "spare"):
		var budget := int(trame["budget"])
		var price := int(trame["price"])
		sim.stock(ClassDB.class_call_static("TrameSim", "spare", budget, price))


# --- Essais ---


func _drive(way: String, robe: String) -> void:
	# Les quatre temps dans l'ordre, comme un joueur.
	var form: Array = FORMS.get(way, [{}, {}])
	await _settled()
	_trame.try_choices(form[0])
	await _shown("06e-trame-1-os")
	_trame.go_to(Steps.FLESH)
	await _settled()
	_trame.try_choices(form[1])
	await _shown("06e-trame-2-chair")
	_trame.go_to(Steps.FACE)
	if way == "devant":
		_trame.select_gesture(Trame.EYES)
		await get_tree().create_timer(1.0).timeout
		_trame.try_choices({"eye_pairs": 2})
		_eyes_forward()
		_trame.try_choices({"eyes_size": 130})
	await _shown("06e-trame")
	_trame.go_to(Steps.COAT)
	# Une robe qui se voit, jusque sur la rive.
	# Un seul nombre vaut pour la teinte et le motif ; sans troisième, l'iris est gris-bleu (4).
	var worn := robe.split_floats(".")
	var motif := int(worn[1] if worn.size() > 1 else worn[0])
	var iris := int(worn[2]) if worn.size() > 2 else 4
	_trame._coat.try_robe({"tint": int(worn[0]), "pattern": motif, "iris": iris})
	await _shown("06e-trame-4-robe")
	if way == "annuler":
		_trame._cancel()
	elif way == "garder":
		_trame._finish(_trame._fresh())
	else:
		print("GAME: trame body %s" % [_trame._body["capabilities"]])
		_trame._finish(_trame.choices)


## Attend que le temps à l'écran soit posé, le photographie, puis laisse l'image se prendre.
func _shown(title: String) -> void:
	await _settled()
	shot_wanted.emit(title, 0.0)
	await get_tree().create_timer(1.5).timeout


func _settled() -> void:
	await get_tree().create_timer(1.0).timeout
	var left := 40.0
	while left > 0.0 and (_trame._breath.opening or not _trame._stage.is_settled()):
		await get_tree().create_timer(0.5).timeout
		left -= 0.5
	await get_tree().create_timer(1.0).timeout


## La place des lignes d'yeux que les deux yeux voient le mieux ensemble. Les places viennent du
## pont, jamais d'ici : le dernier cran d'une ligne n'est pas forcément devant à deux (sur le dos,
## l'œil devient unique et médian).
func _eyes_forward() -> void:
	var best := {}
	var most := -1.0
	for line: Dictionary in _trame._lines:
		if not line["eyes"]:
			continue
		for i in line["positions"].size():
			var place := {
				"segment": line["segment"][i],
				"attach": line["attach"][i],
				"angle": line["angle"][i],
			}
			var made: Dictionary = _trame._compose(_trame._with("eyes", place))
			if made.is_empty():
				continue
			var overlap: float = made["capabilities"]["senses"]["overlap"]
			if overlap > most:
				most = overlap
				best = place
	if not best.is_empty():
		_trame.try_choices({"eyes": best})
	print("GAME: trame eyes forward %s, overlap %.0f deg" % [best, rad_to_deg(most)])


## Essai (`--trame` et `--shots`) : une vue de trois quarts face du corps sur la rive.
static func portrait_later(shore: Node, options: Dictionary) -> void:
	if not options.has("trame") or not options.has("shots"):
		return
	await shore.get_tree().create_timer(9.0).timeout
	var name := "07-rive-%s.png" % options["trame"]
	portrait(shore, str(options["shots"]).path_join(name))


static func portrait(shore: Node, path: String) -> void:
	var player: Node = shore.player
	var at: Vector2 = player.motor.position
	var tall: float = player.plan.hip_height
	var ahead := Vector3(sin(player.motor.heading), 0.0, cos(player.motor.heading))
	var foot := Vector3(at.x, shore.land.ground.height(at.x, at.y), at.y)
	var aim := foot + Vector3.UP * tall * 1.1
	var camera := Camera3D.new()
	camera.fov = 40.0
	shore.add_child(camera)
	var side := ahead.cross(Vector3.UP)
	camera.look_at_from_position(aim + (ahead * 4.0 + side * 1.6 + Vector3.UP) * tall, aim)
	var before := shore.get_viewport().get_camera_3d()
	camera.make_current()
	for i in 3:
		await RenderingServer.frame_post_draw
	var code := shore.get_viewport().get_texture().get_image().save_png(path)
	print("GAME: portrait %s %s" % [path.get_file(), error_string(code)])
	if before != null:
		before.make_current()
	camera.queue_free()
