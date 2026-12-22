extends Node
## La Strate dans la partie (spec 007) : compte les événements, annonce, rappelle, récapitule,
## porte les parures et ouvre l'écran. Tout est côté affichage.
##
## Arguments après `--` : `--strate-echelle=0.3` (seuils abaissés), `--strate-profil=<chemin>`.
## À seuils abaissés, la partie écrit dans un profil d'essai ; en démonstration, nulle part,
## et rien ne s'annonce ni ne se porte.

const Catalog := preload("res://game/progress/catalog.gd")
const Profile := preload("res://game/progress/profile.gd")
const Tracker := preload("res://game/progress/tracker.gd")
const GameUi := preload("res://game/game_ui.gd")
const World := preload("res://game/game_world.gd")
const Photographer := preload("res://game/photographer.gd")
const SoundDirector := preload("res://audio/sound_director.gd")
const Buses := preload("res://audio/sound_buses.gd")
const Membrane := preload("res://ui/membrane.gd")
const VesicleButton := preload("res://ui/vesicle_button.gd")
const Colony := preload("res://ui/colony.gd")
const Chips := preload("res://game/chips.gd")
const Announce := preload("res://ui/strate/announce.gd")
const Screen := preload("res://ui/strate/screen.gd")
const Lineages := preload("res://editor/lineages.gd")
const Adornment := preload("res://ui/strate/adornment.gd")

## Entre deux gouttes, en secondes de jeu.
const SPACING := 15.0
## Au-delà, une menace est trop proche pour annoncer quoi que ce soit.
const CALM := 0.05
## Le rappel s'efface après ce temps.
const HINT_SECONDS := 4.0
## « Approcher » : la moitié faite, ou trois pas restants.
const NEAR_STEPS := 3

var tracker: Tracker

var _options := {}
var _ui: GameUi
var _world: World
var _sound: SoundDirector
var _screen: Screen
var _announce := Announce.new()
var _hint := Chips.new([&"left"] as Array[StringName])
var _recap := Label.new()
var _entry: VesicleButton
var _adornment := Adornment.new()
var _camera_man: Photographer
var _dressed := true
var _queue: Array[Dictionary] = []
var _wait := 0.0
var _spacing := SPACING
var _hint_left := 0.0
var _seconds := 0.0
var _clock := 0.0
var _last_hint := ""


## À appeler avant que l'interface entre dans l'arbre : le bouton de pause y prend son encre.
func attach(ui: GameUi) -> void:
	_ui = ui
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	# Une démonstration ordinaire ne lit ni n'écrit de profil et ne porte rien : les captures
	# des autres scènes restent celles d'un joueur neuf.
	var essay := _options.has("strate-echelle")
	var path := "user://strate-essai.cfg" if essay else "user://strate.cfg"
	if _options.has("autoplay") and not essay and not _options.has("strate-profil"):
		path = ""
		_dressed = false
	var profile := Profile.new(_options.get("strate-profil", path))
	profile.load_file()
	print(
		(
			"STRATE: profile %s, %d unlocked %s"
			% [profile.path, profile.unlocked.size(), profile.counts]
		)
	)
	tracker = Tracker.new(profile)
	if _options.has("strate-echelle"):
		tracker.scale = float(_options["strate-echelle"])
		_spacing = 7.0
	tracker.unlocked.connect(_on_unlocked)
	tracker.advanced.connect(_on_advanced)

	_entry = VesicleButton.new("Strate", &"garner")
	_ui.pause_menu().add_button(_entry)
	_ui.pause_menu().move_child(_entry, _entry.get_index() - 2)
	_entry.pressed.connect(open_screen)


func _ready() -> void:
	_screen = Screen.new(tracker)
	for part: Control in [_hint, _announce, _screen]:
		_ui.root().add_child(part)
	_hint.hide()
	_screen.closed.connect(_on_screen_closed)
	_recap.theme_type_variation = &"Detail"
	_ui.veil().add_note(_recap)
	_ui.screen_changed.connect(_on_ui_screen)
	if _options.has("shots"):
		_camera_man = Photographer.new(_options["shots"])
		add_child(_camera_man)
	# Après le monde : la teinte réécrit ce qu'il vient de dessiner.
	process_priority = 10


func begin(world: World, sound: SoundDirector) -> void:
	_world = world
	_sound = sound
	tracker.begin_game()
	_world.happened.connect(_on_event)
	_adornment.z_index = 1
	_world.add_overlay(_adornment)
	_note_organs.call_deferred()


## La partie quitte l'écran : la parure sort du monde avant qu'il disparaisse.
func leave() -> void:
	if _world == null:
		return
	_world.happened.disconnect(_on_event)
	_adornment.get_parent().remove_child(_adornment)
	_world = null
	_queue.clear()
	_announce.dismiss()
	_hint.hide()
	tracker.profile.save()


## Les organites que la lignée a portés, pour la couche des organes de la Strate.
func _note_organs() -> void:
	if _world == null:
		return
	var lineage: Dictionary = _world.source().call("lineage")
	if lineage.is_empty():
		return
	for item: Dictionary in _world.source().call("cell_organelles", lineage["recipe"]):
		var counter := "organ.%d" % item["kind"]
		if tracker.profile.count(counter) == 0:
			count(counter)


## Un fait de l'âge de la créature.
func count(counter: String) -> void:
	tracker.count(counter)
	tracker.profile.save()


func open_from_home() -> void:
	_portray()
	_screen.open()


func open_screen() -> void:
	_announce.dismiss()
	_hint.hide()
	_ui.pause_menu().hide()
	_portray()
	_screen.open()


## Sa cellule dans la Strate : celle de la partie, sinon la forme de la dernière lignée.
func _portray() -> void:
	var world: Node = _world if _world != null else get_parent().get("_stage")
	var recipe := PackedByteArray()
	if _world != null:
		recipe = _world.source().call("lineage").get("recipe", recipe)
	if recipe.is_empty():
		var memory := ConfigFile.new()
		memory.load("user://memory.cfg")
		var id: String = memory.get_value("lineage", "last", "")
		recipe = Lineages.recipe(id if not Lineages.find(id).is_empty() else "darter")
	_screen.show_cell(world, recipe)


func _input(event: InputEvent) -> void:
	if _screen == null or not _screen.visible:
		return
	var pad_start: bool = (
		event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START
	)
	if event.is_action_pressed("ui_cancel") or pad_start:
		_screen.close()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_clock += delta
	if _world == null:
		_menu_entry()
		if _ui.screen == &"shore":
			_tell_shore(delta)
		return
	var me := _world.me
	_wear_cosmetics(me)
	if _world.process_mode == PROCESS_MODE_DISABLED:
		return
	tracker.watch(me, _world.seen_cells())
	_seconds += delta
	if _seconds >= 1.0:
		_seconds -= 1.0
		tracker.profile.add("seconds")
	_tell(delta, me)
	if _options.has("strate-fin") and _camera_man != null:
		_end_tour()


## La parure n'est pas toujours dans un monde : on la libère avec soi.
func _notification(what: int) -> void:
	if (
		what == NOTIFICATION_PREDELETE
		and is_instance_valid(_adornment)
		and not _adornment.is_inside_tree()
	):
		_adornment.free()


func _exit_tree() -> void:
	if tracker != null:
		tracker.profile.save()


func _on_event(event: Dictionary) -> void:
	if event["type"] == World.TIER_UP or event["type"] == World.DRAFTED:
		_note_organs()
	var rival := false
	if event["type"] == World.DIED:
		rival = _world.seen_cell(event["id"]).get("owner", 0) != 0
	tracker.hear(event, rival, _world.me.get("tier", 0))
	match int(event["type"]):
		World.DIED:
			_announce.dismiss()
			_hint.hide()
			_recap.text = _summary() if _dressed else ""
			tracker.profile.save()
			_shoot("strate-recap", 1.0)
		World.DIVIDED:
			tracker.profile.save()
			if tracker.profile.prefs.get("voice", "") == "sigh":
				# Une voix de la banque, jouée bien plus bas : le soupir.
				_sound._play("voice_2", Buses.SFX, -5.0, -10.0)


func _on_unlocked(deposit: Dictionary) -> void:
	print("STRATE: unlocked %s" % deposit["id"])
	# Le rappel de ce dépôt n'a plus rien à dire.
	if _last_hint.begins_with(deposit["name"]):
		_hint_left = 0.0
	if _dressed:
		_queue.append(deposit)


func _on_advanced(deposit: Dictionary, left: int) -> void:
	if not _dressed:
		return
	var need := tracker.need(deposit)
	if left > NEAR_STEPS and left > need / 2:
		return
	var words := "%s : %s" % [deposit["name"], Catalog.left_words(deposit, left)]
	# Une seule piste à la fois : la plus proche, tant que son rappel est affiché.
	if _hint_left > 1.0 and left > 2 and words != _last_hint:
		return
	_last_hint = words
	_hint.say(&"left", words)
	_hint_left = HINT_SECONDS


## La goutte attend le calme : pas de menace, pas de voile de mort, pas d'ébauches ouvertes.
func _tell(delta: float, me: Dictionary) -> void:
	var calm: bool = (
		_world.danger < CALM
		and me.get("id", 0) != 0
		and _ui.screen == &"hud"
		and not _ui.veil().visible
		and not _ui.drafting_shown()
	)
	_wait -= delta
	if not calm and _world.danger >= CALM:
		_announce.dismiss()
	if calm and not _queue.is_empty() and _wait <= 0.0 and not _announce.busy():
		_announce.say(_queue.pop_front(), _ui.root().size)
		_wait = _spacing
		_sound.play_event("draft_pick")
		_shoot("strate-annonce", 1.6)
	_hint_left -= delta
	_hint.visible = calm and _hint_left > 0.0
	if _hint.visible:
		_hint.reset_size()
		_hint.position = Vector2(GameUi.MARGIN, _ui.hud_top() - 124.0)
		if _hint_left < HINT_SECONDS - 0.6:
			_shoot("strate-rappel", 0.0)


func _tell_shore(delta: float) -> void:
	_wait -= delta
	if not _queue.is_empty() and _wait <= 0.0 and not _announce.busy():
		_announce.say(_queue.pop_front(), _ui.root().size)
		_wait = _spacing


func _summary() -> String:
	var run := tracker.run
	var lines := PackedStringArray()
	var deeds := PackedStringArray()
	for pair: Array in [["bites", "bouchée"], ["divided", "division"], ["grazed", "frôlement"]]:
		deeds.append(Catalog.many(run.get(pair[0], 0), pair[1]))
	lines.append("%s : %s" % [Screen.title_of(tracker.profile.prefs), ", ".join(deeds)])
	var won := PackedStringArray()
	for id in tracker.run_unlocked:
		won.append(Catalog.find(id)["name"])
	lines.append("Déposé cette partie : " + (", ".join(won) if won.size() > 0 else "rien encore"))
	var closest := _closest()
	if not closest.is_empty():
		var left := tracker.need(closest) - tracker.value(closest)
		lines.append("%s : %s" % [closest["name"], Catalog.left_words(closest, left)])
	return "\n".join(lines)


## Le dépôt manquant le plus avancé, en proportion.
func _closest() -> Dictionary:
	var found := {}
	var best := 0.0
	for deposit in Catalog.DEPOSITS:
		if tracker.profile.unlocked.has(deposit["id"]):
			continue
		var share := float(tracker.value(deposit)) / tracker.need(deposit)
		if share > best and share < 1.0:
			best = share
			found = deposit
	return found


## La parure suit le contour réel de la cellule ; son corps et son pigment ne changent pas.
func _wear_cosmetics(me: Dictionary) -> void:
	var state := _world.seen_cell(me.get("id", 0))
	if state.is_empty() or not _dressed:
		_adornment.vanish()
		return
	var prefs := tracker.profile.prefs
	_adornment.motif = prefs.get("motif", "")
	_adornment.glow = prefs.get("glow", "")
	_adornment.sheen = prefs.get("sheen", "")
	var radius: float = state["radius"] * (1.0 + state["pulse"])
	var outline: PackedFloat32Array = _world.outline_of(state["row"])
	_adornment.place(state["pos"], radius, state["heading"], outline)


func _on_ui_screen(screen: StringName) -> void:
	if screen != &"pause" and _screen.visible:
		_screen.hide()
	if screen != &"hud":
		_announce.dismiss()
		_hint.hide()


func _on_screen_closed() -> void:
	var game := get_parent()
	if _ui.screen == &"pause":
		_ui.pause_menu().open()
		_entry.grab_focus()
	elif _ui.screen == &"home":
		_ui.home().open()
		_ui.home().strate.grab_focus()
	elif game.get("_stage") != null:
		game._stage.process_mode = PROCESS_MODE_INHERIT


## Sur le globe, avant la partie : un bouton en bas à droite (ou Select, ou C).
func _menu_entry() -> void:
	var stage: Node = get_parent().get("_stage")
	var on_globe := stage != null and stage.has_signal("site_chosen")
	if on_globe and _ui.root().get_node_or_null("StrateMenu") == null:
		var menu := Colony.new(260.0)
		menu.name = "StrateMenu"
		var button: VesicleButton = menu.add_button(VesicleButton.new("Strate", &"garner"))
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_open_from_menu)
		_ui.root().add_child(menu)
		_ui.root().move_child(_screen, -1)
		menu.show()
	var held := _ui.root().get_node_or_null("StrateMenu") as Control
	if held != null:
		held.visible = on_globe and not _screen.visible
		held.position = _ui.root().size - held.size - Vector2.ONE * GameUi.MARGIN
		if held.visible and _options.has("strate-globe"):
			_globe_tour()


func _unhandled_key_input(event: InputEvent) -> void:
	if _world == null and event.is_pressed() and not event.is_echo() and event.keycode == KEY_C:
		_open_from_menu()


func _unhandled_input(event: InputEvent) -> void:
	if (
		_world == null
		and event is InputEventJoypadButton
		and event.pressed
		and event.button_index == JOY_BUTTON_BACK
	):
		_open_from_menu()


func _open_from_menu() -> void:
	var stage: Node = get_parent().get("_stage")
	if _screen.visible or stage == null or not stage.has_signal("site_chosen"):
		return
	stage.process_mode = PROCESS_MODE_DISABLED
	open_screen()


# --- Contrôle : captures ---


func _shoot(title: String, wait: float) -> void:
	if _camera_man != null:
		_camera_man.take(title, wait)


## `--strate-fin=N` : après N secondes de partie, ouvre pause puis Strate et les photographie.
func _end_tour() -> void:
	if _clock < float(_options["strate-fin"]) or _ui.veil().visible:
		return
	_options.erase("strate-fin")
	_ui.open(&"pause")
	await get_tree().create_timer(0.6).timeout
	_camera_man.take("strate-pause", 0.0)
	await get_tree().create_timer(0.4).timeout
	open_screen()
	_camera_man.take("strate-ecran", 0.8)
	await get_tree().create_timer(1.4).timeout
	_screen.close()
	_ui.open(&"hud")
	_camera_man.take("strate-paree", 2.0)


## `--strate-globe` : photographie le bouton du menu et l'écran ouvert depuis lui, puis quitte.
func _globe_tour() -> void:
	_options.erase("strate-globe")
	await get_tree().create_timer(3.0).timeout
	_camera_man.take("strate-menu", 0.0)
	await get_tree().create_timer(0.3).timeout
	_open_from_menu()
	_camera_man.take("strate-ecran-menu", 0.8)
	await get_tree().create_timer(1.5).timeout
	get_tree().quit()
