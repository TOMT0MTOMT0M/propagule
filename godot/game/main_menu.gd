extends "res://ui/colony.gd"
## Menu principal : le nom du jeu, puis la partie en cours, une nouvelle, la Strate, les
## options et la sortie. Derrière, une eau vivante.

signal resumed
signal started
signal strate_wanted
## Le monde ouvert : reprendre la vie en cours, ou en commencer une par le globe.
signal world_wanted(resume: bool)
## La rive d'avant, tant que le monde ouvert n'a pas repris tout ce qu'elle a (décision 150).
signal shore_wanted
signal options_wanted
signal quit_wanted
signal credits_wanted

const FRESH := "Nouvelle lignée"

var strate: VesicleButton

var _resume: VesicleButton
var _fresh: VesicleButton
var _world: VesicleButton
var _shore: VesicleButton
var _where := Label.new()


func _init() -> void:
	super(500.0)
	add_vesicle(VesicleLabel.new("PROPAGULE", 52, 96.0, &"ScreenTitle"), null, 48.0)
	_resume = add_button(VesicleButton.new("", &"resume", 88.0))
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override("separation", -4)
	_resume.add_child(lines)
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lines.offset_left = VesicleButton.INSET + VesicleButton.PICTOGRAM_SIDE + 20.0
	var title := Label.new()
	title.text = "Continuer"
	lines.add_child(title)
	_where.theme_type_variation = &"Small"
	lines.add_child(_where)
	_resume.pressed.connect(func() -> void: resumed.emit())
	_fresh = add_button(VesicleButton.new(FRESH, &"seed"))
	_fresh.pressed.connect(_on_fresh)
	_world = add_button(VesicleButton.new("Reprendre le monde ouvert", &"resume"))
	_world.pressed.connect(func() -> void: world_wanted.emit(true))
	var globe := add_button(VesicleButton.new("Monde ouvert", &"seed"))
	globe.pressed.connect(func() -> void: world_wanted.emit(false))
	strate = add_button(VesicleButton.new("Strate", &"garner"))
	strate.pressed.connect(func() -> void: strate_wanted.emit())
	var options := add_button(VesicleButton.new("Options", &"options"))
	options.pressed.connect(func() -> void: options_wanted.emit())
	var credits := add_button(VesicleButton.new("Crédits", &"credits"))
	credits.pressed.connect(func() -> void: credits_wanted.emit())
	var quit := add_button(VesicleButton.new("Quitter", &"quit"))
	quit.pressed.connect(func() -> void: quit_wanted.emit())
	_shore = add_button(VesicleButton.new("", &"", 48.0))
	_shore.add_theme_font_size_override("font_size", 21)
	_shore.pressed.connect(func() -> void: shore_wanted.emit())


func _ready() -> void:
	super()
	# L'eau derrière passe du clair au sombre.
	steady()


## `where` : ce qu'on reprendrait ; vide s'il n'y a pas de partie. `world` : une vie attend dans le
## monde ouvert. `shore` : les mots de l'ancienne rive ; vide si aucune lignée n'y a droit. `lost` :
## ce qu'on reprendrait est abîmé, la main va à « Nouvelle lignée ».
func offer(where: String, world := false, shore := "", lost := false) -> void:
	_world.visible = world
	_shore.visible = not shore.is_empty()
	_shore.text = shore
	_where.text = where
	_resume.visible = not where.is_empty()
	focus_first(_resume if _resume.visible and not lost else _fresh)


## Rien n'est effacé ici : on choisit d'abord la lignée.
func _on_fresh() -> void:
	started.emit()
