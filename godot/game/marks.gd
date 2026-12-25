extends Node2D
## Repères posés dans l'eau, en micromètres : répit de naissance, menaces proches, lignées
## rivales. La forme dit le sens, la couleur le confirme.

const Lineages := preload("res://game/lineages.gd")
const Membrane := preload("res://ui/membrane.gd")
const Fonts := preload("res://ui/fonts.gd")
const DANGER := Membrane.DANGER
const SHIELD := Color(1.0, 0.99, 0.92)
## Une menace est signalée à moins de tant de rayons du joueur, membrane à membrane.
const ALERT := 1.2
const TAG_PX := 25
## L'anneau d'une lignée est éclairci d'autant : une teinte sombre se perdrait dans l'ombre.
const GLOW := 0.25

var _me := {}
var _shown := {}
var _um_per_px := 1.0
var _clock := 0.0
var _shield := 0.0
## Rivales dont le nom est écrit dessous, par numéro de cellule.
var _below := {}
var _font := Fonts.face(&"Value")


func show_state(me: Dictionary, shown: Dictionary, um_per_px: float, clock: float) -> void:
	_me = me
	_shown = shown
	_um_per_px = um_per_px
	_clock = clock
	# Durée pleine du répit : la plus longue vue, sans la supposer ici.
	_shield = maxf(_shield, me["protected_left"])
	queue_redraw()


func _draw() -> void:
	for state: Dictionary in _shown.values():
		if state.get("owner", 0) != 0 and state["id"] != _me["id"]:
			_draw_rival(state)
		elif state.get("kin", 0) >= Lineages.FIRST:
			_draw_kin(state)
	if not _shown.has(_me.get("id", 0)):
		return
	var mine: Dictionary = _shown[_me["id"]]
	if _me["protected"]:
		_draw_shield(mine)
	for state: Dictionary in _shown.values():
		if state.get("threat", false):
			_draw_threat(mine, state)


func _draw_shield(mine: Dictionary) -> void:
	var reach: float = mine["radius"] * (1.42 + 0.03 * sin(_clock * 3.0))
	var left: float = _me["protected_left"] / maxf(_shield, 0.01)
	draw_circle(mine["pos"], reach, Color(SHIELD, 0.10))
	draw_arc(mine["pos"], reach, 0.0, TAU, 96, Color(SHIELD, 0.35), _px(2.0), true)
	var start := -PI * 0.5
	draw_arc(mine["pos"], reach, start, start + TAU * left, 96, Color(SHIELD, 0.95), _px(5.0), true)


## Trois chevrons du côté du danger, d'autant plus nets qu'il est proche.
func _draw_threat(mine: Dictionary, other: Dictionary) -> void:
	var gap: Vector2 = other["pos"] - mine["pos"]
	var room: float = (gap.length() - other["radius"] - mine["radius"]) / mine["radius"]
	if room > ALERT:
		return
	var near := 1.0 - maxf(room, 0.0) / ALERT
	var reach: float = mine["radius"] * 1.28
	for i in 3:
		var angle := gap.angle() + (i - 1) * 0.26
		var way := Vector2.from_angle(angle)
		var tip: Vector2 = mine["pos"] + way * (reach + _px(8.0))
		var root: Vector2 = mine["pos"] + way * reach
		var side := way.orthogonal() * _px(7.0)
		var line := PackedVector2Array([root + side, tip, root - side])
		draw_polyline(line, Color(DANGER, 0.25 + 0.75 * near), _px(2.0 + 1.5 * near), true)


## Anneau en pointillés et nom : une rivale se reconnaît sans la couleur.
func _draw_rival(state: Dictionary) -> void:
	var ink := Lineages.ink(state["owner"])
	var reach: float = state["radius"] * 1.22 + _px(6.0)
	for i in 12:
		var from := TAU * i / 12.0 + _clock * 0.08
		draw_arc(
			state["pos"],
			reach,
			from,
			from + 0.30,
			8,
			Color(ink.lightened(GLOW), 0.9),
			_px(3.0),
			true
		)
	var words := Lineages.title(state["owner"])
	var wide := _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_PX).x
	var at: Vector2 = state["pos"] + Vector2(0.0, _tag_height(state, reach, wide))
	draw_set_transform(at, 0.0, Vector2.ONE * _um_per_px)
	var corner := Vector2(-wide * 0.5, 0.0)
	draw_string_outline(
		_font, corner, words, HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_PX, 7, ink.darkened(0.82)
	)
	# Presque blanc, à peine teinté : lisible sur l'eau claire comme dans l'ombre.
	draw_string(_font, corner, words, HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_PX, ink.lightened(0.8))
	draw_set_transform(Vector2.ZERO)


## Hauteur du nom par rapport à la cellule : au-dessus, ou dessous si une voisine occupe la place.
## Il ne change de côté que si le sien est pris et l'autre libre.
func _tag_height(state: Dictionary, reach: float, wide: float) -> float:
	var above := -reach - _px(12.0)
	var under := reach + _px(12.0 + TAG_PX * 0.8)
	var below: bool = _below.get(state["id"], false)
	if (
		_covers(state, under if below else above, wide)
		and not _covers(state, above if below else under, wide)
	):
		below = not below
		_below[state["id"]] = below
	return under if below else above


## Une autre cellule est-elle sous le nom, s'il est écrit à cette hauteur ?
func _covers(state: Dictionary, height: float, wide: float) -> bool:
	var size := Vector2(wide, TAG_PX) * _um_per_px
	var middle: Vector2 = state["pos"] + Vector2(0.0, height - size.y * 0.35)
	for other: Dictionary in _shown.values():
		if other["id"] == state["id"]:
			continue
		var gap: Vector2 = (other["pos"] - middle).abs() - size * 0.5
		if gap.max(Vector2.ZERO).length() < other["radius"]:
			return true
	return false


## Sœur d'une rivale : le même anneau, réduit à des points, dans sa couleur et sans nom. Les points
## s'arrêtent au bord des lignées voisines : sur elles, ils nommeraient la mauvaise cellule.
func _draw_kin(state: Dictionary) -> void:
	var ink := Lineages.ink(state["kin"])
	var reach: float = state["radius"] * 1.22 + _px(6.0)
	for i in 12:
		var way := Vector2.from_angle(TAU * i / 12.0 + _clock * 0.08)
		var at: Vector2 = state["pos"] + way * reach
		if not _on_rival(at):
			draw_circle(at, _px(4.0), Color(ink.lightened(GLOW), 0.9))


func _on_rival(at: Vector2) -> bool:
	for other: Dictionary in _shown.values():
		var rival: bool = other.get("owner", 0) != 0
		if rival and at.distance_to(other["pos"]) < other["radius"]:
			return true
	return false


func _px(count: float) -> float:
	return count * _um_per_px
