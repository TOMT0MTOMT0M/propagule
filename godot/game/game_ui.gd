extends "res://ui/cell_ui.gd"
## Interface de la partie : le HUD « Membrane », plus ce que la spec 004 apporte (répit, série,
## effort, division, ébauches, mort). Tout vient de `player()`, `drafts()` et `events()`.

signal draft_chosen(index: int)
signal guide_toggled(on: bool)

const CellNotes := preload("res://game/cell_notes.gd")
const Chips := preload("res://game/chips.gd")
const DeathVeil := preload("res://game/death_veil.gd")
const DraftCards := preload("res://game/draft_cards.gd")
const MainMenu := preload("res://game/main_menu.gd")
const ResultCard := preload("res://game/result_card.gd")
const Catalog := preload("res://game/progress/catalog.gd")
const Keycap := preload("res://ui/keycap.gd")
const TierLens := preload("res://ui/tier_lens.gd")
const VesicleSwitch := preload("res://ui/vesicle_switch.gd")

var _status := Chips.new([&"shield", &"streak", &"risk", &"surplus"] as Array[StringName])
var _notice := Chips.new([&"notice"] as Array[StringName], Control.SIZE_SHRINK_CENTER)
var _prompt := Chips.new([&"divide"] as Array[StringName], Control.SIZE_SHRINK_CENTER)
var _home := MainMenu.new()
var _cards := DraftCards.new()
var _divide_keys := Node2D.new()
var _divisible := false
var _veil := DeathVeil.new()
var _cell_notes := CellNotes.new()
var _scrim := ColorRect.new()
var _guide_switch := VesicleSwitch.new()
var _longest_wait := 0.0
var _longest_burst := 0.0


func _init() -> void:
	super()
	for part: Control in [_status, _notice, _prompt, _cards]:
		_root.add_child(part)
		part.hide()
	_cell_notes.hide()
	_root.add_child(_cell_notes)
	_root.add_child(_veil)
	_scrim.color = Color(0.01, 0.04, 0.05, 0.42)
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scrim.hide()
	_root.add_child(_scrim)
	_divide_keys.hide()
	_divide_keys.set_meta(&"wide", 0.0)
	_root.add_child(_divide_keys)
	_notice.steady()
	_status.steady()
	# Le voile passe sous les menus : la pause reste lisible pendant une mort.
	_root.move_child(_veil, 0)
	_cards.chosen.connect(func(index: int) -> void: draft_chosen.emit(index))
	_add_guide_option()
	_root.add_child(_home)
	_menus[&"home"] = _home
	_home.options_wanted.connect(open.bind(&"options"))
	_home.credits_wanted.connect(open.bind(&"credits"))
	_credits.closed.connect(open.bind(&"home"))
	_home.quit_wanted.connect(func() -> void: quit_wanted.emit())


func _process(delta: float) -> void:
	super(delta)
	_center(_notice, 34.0)
	_center(_prompt, _root.size.y - 150.0)
	_center(_cards, _root.size.y - _cards.size.y - MARGIN)
	_divide_keys.visible = _divisible and _prompt.is_visible_in_tree()
	_divide_keys.position = _prompt.position + Vector2(-_divide_keys.get_meta(&"wide"), 5.0)


func _unhandled_input(event: InputEvent) -> void:
	# Avant la partie, l'ouverture et le globe gardent leurs touches ; en jeu, B ne met pas
	# en pause.
	var pad_back: bool = event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B
	if screen in [&"none", &"home", &"result"] or (screen in [&"hud", &"shore"] and pad_back):
		return
	if screen == &"credits":
		# On n'en sort que vers le menu : ni pause ni jeu derrière.
		if (
			event.is_action_pressed("ui_cancel")
			or (
				event is InputEventJoypadButton
				and event.pressed
				and event.button_index == JOY_BUTTON_START
			)
		):
			get_viewport().set_input_as_handled()
			open(&"home")
		return
	super(event)


func open(wanted: StringName) -> void:
	super(wanted)
	if wanted == &"hud":
		_show_divide_keys()
	for part: Control in [_status, _notice, _prompt]:
		part.visible = wanted == &"hud"
	_notice.visible = wanted in [&"hud", &"shore", &"home"]
	_cell_notes.visible = wanted == &"hud"
	_scrim.visible = wanted == &"result"
	_cards.visible = wanted == &"hud" and _cards.get_meta(&"open", false)


## Replace les menus une fois que leurs tailles sont connues.
func layout_soon() -> void:
	_layout.call_deferred()


## Les mots posés près de la cellule : refus de la bouche, souffle.
func cell_notes() -> CellNotes:
	return _cell_notes


func home() -> MainMenu:
	return _home


## Montre un bilan ; un seul à la fois.
func present(card: ResultCard) -> void:
	if _menus.has(&"result"):
		_menus[&"result"].queue_free()
	_menus[&"result"] = card
	_root.move_child(_scrim, -1)
	_root.add_child(card)
	_layout.call_deferred()
	# Le même écran peut se suivre : on repart de rien.
	screen = &"none"
	open(&"result")


func buttons() -> Array[Node]:
	return _root.find_children("*", "BaseButton", true, false)


## Bandeau du guide ; un texte vide le retire.
func tell(words: String, danger := false) -> void:
	_notice.say(&"notice", words)
	_notice.warn(&"notice", danger)


func veil() -> DeathVeil:
	return _veil


## Des cartes d'ébauches sont à l'écran.
func drafting_shown() -> bool:
	return _cards.visible


func set_guide_option(on: bool) -> void:
	_guide_switch.button_pressed = on


## Refaits à chaque retour au jeu : les touches ont pu changer.
func _show_divide_keys() -> void:
	for old in _divide_keys.get_children():
		_divide_keys.remove_child(old)
		old.queue_free()
	var left := 0.0
	var caps: Array[Keycap] = [
		Keycap.new(&"key", Bindings.key_name("divide")),
		Keycap.new(&"pad", Bindings.pad_name("divide")),
	]
	for cap: Keycap in caps:
		cap.position.x = left
		left += cap.width + 8.0
		_divide_keys.add_child(cap)
	_divide_keys.set_meta(&"wide", left + 4.0)


## Une ligne de plus dans les options, juste avant « Retour ».
func _add_guide_option() -> void:
	var row: HBoxContainer = _options.add_row("Guide pendant la partie")
	_guide_switch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_guide_switch.button_pressed = true
	row.add_child(_guide_switch)
	_guide_switch.join(_options.inlay)
	_guide_switch.toggled.connect(func(on: bool) -> void: guide_toggled.emit(on))


func show_player(me: Dictionary, surplus := "") -> void:
	# Durées pleines : les plus longues vues, pour ne pas recopier la règle.
	_longest_wait = maxf(_longest_wait, me["burst_wait"])
	_longest_burst = maxf(_longest_burst, me["burst_left"])
	var effort := 1.0
	if me["bursting"]:
		effort = me["burst_left"] / _longest_burst
	elif me["burst_wait"] > 0.0:
		effort = 1.0 - me["burst_wait"] / _longest_wait
	var state := {
		"tier": me["tier"],
		"growth": me["progress"],
		"energy": me["energy"],
		"charges": [effort, me["gut"], me["energy"]],
	}
	show_state(state, me["pos"])
	var alive: bool = me["id"] != 0
	if screen == &"hud" and (me["bursting"] or me["burst_wait"] > 0.0 or me["streak"] > 1):
		_hud.wake()
	_status.say(
		&"shield",
		"Répit de naissance  %d s" % ceili(me["protected_left"]) if me["protected"] else ""
	)
	var streak := ""
	if alive and me["streak"] > 1:
		streak = "Série  %d%s" % [me["streak"], "   en appétit" if me["appetite"] else ""]
	_status.say(&"streak", streak)
	_status.say(&"surplus", surplus)
	var risk: int = me["tier"] - me["lineage_tier"]
	var words := ""
	if alive and risk > 0:
		words = "À transmettre : %d palier%s" % [risk, "s" if risk > 1 else ""]
	_status.say(&"risk", words)
	var ready_for: int = me["drafts_ready"] if alive else 0
	_divisible = ready_for > 0
	var drafts_ready := Catalog.many(ready_for, "ébauche")
	_prompt.say(&"divide", "Se diviser   %s" % drafts_ready if _divisible else "")


func offer(drafts: Array, world: Node) -> void:
	_cards.offer(drafts, world)
	_cards.set_meta(&"open", true)
	_cards.visible = screen == &"hud"


func close_drafts() -> void:
	_cards.set_meta(&"open", false)
	_cards.hide()


func show_death(cause: String, lost: int) -> void:
	var words := "Rien n'est perdu : la lignée garde ce palier."
	if lost > 0:
		words = "%d palier%s non transmis" % [lost, "s" if lost > 1 else ""]
	_veil.fall(cause, words)


func show_birth(sister: bool, tier: int) -> void:
	var from := "Tu reprends une sœur" if sister else "Tu renais dans une eau calme"
	_veil.lift("%s, palier %s" % [from, TierLens.numeral(tier)])


func _asks_for_cyst(_event: InputEvent) -> bool:
	return false


func _center(part: Control, top: float) -> void:
	if part.is_visible_in_tree():
		part.reset_size()
		part.position = Vector2((_root.size.x - part.size.x) * 0.5, top)


func _layout() -> void:
	super()
	_status.position = Vector2(MARGIN, MARGIN)
	_home.position.x = MENU_LEFT
	_credits.position.x = roundf((_root.size.x - _credits.size.x) * 0.5)
	if _menus.has(&"result"):
		_menus[&"result"].position.x = roundf((_root.size.x - _menus[&"result"].size.x) * 0.5)
