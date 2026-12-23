extends VBoxContainer
## Les choix du squelette (corps, pattes) ou de la chair (musculature, corpulence) : une ligne par
## choix, « Hérité » en tête, le prix sur chaque pastille. Sous les lignes, ce que la pastille visée
## (survol ou focus) donnerait, face au corps hérité comme à droite. Rien n'est décidé ici : les
## corps viennent du pont, les prix de `trame_rules.gd`.
##
## Le cuir n'est pas proposé : il ne protège encore de rien et ralentit, ce serait un piège.

signal wanted(choices: Dictionary)
signal aimed(choices: Dictionary)

const Chip := preload("res://editor/trame_chip.gd")
const Cloth := preload("res://editor/trame_cloth.gd")
const Rules := preload("res://editor/trame_rules.gd")
const Words := preload("res://editor/trame_words.gd")
const Membrane := preload("res://ui/membrane.gd")
## Clé du pont -> titre de la ligne, puis le mot de chaque code (0 : hérité).
const ROWS := {
	"size": ["Corps", "Hérité", "Petit", "Moyen", "Grand"],
	"legs": ["Pattes", "Héritées", "Courtes", "Moyennes", "Longues"],
	"brawn": ["Musculature", "Héritée", "Fine", "Moyenne", "Forte"],
	"flesh": ["Corpulence", "Héritée", "Sèche", "Moyenne", "Ronde"],
}
const CHIP := Vector2(105.0, 66.0)
const WORDS_PX := 20
var _keys: Array[String] = []
var _chips := {}
var _titles := {}
var _effect_title: Label
var _effects: Label
var _rules: Rules
var _choices := {}
## Rend le corps que donneraient des choix.
var _compose := Callable()
## La pastille visée : [clé, code].
var _at: Array = []


func _init(keys: Array[String]) -> void:
	_keys = keys
	add_theme_constant_override("separation", 8)
	for key in keys:
		var title := Words.label("", &"Value")
		add_child(title)
		_titles[key] = title
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 6)
		var chips: Array[Button] = []
		for code in 4:
			var chip := Chip.make("", true)
			chip.custom_minimum_size = CHIP
			chip.add_theme_font_size_override("font_size", WORDS_PX)
			Chip.tighten(chip, 6.0)
			chip.pressed.connect(func() -> void: wanted.emit({key: code}))
			var seen := func() -> void: _aim(key, code)
			chip.mouse_entered.connect(seen)
			chip.focus_entered.connect(seen)
			line.add_child(chip)
			chips.append(chip)
		_chips[key] = chips
		add_child(line)
	_effect_title = Words.label("", &"Value")
	add_child(_effect_title)
	_effects = Words.label("", &"Small")
	_effects.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Quatre lignes tenues d'avance : la carte ne change pas de taille d'une pastille à l'autre.
	_effects.custom_minimum_size = Vector2(CHIP.x * 4.0 + 18.0, 128.0)
	add_child(_effects)
	_at = [keys[0], 0]


## `compose` : rend le corps du pont pour des choix. `under` : le bouton sous la dernière ligne.
func wire(compose: Callable, under: Button) -> void:
	_compose = compose
	var lines: Array = []
	for key in _keys:
		lines.append(_chips[key])
		# Le prix refusé garde son orange, sans l'encre de la carte.
		for chip: Button in _chips[key]:
			Chip.refused_price(chip, "manque")
			(chip.get_node(^"Price") as Label).material = null
			Chip.refused_price(chip, "")
	Chip.weave(lines, under)


## « Haut » depuis ces boutons remonte à la dernière ligne.
func reach_from(below: Array) -> void:
	for button: Button in below:
		button.focus_neighbor_top = button.get_path_to(_chips[_keys[-1]][0])


## La pastille où la manette et le clavier arrivent : le choix en cours de la première ligne.
func first() -> Button:
	return _chips[_keys[0]][int(_choices[_keys[0]])]


## Les choix de ce temps, tous rendus à l'hérité.
func inherited() -> Dictionary:
	var out := {}
	for key in _keys:
		out[key] = 0
	return out


func show_choices(rules: Rules, choices: Dictionary) -> void:
	_rules = rules
	_choices = choices
	for key in _keys:
		var words: Array = ROWS[key]
		var now := int(choices[key])
		_titles[key].text = "%s · %s" % [words[0], (words[now + 1] as String).to_lower()]
		for code in 4:
			var chip: Button = _chips[key][code]
			var short := _missing(key, code)
			var note := "manque %d" % short
			if short <= 0:
				var cost := _cost(key, code)
				note = "étoffe %d" % cost if cost > 0 else "gratuit"
			if code == 0 and short <= 0:
				note = "ta lignée"
			chip.text = "%s\n%s" % [words[code + 1], note if short <= 0 else " "]
			chip.set_pressed_no_signal(code == now)
			Chip.refused_price(chip, note if short > 0 else "")
	_say_effects()


func flash_refused(refused: Dictionary) -> void:
	for key in _keys:
		if refused.has(key):
			Chip.refuse(_chips[key][int(refused[key])], Cloth.SHOWN)


func _aim(key: String, code: int) -> void:
	_at = [key, code]
	_say_effects()
	if _rules != null:
		aimed.emit({key: code})


func _with(key: String, code: int) -> Dictionary:
	var other := _choices.duplicate()
	other[key] = code
	return other


## L'étoffe que cette pastille demande de plus que l'hérité de sa ligne.
func _cost(key: String, code: int) -> int:
	return _rules.price(_with(key, code)) - _rules.price(_with(key, 0))


## L'étoffe qui manque pour la prendre ; 0 si elle est abordable.
func _missing(key: String, code: int) -> int:
	var asked := _rules.price(_with(key, code))
	if _rules.accepts(asked) or asked <= _rules.price(_choices):
		return 0
	return asked - _rules.budget()


## Le corps que donnerait la pastille visée, en clair : les mêmes écarts avec l'hérité, tous les
## choix compris, que le panneau de droite après le clic.
func _say_effects() -> void:
	if _rules == null or not visible:
		return
	var key: String = _at[0]
	var code: int = _at[1]
	var words: Array = ROWS[key]
	_effect_title.text = "%s : %s" % [words[0], (words[code + 1] as String).to_lower()]
	var made: Dictionary = _compose.call(_with(key, code))
	var plain: Dictionary = _compose.call(_rules.fresh_choices())
	if made.is_empty() or plain.is_empty():
		_effects.text = "Ce corps ne tiendrait pas debout."
		return
	var said: Array[String] = []
	var upkeep := _rules.upkeep(_with(key, code))
	for row: Array in Words.MEASURES:
		var was := Words.measure(plain["capabilities"], row[1], 0)
		var now := Words.measure(made["capabilities"], row[1], upkeep)
		if Words.amount(row[1], was) != Words.amount(row[1], now):
			# Rien ne se coupe en bout de ligne, pas même « m/s ».
			var change := Words.change(row[1], was, now).replace(" ", "\u00a0")
			change = change.replace("/", "\u2060/\u2060")
			said.append("%s\u00a0%s" % [row[0], change])
	_effects.text = " · ".join(said) if not said.is_empty() else "Le corps de ta lignée."
	var short := _missing(key, code)
	if short > 0:
		_effect_title.text += " · trop cher"
		_effects.text = "Il manque %d d'étoffe à ta cellule.\n%s" % [short, _effects.text]
