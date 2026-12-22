extends "res://ui/cell_ui.gd"
## Interface de la partie : le HUD « Membrane », plus ce que la spec 004 apporte (répit, série,
## effort, division, ébauches, mort). Tout vient de `player()`, `drafts()` et `events()`.

signal draft_chosen(index: int)
signal guide_toggled(on: bool)

const Chips := preload("res://game/chips.gd")
const DeathVeil := preload("res://game/death_veil.gd")
const DraftCards := preload("res://game/draft_cards.gd")
const TierLens := preload("res://ui/tier_lens.gd")
const VesicleSwitch := preload("res://ui/vesicle_switch.gd")

var _status := Chips.new([&"shield", &"streak", &"risk"] as Array[StringName])
var _notice := Chips.new([&"notice"] as Array[StringName], Control.SIZE_SHRINK_CENTER)
var _prompt := Chips.new([&"divide"] as Array[StringName], Control.SIZE_SHRINK_CENTER)
var _cards := DraftCards.new()
var _veil := DeathVeil.new()
var _guide_switch := VesicleSwitch.new()
var _longest_wait := 0.0
var _longest_burst := 0.0


func _init() -> void:
	super()
	for part: Control in [_status, _notice, _prompt, _cards]:
		_root.add_child(part)
		part.hide()
	_root.add_child(_veil)
	# Le voile passe sous les menus : la pause reste lisible pendant une mort.
	_root.move_child(_veil, 0)
	_cards.chosen.connect(func(index: int) -> void: draft_chosen.emit(index))
	_add_guide_option()


func _process(delta: float) -> void:
	super(delta)
	_center(_notice, 118.0)
	_center(_prompt, _root.size.y - 150.0)
	_center(_cards, _root.size.y - _cards.size.y - MARGIN)


func _unhandled_input(event: InputEvent) -> void:
	# Avant la partie, l'ouverture et le globe gardent leurs touches ; en jeu, B ne met pas
	# en pause.
	var pad_back: bool = event is InputEventJoypadButton and event.button_index == JOY_BUTTON_B
	if screen == &"none" or (screen == &"hud" and pad_back):
		return
	super(event)


func open(wanted: StringName) -> void:
	super(wanted)
	for part: Control in [_status, _notice, _prompt]:
		part.visible = wanted == &"hud"
	_cards.visible = wanted == &"hud" and _cards.get_meta(&"open", false)


func buttons() -> Array[Node]:
	return _root.find_children("*", "BaseButton", true, false)


## Bandeau du guide ; un texte vide le retire.
func tell(words: String) -> void:
	_notice.say(&"notice", words)


## Une ligne de plus dans les options, juste avant « Retour ».
func _add_guide_option() -> void:
	var row: HBoxContainer = _options._row("Guide pendant la partie")
	_guide_switch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_guide_switch.button_pressed = true
	row.add_child(_guide_switch)
	_guide_switch.join(_options.inlay)
	_guide_switch.toggled.connect(func(on: bool) -> void: guide_toggled.emit(on))
	var pebble := row.get_parent()
	_options.move_child(pebble, pebble.get_index() - 1)


func show_player(me: Dictionary) -> void:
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
	var risk: int = me["tier"] - me["lineage_tier"]
	var words := ""
	if alive and risk > 0:
		words = "À transmettre : %d palier%s" % [risk, "s" if risk > 1 else ""]
	_status.say(&"risk", words)
	var ready_for: int = me["drafts_ready"] if alive else 0
	_prompt.say(
		&"divide", "F  ou  Y   Se diviser   %d ébauches" % ready_for if ready_for > 0 else ""
	)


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
