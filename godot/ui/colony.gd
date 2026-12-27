extends VBoxContainer
## Colonie : une colonne de vésicules fusionnées, base de tous les menus.
## `body` porte les grandes vésicules, `inlay` les petites commandes posées dessus.

const Membrane := preload("res://ui/membrane.gd")
const GlassBody := preload("res://ui/glass_body.gd")
const VesicleButton := preload("res://ui/vesicle_button.gd")
const VesicleLabel := preload("res://ui/vesicle_label.gd")
const CORNER := 34.0
const BULGE := 7.0

var body := GlassBody.new()
var inlay := GlassBody.new()

var _first: Control
var _tween: Tween


func _init(width := 400.0) -> void:
	custom_minimum_size.x = width
	add_theme_constant_override("separation", 22)
	add_child(body)
	add_child(inlay)
	inlay.tune({"bevel": 13.0, "bend": 24.0, "milk": 0.30, "shade": 0.08, "merge": 14.0})
	hide()


func _ready() -> void:
	var ink := Membrane.make_material(Membrane.INK_SHADER)
	body.share_ink(ink)
	Membrane.ink(self, ink)
	# Un seul repère pour les deux corps : ils basculent ensemble.
	inlay.follow_probe(body)


## Verre dense et encre sombre, quel que soit le fond : sur un fond moyen l'encre adaptative
## hésite et vire au gris. À appeler une fois dans l'arbre.
func steady(density := 0.6) -> void:
	if Membrane.contrast:
		density = Membrane.SOLID
	for glass: GlassBody in [body, inlay]:
		glass.tune({"solidity": density})
	body._ink.set_shader_parameter("solidity", density)


func add_title(words: String) -> void:
	add_vesicle(VesicleLabel.new(words, 30, 56.0, &"CardTitle"))


## `within` : conteneur d'accueil, la colonne par défaut.
func add_vesicle(control: Control, within: Container = null, corner := CORNER) -> void:
	(self if within == null else within).add_child(control)
	body.follow(control, corner, BULGE)


func add_button(button: VesicleButton, within: Container = null) -> VesicleButton:
	add_vesicle(button, within)
	wire(button, body)
	return button


## Une petite commande posée sur une grande vésicule.
func add_inlay(button: VesicleButton, within: Container) -> void:
	within.add_child(button)
	inlay.follow(button)
	wire(button, inlay)


func wire(button: VesicleButton, on: GlassBody) -> void:
	button.focus_entered.connect(on.set_focus.bind(button, true))
	button.focus_exited.connect(on.set_focus.bind(button, false))
	button.button_down.connect(on.press.bind(button))


## L'onglet ouvert se remplit de liquide ; les autres restent aussi lisibles que lui.
func mark_tab(tab: Control, current: bool) -> void:
	body.set_level(tab, 1.0 if current else -1.0)


func focus_first(control: Control) -> void:
	_first = control


func open() -> void:
	_answer_hands(true)
	show()
	_first.grab_focus()
	_fade(0.0, 1.0)


func close() -> void:
	if not visible:
		return
	_answer_hands(false)
	_fade(1.0, 0.0)
	_tween.tween_callback(hide)


## Un menu qui s'efface se voit encore un instant : sans cela, une flèche pressée dans le menu
## suivant y ramènerait la main, et elle se perdrait quand il disparaît.
func _answer_hands(on: bool) -> void:
	focus_behavior_recursive = FOCUS_BEHAVIOR_INHERITED if on else FOCUS_BEHAVIOR_DISABLED
	mouse_behavior_recursive = MOUSE_BEHAVIOR_INHERITED if on else MOUSE_BEHAVIOR_DISABLED


func _fade(from: float, to: float) -> void:
	if _tween != null:
		_tween.kill()
	modulate.a = from
	_tween = create_tween().set_trans(Tween.TRANS_SINE)
	_tween.tween_property(self, "modulate:a", to, Membrane.seconds(0.18))
