extends Node2D
## Les parures dessinées par-dessus une cellule. Règle : le joueur reste ambre et se reconnaît
## d'un coup d'œil. Une parure est donc un détail de membrane (liseré, motif, reflet, halo très
## léger) qui suit le contour réel : ni teinte du corps, ni anneau qui ferait repère de jeu.

const STRIPE := Color(0.34, 0.16, 0.04, 0.30)
const SOOT := Color(0.16, 0.10, 0.06, 0.38)
const HEM := Color(0.78, 1.0, 0.96, 0.55)
const PEARL := Color(0.92, 0.90, 1.0)
const AQUA := Color(0.66, 0.96, 0.90)
const HALO := Color(0.45, 0.90, 0.84)
## Vers la lumière de la scène, en haut à gauche.
const LIT := -2.2

var motif := ""
var glow := ""
var sheen := ""

var _at := Vector2.ZERO
var _radius := 0.0
var _heading := 0.0
var _outline := PackedFloat32Array()


## `outline` : rayons polaires de la recette, en parts du rayon, dans le repère de la cellule.
func place(at: Vector2, radius: float, heading: float, outline: PackedFloat32Array) -> void:
	_at = at
	_radius = radius
	_heading = heading
	_outline = outline
	queue_redraw()


func vanish() -> void:
	if _radius > 0.0:
		_radius = 0.0
		queue_redraw()


func _draw() -> void:
	if _radius > 0.0:
		paint(self, _at, _radius, _heading, _outline, [motif, glow, sheen])


## Même dessin dans l'eau et sur les médaillons. `worn` : motif, halo, reflet. `strength`
## renforce le trait pour les petits médaillons, où un détail se perdrait.
static func paint(
	on: CanvasItem,
	at: Vector2,
	radius: float,
	heading: float,
	outline: PackedFloat32Array,
	worn: Array,
	strength := 1.0,
	bold := 1.0
) -> void:
	var body := {"at": at, "radius": radius, "heading": heading, "outline": outline, "bold": bold}
	if worn[1] == "ember":
		for i in 4:
			var soft := Color(HALO, 0.055 * (4 - i) / 4.0 * strength)
			_membrane(on, body, 1.04 + 0.035 * i, 0.0, TAU, soft, radius * 0.04)
	match worn[0]:
		"stripes":
			_stripes(on, body, strength)
		"soot":
			_soot(on, body, strength)
		"vigil":
			# Deux anneaux fins, comme des yeux restés ouverts.
			var watch := Color(PEARL, minf(0.55 * strength, 1.0))
			for ring: float in [0.52, 0.72]:
				_membrane(on, body, ring, 0.0, TAU, watch, radius * 0.020)
		"sisters":
			# Deux flancs seulement : un liseré, pas un cercle.
			var tone := Color(HEM, minf(HEM.a * strength, 1.0))
			for side: float in [-PI * 0.5, PI * 0.5]:
				var from := heading + side - 0.85
				_membrane(on, body, 0.91, from, from + 1.7, tone, radius * 0.022)
	if worn[2] == "nacre":
		var pearl := Color(PEARL, minf(0.75 * strength, 1.0))
		var aqua := Color(AQUA, minf(0.50 * strength, 1.0))
		_membrane(on, body, 0.95, LIT - 0.55, LIT + 0.35, pearl, radius * 0.040)
		_membrane(on, body, 0.90, LIT - 0.20, LIT + 0.70, aqua, radius * 0.022)
		_membrane(on, body, 0.95, LIT + PI - 0.30, LIT + PI + 0.30, aqua, radius * 0.022)


static func _reach(body: Dictionary, angle: float) -> float:
	var outline: PackedFloat32Array = body["outline"]
	var count := outline.size()
	if count == 0:
		return body["radius"]
	var spot := fposmod(angle - body["heading"], TAU) / TAU * count
	var low := int(spot) % count
	return body["radius"] * lerpf(outline[low], outline[(low + 1) % count], spot - floorf(spot))


## Un arc qui épouse la membrane, effilé aux deux bouts.
static func _membrane(
	on: CanvasItem, body: Dictionary, depth: float, from: float, to: float, tone: Color, wide: float
) -> void:
	var whole := to - from >= TAU - 0.01
	var steps := 72 if whole else 24
	var last := Vector2.ZERO
	for i in steps + 1:
		var angle := lerpf(from, to, float(i) / steps)
		var spot: Vector2 = body["at"] + Vector2.from_angle(angle) * _reach(body, angle) * depth
		if i > 0:
			var taper := 1.0 if whole else sin(PI * (i - 0.5) / steps)
			var shade := Color(tone, tone.a * (0.3 + 0.7 * taper))
			on.draw_line(last, spot, shade, wide * body["bold"] * taper, true)
		last = spot


## Trois paires de stries courtes sur les flancs.
static func _stripes(on: CanvasItem, body: Dictionary, strength: float) -> void:
	var radius: float = body["radius"]
	var tone := Color(STRIPE, minf(STRIPE.a * strength, 1.0))
	for side: float in [-1.0, 1.0]:
		for i in 3:
			var angle: float = body["heading"] + side * (1.0 + 0.55 * i)
			var out := Vector2.from_angle(angle)
			var rim := _reach(body, angle)
			var from: Vector2 = body["at"] + out * rim * 0.88
			var to: Vector2 = body["at"] + out.rotated(side * 0.14) * rim * 0.58
			var middle := from.lerp(to, 0.5)
			on.draw_line(from, middle, tone, radius * 0.055 * body["bold"], true)
			on.draw_line(middle, to, Color(tone, tone.a * 0.6), radius * 0.030 * body["bold"], true)


## Mouchetures semées toujours au même endroit du corps.
static func _soot(on: CanvasItem, body: Dictionary, strength: float) -> void:
	var tone := Color(SOOT, minf(SOOT.a * strength, 1.0))
	for i in 26:
		var luck := fposmod(sin(i * 91.7) * 4375.85, 1.0)
		var angle: float = body["heading"] + i * 2.39996
		var reach := _reach(body, angle) * (0.34 + 0.50 * sqrt(fposmod(i * 0.618, 1.0)))
		var spot: Vector2 = body["at"] + Vector2.from_angle(angle) * reach
		var size: float = body["radius"] * (0.014 + 0.024 * luck) * body["bold"]
		on.draw_circle(spot, size, tone, true, -1.0, true)
