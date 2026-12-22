extends RefCounted
## FAUX monde du milieu sans soleil : banc d'essai pour l'affichage, PAS des règles de jeu.
## Positions en micromètres, angles en radians, axe Y vers le bas.

const BEARER := 0
const GRAZER := 1
const HUNTER := 2
const STARTLER := 3

const RADIUS: Array[float] = [8.0, 3.4, 17.0, 5.2]
const TOP_SPEED: Array[float] = [34.0, 30.0, 9.0, 7.0]
const COUNT: Array[int] = [3, 9, 2, 5]
## Les cellules qui sortent de ce cadre reviennent de l'autre côté.
const ARENA := Vector2(230.0, 130.0)

const FLASHES := 3
const FLASH_GAP := 0.42
const RECHARGE := 6.0

var cells: Array[Dictionary] = []
var player := {}
var wish := Vector2.ZERO
var alarm_count := 0

var _rng := RandomNumberGenerator.new()


func start(run_seed: int) -> void:
	_rng.seed = run_seed
	cells.clear()
	player = _add(BEARER, Vector2.ZERO, -0.35)
	# Un duo placé à la main : la chasseuse vient toucher la porteuse de Sursaut.
	_add(HUNTER, Vector2(56.0, 14.0), PI + 0.15)
	_add(STARTLER, Vector2(25.0, 10.0), -0.5)
	_add(GRAZER, Vector2(-26.0, -16.0), 0.3)
	_add(GRAZER, Vector2(9.0, -27.0), 2.6)
	_add(STARTLER, Vector2(-44.0, 22.0), 1.2)
	var present: Array[int] = [1, 2, 1, 2]
	for species in COUNT.size():
		for i in COUNT[species] - present[species]:
			_scatter(species)


func tick(delta: float) -> void:
	for cell in cells:
		cell["clock"] += delta
		if cell == player:
			_steer(cell, wish, delta)
		else:
			_wander(cell, delta)
		_flash(cell, delta)
		var gap: Vector2 = cell["pos"] - player["pos"]
		var wrapped := (gap + ARENA * 0.5).posmodv(ARENA) - ARENA * 0.5
		cell["pos"] = player["pos"] + wrapped
	_touch()


func _add(species: int, at: Vector2, heading: float) -> Dictionary:
	var cell := {
		"species": species,
		"seed": _rng.randf_range(0.02, 0.98),
		"pos": at,
		"heading": heading,
		"velocity": Vector2.ZERO,
		"radius": RADIUS[species] * _rng.randf_range(0.92, 1.1),
		"clock": _rng.randf() * TAU,
		"beat": _rng.randf() * TAU,
		"effort": 0.0,
		"flash": 0.0,
		"since": INF,
	}
	cells.append(cell)
	return cell


func _scatter(species: int) -> void:
	for attempt in 60:
		var at := Vector2(_rng.randf_range(-0.5, 0.5), _rng.randf_range(-0.5, 0.5)) * ARENA
		var free := true
		for other in cells:
			if at.distance_to(other["pos"]) < (RADIUS[species] + other["radius"]) * 1.6:
				free = false
		if free:
			_add(species, at, _rng.randf_range(-PI, PI))
			return


func _wander(cell: Dictionary, delta: float) -> void:
	var turn: float = 0.5 * sin(cell["clock"] * 0.7 + cell["seed"] * 40.0)
	var push := 0.35
	if cell["species"] == GRAZER:
		# Bonds : longues pauses dans le noir, puis une course qui allume l'eau.
		push = 0.08 + 0.9 * smoothstep(0.35, 0.7, sin(cell["clock"] * 1.3))
	_steer(cell, Vector2.from_angle(cell["heading"] + turn) * push, delta)


func _steer(cell: Dictionary, direction: Vector2, delta: float) -> void:
	var strength := minf(direction.length(), 1.0)
	if strength > 0.03:
		cell["heading"] = rotate_toward(cell["heading"], direction.angle(), 2.2 * strength * delta)
	var goal := Vector2.from_angle(cell["heading"]) * TOP_SPEED[cell["species"]] * strength
	cell["velocity"] = cell["velocity"].lerp(goal, 1.0 - exp(-3.0 * delta))
	cell["pos"] += cell["velocity"] * delta
	cell["effort"] = clampf(cell["velocity"].length() / TOP_SPEED[cell["species"]], 0.0, 1.0)
	cell["beat"] = fmod(cell["beat"] + delta * (2.0 + 16.0 * cell["effort"]), TAU)


## Trois éclairs brefs par alarme : montée quasi immédiate, chute en un dixième de seconde.
func _flash(cell: Dictionary, delta: float) -> void:
	cell["since"] += delta
	var since: float = cell["since"]
	var rank := floorf(since / FLASH_GAP)
	cell["flash"] = 0.0
	if rank < FLASHES:
		var t := since - rank * FLASH_GAP
		cell["flash"] = minf(t / 0.02, 1.0) * exp(-t / 0.11) * pow(0.75, rank)


func _touch() -> void:
	for a in cells:
		for b in cells:
			if a == b:
				continue
			var gap: Vector2 = b["pos"] - a["pos"]
			var reach: float = (a["radius"] + b["radius"]) * 1.1
			if gap.length() >= reach or gap.length() < 0.01:
				continue
			var share: float = a["radius"] / (a["radius"] + b["radius"])
			b["pos"] += gap.normalized() * (reach - gap.length()) * share
			if b["species"] == STARTLER and b["since"] > RECHARGE:
				b["since"] = 0.0
				alarm_count += 1
