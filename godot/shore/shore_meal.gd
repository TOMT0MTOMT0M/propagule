extends Control
## Le repas sur la rive : pourquoi on ne peut pas manger, ce que la bouche et le régime changent,
## et l'anneau des bouchées. Aucune règle ici : la cible, les plantes vides, les bouchées prises et
## les refus viennent de la règle. Posé sur l'affichage de la rive, il se cache avec lui.

const Membrane := preload("res://ui/membrane.gd")
const GlassBody := preload("res://ui/glass_body.gd")
const Fonts := preload("res://ui/fonts.gd")
const Lines := preload("res://shore/shore_lines.gd")
const Motor := preload("res://locomotion/motor.gd")

## Cibles de l'action et sortes de nourriture du pont (`shore.rs`).
const NOTHING := 0
const EAT := 1
const EGGS := 3
const CARRION := 4
const GRAZER := 1
const OMNIVORE := 2
## Une carcasse tient quatre plantes (`ShoreSim.picked`).
const CARRION_PLANTS := 4
## Priorité dans le bandeau du guide : au-dessus des conseils, sous les dangers.
const RANK := 2
## Avant de redire la même cause (s).
const REPEAT := 8.0
## Jusqu'où, au-delà de la bouche, une plante compte comme « tout près » (m).
const CLOSE := 2.5
const VESSEL := 86.0
const RING := 27.0
const END_SECONDS := 0.8

var _shore: Node
var _glass := GlassBody.new()
var _vessel := Control.new()
var _face := Node2D.new()
var _font := Fonts.face(&"Value")

var _next := {}
var _waiting: Array[String] = []
var _was_acting := false
var _was_refused := -1
var _was_finished := false
## Plantes vides à l'image précédente, et bouchées comptées par rang de plante.
var _was_bare := PackedInt32Array()
var _bites := {}
var _chew := 0.0
var _shown := 0.0
var _taken := 0
var _total := 0
var _part := 0.0
var _end := 0.0


func _init(shore: Node) -> void:
	_shore = shore
	# Après la rive : ses événements de l'image sont déjà passés.
	process_priority = 10
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_glass)
	_glass.tune({"merge": 16.0, "bevel": 20.0, "bend": 36.0})
	_vessel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vessel.hide()
	add_child(_vessel)
	_glass.follow(_vessel, -1.0, 5.0)
	var ink := Membrane.make_material(Membrane.INK_SHADER)
	_glass.share_ink(ink)
	_face.material = ink
	_face.draw.connect(_draw_ring)
	add_child(_face)


## Une journée s'ouvre : assiettes neuves.
func morning() -> void:
	_bites.clear()
	_waiting.clear()
	_was_bare = _shore._sim.bare()
	_chew = 0.0
	_end = 0.0
	_was_refused = -1


## Une bouchée avalée, de la sorte donnée par la règle.
func heard(kind: int) -> void:
	_chew = 0.0
	var sim: RefCounted = _shore._sim
	if kind < EGGS:
		var rank := _plant(_was_bare, 0.3)
		if rank >= 0:
			_bites[rank] = int(_bites.get(rank, 0)) + 1
			_total = sim.bites_per_plant()
			_taken = mini(_bites[rank], _total - 1)
			if sim.bare().has(rank):
				_finish_meal()
	elif kind == CARRION:
		var rank := _carcass()
		if rank >= 0:
			_total = sim.bites_per_plant() * CARRION_PLANTS
			_taken = _carrion_bites(rank)
			if _taken >= _total:
				_finish_meal()
	_first_meal()


func _process(delta: float) -> void:
	# En pause, la rive est arrêtée : rien ne se dit, rien ne se remplit.
	if not _shore.can_process() or not _shore._ready_to_play or _shore.now.is_empty():
		return
	if _shore._finished != _was_finished:
		_was_finished = _shore._finished
		# Reprise après une fin : la même journée repart, ou une autre.
		if not _was_finished:
			morning()
	var step := minf(delta, 1.0 / 25.0)
	var acting: bool = _shore._acting()
	var target: int = _shore.now.get("target", NOTHING)
	if not _was_finished:
		_explain(acting and not _was_acting, target)
		_tell_waiting()
	_was_acting = acting
	_fill(step, acting and target == EAT and not _was_finished)
	_was_bare = _shore._sim.bare()


# --- Pourquoi on ne mange pas ---


func _explain(pressed: bool, target: int) -> void:
	var refused: int = _shore._sim.refused()
	if refused >= 0 and target != EAT and (pressed or refused != _was_refused):
		_refuse("meal_carrion" if refused == CARRION else "meal_eggs")
	_was_refused = refused
	if not pressed or target != NOTHING or refused >= 0:
		return
	var near := _plant(_shore._sim.bare(), CLOSE)
	var empty := _empty_plant()
	var motor: Object = _shore.player.motor
	if motor.swimming or motor.air == Motor.Air.FLIGHT:
		if near >= 0:
			_refuse("meal_footing")
	elif empty >= 0 and (near < 0 or _far(empty) < _far(near)):
		_refuse("meal_bare")
	elif near >= 0 and _far(near) > _shore._sim.mouth_reach():
		_refuse("meal_far")
	elif _spent_carcass():
		_refuse("meal_spent")


func _refuse(id: String) -> void:
	if _shore._time >= _next.get(id, 0.0) and _tell(id):
		_next[id] = _shore._time + REPEAT


## Par le bandeau du guide ; un danger affiché garde la place.
func _tell(id: String) -> bool:
	if _shore._line_age < _shore.LINE_SECONDS and _shore._line_rank > RANK:
		return false
	_shore._line_rank = RANK
	_shore._line_age = 0.0
	var words := Lines.text(id, _shore._pad)
	_shore.spoke.emit(words, false)
	if _shore.options.has("autoplay"):
		print("SHORE: %5.1f s  %s" % [_shore._time, words])
	return true


## Le premier repas après la Trame : ce que la bouche et le régime choisis changent.
func _first_meal() -> void:
	var trame: Dictionary = _shore.state.get("trame", {})
	if trame.is_empty() or trame.get("told_meal", false) or not _shore.talks:
		return
	trame["told_meal"] = true
	var bites: int = _shore._sim.bites_per_plant()
	if bites < 3:
		_waiting.append("meal_big")
	elif bites > 3:
		_waiting.append("meal_small")
	var senses: Dictionary = _shore.player.body.capabilities().get("senses", {})
	var diet: int = senses.get("diet", 0)
	if diet == GRAZER:
		_waiting.append("meal_grazer")
	elif diet == OMNIVORE:
		_waiting.append("meal_omnivore")


func _tell_waiting() -> void:
	if _waiting.is_empty():
		return
	var busy: bool = _shore._line_age < _shore.LINE_SECONDS and _shore._line_rank >= RANK
	if not busy and _tell(_waiting[0]):
		_waiting.pop_front()


# --- Ce qui est sous la bouche ---


func _far(rank: int) -> float:
	var spots: PackedVector2Array = _shore._place["plants"]
	return _shore.player.motor.position.distance_to(spots[rank])


## La plante garnie la plus proche, jusqu'à `margin` au-delà de la bouche ; -1 : aucune.
func _plant(bare: PackedInt32Array, margin: float) -> int:
	var best := -1
	var gap: float = _shore._sim.mouth_reach() + margin
	for i in _shore._place["plants"].size():
		if not bare.has(i) and _far(i) <= gap:
			gap = _far(i)
			best = i
	return best


func _empty_plant() -> int:
	var best := -1
	var gap: float = _shore._sim.mouth_reach()
	for i: int in _shore._sim.bare():
		if _far(i) <= gap:
			gap = _far(i)
			best = i
	return best


## La carcasse sous la bouche ; -1 : aucune, ou pas de corps composé.
func _carcass() -> int:
	if _shore.state.get("trame", {}).is_empty():
		return -1
	var places: PackedVector2Array = _shore._omens.carrion_places()
	var reach: float = _shore._sim.mouth_reach() + 0.05
	for i in places.size():
		if _shore.player.motor.position.distance_to(places[i]) <= reach:
			return i
	return -1


func _carrion_bites(rank: int) -> int:
	var taken: PackedByteArray = _shore._sim.picked()["carrion"]
	return taken[rank] if rank < taken.size() else 0


func _spent_carcass() -> bool:
	var rank := _carcass()
	var total: int = _shore._sim.bites_per_plant() * CARRION_PLANTS
	return rank >= 0 and _carrion_bites(rank) >= total


# --- L'anneau ---


func _finish_meal() -> void:
	_taken = _total
	_part = 0.0
	_end = END_SECONDS


func _fill(delta: float, eating: bool) -> void:
	_end = maxf(_end - delta, 0.0)
	var sim: RefCounted = _shore._sim
	if eating and _end == 0.0:
		var bites: int = sim.bites_per_plant()
		var rank := _plant(sim.bare(), 0.0)
		var carcass := _carcass()
		# Une plante d'abord ; la carcasse quand elle est seule, ou plus près.
		var flesh: bool = (
			carcass >= 0
			and _carrion_bites(carcass) < bites * CARRION_PLANTS
			and (
				rank < 0
				or (
					_shore.player.motor.position.distance_to(
						_shore._omens.carrion_places()[carcass]
					)
					< _far(rank)
				)
			)
		)
		if flesh:
			_total = bites * CARRION_PLANTS
			_taken = _carrion_bites(carcass)
		else:
			_total = bites
			_taken = mini(int(_bites.get(rank, 0)), bites - 1)
		_chew += delta
		# Trois secondes la plante à l'allure ordinaire, partagées entre ses bouchées.
		var one: float = 3.0 / maxf(sim.bite_pace() * bites, 0.1)
		_part = minf(_chew / one, 0.97)
	elif not eating:
		_chew = 0.0
	var wanted := 1.0 if (eating or _end > 0.0) and _total > 0 else 0.0
	_shown = move_toward(_shown, wanted, delta / maxf(Membrane.seconds(0.18), 0.001))
	_vessel.visible = _shown > 0.0
	_glass.visible = _vessel.visible
	_face.visible = _vessel.visible
	if not _vessel.visible:
		return
	_vessel.size = Vector2.ONE * VESSEL * lerpf(0.6, 1.0, _shown)
	_vessel.position = Vector2(size.x * 0.5, size.y - 226.0) - _vessel.size * 0.5
	_face.queue_redraw()


## Un cran par bouchée : ambre ce qui est pris, le cran en cours se remplit.
func _draw_ring() -> void:
	if _total <= 0:
		return
	var at := _vessel.position + _vessel.size * 0.5
	var each := TAU / _total
	var gap := 0.22 if _total <= 4 else 0.09
	for i in _total:
		var from := -PI * 0.5 + each * i + gap * 0.5
		var to := from + each - gap
		var back := Color(Membrane.INK, 0.26 * _shown)
		_face.draw_arc(at, RING, from, to, 24, back, 7.0, true)
		var full := 1.0 if i < _taken else (_part if i == _taken and _end == 0.0 else 0.0)
		if full > 0.0:
			var end := lerpf(from, to, full)
			var rim := Color(Membrane.INK, 0.30 * _shown)
			_face.draw_arc(at, RING, from, end, 24, rim, 10.0, true)
			_face.draw_arc(at, RING, from, end, 24, Color(Membrane.AMBER, _shown), 7.0, true)
	var ink := Color(Membrane.INK, _shown)
	if _end > 0.0:
		var tick := PackedVector2Array(
			[at + Vector2(-9.0, 0.0), at + Vector2(-2.0, 7.0), at + Vector2(10.0, -7.0)]
		)
		_face.draw_polyline(tick, ink, 4.0, true)
		if not Membrane.reduced:
			var spread := 1.0 - _end / END_SECONDS
			var ripple := Color(Membrane.PALE, 0.8 * (1.0 - spread))
			_face.draw_arc(at, RING + 8.0 + 22.0 * spread, 0.0, TAU, 48, ripple, 3.0, true)
		return
	var words := "%d/%d" % [_taken, _total]
	var wide := _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	var from := at + Vector2(-wide * 0.5, 6.0)
	_face.draw_string(_font, from, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, ink)
