extends HBoxContainer
## Onglet Créature : incarner une espèce de la faune du monde ou un corps du jeu, à la taille voulue.
## La taille refait la recette en Rust (`CreatureBody.resized`) : masse et capacités en découlent.

const Creature := preload("res://locomotion/creature.gd")
const Looks := preload("res://creature/scripts/skin_presets.gd")

## Corps du jeu : nom, et indice de `CreatureBody.sample` et de `Looks.walker`.
const BODIES := [
	["Quadrupède", 0],
	["Bipède", 1],
	["Six pattes", 2],
	["Éventail", 3],
	["Dalle (départ)", 4],
	["Échasses", 5],
	["Chapelet", 6],
]
const HABITATS := {
	"ice": "glace",
	"tundra": "toundra",
	"taiga": "taïga",
	"temperate_forest": "forêt tempérée",
	"rainforest": "forêt humide",
	"grassland": "prairie",
	"maquis": "maquis",
	"savanna": "savane",
	"desert": "désert",
	"marsh": "marais",
	"littoral": "littoral",
	"volcanic": "volcan",
	"amphibious": "bord de l'eau",
}
const FILTERS: Array[String] = ["toutes", "terrestres", "aquatiques", "volantes"]
const START := 4

var _menu: CanvasLayer
## Une ligne par corps : `name`, `recipe`, `number` (espèce, -1 : corps du jeu), `entry`, `sample`,
## `able` (capacités).
var _rows: Array[Dictionary] = []
var _shown: Array[int] = []
var _list := ItemList.new()
var _filter := OptionButton.new()
var _detail := Label.new()
var _size := HSlider.new()
var _size_label := Label.new()
var _current := {}
var _current_size := 1.0
var _next_species := 0
var _species := -1
var _growing: Creature
var _start_mass := 1.0


func _init(menu: CanvasLayer) -> void:
	_menu = menu


func _ready() -> void:
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(left)
	for name_filter in FILTERS:
		_filter.add_item(name_filter)
	_filter.item_selected.connect(func(_row: int) -> void: _fill())
	left.add_child(_filter)
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(func(row: int) -> void: _tell(_rows[_shown[row]]))
	_list.item_activated.connect(func(row: int) -> void: wear(_rows[_shown[row]]))
	left.add_child(_list)
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 380
	add_child(right)
	_button(
		right,
		"Incarner (ou double clic)",
		func() -> void:
			var picked := _list.get_selected_items()
			if not picked.is_empty():
				wear(_rows[_shown[picked[0]]])
	)
	_button(
		right,
		"Créature au hasard",
		func() -> void:
			if not _shown.is_empty():
				var row := randi() % _shown.size()
				_list.select(row)
				_list.ensure_current_is_visible()
				wear(_rows[_shown[row]])
	)
	_button(
		right,
		"Reprendre ma créature de départ",
		func() -> void:
			_size.set_value_no_signal(0.0)
			_show_size()
			wear(_rows[START])
	)
	right.add_child(_size_label)
	# En puissances de deux : -2 donne ×0,25 et 2 donne ×4.
	_size.min_value = -2.0
	_size.max_value = 2.0
	_size.step = 0.25
	_size.value_changed.connect(func(_v: float) -> void: _show_size())
	_size.drag_ended.connect(
		func(changed: bool) -> void:
			if changed:
				wear(_current)
	)
	right.add_child(_size)
	_button(right, "Appliquer la taille", func() -> void: wear(_current))
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_detail)
	_show_size()
	_start_mass = _menu.world.player.motor.mass
	for one: Array in BODIES:
		var recipe := CreatureBody.sample(one[1])
		_rows.append(
			{
				"name": one[0],
				"number": -1,
				"sample": one[1],
				"recipe": recipe,
				"able": _able(recipe),
				"entry": {}
			}
		)
	_current = _rows[START]
	_fill()


func _button(into: Control, text: String, what: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.pressed.connect(what)
	into.add_child(button)


func _size_factor() -> float:
	return pow(2.0, _size.value)


func _show_size() -> void:
	_size_label.text = "Taille : ×%.2f (longueurs ; la masse suit)" % _size_factor()


func _able(recipe: PackedByteArray) -> Dictionary:
	var body := CreatureBody.new()
	return body.capabilities() if body.load(recipe) else {}


func _sim() -> RefCounted:
	return _menu.world._herds._sim


## Une espèce par image : son corps prend jusqu'à 100 ms à bâtir.
func _process(_delta: float) -> void:
	var sim := _sim()
	if sim == null or not _menu.world.is_open or _next_species >= int(sim.call("species_count")):
		return
	var entry: Dictionary = sim.call("body", _next_species)
	if not entry.is_empty():
		var habitat := str(entry["habitat"])
		(
			_rows
			. append(
				{
					# Une DLL d'avant les noms n'en donne pas.
					"name": entry.get("name", "Espèce %d" % _next_species),
					"number": _next_species,
					"sample": -1,
					"recipe": entry["recipe"],
					"able": _able(entry["recipe"]),
					"entry": entry,
					"habitat": HABITATS.get(habitat, habitat),
				}
			)
		)
	_next_species += 1
	_fill()
	if _next_species >= int(sim.call("species_count")):
		print("DEBUG: %d bodies listed" % _rows.size())


func _moves(row: Dictionary) -> String:
	var able: Dictionary = row["able"]
	var out := PackedStringArray()
	if int(able.get("legs", 0)) > 0:
		out.append("marche %d pattes" % able["legs"])
	if able.get("can_fly", false):
		out.append("vol")
	if str(able.get("swim_mode", "None")) != "None":
		out.append("nage %.1f m/s" % able["swim"])
	return ", ".join(out)


func _fits(row: Dictionary) -> bool:
	var able: Dictionary = row["able"]
	var flies: bool = able.get("can_fly", false)
	var wet: bool = (
		row.get("habitat", "") == HABITATS["amphibious"]
		or float(able.get("swim", 0.0)) > float(able.get("walk", 0.0))
	)
	match _filter.selected:
		1:
			return not flies and int(able.get("legs", 0)) > 0
		2:
			return wet
		3:
			return flies
	return true


## Pilotage partiel : ce que les commandes de debug ne mènent qu'au mieux.
func _partial(row: Dictionary) -> String:
	var able: Dictionary = row["able"]
	if int(able.get("legs", 0)) == 0:
		return "pilotage partiel : sans patte"
	return ""


func _label(row: Dictionary) -> String:
	var mass: float = row["able"].get("mass", 0.0)
	var text := (
		"%s   %s   %s" % [row["name"], _menu.mass_text(mass), row.get("habitat", "corps du jeu")]
	)
	text += "   " + _moves(row)
	var partial := _partial(row)
	return text if partial.is_empty() else text + "   [%s]" % partial


func _fill() -> void:
	var picked := _list.get_selected_items()
	var was: int = _shown[picked[0]] if not picked.is_empty() else -1
	_list.clear()
	_shown.clear()
	for k in _rows.size():
		if _fits(_rows[k]):
			_shown.append(k)
			_list.add_item(_label(_rows[k]))
			if k == was:
				_list.select(_shown.size() - 1)


func _tell(row: Dictionary) -> void:
	var able: Dictionary = row["able"]
	var lines := PackedStringArray(
		[
			"%s, %s" % [row["name"], _menu.mass_text(able.get("mass", 0.0))],
			_moves(row),
			(
				"marche %.1f m/s, pointe %.1f m/s, saut %.1f m"
				% [able.get("walk", 0.0), able.get("sprint", 0.0), able.get("jump_height", 0.0)]
			),
			(
				"nage %s %.1f m/s, plongée %.1f m/s"
				% [able.get("swim_mode", "?"), able.get("swim", 0.0), able.get("dive", 0.0)]
			),
			"vol : %s (limite : %s)" % [able.get("flight", "?"), able.get("flight_limit", "?")],
			(
				"(tailles à ×1)"
				if int(row["number"]) < 0
				else "(tailles à ×1 ; espèce n° %d)" % row["number"]
			),
			"En l'air : Espace bat des ailes, Ctrl pique. Dans l'eau : Espace monte, Ctrl plonge.",
		]
	)
	_detail.text = "\n".join(lines)


## Espèce suivante ou précédente dans la liste filtrée (F6, Maj+F6).
func step(by: int) -> void:
	if _shown.is_empty():
		return
	var here := _shown.find(_species)
	var row := posmod((here if here >= 0 else (-1 if by > 0 else 0)) + by, _shown.size())
	_list.select(row)
	_list.ensure_current_is_visible()
	wear(_rows[_shown[row]])


func current_name() -> String:
	var name_row: String = _current.get("name", "Dalle (départ)")
	return name_row if _current_size == 1.0 else "%s ×%.2f" % [name_row, _current_size]


func _look(row: Dictionary, size: float) -> Dictionary:
	if int(row["number"]) >= 0:
		var share: float = float(row["entry"]["mass_g"]) / 1000.0 / _start_mass
		return Looks.species(row["entry"], 0.85 * pow(share, 1.0 / 3.0) * size)
	var look := Looks.walker(row["sample"])
	for key: String in Looks.SIZES:
		if look["skin"].has(key):
			look["skin"][key] *= CreatureBody.heir_size(_menu.world.FAMILY) * size
	return look


## Bâtit le corps (quelques secondes : la peau), puis le met à la place du joueur.
func wear(row: Dictionary) -> void:
	if _growing != null or _menu.busy or not _menu.world.is_open:
		_menu.say("Un corps ou un voyage est déjà en préparation.")
		return
	var size := _size_factor()
	var recipe: PackedByteArray = row["recipe"]
	if size != 1.0:
		recipe = CreatureBody.resized(recipe, roundi(size * 1000.0))
		if recipe.is_empty():
			_menu.say(
				(
					"%s : corps impossible à la taille ×%.2f (bornes de la recette)."
					% [row["name"], size]
				)
			)
			return
	_species = _rows.find(row)
	_growing = Creature.new()
	if int(row["number"]) >= 0:
		_growing.species_seed = row["entry"]["seed"]
	if not _growing.grow(recipe, _look(row, size)):
		_growing.free()
		_growing = null
		_menu.say("%s : recette refusée." % row["name"])
		return
	_menu.say("Préparation de « %s » ×%.2f (la peau se calcule)..." % [row["name"], size])
	while not _growing.is_grown() or _menu.busy or not _menu.world.is_open:
		await get_tree().process_frame
	_menu.world.swap_body(_growing)
	_growing = null
	_current = row
	_current_size = size
	_tell(row)
	var note := _partial(row)
	_menu.say(
		(
			"Incarné : %s, %s%s."
			% [
				current_name(),
				_menu.mass_text(_menu.world.player.motor.mass),
				"" if note.is_empty() else " (%s)" % note
			]
		)
	)


func _exit_tree() -> void:
	if _growing != null:
		_growing.free()
		_growing = null
