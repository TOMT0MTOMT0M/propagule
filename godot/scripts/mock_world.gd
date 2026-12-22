extends RefCounted
## FAUX monde : banc d'essai pour l'affichage, PAS des règles de jeu.
##
## Offre la même interface que `PropaguleBridge` (spec 001, « Interface du pont ») :
## positions en micromètres, angles en radians, axe Y vers le bas comme Godot.
## Tout ce qui suit est inventé pour remplir l'écran. Rien n'est à porter en Rust.
## Les recettes sont des octets opaques : seules `cell_outline` et `cell_organelles` les lisent.

const KIND_PROPULSION := 0
const KIND_DIGESTION := 1
const KIND_RESERVE := 2
const KIND_CORE := 3

const TIER_RADIUS: Array[float] = [12.0, 18.0, 27.0, 40.0, 60.0]
const PLAYER_ID := 1
const FOOD_ENERGY := 0.07
## Mêmes numéros que `PropaguleBridge` (spec 004).
const EVENT_BORN := 0
const EVENT_ATE := 1
const EVENT_TIER_UP := 2
const EVENT_TOUCHED := 3
const EVENT_DIVIDED := 6
const EVENT_DRAFTS := 7
const EVENT_DRAFTED := 8
const EVENT_REFUSED := 9
const NOT_READY := 3
const STREAK_SECONDS := 1.6
const BURST_SECONDS := 1.5
const BURST_REST := 3.0
const SHIELD_SECONDS := 8.0
const MAX_EVENTS := 256
const ARENA_IN_RADII := Vector2(15.0, 9.5)

var small_count := 46
var large_count := 11
var food_count := 190

var _rng := RandomNumberGenerator.new()
var _cells: Array[Dictionary] = []
var _food := PackedVector2Array()
var _player := {}
var _wish := Vector2.ZERO
var _tier := 0
var _tier_held := false
var _energy := 0.35
var _arena := Vector2.ONE
var _hits: Array[Dictionary] = []
var _hit_rest := 0.0
var _events: Array[Dictionary] = []
var _drafts: Array[Dictionary] = []
var _age := 0.0
var _streak := 0
var _last_meal := -10.0
var _burst_held := false
var _burst_end := -10.0
var _lineage_tier := 0


func start_solo(run_seed: int) -> void:
	_rng.seed = run_seed
	_tier = 0
	_energy = 0.35
	_wish = Vector2.ZERO
	_arena = ARENA_IN_RADII * TIER_RADIUS[0]
	_cells.clear()
	_player = _make_cell(PLAYER_ID, 0, 0, Vector2.ZERO, TIER_RADIUS[0])
	_player["heading"] = -0.35
	_cells.append(_player)
	# Deux voisines placées à la main, pour que la comparaison de taille soit visible d'emblée.
	_cells.append(_make_cell(2, 2, 0, Vector2(39.0, 13.0), 25.0))
	_cells.append(_make_cell(3, 1, 0, Vector2(-27.0, -17.0), 5.6))
	_cells.append(_make_cell(4, 1, 1, Vector2(-31.0, 24.0), 6.4))
	for i in large_count - 1:
		_place(2, i % 3, _rng.randf_range(21.0, 29.0))
	for i in small_count - 2:
		_place(1, i % 4, _rng.randf_range(4.2, 7.0))
	_food.clear()
	for i in food_count:
		_food.append(_random_point())
	_events.clear()
	_drafts.clear()
	_age = 0.0
	_streak = 0
	_last_meal = -10.0
	_burst_end = -10.0
	_lineage_tier = 0
	_tell(EVENT_BORN, {"id": PLAYER_ID, "sister": false})


## Ici, une rivale n'est qu'une étiquette sur les premières grandes cellules.
func start_solo_with_rivals(run_seed: int, rivals: int) -> void:
	start_solo(run_seed)
	var owner := 2
	for cell in _cells:
		if cell["species"] == 2 and owner < rivals + 2:
			cell["owner"] = owner
			owner += 1


func send_move(direction: Vector2) -> void:
	_wish = direction.limit_length(1.0)


func send_burst(active: bool) -> void:
	if active and not _burst_held and _wish != Vector2.ZERO and _age > _burst_end + BURST_REST:
		_burst_end = _age + BURST_SECONDS
	_burst_held = active


func send_divide() -> void:
	if _drafts_ready() == 0:
		_tell(EVENT_REFUSED, {"reason": NOT_READY})
		return
	_lineage_tier = _tier
	var id := _cells.size() + 1
	_cells.append(_make_cell(id, 0, 0, _player["pos"], _player["radius"]))
	for kind in 2:
		_drafts.append({"kind": kind, "recipe": PackedByteArray([0, kind + 1, 0xA7])})
	_tell(EVENT_DIVIDED, {"id": id, "tier": _tier})
	_tell(EVENT_DRAFTS, {"count": _drafts.size()})


func send_choose(index: int) -> void:
	if index < 0 or index >= _drafts.size():
		_tell(EVENT_REFUSED, {"reason": NOT_READY})
		return
	_player["recipe"] = _drafts[index]["recipe"]
	_tell(EVENT_DRAFTED, {"kind": _drafts[index]["kind"]})
	_drafts.clear()


func events() -> Array[Dictionary]:
	var out := _events.duplicate()
	_events.clear()
	return out


func drafts() -> Array[Dictionary]:
	return _drafts


func food_kinds() -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(_food.size())
	for i in out.size():
		out[i] = _kind_of(i)
	return out


## Mesures inventées, seulement pour remplir les cartes d'ébauche.
func cell_traits(recipe: PackedByteArray, _radius: float) -> Dictionary:
	var out := {"mass": 100, "upkeep": 100, "burst": BURST_SECONDS}
	for key: String in ["thrust", "digestion", "reserve"]:
		out[key] = 100
	if recipe[1] > 0:
		out[["thrust", "digestion"][(recipe[1] - 1) % 2]] = 130
		out["mass"] = 106
	return out


func _drafts_ready() -> int:
	return 2 if _tier > _lineage_tier and _drafts.is_empty() else 0


func _kind_of(index: int) -> int:
	return 3 if index % 23 == 0 else index % 3


func _tell(type: int, fields: Dictionary) -> void:
	fields["type"] = type
	fields["pos"] = _player["pos"]
	_events.append(fields)
	if _events.size() > MAX_EVENTS:
		_events.pop_front()


func tick(delta: float) -> void:
	_age += delta
	if _age - _last_meal > STREAK_SECONDS:
		_streak = 0
	_steer(_player, _wish, delta)
	for cell in _cells:
		if cell["id"] == PLAYER_ID:
			continue
		cell["turn"] = clampf(cell["turn"] + _rng.randf_range(-1.6, 1.6) * delta, -0.5, 0.5)
		var push: float = 0.35 + 0.25 * sin(cell["clock"])
		cell["clock"] += delta * 0.7
		_steer(cell, Vector2.from_angle(cell["heading"] + cell["turn"]) * push, delta)
	_separate()
	_sting(delta)
	_wrap_around_player()
	_eat()


func player() -> Dictionary:
	return {
		"id": PLAYER_ID,
		"pos": _player["pos"],
		"heading": _player["heading"],
		"radius": _player["radius"],
		"tier": _tier,
		"energy": _energy,
		"progress": _energy,
		"gut": clampf(1.0 - (_age - _last_meal) * 0.5, 0.0, 1.0),
		"protected": _age < SHIELD_SECONDS,
		"protected_left": maxf(SHIELD_SECONDS - _age, 0.0),
		"streak": _streak,
		"appetite": _streak >= 5,
		"bursting": _age < _burst_end,
		"burst_left": maxf(_burst_end - _age, 0.0),
		"burst_wait": clampf(_burst_end + BURST_REST - _age, 0.0, BURST_REST),
		"lineage_tier": _lineage_tier,
		"drafts_ready": _drafts_ready(),
		"drafts_open": _drafts.size(),
	}


func cells() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for cell in _cells:
		(
			out
			. append(
				{
					"id": cell["id"],
					"species": cell["species"],
					"owner": cell.get("owner", 1 if cell["id"] == PLAYER_ID else 0),
					"threat": cell["radius"] > _player["radius"] * 1.25,
					"edible": cell["radius"] * 1.25 < _player["radius"],
					"pos": cell["pos"],
					"heading": cell["heading"],
					"radius": cell["radius"],
					"recipe": cell["recipe"],
				}
			)
		)
	return out


func food() -> PackedVector2Array:
	return _food


## Hors interface du pont actuel : coups reçus depuis le dernier appel (cellule touchée,
## angle d'où vient le coup, force de 0 à 1). Sert à montrer l'effet avant que la règle existe.
func take_hits() -> Array[Dictionary]:
	var out := _hits.duplicate()
	_hits.clear()
	return out


func _sting(delta: float) -> void:
	_hit_rest -= delta
	for cell in _cells:
		if _hit_rest > 0.0 or cell["species"] != 2:
			continue
		var gap: Vector2 = cell["pos"] - _player["pos"]
		if gap.length() < (cell["radius"] + _player["radius"]) * 0.97:
			_hits.append({"id": PLAYER_ID, "angle": gap.angle(), "strength": 0.8})
			_tell(EVENT_TOUCHED, {"id": cell["id"], "species": cell["species"]})
			_energy = maxf(_energy - 0.05, 0.0)
			_hit_rest = 2.6


func cell_outline(recipe: PackedByteArray, points: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in points:
		var angle := TAU * float(i) / float(points)
		out.append(Vector2.from_angle(angle) * _membrane(recipe, angle))
	return out


func cell_organelles(recipe: PackedByteArray) -> Array[Dictionary]:
	var species := recipe[0]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(recipe)
	var out: Array[Dictionary] = []
	# Propulsion : posée sur la membrane, tournée vers l'extérieur, plutôt à l'arrière.
	var rear: Array = [[PI - 0.42, PI + 0.38], [PI], [PI - 0.9, PI, PI + 0.8, 1.35, -1.5]][species]
	for base_angle: float in rear:
		var angle := base_angle + rng.randf_range(-0.12, 0.12)
		var root := Vector2.from_angle(angle) * _membrane(recipe, angle) * 0.97
		var length: float = [0.62, 0.95, 0.34][species]
		out.append(_organelle(KIND_PROPULSION, root, length, angle))
	var core_at := Vector2(0.18, -0.12) if species != 1 else Vector2(0.2, 0.0)
	out.append(_organelle(KIND_CORE, core_at, [0.3, 0.32, 0.25][species], rng.randf() * TAU))
	var wanted: Array = [
		[KIND_DIGESTION, 0.23],
		[KIND_RESERVE, 0.2],
		[KIND_DIGESTION, 0.17],
		[KIND_RESERVE, 0.14],
	]
	if species == 1:
		wanted = [[KIND_RESERVE, 0.22], [KIND_DIGESTION, 0.2]]
	elif species == 2:
		wanted = [
			[KIND_DIGESTION, 0.2],
			[KIND_DIGESTION, 0.18],
			[KIND_RESERVE, 0.17],
			[KIND_DIGESTION, 0.15],
			[KIND_RESERVE, 0.14],
			[KIND_RESERVE, 0.11],
			[KIND_DIGESTION, 0.11],
		]
	for item: Array in wanted:
		_try_put(out, recipe, rng, item[0], item[1])
	return out


## Hors interface du pont : fixe le palier et l'y maintient, pour les captures.
func force_tier(tier: int) -> void:
	_tier = clampi(tier, 0, TIER_RADIUS.size() - 1)
	_player["radius"] = TIER_RADIUS[_tier]
	_tier_held = true
	_tell(EVENT_TIER_UP, {"tier": _tier})


## Hors interface du pont : `count` cellules, toutes dans le cadre, pour la mesure.
## Leurs tailles couvrent la surface de l'écran sans l'empiler plus qu'un jeu réel.
func crowd(count: int) -> void:
	var view := Vector2(6.2, 3.4) * TIER_RADIUS[0]
	_arena = view
	_tier_held = true
	_cells.assign([_player])
	while _cells.size() < count:
		var species := 1 if _cells.size() % 8 != 0 else 2
		var at := Vector2(_rng.randf_range(-view.x, view.x), _rng.randf_range(-view.y, view.y))
		var size := _rng.randf_range(3.5, 6.0) if species == 1 else _rng.randf_range(12.0, 16.0)
		_cells.append(_make_cell(_cells.size() + 1, species, _cells.size() % 4, at, size))


func _make_cell(id: int, species: int, variant: int, at: Vector2, radius: float) -> Dictionary:
	return {
		"id": id,
		"species": species,
		"pos": at,
		"heading": _rng.randf_range(-PI, PI),
		"radius": radius,
		"recipe": PackedByteArray([species, variant, 0xA7]),
		"velocity": Vector2.ZERO,
		"turn": _rng.randf_range(-0.4, 0.4),
		"clock": _rng.randf() * TAU,
	}


func _organelle(kind: int, at: Vector2, size: float, angle: float) -> Dictionary:
	return {"kind": kind, "pos": at, "size": size, "angle": angle}


func _membrane(recipe: PackedByteArray, angle: float) -> float:
	var species := recipe[0]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(recipe)
	var axes: Vector2 = [Vector2(1.14, 0.88), Vector2(1.22, 0.8), Vector2(1.06, 0.95)][species]
	var wobble: float = [0.035, 0.02, 0.085][species]
	var radius := axes.x * axes.y / Vector2(axes.y * cos(angle), axes.x * sin(angle)).length()
	for k in range(2, 7):
		var phase := rng.randf() * TAU
		radius *= 1.0 + wobble * rng.randf_range(0.4, 1.0) * cos(k * angle + phase) * 2.6 / k
	return radius


func _try_put(
	list: Array[Dictionary],
	recipe: PackedByteArray,
	rng: RandomNumberGenerator,
	kind: int,
	size: float
) -> void:
	for attempt in 60:
		var angle := rng.randf() * TAU
		var reach := maxf(_membrane(recipe, angle) - size - 0.1, 0.0)
		var at := Vector2.from_angle(angle) * reach * sqrt(rng.randf_range(0.15, 1.0))
		var free := true
		for other in list:
			if other["kind"] == KIND_PROPULSION:
				continue
			if at.distance_to(other["pos"]) < (size + other["size"]) * 0.98:
				free = false
		if free:
			list.append(_organelle(kind, at, size, rng.randf() * TAU))
			return


func _place(species: int, variant: int, radius: float) -> void:
	for attempt in 40:
		var at := _random_point()
		var free := true
		for cell in _cells:
			if at.distance_to(cell["pos"]) < (radius + cell["radius"]) * 1.35 + 6.0:
				free = false
		if free:
			_cells.append(_make_cell(_cells.size() + 1, species, variant, at, radius))
			return


func _random_point() -> Vector2:
	var x := _rng.randf_range(-_arena.x, _arena.x)
	return Vector2(x, _rng.randf_range(-_arena.y, _arena.y))


func _steer(cell: Dictionary, wish: Vector2, delta: float) -> void:
	if wish.length() > 0.05:
		cell["heading"] = rotate_toward(cell["heading"], wish.angle(), 2.4 * delta * wish.length())
	var top_speed: float = 9.0 + cell["radius"] * 1.5
	var goal := Vector2.from_angle(cell["heading"]) * top_speed * wish.length()
	cell["velocity"] = cell["velocity"].lerp(goal, 1.0 - exp(-2.5 * delta))
	cell["pos"] += cell["velocity"] * delta


func _separate() -> void:
	for big in _cells:
		if big["species"] != 2:
			continue
		for cell in _cells:
			if cell["id"] == big["id"]:
				continue
			var gap: Vector2 = cell["pos"] - big["pos"]
			var least: float = (cell["radius"] + big["radius"]) * 0.96
			if gap.length_squared() < least * least and gap != Vector2.ZERO:
				cell["pos"] += gap.normalized() * (least - gap.length()) * 0.2


func _wrap_around_player() -> void:
	var center: Vector2 = _player["pos"]
	for cell in _cells:
		cell["pos"] = _wrapped(cell["pos"], center, 1.0)


func _wrapped(at: Vector2, center: Vector2, margin: float) -> Vector2:
	var half := _arena * margin
	var gap := at - center
	# Dans l'arène, la position reste exacte au bit près : l'affichage suit la nourriture ainsi.
	if absf(gap.x) <= half.x and absf(gap.y) <= half.y:
		return at
	return center + Vector2(wrapf(gap.x, -half.x, half.x), wrapf(gap.y, -half.y, half.y))


## Nouveau palier : peuple la couronne qui vient d'entrer dans l'arène, à la nouvelle échelle.
func _widen() -> void:
	var before := _arena
	var center: Vector2 = _player["pos"]
	var unit := TIER_RADIUS[_tier]
	_arena = _arena.max(ARENA_IN_RADII * unit)
	for i in 170:
		var gap := _random_point()
		if absf(gap.x) < before.x and absf(gap.y) < before.y:
			continue
		var species := 2 if i % 5 == 0 else 1
		var size := unit * (_rng.randf_range(1.7, 2.4) if species == 2 else 0.45)
		if i < 40:
			_cells.append(_make_cell(_cells.size() + 1, species, i % 4, center + gap, size))
		else:
			_food.append(center + gap)


func _eat() -> void:
	var center: Vector2 = _player["pos"]
	var reach: float = _player["radius"]
	for i in _food.size():
		_food[i] = _wrapped(_food[i], center, 1.0)
		if _food[i].distance_squared_to(center) > reach * reach:
			continue
		var side := -1.0 if _rng.randf() < 0.5 else 1.0
		_food[i] = center + Vector2(side * _arena.x * 0.98, _rng.randf_range(-1.0, 1.0) * _arena.y)
		_energy += FOOD_ENERGY
		_streak += 1
		_last_meal = _age
		var bite := {"id": 0, "kind": _kind_of(i), "value": 1, "gained": 1, "streak": _streak}
		_tell(EVENT_ATE, bite)
	if _energy >= 1.0 and not _tier_held and _tier < TIER_RADIUS.size() - 1:
		_energy = 0.2
		_tier += 1
		_widen()
		_tell(EVENT_TIER_UP, {"tier": _tier})
	_energy = minf(_energy, 1.0)
	_player["radius"] = lerpf(_player["radius"], TIER_RADIUS[_tier], 0.03)
