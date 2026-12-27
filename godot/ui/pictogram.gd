extends Control
## Pictogrammes de PROPAGULE, dessinés par code. Repère : carré de -1 à 1.

const Membrane := preload("res://ui/membrane.gd")

@export var kind: StringName = &"beater":
	set(value):
		kind = value
		queue_redraw()
@export var ink := Membrane.INK:
	set(value):
		ink = value
		queue_redraw()

var _unit := 1.0


func _init(what: StringName = &"beater", side := 40.0) -> void:
	kind = what
	custom_minimum_size = Vector2(side, side)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	_unit = minf(size.x, size.y) * 0.5
	draw_set_transform(size * 0.5)
	match kind:
		&"beater":
			_beater()
		&"retort":
			_retort()
		&"garner":
			_garner()
		&"taster":
			_taster()
		&"fringe":
			_fringe()
		&"creel":
			_creel()
		&"resume":
			_resume()
		&"options":
			_options()
		&"quit":
			_quit()
		&"accept":
			_accept()
		&"back":
			_back()
		&"seed":
			_seed()
		&"climb":
			_climb()
		&"keep":
			_keep()
		&"alert":
			_alert()
		&"credits":
			_credits()
		_:
			push_error("MEMBRANE: unknown pictogram %s" % kind)


## Trait à bouts ronds dont l'épaisseur passe de `from` à `to`.
func _stroke(points: PackedVector2Array, from := 0.11, to := -1.0) -> void:
	var last := from if to < 0.0 else to
	var scaled := PackedVector2Array()
	for point in points:
		scaled.append(point * _unit)
	if is_equal_approx(from, last):
		draw_polyline(scaled, ink, from * _unit, true)
	else:
		for i in scaled.size() - 1:
			var width := lerpf(from, last, float(i) / (scaled.size() - 2))
			draw_line(scaled[i], scaled[i + 1], ink, width * _unit, true)
	_dot(points[0], from * 0.5)
	_dot(points[-1], last * 0.5)


func _dot(at: Vector2, radius: float, alpha := 1.0) -> void:
	draw_circle(at * _unit, radius * _unit, Color(ink, ink.a * alpha), true, -1.0, true)


func _curve(a: Vector2, b: Vector2, c: Vector2, d: Vector2, steps := 18) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in steps + 1:
		points.append(a.bezier_interpolate(b, c, d, float(i) / steps))
	return points


func _arc(at: Vector2, radius: float, from: float, to: float, steps := 28) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in steps + 1:
		points.append(at + Vector2.from_angle(lerpf(from, to, float(i) / steps)) * radius)
	return points


## Battant : une lame ancrée dans la paroi, et l'écho de son battement.
func _beater() -> void:
	_stroke(_arc(Vector2(-1.35, 0.0), 0.75, -0.95, 0.95))
	var blade := [Vector2(-0.5, 0.0), Vector2(0.0, -0.75), Vector2(0.3, 0.75), Vector2(0.9, -0.2)]
	_stroke(_curve(blade[0], blade[1], blade[2], blade[3]), 0.17, 0.07)
	_stroke(
		_curve(Vector2(-0.1, 0.42), Vector2(0.1, 0.8), Vector2(0.5, 0.75), Vector2(0.75, 0.4)), 0.1
	)


## Cornue : une panse à col courbe, à demi pleine.
func _retort() -> void:
	var middle := Vector2(-0.22, 0.25)
	var bowl := _arc(middle, 0.58, -0.35, -0.35 + TAU * 0.82)
	bowl.append_array(
		_curve(bowl[-1], Vector2(-0.05, -0.75), Vector2(0.45, -0.85), Vector2(0.85, -0.45))
	)
	_stroke(bowl)
	_stroke(_curve(bowl[0], Vector2(0.42, -0.2), Vector2(0.55, -0.35), Vector2(0.68, -0.15), 10))
	_dot(middle + Vector2(-0.12, 0.16), 0.2)
	_dot(middle + Vector2(0.2, 0.0), 0.11)


## Grenier : des grains serrés sous une poche ouverte.
func _garner() -> void:
	_stroke(_arc(Vector2.ZERO, 0.82, 0.12 * PI, 0.88 * PI))
	for grain: Vector3 in [
		Vector3(0.0, 0.32, 0.25),
		Vector3(-0.42, 0.0, 0.21),
		Vector3(0.42, 0.02, 0.21),
		Vector3(0.0, -0.22, 0.2),
		Vector3(-0.24, -0.62, 0.14),
		Vector3(0.3, -0.52, 0.12),
	]:
		_dot(Vector2(grain.x, grain.y), grain.z)


## Goûteur : deux capteurs écartés, un seul nerf ; l'odeur est plus forte d'un côté.
func _taster() -> void:
	for side: float in [-1.0, 1.0]:
		var tip := Vector2(0.58 * side, -0.12)
		_stroke(_curve(Vector2(0.0, 0.85), Vector2(0.0, 0.35), Vector2(0.58 * side, 0.5), tip))
		_dot(tip, 0.18)
	_dot(Vector2(0.72, -0.72), 0.12)
	_dot(Vector2(0.36, -0.78), 0.09)
	_dot(Vector2(0.02, -0.66), 0.06)


## Frange : une rangée de cils prise dans une même vague.
func _fringe() -> void:
	_stroke(_curve(Vector2(-0.9, 0.5), Vector2(-0.4, 0.75), Vector2(0.4, 0.75), Vector2(0.9, 0.5)))
	for i in 6:
		var x := -0.78 + i * 0.31
		var lean := 0.34 * sin(i * 0.95 - 0.4)
		var foot := Vector2(x, 0.62 - 0.12 * absf(x))
		var tip := Vector2(x + lean, -0.5 - 0.2 * cos(i * 0.95))
		_stroke(_curve(foot, foot + Vector2(0.0, -0.5), tip + Vector2(0.0, 0.4), tip), 0.10, 0.06)


## Nasse : une poche ouverte vers le haut, lèvres rentrées, la proie déjà dedans.
func _creel() -> void:
	draw_set_transform(size * 0.5, -PI * 0.5)
	var mouth := _arc(Vector2(-0.15, 0.0), 0.72, 0.24 * PI, 1.76 * PI)
	_stroke(mouth)
	for side: float in [-1.0, 1.0]:
		var lip := Vector2(-0.15, 0.0) + Vector2.from_angle(0.24 * PI * side) * 0.72
		_stroke(
			_curve(
				lip,
				lip + Vector2(0.0, -0.2 * side),
				Vector2(0.1, 0.2 * side),
				Vector2(-0.1, 0.17 * side)
			)
		)
	_dot(Vector2(-0.45, 0.0), 0.16)


## Reprendre : une cellule en goutte qui file, son sillage derrière.
func _resume() -> void:
	var body := PackedVector2Array()
	for i in 40:
		var angle := TAU * i / 40.0
		var pinch := 1.0 - 0.45 * maxf(-cos(angle), 0.0)
		body.append(Vector2(0.25 + 0.6 * cos(angle), 0.55 * sin(angle) * pinch) * _unit)
	body.append(body[0])
	draw_polyline(body, ink, 0.11 * _unit, true)
	_dot(Vector2(0.38, 0.0), 0.15)
	_stroke(
		_curve(Vector2(-0.3, 0.0), Vector2(-0.5, -0.3), Vector2(-0.65, 0.3), Vector2(-0.9, 0.0)),
		0.16,
		0.09
	)


## Options : trois capillaires, trois niveaux.
func _options() -> void:
	for i in 3:
		var x := -0.6 + 0.6 * i
		_stroke(PackedVector2Array([Vector2(x, -0.8), Vector2(x, 0.8)]), 0.09)
		_dot(Vector2(x, [0.35, -0.4, 0.1][i]), 0.19)


## Quitter : un grain sort d'une membrane ouverte.
func _quit() -> void:
	_stroke(_arc(Vector2(-0.2, 0.0), 0.68, 0.22 * PI, 1.78 * PI))
	_stroke(PackedVector2Array([Vector2(-0.15, 0.0), Vector2(0.45, 0.0)]), 0.06, 0.11)
	_dot(Vector2(0.68, 0.0), 0.16)


## Valider : la coque se referme sur une forme approuvée.
func _accept() -> void:
	_stroke(_arc(Vector2.ZERO, 0.82, -0.12 * PI, 1.62 * PI))
	_stroke(PackedVector2Array([Vector2(-0.36, 0.02), Vector2(-0.06, 0.34), Vector2(0.62, -0.5)]))


## Nouvelle partie : une propagule, son noyau et le germe qui pointe.
func _seed() -> void:
	_stroke(_arc(Vector2(-0.12, 0.18), 0.6, -0.12 * PI, 1.62 * PI))
	_dot(Vector2(-0.2, 0.24), 0.2)
	_stroke(
		_curve(Vector2(0.2, -0.24), Vector2(0.35, -0.5), Vector2(0.45, -0.7), Vector2(0.8, -0.78)),
		0.13,
		0.07
	)


## Sortir de l'eau : une flèche au-dessus de l'onde.
func _climb() -> void:
	_stroke(
		_curve(Vector2(-0.85, 0.6), Vector2(-0.3, 0.25), Vector2(0.3, 0.95), Vector2(0.85, 0.6))
	)
	_stroke(PackedVector2Array([Vector2(0.0, 0.2), Vector2(0.0, -0.75)]))
	_stroke(PackedVector2Array([Vector2(-0.4, -0.38), Vector2(0.0, -0.8), Vector2(0.4, -0.38)]))


func _back() -> void:
	_stroke(
		_curve(Vector2(0.75, 0.5), Vector2(0.75, -0.3), Vector2(0.1, -0.3), Vector2(-0.7, -0.15))
	)
	_stroke(PackedVector2Array([Vector2(-0.25, -0.62), Vector2(-0.75, -0.15), Vector2(-0.2, 0.28)]))


## Garder : une goutte descend dans la coque ouverte.
func _keep() -> void:
	_stroke(_arc(Vector2(0.0, 0.05), 0.78, 0.0, PI))
	_stroke(PackedVector2Array([Vector2(0.0, -0.85), Vector2(0.0, 0.3)]), 0.06, 0.11)
	_stroke(PackedVector2Array([Vector2(-0.32, 0.02), Vector2(0.0, 0.36), Vector2(0.32, 0.02)]))


## Attention : un trait et son point dans une paroi à trois côtés.
func _alert() -> void:
	var wall := PackedVector2Array(
		[Vector2(0.0, -0.8), Vector2(0.88, 0.7), Vector2(-0.88, 0.7), Vector2(0.0, -0.8)]
	)
	_stroke(wall)
	_stroke(PackedVector2Array([Vector2(0.0, -0.28), Vector2(0.0, 0.2)]), 0.14)
	_dot(Vector2(0.0, 0.45), 0.09)


## Trois gouttes reliées : ceux sur qui le jeu s'appuie.
func _credits() -> void:
	var points := [Vector2(0.0, -0.55), Vector2(-0.58, 0.45), Vector2(0.58, 0.45)]
	for i in 3:
		_stroke(PackedVector2Array([points[i], points[(i + 1) % 3]]), 0.08)
	for point: Vector2 in points:
		_dot(point, 0.27)
