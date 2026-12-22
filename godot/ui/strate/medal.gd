extends Control
## Le dessin d'un dépôt : une petite cellule qui porte la parure, ou sa silhouette vide.

const Adornment := preload("res://ui/strate/adornment.gd")
const Catalog := preload("res://game/progress/catalog.gd")
const AMBER_PIGMENT := Color(0.03, 0.31, 1.05)
const INK := Color(0.10, 0.12, 0.11)
## Silhouette d'un dépôt manquant : les médaillons manquants n'existent que sur fond sombre.
const EMPTY := Color(0.95, 0.97, 0.94)

var sheen := ""
var motif := ""
var glow := ""
var voice := false
var won := false
## Teinte d'une trouvaille sans parure ; transparente pour les dépôts.
var tone := Color.TRANSPARENT

var _clock := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_find(colour: Color, gained: bool) -> void:
	tone = colour
	won = gained
	sheen = ""
	motif = ""
	glow = ""
	voice = false
	queue_redraw()


func show_deposit(id: String, gained: bool) -> void:
	tone = Color.TRANSPARENT
	won = gained
	var slot: String = Catalog.find(id).get("slot", "")
	sheen = id if slot == "sheen" else ""
	motif = id if slot == "motif" else ""
	glow = id if slot == "glow" else ""
	voice = slot == "voice"
	queue_redraw()


## Aperçu de sa propre cellule, avec tout ce qui est porté.
func wear(sheen_id: String, motif_id: String, glow_id: String) -> void:
	won = true
	voice = false
	sheen = sheen_id
	motif = motif_id
	glow = glow_id
	queue_redraw()


func _process(delta: float) -> void:
	_clock += delta
	if is_visible_in_tree() and won and voice:
		queue_redraw()


func _draw() -> void:
	var middle := size * 0.5
	var small := size.x < 120.0
	var radius := minf(size.x, size.y) * (0.41 if small else 0.38)
	if not won:
		for i in 16:
			var from := TAU * i / 16.0
			draw_arc(middle, radius, from, from + 0.22, 6, Color(EMPTY, 0.55), 2.0, true)
		draw_circle(middle + Vector2(radius * 0.2, -radius * 0.1), radius * 0.2, Color(EMPTY, 0.22))
		return
	if tone.a > 0.0:
		for i in 4:
			draw_circle(middle, radius * (1.3 - 0.07 * i), Color(tone, 0.07), true, -1.0, true)
		draw_circle(middle, radius * 0.86, tone, true, -1.0, true)
		draw_circle(middle - Vector2.ONE * radius * 0.28, radius * 0.24, Color(1, 1, 1, 0.55))
		draw_arc(middle, radius * 0.86, 0.0, TAU, 56, tone.darkened(0.5), 2.0, true)
		return
	var body := Color(exp(-AMBER_PIGMENT.r), exp(-AMBER_PIGMENT.g), exp(-AMBER_PIGMENT.b))
	draw_circle(middle, radius, Color(body, 0.80), true, -1.0, true)
	draw_circle(middle + Vector2(radius * 0.12, radius * 0.08), radius * 0.24, Color(INK, 0.30))
	draw_arc(middle, radius, 0.0, TAU, 72, body.darkened(0.45), 2.5, true)
	# Aperçu accentué, ici seulement : dans l'eau la parure reste discrète.
	var strength := 4.5 if small else 2.0
	var bold := 2.2 if small else 1.5
	var flat := PackedFloat32Array()
	Adornment.paint(self, middle, radius, -PI * 0.5, flat, [motif, glow, sheen], strength, bold)
	if voice:
		for i in 3:
			var reach := radius * (1.14 + 0.16 * i + 0.04 * sin(_clock * 3.0 - i))
			draw_arc(middle, reach, -0.7, 0.7, 20, Color(INK, 0.7 - 0.2 * i), 2.5, true)
			draw_arc(middle, reach, PI - 0.7, PI + 0.7, 20, Color(INK, 0.7 - 0.2 * i), 2.5, true)
