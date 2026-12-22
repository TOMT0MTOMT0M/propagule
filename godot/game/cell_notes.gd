extends Control
## Les mots posés près de notre cellule : pourquoi la bouche refuse ce qu'elle touche, et le
## souffle qui manque. Lit l'état du monde, ne calcule aucune règle.

const Membrane := preload("res://ui/membrane.gd")
const Chips := preload("res://game/chips.gd")
## Valeurs de `cells()["refusal"]` (`rules::MealRefusal`).
const WHY := {
	1: "Trop grosse pour ta bouche",
	2: "Trop petite : elle file hors de ta bouche",
	3: "De ta lignée : elle ne se mange pas",
	4: "Protégée : elle vient de naître",
}
const TOO_BIG := 1
const SHOWN_SECONDS := 2.4
const FADE_SECONDS := 0.2
## Silence avant de redire la même raison, puis avant de reparler de la même cellule.
const SAME_WHY_AFTER := 5.0
const SAME_CELL_AFTER := 12.0
## Poursuite à partir de laquelle on prévient, avant d'être à bout.
const CHASE_WARNS := 0.5
## Écart au corps, et marge aux bords, en pixels de l'interface.
const GAP := 18.0
const EDGE := 24.0
## Plus dense que les autres pastilles : elles passent au-dessus d'eaux très sombres.
const DENSITY := 0.85

var _why := Chips.new([&"why"] as Array[StringName], Control.SIZE_SHRINK_CENTER)
var _breath := Chips.new([&"breath"] as Array[StringName], Control.SIZE_SHRINK_CENTER)
var _clock := 0.0
var _left := 0.0
var _why_again := {}
var _cell_again := {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for chips: Chips in [_why, _breath]:
		add_child(chips)
		chips.steady(Membrane.SOLID if Membrane.contrast else DENSITY)
		chips.modulate.a = 0.0


## À chaque image de la partie.
func watch(world: Node, delta: float) -> void:
	_clock += delta
	var me: Dictionary = world.me
	var alive: bool = me.get("id", 0) != 0
	if not alive:
		_left = 0.0
		_why.modulate.a = 0.0
		_breath.modulate.a = 0.0
		return
	_hear(world.blocked)
	_left = maxf(_left - delta, 0.0)
	_fade(_why, _left > 0.0, delta)
	var winded: float = me.get("winded", 0.0)
	var chase: float = me.get("chase", 0.0)
	var tired := winded > 0.0 or chase >= CHASE_WARNS
	if tired:
		_breath.say(&"breath", "À bout de souffle" if winded > 0.0 else "Le souffle faiblit")
		# Essoufflée : le liquide se vide avec la récupération. Avant : il monte avec l'effort.
		var hot := Membrane.DANGER.lerp(Membrane.AMBER, 0.55)
		_breath.fill(&"breath", winded if winded > 0.0 else chase, hot)
	_fade(_breath, tired, delta)
	var cell: Rect2 = world.player_on_screen()
	var here := get_global_transform_with_canvas().affine_inverse()
	var middle: Vector2 = here * cell.position
	var radius: float = cell.size.x / get_global_transform_with_canvas().get_scale().x
	_place(_why, middle + Vector2(0.0, -radius - GAP), true)
	_place(_breath, middle + Vector2(0.0, radius + GAP), false)


func _hear(blocked: Dictionary) -> void:
	if blocked.is_empty():
		return
	var code: int = blocked["refusal"]
	var id: int = blocked["id"]
	if not WHY.has(code) or _clock < _cell_again.get(id, 0.0) or _clock < _why_again.get(code, 0.0):
		return
	# Une phrase à l'écran se lit jusqu'au bout.
	if _left > 0.0:
		return
	_why.say(&"why", WHY[code])
	_why.warn(&"why", code == TOO_BIG and blocked["threat"])
	_left = SHOWN_SECONDS
	_why_again[code] = _clock + SHOWN_SECONDS + SAME_WHY_AFTER
	_cell_again[id] = _clock + SAME_CELL_AFTER


func _fade(chips: Chips, on: bool, delta: float) -> void:
	var step := 1.0 if Membrane.reduced else delta / FADE_SECONDS
	chips.modulate.a = move_toward(chips.modulate.a, 1.0 if on else 0.0, step)
	chips.visible = chips.modulate.a > 0.0


## `at` : milieu du bord bas (`above`) ou haut de la pastille.
func _place(chips: Chips, at: Vector2, above: bool) -> void:
	if not chips.visible:
		return
	chips.reset_size()
	var room: Vector2 = (get_parent() as Control).size
	var spot := at - Vector2(chips.size.x * 0.5, chips.size.y if above else 0.0)
	chips.position = spot.clamp(Vector2.ONE * EDGE, room - chips.size - Vector2.ONE * EDGE).round()
