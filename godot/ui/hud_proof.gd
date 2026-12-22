extends Node
## Démonstration : l'interface par-dessus la scène de la spec 001, instanciée telle quelle.
## Arguments après `--` : `--hud=hud|pause|options|editor|none`, `--night`,
## `--glass=full|light|minimal`, `--reduced`. Ceux de `cell_proof.gd` restent valables.
## En jeu : Échap ou Start pour la pause, E ou X pour le Kyste.

const Membrane := preload("res://ui/membrane.gd")
const CellUi := preload("res://ui/cell_ui.gd")
const WORLD_PATH := "res://scenes/cell_proof.tscn"
const NIGHT := Color(0.17, 0.20, 0.24)
const QUALITIES := {
	"full": Membrane.Quality.FULL,
	"light": Membrane.Quality.LIGHT,
	"minimal": Membrane.Quality.MINIMAL,
}

var ui: CellUi

var _options := {}
var _world: Node
var _clock := 0.0


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	Membrane.quality = QUALITIES[_options.get("glass", "full")]
	Membrane.reduced = _options.has("reduced")
	_world = load(WORLD_PATH).instantiate()
	add_child(_world)
	if _options.has("night"):
		_fall_night()
	ui = CellUi.new()
	add_child(ui)
	ui.quit_wanted.connect(get_tree().quit)
	ui.screen_changed.connect(_on_screen_changed)
	ui.open(StringName(_options.get("hud", "hud")))


func _process(delta: float) -> void:
	_clock += delta
	var player: Dictionary = _world._source.call("player")
	ui.show_state(_read(player), player["pos"])


## Le pont ne donne pas encore la progression ni la charge des organites :
## elles sont imitées ici, pour la démonstration seulement.
func _read(player: Dictionary) -> Dictionary:
	return {
		"tier": player["tier"],
		"energy": player["energy"],
		"growth": player.get("growth", fmod(0.62 + _clock * 0.004, 1.0)),
		"charges": [-1.0, 0.45, player["energy"]],
	}


## Fond sombre : la même scène, éclairée comme le soir. Dessous l'interface, donc réfractée.
func _fall_night() -> void:
	var dusk := CanvasLayer.new()
	dusk.layer = 10
	var shade := ColorRect.new()
	shade.color = NIGHT
	shade.material = CanvasItemMaterial.new()
	shade.material.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dusk.add_child(shade)
	add_child(dusk)


## En jeu, la pause arrête le monde local ; une capture le laisse vivre sous le verre.
func _on_screen_changed(screen: StringName) -> void:
	var stopped := screen in [&"pause", &"options"] and not _options.has("demo")
	_world.process_mode = PROCESS_MODE_DISABLED if stopped else PROCESS_MODE_INHERIT
