extends Node
## Le jeu : choix du lieu, ouverture, puis la partie de la phase cellule en solo contre des
## lignées tenues par des bots.
##
## Arguments après `--` : `--start=globe|opening|play` (globe par défaut), `--autoplay` (pilote
## de démonstration), `--shots=<dossier>`, `--seconds=N` (quitte après N secondes de partie),
## `--ripe=N` (force un palier après N secondes), `--doom=N` (le pilote cherche la mort après
## N secondes, une fois), et ceux de `cell_proof.gd`.

const GameUi := preload("res://game/game_ui.gd")
const Guide := preload("res://game/guide.gd")
const Photographer := preload("res://game/photographer.gd")
const Progress := preload("res://game/progress/progress.gd")
const Sites := preload("res://globe/sites.gd")
const SoundDirector := preload("res://audio/sound_director.gd")
const World := preload("res://game/game_world.gd")
const GLOBE := "res://scenes/globe_proof.tscn"
const OPENING := "res://scenes/opening_proof.tscn"
const WORLD := "res://scenes/game_world.tscn"
const MEMORY := "user://memory.cfg"
## Dès la deuxième partie, on ne revoit que la fin de l'ouverture (décision 29).
const SHORT_OPENING_AT := 46.0
## La goutte a laissé la place à la cellule : inutile d'attendre la fin de la séquence.
const OPENING_OVER_AT := 57.4
const TOP_TIER := 7.0
## Profondeur du son quand aucun site n'est choisi ; un site pose la sienne.
const WATER_DEPTH := 0.25
## Force du son de chaque bouchée : miette, fibre, goutte, perle, proie.
const BITES: Array[float] = [0.35, 0.5, 0.7, 1.0, 1.0]
const SIZE := Vector2i(1920, 1080)

var _options := {}
var _site: StringName = &""
var _stage: Node
var _world: World
var _ui := GameUi.new()
var _guide := Guide.new()
var _progress := Progress.new()
var _sound: SoundDirector
var _camera_man: Photographer
var _curtain := ColorRect.new()
var _changing := false
var _played := 0.0
var _tally := {}


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	if _options.has("shots"):
		get_window().borderless = true
		get_window().size = SIZE
		get_window().position = DisplayServer.screen_get_position()
		_camera_man = Photographer.new(_options["shots"])
		add_child(_camera_man)
	_progress.attach(_ui)
	add_child(_ui)
	add_child(_progress)
	_ui.quit_wanted.connect(get_tree().quit)
	_ui.screen_changed.connect(_on_screen_changed)
	_ui.draft_chosen.connect(func(index: int) -> void: _world.choose(index))
	_guide.process_mode = PROCESS_MODE_DISABLED
	_guide.spoke.connect(_on_guide_spoke)
	add_child(_guide)
	_ui.guide_toggled.connect(func(on: bool) -> void: _guide.enabled = on)
	_ui._guide_switch.button_pressed = _guide.enabled
	_hang_curtain()
	match _options.get("start", "globe"):
		"play":
			_begin(load(WORLD).instantiate())
		"opening":
			_open_story()
		_:
			_choose_site()


func _process(delta: float) -> void:
	if _world == null:
		if _stage != null and _stage.get("cell_scene") != null and _stage.time >= OPENING_OVER_AT:
			_stage.time = _stage.DURATION
		return
	if _world.process_mode == PROCESS_MODE_DISABLED:
		return
	var me := _world.me
	_ui.show_player(me)
	_guide.watch(_world, _ui._veil.visible)
	_sound.set_danger(_world.danger)
	_sound.set_player_size(me["tier"] / TOP_TIER)
	_sound.set_effort(me["bursting"], me["burst_wait"])
	_played += delta
	_run_script(me)


func _choose_site() -> void:
	_stage = load(GLOBE).instantiate()
	_stage.site_chosen.connect(_on_site_chosen)
	add_child(_stage)
	if _options.has("autoplay"):
		_stage._step(1)
		await get_tree().create_timer(3.0).timeout
		_stage._confirm()


func _on_site_chosen(id: StringName) -> void:
	if _changing:
		return
	_changing = true
	_site = id
	await _draw_curtain(1.0, 0.6)
	_stage.queue_free()
	_stage = null
	# Une image d'écart : le globe rend sa mémoire avant que l'ouverture prenne la sienne.
	await get_tree().process_frame
	_open_story()
	_draw_curtain(0.0, 0.6)
	_changing = false


func _open_story() -> void:
	_start_sound()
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
	_world.happened.connect(_on_event)
	add_child(_world)
	move_child(_world, 0)
	_world.set_process(true)
	_progress.begin(_world, _sound)
	print("GAME: play, seed %s" % _world._options["seed"])
	_ui.open(&"hud")
	for button: BaseButton in _ui.buttons():
		button.focus_entered.connect(_sound.play_event.bind("ui_hover"))
		if button.get_parent() is GameUi.DraftCards:
			button.mouse_entered.connect(_sound.play_event.bind("draft_hover"))
		else:
			button.pressed.connect(_sound.play_event.bind("ui_confirm"))
	_guide.process_mode = PROCESS_MODE_INHERIT
	_welcome()


func _welcome() -> void:
	for site: Dictionary in Sites.ALL:
		if site["id"] == _site:
			_guide.say("welcome_site", {"site": site["name"]})
			return
	_guide.say("welcome")


func _on_guide_spoke(words: String, danger: bool) -> void:
	_ui.tell(words)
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
			_shoot("3-ebauches", 1.2)
		World.DRAFTED:
			_sound.play_event("draft_pick")
			_ui.close_drafts()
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
	return "Par une chasseuse plus large que toi"


func _on_screen_changed(screen: StringName) -> void:
	if _world != null:
		var stopped := screen in [&"pause", &"options"]
		_world.process_mode = PROCESS_MODE_DISABLED if stopped else PROCESS_MODE_INHERIT
		_guide.process_mode = _world.process_mode


func _start_sound() -> void:
	if _sound == null:
		_sound = SoundDirector.new()
		_sound.set_depth(WATER_DEPTH)
		_sound.set_site(_site)
		add_child(_sound)


func _hang_curtain() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_curtain.color = Color(0.0, 0.0, 0.0, 0.0)
	_curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
	_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_curtain)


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
	if _options.has("ripe") and _played > float(_options["ripe"]):
		_options.erase("ripe")
		_world.force_tier(me["tier"] + 1)
	if _options.has("doom") and _played > float(_options["doom"]):
		_options.erase("doom")
		_world.set_reckless(true)
	if _options.has("seconds") and _played > float(_options["seconds"]):
		print("GAME: %.0f s, tier %d, lineage %d" % [_played, me["tier"], me["lineage_tier"]])
		print("GAME: events by type %s" % _tally)
		get_tree().quit()
