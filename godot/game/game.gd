extends Node
## Le jeu d'un bout à l'autre : menu, lieu de naissance, ouverture, âge de la cellule, bilan,
## sortie de l'eau, première nuit de la créature. Il enchaîne et sauvegarde ; les règles sont en
## Rust, l'affichage de chaque âge dans son monde.
##
## Arguments après `--` : `--start=menu|globe|opening|play|creature` (menu par défaut),
## `--autoplay` (pilote de démonstration, partie d'essai à part), `--haste` (abrège les âges),
## `--save=<fichier>`, `--resume` (le pilote reprend la partie), `--site=<id>`,
## `--shots=<dossier>`, `--seconds=N` (quitte après N secondes), `--ripe=N` (force un palier
## après N secondes), `--doom=N` (le pilote cherche la mort après N secondes, une fois), et ceux
## de `cell_proof.gd` et de `shore_stage.gd` ; `--temper=0|1|2` (allure de la lignée), `--trame=`.

const Lineages := preload("res://editor/lineages.gd")
const LineagePick := preload("res://game/lineage_pick.gd")
const Kyste := preload("res://editor/kyste.gd")
const Bindings := preload("res://ui/bindings.gd")
const Loading := preload("res://game/loading.gd")
const CellReport := preload("res://game/cell_report.gd")
const Ebb := preload("res://game/ebb.gd")
const FirstRun := preload("res://game/first_run.gd")
const Comfort := preload("res://game/comfort.gd")
const GameUi := preload("res://game/game_ui.gd")
const Guide := preload("res://game/guide.gd")
const OpenDoor := preload("res://game/open_door.gd")
const Passage := preload("res://game/passage.gd")
const Photographer := preload("res://game/photographer.gd")
const Progress := preload("res://game/progress/progress.gd")
const ResultCard := preload("res://game/result_card.gd")
const SaveFile := preload("res://game/save_file.gd")
const Sites := preload("res://globe/sites.gd")
const SoundDirector := preload("res://audio/sound_director.gd")
const TramePassage := preload("res://game/trame_passage.gd")
const Video := preload("res://bake/video.gd")
const World := preload("res://game/game_world.gd")
const GLOBE := "res://scenes/globe_proof.tscn"
const OPENING := "res://scenes/opening_proof.tscn"
const WORLD := "res://scenes/game_world.tscn"
const SHORE := "res://shore/shore_stage.gd"
const Shine := preload("res://shore/shore_shine.gd")
const MEMORY := "user://memory.cfg"
## Dès la deuxième partie, on ne revoit que la fin de l'ouverture (décision 29).
const SHORT_OPENING_AT := 46.0
## L'Étiage a fini son fondu : l'eau qu'il couvre ne se voit plus.
const EBB_FADE := 1.0
## La goutte a laissé la place à la cellule : inutile d'attendre la fin de la séquence.
const OPENING_OVER_AT := 57.4
const TOP_TIER := 7.0
## Palier de naissance, comme `rules::PLAYER_START_TIER`.
const BIRTH_TIER := 3
## Profondeur du son quand aucun site n'est choisi ; un site pose la sienne.
const WATER_DEPTH := 0.25
## Force du son de chaque bouchée : miette, fibre, goutte, perle, proie.
const BITES: Array[float] = [0.35, 0.5, 0.7, 1.0, 1.0]
const SIZE := Vector2i(1920, 1080)
## Entre la dernière transmission et le bilan : le temps de voir la sœur partir.
const REPORT_WAIT := 2.6
const FIGURES := {"Bouchées": "bouchées", "Gorgées": "gorgées", "Chemin": "parcourus"}
## Même ordre que `PropaguleBridge.temperament`.
const TEMPERS: Array[String] = ["", "craintive", "opportuniste", "embusquée", "grégaire"]

var _options := {}
## Graine de la partie neuve, tirée avant le globe. Vide si on ne passe pas par lui.
var _seed := ""
var _site: StringName = &""
## Le globe mène au monde ouvert, et non à la cellule.
var _to_open := false
var _stage: Node
var _world: World
## Le monde de la créature, `shore_stage.gd`.
var _shore: Node
var _save: SaveFile
## Lignée de la partie ouverte ; vide pour une partie d'avant les trois lignées.
var _lineage := ""
## Allure de la lignée ouverte (règle `Temper` : 0 calme, 1 vive, 2 rude), gardée avec la partie.
var _temper := 1
## Organites rangés par le Kyste, et palier où il a servi (un par transmission).
var _pocket: Array = []
var _kyste_tier := 0
var _kyste: Control
## Chiffres des séances d'avant, pour un bilan qui couvre toute la phase.
var _past := {}
var _finish_wait := 0.0
var _reported := false
var _passage := Passage.new()
var _ui := GameUi.new()
var _guide: Guide
var _progress := Progress.new()
var _sound: SoundDirector
var _camera_man: Photographer
var _was_touching := false
var _curtain := ColorRect.new()
var _changing := false
var _loading := Loading.new(_curtain)
var _played := 0.0
var _tally := {}


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	if _options.get("world", "") == "open":
		add_child(load("res://world/open_world.tscn").instantiate())
		return
	# Les réglages d'image sont appliqués par l'interface (`cell_ui.gd`).
	DiskCache.purge_tmp()
	if _options.has("shots"):
		get_window().borderless = true
		get_window().size = SIZE
		get_window().position = DisplayServer.screen_get_position()
		_camera_man = Photographer.new(_options["shots"])
		add_child(_camera_man)
	_progress.attach(_ui)
	add_child(_ui)
	add_child(_progress)
	# La musique lit l'état du jeu et ne le modifie pas (audio/music/conductor.gd).
	add_child(preload("res://audio/music/conductor.gd").new(self))
	var memory := ConfigFile.new()
	memory.load(MEMORY)
	_open_slot(str(memory.get_value("lineage", "last", "")))
	_ui.quit_wanted.connect(_quit)
	_ui.home().resumed.connect(_resume)
	_ui.home().started.connect(_start_new)
	_ui.home().strate_wanted.connect(_open_strate)
	_ui.home().world_wanted.connect(_go_open)
	_ui.pause_menu().home_wanted.connect(_go_home)
	_ui.pause_menu().leave_wanted.connect(_leave_water)
	_ui.screen_changed.connect(_on_screen_changed)
	_ui.draft_chosen.connect(func(index: int) -> void: _world.choose(index))
	_make_guide()
	Video.changed().connect(_on_video_changed)
	_ui.guide_toggled.connect(_on_guide_toggled)
	_ui.set_guide_option(_guide.enabled)
	_hang_curtain()
	add_child(_loading)
	add_child(Comfort.new(self))
	_site = StringName(_options.get("site", ""))
	match _options.get("start", "menu"):
		"play":
			if _options.has("lineage"):
				_open_slot(Lineages.ALL[int(_options["lineage"]) % 3]["id"])
			World.launch = _birth()
			_open_water()
		"opening":
			_open_story()
		"globe":
			_choose_site()
		"creature":
			_enter_shore({"seed": _options.get("seed", "7")})
		"trame":
			TramePassage.from_the_bank(self)
		_:
			var slots := [""] + Lineages.ALL.map(func(e: Dictionary) -> String: return e["id"])
			# Les pilotes et les parties d'essai gardent le menu.
			var tour := _options.has("autoplay") or _options.has("save")
			if not tour and FirstRun.is_first(MEMORY, slots.map(_slot_path)):
				_open_first_run()
			else:
				_open_home()


func _process(delta: float) -> void:
	if _world == null:
		if _stage != null and _stage.get("cell_scene") != null and _stage.time >= OPENING_OVER_AT:
			_stage.time = _stage.DURATION
		return
	if _world.process_mode == PROCESS_MODE_DISABLED:
		return
	var me := _world.me
	_ui.show_player(me, "Surcroît : tu luis et tu attires" if _world.surplus else "")
	_ui.cell_notes().watch(_world, delta)
	_guide.watch(_world, _ui.veil().visible)
	_sound.set_danger(_world.danger)
	_sound.set_player_size(me["tier"] / TOP_TIER)
	_sound.set_effort(me["bursting"], me["burst_wait"])
	_sound.set_energy(me.get("energy", 1.0))
	if _world.touching and not _was_touching:
		_sound.play_event("brush")
	_was_touching = _world.touching
	_played += delta
	_watch_finish(delta, me)
	_run_script(me)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_store()


func _quit() -> void:
	_store()
	_leave_game()


func _leave_game() -> void:
	SoundDirector.shutdown()
	get_tree().quit()


func _exit_tree() -> void:
	Ebb.settle()


# --- Chargement ---


## La partie de la cellule, telle que `World.launch` la décrit.
func _open_water() -> void:
	var veil := await _loading.behind(
		[WORLD], &"water", "L’eau se remplit…", func() -> void: _begin(load(WORLD).instantiate())
	)
	veil.lift()


# --- Première ouverture ---


## Droit au jeu : première lignée, allure Vive, premier lieu, sans menu.
func _open_first_run() -> void:
	var id: String = Lineages.ALL[0]["id"]
	_open_slot(id)
	FirstRun.remember(MEMORY, id)
	_site = StringName(Sites.ALL[0]["id"])
	print("GAME: first run, straight into the opening")
	_shoot("00-premiere-ouverture", 6.0)
	_open_story()


# --- Menu principal ---


func _open_home() -> void:
	World.launch = {"demo": true, "site": 7}
	var veil := await _loading.behind(
		[WORLD],
		&"home",
		"L’eau se remplit…",
		func() -> void:
			_stage = load(WORLD).instantiate()
			add_child(_stage)
			move_child(_stage, 0)
	)
	var saved := _save.read()
	if saved.is_empty():
		# La dernière lignée choisie n'a rien écrit : une autre attend peut-être.
		for entry: Dictionary in Lineages.ALL:
			if not SaveFile.new(_slot_path(entry["id"])).read().is_empty():
				_open_slot(entry["id"])
				saved = _save.read()
				break
	_ui.home().offer(_describe(saved), OpenDoor.is_waiting())
	_shoot("00-menu", 2.5)
	_ui.open(&"home")
	_ui.layout_soon()
	_link_buttons()
	veil.lift()
	if _options.has("autoplay"):
		_demo_home(saved)


func _demo_home(saved: Dictionary) -> void:
	await get_tree().create_timer(3.0).timeout
	_shoot("00-menu", 0.0)
	await get_tree().create_timer(0.6).timeout
	if _options.has("resume") and not saved.is_empty():
		_resume()
	else:
		_start_new()


func _slot_path(id: String) -> String:
	if _options.has("save"):
		return _options["save"]
	var name := "user://partie-essai" if _options.has("autoplay") else "user://partie"
	return name + ("" if id.is_empty() else "-" + id) + ".sav"


func _open_slot(id: String) -> void:
	_lineage = id
	_save = SaveFile.new(_slot_path(id))


## « Cellule, palier III, Saumure » : de quoi reconnaître sa partie.
func _describe(saved: Dictionary) -> String:
	if saved.is_empty():
		return ""
	var words: String = "La première nuit"
	if saved["age"] == "cell":
		words = "Cellule, palier %s" % GameUi.TierLens.numeral(int(saved.get("tier", 1)))
	elif int(saved.get("day", 1)) > 1:
		words = "Jour %d" % int(saved["day"])
	var where := _site_name(StringName(saved.get("site", "")))
	return words if where.is_empty() else "%s, %s" % [words, where]


func _open_strate() -> void:
	_ui.home().hide()
	_progress.open_from_home()


## Le monde ouvert : la vie en cours, ou un lieu à choisir sur le globe.
func _go_open(resume: bool) -> void:
	if _changing:
		return
	_changing = true
	if resume:
		OpenDoor.pass_through(get_tree(), {})
		return
	_to_open = true
	await _close_home()
	await _choose_site()
	_changing = false


func _close_home() -> void:
	_ui.open(&"none")
	await _draw_curtain(1.0, 0.5)
	_stage.queue_free()
	_stage = null
	await get_tree().process_frame


## Trois lignées, une partie chacune : on choisit avant de choisir le lieu.
func _start_new() -> void:
	if _changing:
		return
	var held := {}
	for entry: Dictionary in Lineages.ALL:
		var words := _describe(SaveFile.new(_slot_path(entry["id"])).read())
		if not words.is_empty() and not _options.has("save"):
			held[entry["id"]] = words
	_ui.open(&"none")
	var pick := LineagePick.new(_stage, held)
	_ui.root().add_child(pick)
	pick.cancelled.connect(
		func() -> void:
			pick.queue_free()
			_ui.open(&"home")
	)
	pick.picked.connect(
		func(id: String, resume: bool, temper: int) -> void:
			pick.queue_free()
			_temper = temper
			_on_lineage(id, resume)
	)
	_link_buttons()
	if _options.has("autoplay"):
		_shoot("00-lignees", 1.5)
		await get_tree().create_timer(2.5).timeout
		var wanted: int = int(_options.get("lineage", "0"))
		pick.ask_temper(Lineages.ALL[wanted % 3]["id"])
		_shoot("00-allure", 1.0)
		await get_tree().create_timer(2.0).timeout
		pick.picked.emit(Lineages.ALL[wanted % 3]["id"], false, int(_options.get("temper", "1")))


func _on_lineage(id: String, resume: bool) -> void:
	if _changing:
		return
	_open_slot(id)
	FirstRun.remember(MEMORY, id)
	if resume:
		_resume()
		return
	_changing = true
	_past = {}
	_pocket = []
	_kyste_tier = 0
	_played = 0.0
	await _close_home()
	await _choose_site()
	_changing = false


## Forme de départ de la lignée choisie, au palier de naissance des règles.
func _birth() -> Dictionary:
	var found := {"site": _site_number()}
	if not _seed.is_empty():
		found["seed"] = int(_seed)
	if not Lineages.find(_lineage).is_empty():
		found["recipe"] = Lineages.recipe(_lineage)
		found["born"] = found["recipe"]
		found["tier"] = BIRTH_TIER
	return found


## Corps de naissance de la lignée : le repère qui rend la même mare à une partie reprise.
## Vide sans lignée : le corps commun.
func _born() -> PackedByteArray:
	if Lineages.find(_lineage).is_empty():
		return PackedByteArray()
	return Lineages.recipe(_lineage)


func _resume() -> void:
	if _changing:
		return
	_changing = true
	var saved := _save.read()
	_temper = int(saved.get("temper", 1))
	_lineage = str(saved.get("lineage", _lineage))
	await _close_home()
	_site = StringName(saved.get("site", ""))
	if saved["age"] == "shore":
		_changing = false
		_enter_shore(saved)
		return
	_past = saved.get("report", {})
	_pocket = _whole(saved.get("pocket", []))
	_kyste_tier = int(saved.get("kyste", 0))
	World.launch = {
		"seed": int(saved.get("seed", "1")),
		"site": _site_number(),
		"recipe": SaveFile.unpack(saved, "recipe"),
		"tier": int(saved.get("tier", 1)),
		"born": _born(),
	}
	await _open_water()
	_changing = false


func _go_home() -> void:
	if _changing:
		return
	_changing = true
	_store()
	_ui.open(&"none")
	await _draw_curtain(1.0, 0.4)
	await _clear_age()
	await _open_home()
	_changing = false


## Retire l'âge en cours, quel qu'il soit, et tout ce qui le suivait.
func _clear_age() -> void:
	_progress.leave()
	_ui.close_drafts()
	_ui.pause_menu().leave.hide()
	_guide.queue_free()
	_make_guide()
	_tally.clear()
	for node: Node in [_world, _shore, _sound]:
		if node != null:
			node.queue_free()
	_world = null
	_shore = null
	_sound = null
	# Une image d'écart : la carte rend sa mémoire avant que la suite prenne la sienne.
	await get_tree().process_frame


func _make_guide() -> void:
	_guide = Guide.new()
	_guide.process_mode = PROCESS_MODE_DISABLED
	_guide.spoke.connect(_on_guide_spoke)
	add_child(_guide)


# --- Naissance ---


func _choose_site() -> void:
	_seed = _options.get("seed", str(randi() % 1_000_000))
	var veil := await _loading.behind(
		[GLOBE],
		&"globe",
		"La planète tourne jusqu’à toi…",
		func() -> void:
			_stage = load(GLOBE).instantiate()
			# La planète que l'on fait tourner est celle de la partie : même graine jusqu'au bout.
			if "world_seed" in _stage:
				_stage.world_seed = int(_seed)
			_stage.site_chosen.connect(_on_site_chosen)
			add_child(_stage)
	)
	# La planète se calcule en une dizaine de secondes : le voile attend qu'elle soit là.
	if _stage.has_method("is_planet_ready") and not _stage.is_planet_ready():
		await _stage.planet_ready
	veil.lift()
	# Pendant qu'on choisit, on lit déjà la suite.
	_loading.prefetch(OPENING)
	_loading.prefetch(WORLD)
	if _options.has("autoplay"):
		_demo_site()


func _demo_site() -> void:
	_stage._step(1)
	await get_tree().create_timer(3.0).timeout
	_shoot("01-lieu", 0.0)
	await get_tree().create_timer(0.3).timeout
	_stage._confirm()


## Rang du site dans `monde.md`, de 1 à 9 ; 0 si aucun n'est choisi.
func _site_number() -> int:
	for i in Sites.ALL.size():
		if StringName(Sites.ALL[i]["id"]) == _site:
			return i + 1
	return 0


func _site_name(id: StringName) -> String:
	for site: Dictionary in Sites.ALL:
		if StringName(site["id"]) == id:
			return site["name"]
	return ""


func _on_site_chosen(id: StringName) -> void:
	if _changing:
		return
	_changing = true
	_site = id
	if _to_open:
		OpenDoor.pass_through(get_tree(), {"seed": _seed, "site": str(id), "fresh": ""})
		return
	await _draw_curtain(1.0, 0.6)
	_stage.queue_free()
	_stage = null
	# Une image d'écart : le globe rend sa mémoire avant que l'ouverture prenne la sienne.
	await get_tree().process_frame
	await _open_story()
	_changing = false


func _open_story() -> void:
	_start_sound()
	World.launch = _birth()
	var veil := await _loading.behind(
		[OPENING, WORLD], &"opening", "La première goutte se forme…", _build_story
	)
	veil.lift()


func _build_story() -> void:
	_stage = load(OPENING).instantiate()
	_stage.cell_scene = WORLD
	if _knows_opening():
		_stage.time = SHORT_OPENING_AT
	_stage.finished.connect(_on_opening_finished, CONNECT_DEFERRED)
	add_child(_stage)


## La cellule de la goutte est déjà la partie : on la sort telle quelle, sans coupure.
func _on_opening_finished() -> void:
	_remember_opening()
	var world: World = _stage._cell
	world.get_parent().remove_child(world)
	_stage.queue_free()
	_stage = null
	_begin(world)


func _begin(world: World) -> void:
	_start_sound()
	_world = world
	_reported = false
	_finish_wait = 0.0
	_world.happened.connect(_on_event)
	add_child(_world)
	move_child(_world, 0)
	_world.set_process(true)
	_progress.begin(_world, _sound)
	print("GAME: play, seed %s" % _world.seed_text())
	_ui.open(&"hud")
	_link_buttons()
	_guide.process_mode = PROCESS_MODE_INHERIT
	_welcome()


## Chaque bouton sonne, une fois : les écrans arrivent à des moments différents.
func _link_buttons() -> void:
	for button: BaseButton in _ui.buttons():
		if button.has_meta(&"linked"):
			continue
		button.set_meta(&"linked", true)
		button.focus_entered.connect(_click.bind("ui_hover"))
		if button.get_parent() is GameUi.DraftCards:
			button.mouse_entered.connect(_click.bind("draft_hover"))
		else:
			var back: bool = button is Button and button.text.begins_with("Retour")
			button.pressed.connect(_click.bind("ui_back" if back else "ui_accept"))


func _click(event: String) -> void:
	if _sound != null:
		_sound.play_event(event)


func _welcome() -> void:
	var words := _site_name(_site)
	if words.is_empty():
		_guide.say("welcome")
	else:
		_guide.say("welcome_site", {"site": words})


# --- Le Kyste ---


func _unhandled_input(event: InputEvent) -> void:
	if _world == null or _ui.screen != &"hud" or _kyste != null or _changing:
		return
	if event.is_action_pressed("cyst") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_open_kyste()


## À l'abri seulement : rien à transmettre, aucune ébauche en attente, une fois par palier.
func _open_kyste() -> void:
	var me := _world.me
	var lineage: Dictionary = _world.source().call("lineage")
	var why := ""
	if lineage.is_empty() or me.get("id", 0) == 0 or _world.complete:
		return
	if me["tier"] > me["lineage_tier"] or me["drafts_open"] > 0:
		why = "Le Kyste se forme à l'abri : divise-toi d'abord."
	elif int(lineage["tier"]) <= _kyste_tier:
		why = "La coque a déjà servi. Transmets un palier de plus."
	if not why.is_empty():
		_ui.tell(why)
		return
	_world.process_mode = PROCESS_MODE_DISABLED
	_guide.process_mode = PROCESS_MODE_DISABLED
	_ui.close_drafts()
	_ui.open(&"none")
	_kyste = Kyste.new(_world, lineage["recipe"], _pocket)
	_kyste.closed.connect(_close_kyste)
	_kyste.applied.connect(_reshape)
	_ui.root().add_child(_kyste)
	_link_buttons()
	_sound.play_event("shell_clap", 0.7)


func _close_kyste() -> void:
	_sound.play_event("shell_clap", 0.7)
	_kyste.queue_free()
	_kyste = null
	_world.process_mode = PROCESS_MODE_INHERIT
	_guide.process_mode = PROCESS_MODE_INHERIT
	_ui.open(&"hud")


## La nouvelle forme passe aux règles. Le pont n'a pas encore de commande de remodelage : à
## défaut, l'eau est rouverte comme à une reprise de partie, avec cette forme.
func _reshape(recipe: PackedByteArray, pocket: Array) -> void:
	_changing = true
	var lineage: Dictionary = _world.source().call("lineage")
	_pocket = pocket
	_kyste_tier = int(lineage["tier"])
	_progress.count("kyste")
	_sound.play_event("place_organelle")
	if _world.source().has_method("send_reshape"):
		_world.source().call("send_reshape", recipe)
		_close_kyste()
		_store()
		_changing = false
		return
	_past = CellReport.merged(_world.source().call("report"), _past)
	await _draw_curtain(1.0, 0.5)
	_kyste.queue_free()
	_kyste = null
	World.launch = {
		"seed": int(_world.seed_text()),
		"site": _site_number(),
		"recipe": recipe,
		"tier": _kyste_tier,
		"born": _born(),
	}
	await _clear_age()
	_begin(load(WORLD).instantiate())
	_store()
	_draw_curtain(0.0, 0.8)
	_changing = false


## Le JSON rend des flottants : la recette veut des entiers.
static func _whole(items: Array) -> Array:
	var found := []
	for item: Dictionary in items:
		var made := {}
		for key: String in item:
			made[key] = int(item[key])
		found.append(made)
	return found


# --- Sauvegarde et fin de la phase cellule ---


## Écrit la partie en cours. Appelé aux moments sûrs : transmission, bilan, menu, sortie.
func _store() -> void:
	if _world != null:
		var lineage: Dictionary = _world.source().call("lineage")
		if lineage.is_empty():
			return
		(
			_save
			. write(
				{
					"age": "cell",
					"lineage": _lineage,
					"pocket": _pocket,
					"kyste": _kyste_tier,
					"seed": _world.seed_text(),
					"site": _site,
					"recipe": SaveFile.pack(lineage["recipe"]),
					"tier": lineage["tier"],
					"report": CellReport.merged(_world.source().call("report"), _past),
					"temper": _temper,
				}
			)
		)
	elif _shore != null:
		var data: Dictionary = _shore.snapshot()
		data["lineage"] = _lineage
		data["temper"] = _temper
		if _shore.state.has("trame"):
			data["trame"] = _shore.state["trame"]
		_save.write(data)


func _watch_finish(delta: float, me: Dictionary) -> void:
	if not _world.complete:
		return
	_ui.pause_menu().leave.show()
	if _reported or me["drafts_open"] > 0 or me["id"] == 0 or _ui.screen != &"hud":
		_finish_wait = 0.0
		return
	_finish_wait += delta
	if _finish_wait > REPORT_WAIT:
		_reported = true
		_show_report()


func _show_report() -> void:
	_store()
	# Le temps de lire le bilan : la rive et la cuvette de l'Étiage se préparent.
	_loading.prefetch(SHORE)
	Ebb.prepare()
	var card := CellReport.card(
		CellReport.merged(_world.source().call("report"), _past), _world.source().call("ranking")
	)
	card.chosen.connect(_on_report_choice)
	_ui.present(card)
	_link_buttons()
	_shoot("05-bilan", 1.0)
	if _options.has("autoplay"):
		await get_tree().create_timer(4.0).timeout
		_leave_water()


func _on_report_choice(id: StringName) -> void:
	if id == &"leave":
		_leave_water()
	else:
		_ui.open(&"hud")


# --- Sortie de l'eau et créature ---


## Sortir de l'eau : l'Étiage joué, puis la rive se construit sous le passage.
func _leave_water() -> void:
	if _changing or _world == null:
		return
	_changing = true
	_store()
	var lineage: Dictionary = _world.source().call("lineage")
	var state := {"seed": _world.seed_text(), "cell": SaveFile.pack(lineage["recipe"])}
	var life := TramePassage.life_of(_world.source(), lineage)
	_ui.close_drafts()
	_ui.open(&"none")
	_guide.process_mode = PROCESS_MODE_DISABLED
	var ebb := Ebb.new(_world, lineage["recipe"], _options.has("autoplay"))
	ebb.shot_wanted.connect(_shoot)
	var trame := TramePassage.ahead(life, str(_site))
	ebb.breath_elsewhere = ClassDB.class_exists("TrameSim")
	add_child(ebb)
	_world.process_mode = PROCESS_MODE_DISABLED
	get_tree().create_timer(EBB_FADE).timeout.connect(_hide_water.bind(_world))
	_sound.set_danger(0.0)
	await ebb.done
	await TramePassage.between(self, state, life, ebb, trame)
	_progress.count("breath")
	_enter_shore(state, ebb)


## Sous l'Étiage, ni l'eau ni ses calques (la loupe) ne sont dessinés.
func _hide_water(world: Variant) -> void:
	if not is_instance_valid(world) or world != _world:
		return
	_world.hide()
	for child in _world.get_children():
		if child is CanvasLayer:
			child.hide()


func _enter_shore(state: Dictionary, ebb: Node = null) -> void:
	_changing = true
	var resumed: bool = state.get("age", "") == "shore"
	var words := PackedStringArray(
		["Des milliers de générations plus tard,", "ses filles marchent sur la rive."]
	)
	if resumed:
		words = PackedStringArray(["Au bord de l'eau"])
	_shoot("06-passage", 1.0 if resumed else 3.0)
	if ebb == null:
		await _passage.climb(words, 1.6 if resumed else Passage.RISE_SECONDS)
	else:
		_shoot("06d-lumiere", 1.7)
		await ebb.whiten("\n".join(words))
	await get_tree().create_timer(0.4).timeout
	var veil := await _loading.behind(
		[SHORE], &"shore", "La rive se dessine…", _build_shore.bind(state)
	)
	_ui.open(&"shore")
	if ebb == null:
		await veil.lift()
		await _passage.surface()
	else:
		# La lumière de l'Étiage a dit sa phrase : le rideau s'ouvre droit sur la rive.
		ebb.queue_free()
		await veil.lift()
	_changing = false


func _build_shore(state: Dictionary) -> void:
	_curtain.color = Color(0.0, 0.0, 0.0, 0.0)
	state["site"] = _site
	state["temper"] = _temper
	FirstRun.welcome(MEMORY, _lineage, state, _options)
	_progress.count("place.%s" % _site)
	_shore = load(SHORE).new()
	_shore.state = state
	_shore.options = _options
	_shore.shot_wanted.connect(_shoot)
	_shore.saved.connect(_store)
	_shore.ended.connect(_on_shore_ended)
	_shore.counted.connect(_progress.count)
	_shore.spoke.connect(_ui.tell)
	_shore.loading_progress.connect(_loading.report)
	add_child(_shore)
	move_child(_shore, 0)
	_shore.talks = _guide.enabled
	await _shore.opened
	_shore.wear(_ui.root())
	_shore.add_child(Shine.new(_shore))
	_store()
	TramePassage.portrait_later(_shore, _options)


## Fin d'une nuit, bonne ou mauvaise. `rows` : ce que la rive a compté.
func _on_shore_ended(won: bool, title: String, lead: String, rows: Array) -> void:
	_store()
	# Les trois chiffres de la journée en grand, le reste en liste.
	var figures := []
	var kept := []
	for row: Array in rows:
		if FIGURES.has(row[0]):
			figures.append([row[1], FIGURES[row[0]]])
		else:
			kept.append(row)
	var next := [&"again", "Vivre un jour de plus", &"resume"]
	if not won:
		next = [&"again", "Repartir de la rive", &"resume"]
	var card := ResultCard.new(
		title, lead, kept, [next, [&"home", "Menu principal", &"back"]], figures, [], won
	)
	card.chosen.connect(_on_shore_choice)
	_ui.present(card)
	_link_buttons()
	_shoot("12-aube" if won else "11-mort", 1.2)
	if _options.has("autoplay"):
		await get_tree().create_timer(4.0).timeout
		if won or _tally.has("died"):
			print("GAME: end of the tour")
			_leave_game()
		else:
			_tally["died"] = 1
			_on_shore_choice(&"again")


func _on_shore_choice(id: StringName) -> void:
	if id == &"home":
		_go_home()
		return
	_ui.open(&"none")
	await _draw_curtain(1.0, 0.5)
	_shore.restart()
	_store()
	_ui.open(&"shore")
	_draw_curtain(0.0, 0.8)


## Le paysage de la rive relit les réglages d'image dès qu'ils changent.
func _on_video_changed(_key: String) -> void:
	if _shore == null:
		return
	var land: Variant = _shore.get("land")
	if land != null and land.has_method("apply_video"):
		land.apply_video()


func _on_guide_toggled(on: bool) -> void:
	_guide.enabled = on
	if _shore != null:
		_shore.talks = on


func _on_guide_spoke(words: String, danger: bool) -> void:
	_ui.tell(words, danger)
	if danger:
		_shoot("guide-danger", 0.2)
	if _options.has("autoplay") and not words.is_empty():
		print("GUIDE: %5.1f s  %s" % [_played, words])


func _on_event(event: Dictionary) -> void:
	var type: int = event["type"]
	_tally[type] = _tally.get(type, 0) + 1
	_guide.hear(event)
	match type:
		World.BORN:
			_ui.show_birth(event["sister"], _world.me["lineage_tier"])
			if _tally.has(World.DIED):
				_sound.play_event("rebirth")
		World.ATE:
			_sound.play_bite(
				event["kind"], event["streak"], BITES[clampi(event["kind"], 0, BITES.size() - 1)]
			)
			if event["streak"] >= 3:
				_shoot("2-manger", 0.25)
		World.TIER_UP:
			_sound.play_event("tier_up")
			_shoot("palier", 0.45)
		World.TOUCHED:
			_sound.play_event("hit", 0.7)
		World.GRAZED:
			_sound.play_event("graze")
		World.DIVIDED:
			_sound.play_event("divide")
		World.DRAFTS:
			_ui.offer(_world.drafts(), _world)
			_sound.play_event("draft_offer")
			_shoot("3-ebauches", 1.2)
		World.DRAFTED:
			_sound.play_event("draft_pick")
			_ui.close_drafts()
			if not _world.complete:
				_ui.tell("%s : former un Kyste et placer tes organites" % Bindings.key_name("cyst"))
			_store()
		World.DIED:
			_sound.play_event("death")
			_ui.close_drafts()
			_ui.show_death(_cause(event), event["lost"])
			_world.set_reckless(false)
			_shoot("4-mort", 0.8)


func _cause(event: Dictionary) -> String:
	var hunter := _world.seen_cell(event["id"])
	if hunter.get("owner", 0) != 0:
		return "Par la lignée %s, plus large que toi" % World.Lineages.title(hunter["owner"])
	var temper: int = _world.source().call("temperament", hunter.get("species", 0))
	var words := ("chasseuse %s" % TEMPERS[temper]).strip_edges()
	return "Par une %s, plus large que toi" % words


func _on_screen_changed(screen: StringName) -> void:
	var stopped := screen in [&"pause", &"options", &"result"]
	var mode := PROCESS_MODE_DISABLED if stopped else PROCESS_MODE_INHERIT
	if _world != null:
		_world.process_mode = mode
		_guide.process_mode = mode
	if _shore != null:
		_shore.set_paused(stopped)


func _start_sound() -> void:
	if _sound == null:
		_sound = SoundDirector.new()
		_sound.set_depth(WATER_DEPTH)
		add_child(_sound)
	_sound.set_site(_site)


func _hang_curtain() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_curtain.color = Color(0.0, 0.0, 0.0, 0.0)
	_curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
	_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_curtain)
	layer.add_child(_passage)


func _draw_curtain(to: float, duration: float) -> void:
	var tween := create_tween()
	tween.tween_property(_curtain, "color:a", to, duration)
	await tween.finished


func _knows_opening() -> bool:
	var memory := ConfigFile.new()
	return memory.load(MEMORY) == OK and memory.get_value("opening", "seen", false)


func _remember_opening() -> void:
	var memory := ConfigFile.new()
	memory.load(MEMORY)
	memory.set_value("opening", "seen", true)
	memory.save(MEMORY)


# --- Contrôle : captures et durée ---


func _shoot(title: String, wait: float) -> void:
	if _camera_man != null:
		_camera_man.take(title, wait)


func _run_script(me: Dictionary) -> void:
	if _played > 2.0:
		_shoot("1-debut", 0.0)
	if _options.has("haste") and _played > 5.0 and me["tier"] < World.GOAL and me["id"] != 0:
		_world.force_tier(World.GOAL)
	if _options.has("ripe") and _played > float(_options["ripe"]):
		_options.erase("ripe")
		_world.force_tier(me["tier"] + 1)
	if _options.has("doom") and _played > float(_options["doom"]):
		_options.erase("doom")
		_world.set_reckless(true)
	if _options.has("seconds") and _played > float(_options["seconds"]):
		print("GAME: %.0f s, tier %d, lineage %d" % [_played, me["tier"], me["lineage_tier"]])
		print("GAME: events by type %s" % _tally)
		_leave_game()
