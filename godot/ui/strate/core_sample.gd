extends Control
## La carotte : une coupe de sédiment à cinq couches. Les dépôts obtenus sont des nodules
## colorés dans leur couche, les suivants des empreintes vides. Seule la couche feuilletée les
## montre ; cliquer une couche l'ouvre.

signal layer_picked(layer: int)

const Catalog := preload("res://game/progress/catalog.gd")
const Fonts := preload("res://ui/fonts.gd")
## Terres sourdes, de bas en haut : vivant, vestiges, organes, parures, lieux.
const EARTHS: Array[Color] = [
	Color(0.21, 0.29, 0.27),
	Color(0.34, 0.33, 0.30),
	Color(0.43, 0.34, 0.31),
	Color(0.36, 0.40, 0.42),
	Color(0.50, 0.50, 0.44),
]
## Part de la hauteur de chaque couche, de bas en haut.
const SHARES: Array[float] = [0.21, 0.17, 0.17, 0.25, 0.20]
const PARURES := 3
## Arrondi de la carotte en haut et en bas.
const ROUND := 44.0
const POINTS := 48
const Membrane := preload("res://ui/membrane.gd")
const PALE := Membrane.PALE
const PEARLS := {
	"stripes": Color(0.78, 0.55, 0.70),
	"soot": Color(0.16, 0.18, 0.20),
	"ember": Color(0.50, 0.95, 0.85),
	"nacre": Color(0.80, 0.68, 0.92),
	"sigh": Color(0.55, 0.72, 0.85),
	"sisters": Color(0.90, 0.99, 0.96),
	"vigil": Color(0.62, 0.66, 0.86),
	"runner": Color(0.60, 0.70, 0.48),
	"riverside": Color(0.62, 0.52, 0.40),
}

var _unlocked: Array = []
## Par couche, les trouvailles (voir `finds.gd`), et la couche feuilletée.
var _finds: Array = []
var _open := PARURES
var _focus := ""
var _font := Fonts.face(&"Value")


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed):
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	var bottom := size.y
	for layer in Catalog.LAYERS.size():
		bottom -= size.y * SHARES[layer]
		if event.position.y >= bottom - 1.0:
			layer_picked.emit(layer)
			return


func show_state(unlocked: Array, focus: String, finds: Array, open: int) -> void:
	_unlocked = unlocked
	_finds = finds
	_open = open
	_focus = focus
	queue_redraw()


func _draw() -> void:
	var bottom := size.y
	for layer in Catalog.LAYERS.size():
		var tall := size.y * SHARES[layer]
		var top := bottom - tall
		_band(top, bottom, EARTHS[layer], layer)
		var title: String = Catalog.LAYERS[layer]
		if layer < _finds.size():
			var won: int = _finds[layer].filter(func(f: Dictionary) -> bool: return f["won"]).size()
			title = "%s   %d / %d" % [title, won, _finds[layer].size()]
		draw_string(
			_font, Vector2(22.0, top + 34.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, PALE
		)
		if layer == _open and layer < _finds.size():
			if layer == PARURES:
				_deposits(top, tall)
			else:
				_nodules(top, tall, _finds[layer])
		if layer == _open:
			var picked := Membrane.chip(Color(Membrane.AMBER, 0.0), 30.0)
			picked.set_border_width_all(5)
			picked.border_color = Membrane.AMBER
			draw_style_box(picked, Rect2(5.0, top + 9.0, size.x - 10.0, tall - 16.0))
		bottom = top
	# Galbe de la carotte : sombre sur les flancs, un filet de lumière à gauche.
	# Chaque bande suit l'arrondi : rien ne dépasse aux quatre coins.
	for i in 14:
		var shade := Color(0.0, 0.0, 0.0, 0.030 * (14 - i))
		_flank(4.0 * i, 4.0, shade)
		_flank(size.x - 6.0 * (i + 1), 6.0, shade)
	draw_rect(Rect2(size.x * 0.12, 0.0, 10.0, size.y), Color(1, 1, 1, 0.07))


func _flank(left: float, wide: float, shade: Color) -> void:
	var cut := _curve(left + wide * 0.5)
	draw_rect(Rect2(left, cut, wide, size.y - cut * 2.0), shade)


## Ce que l'arrondi retire en haut et en bas, à cette abscisse.
func _curve(x: float) -> float:
	var side := clampf(minf(x, size.x - x), 0.0, ROUND)
	return ROUND - sqrt(maxf(ROUND * ROUND - (ROUND - side) * (ROUND - side), 0.0))


func _edge(height: float, x: float, seed_value: int) -> float:
	var curve := _curve(x)
	if height <= 1.0:
		return height + curve
	if height >= size.y - 1.0:
		return height - curve
	return height + 7.0 * sin(x * 0.021 + seed_value * 2.1) + 3.0 * sin(x * 0.067 + seed_value)


func _band(top: float, bottom: float, earth: Color, layer: int) -> void:
	var points := PackedVector2Array()
	for i in POINTS + 1:
		var x := size.x * i / POINTS
		points.append(Vector2(x, _edge(top, x, layer + 1)))
	for i in range(POINTS, -1, -1):
		var x := size.x * i / POINTS
		points.append(Vector2(x, _edge(bottom, x, layer)))
	draw_colored_polygon(points, earth)
	draw_polyline(points.slice(0, POINTS + 1), Color(1, 1, 1, 0.22), 2.0, true)


func _deposits(top: float, _tall: float) -> void:
	for i in Catalog.DEPOSITS.size():
		var id: String = Catalog.DEPOSITS[i]["id"]
		var at := Vector2(
			size.x * (0.14 + 0.18 * (i % 5)), top + 78.0 + 62.0 * (i / 5) + 8.0 * (i % 2)
		)
		var radius := 22.0
		if _unlocked.has(id):
			var tone: Color = PEARLS[id]
			draw_circle(at + Vector2(3.0, 5.0), radius, Color(0, 0, 0, 0.35), true, -1.0, true)
			draw_circle(at, radius, tone, true, -1.0, true)
			draw_circle(at - Vector2(8.0, 9.0), radius * 0.3, Color(1, 1, 1, 0.55))
			draw_arc(at, radius, 0.0, TAU, 48, tone.darkened(0.5), 2.0, true)
		else:
			draw_circle(at, radius, Color(0, 0, 0, 0.28), true, -1.0, true)
			for k in 10:
				var from := TAU * k / 10.0
				draw_arc(at, radius, from, from + 0.35, 6, Color(PALE, 0.55), 2.0, true)
		if id == _focus:
			draw_arc(at, radius + 8.0, 0.0, TAU, 64, PALE, 3.0, true)


func _nodules(top: float, tall: float, finds: Array) -> void:
	var rows := ceili(finds.size() / 5.0)
	var step := (tall - 58.0) / rows
	for i in finds.size():
		var at := Vector2(
			size.x * (0.14 + 0.18 * (i % 5)), top + 50.0 + step * (0.5 + i / 5) + 5.0 * (i % 2)
		)
		var radius := 17.0
		if finds[i]["won"]:
			var tone: Color = finds[i]["tone"]
			draw_circle(at + Vector2(2.0, 4.0), radius, Color(0, 0, 0, 0.35), true, -1.0, true)
			draw_circle(at, radius, tone, true, -1.0, true)
			draw_circle(at - Vector2(5.0, 6.0), radius * 0.3, Color(1, 1, 1, 0.55))
			draw_arc(at, radius, 0.0, TAU, 40, tone.darkened(0.5), 2.0, true)
		else:
			draw_circle(at, radius, Color(0, 0, 0, 0.28), true, -1.0, true)
			for k in 8:
				var from := TAU * k / 8.0
				draw_arc(at, radius, from, from + 0.4, 6, Color(PALE, 0.5), 2.0, true)
