extends RefCounted
## Forme en cours d'édition : 32 rayons de membrane et des organites en coordonnées polaires,
## comme la recette de `creature_core::cell`. PROVISOIRE : le serveur reste seul juge.
##
## Repère : +X vers l'avant, angles en radians de +X vers +Y, rayon unité = plus grand rayon.
## Un organite est un dictionnaire : kind, bearing, depth (0 à 1), size, lean (inclinaison
## par rapport à la direction qui sort de la cellule).

const KNOTS := 32
const MIN_RADIUS := 90.0 / 255.0
const MAX_STEP := 48.0 / 255.0
const MAX_ORGANELLES := 16
const MAX_LEAN := deg_to_rad(75.0)
const BUDGET := 100.0
## Entretien de la membrane pour un disque parfait ; un contour plissé coûte plus.
const MEMBRANE_COST := 10.0

## `cost` : énergie à la taille `size` ; elle suit la surface de l'organite.
const KINDS := {
	&"beater": {"name": "Battant", "rim": true, "size": 0.30, "cost": 13.0},
	&"retort": {"name": "Cornue", "rim": false, "size": 0.20, "cost": 11.0},
	&"garner": {"name": "Grenier", "rim": false, "size": 0.16, "cost": 5.0},
	&"taster": {"name": "Goûteur", "rim": true, "size": 0.13, "cost": 4.0},
	&"fringe": {"name": "Frange", "rim": true, "size": 0.24, "cost": 9.0},
	&"creel": {"name": "Nasse", "rim": true, "size": 0.26, "cost": 12.0},
	&"ember": {"name": "Braise", "rim": false, "size": 0.21, "cost": 9.0},
}
const MIN_SIZE := 0.09
const MAX_SIZE := 0.43

var rim := PackedFloat32Array()
var organelles: Array[Dictionary] = []


static func starter() -> RefCounted:
	var form: RefCounted = new()
	for i in KNOTS:
		form.rim.append(0.955 + 0.045 * cos(TAU * i / KNOTS * 2.0))
	form.organelles.append(make(&"ember", 0.0, 0.0))
	form.organelles.append(make(&"retort", 0.0, 0.55))
	var beater := make(&"beater", deg_to_rad(155.0), 1.0)
	beater["lean"] = deg_to_rad(12.0)
	form.organelles.append(beater)
	form.organelles.append(mirrored(beater))
	return form


static func make(kind: StringName, bearing: float, depth: float) -> Dictionary:
	return {
		"kind": kind,
		"bearing": bearing,
		"depth": 1.0 if KINDS[kind]["rim"] else depth,
		"size": KINDS[kind]["size"],
		"lean": 0.0,
	}


static func mirrored(item: Dictionary) -> Dictionary:
	var twin := item.duplicate()
	twin["bearing"] = -item["bearing"]
	twin["lean"] = -item["lean"]
	return twin


func copy() -> RefCounted:
	var other: RefCounted = get_script().new()
	other.rim = rim.duplicate()
	for item in organelles:
		other.organelles.append(item.duplicate())
	return other


func equals(other: RefCounted) -> bool:
	return rim == other.rim and organelles == other.organelles


## Spline cubique uniforme, comme `CellRecipe::radius_at`.
func radius_at(angle: float) -> float:
	var x := fposmod(angle, TAU) / TAU * KNOTS
	var i := int(x)
	var u := x - i
	var v := 1.0 - u
	var sum := v * v * v * rim[(i + KNOTS - 1) % KNOTS]
	sum += (3.0 * u * u * u - 6.0 * u * u + 4.0) * rim[i % KNOTS]
	sum += (3.0 * v * v * v - 6.0 * v * v + 4.0) * rim[(i + 1) % KNOTS]
	sum += u * u * u * rim[(i + 2) % KNOTS]
	return sum / 6.0


func position_of(item: Dictionary) -> Vector2:
	var bearing: float = item["bearing"]
	return Vector2.from_angle(bearing) * radius_at(bearing) * float(item["depth"])


static func angle_of(item: Dictionary) -> float:
	return item["bearing"] + item["lean"]


func perimeter() -> float:
	var total := 0.0
	var last := Vector2(radius_at(0.0), 0.0)
	for i in range(1, 65):
		var angle := TAU * i / 64.0
		var point := Vector2.from_angle(angle) * radius_at(angle)
		total += last.distance_to(point)
		last = point
	return total


static func cost_of(item: Dictionary) -> float:
	var data: Dictionary = KINDS[item["kind"]]
	return data["cost"] * pow(item["size"] / data["size"], 2.0)


func cost() -> float:
	var folds := perimeter() / (TAU * _mean_radius())
	var total := MEMBRANE_COST * folds * folds
	for item in organelles:
		total += cost_of(item)
	return total


func count(kind: StringName) -> int:
	return organelles.reduce(
		func(sum: int, item: Dictionary) -> int: return sum + int(item["kind"] == kind), 0
	)


## Indice du reflet d'un organite, ou -1.
func twin_of(index: int) -> int:
	var wanted := mirrored(organelles[index])
	for i in organelles.size():
		var other := organelles[i]
		if (
			i != index
			and other["kind"] == wanted["kind"]
			and absf(other["size"] - wanted["size"]) < 0.004
			and position_of(other).distance_to(position_of(wanted)) < 0.03
		):
			return i
	return -1


## Tire ou pousse le contour autour d'une direction ; les voisins suivent en douceur.
func pull(bearing: float, amount: float, symmetric: bool) -> void:
	var sides := [bearing, -bearing] if symmetric else [bearing]
	for i in KNOTS:
		var weight := 0.0
		for side: float in sides:
			var gap := angle_difference(side, TAU * i / KNOTS) / TAU * KNOTS
			weight = maxf(weight, exp(-gap * gap / 6.0))
		rim[i] = clampf(rim[i] + amount * weight, MIN_RADIUS, 1.0)
	# La pente reste bornée : en tirant on entraîne les voisins, en poussant aussi.
	for turn in 2:
		for i in KNOTS * 2:
			for pair: Array in [[i, i + 1], [KNOTS * 2 - i, KNOTS * 2 - i - 1]]:
				var from := rim[pair[0] % KNOTS]
				var to: int = pair[1] % KNOTS
				if amount > 0.0:
					rim[to] = maxf(rim[to], from - MAX_STEP)
				else:
					rim[to] = minf(rim[to], from + MAX_STEP)


## Le plus grand rayon vaut toujours 1 : la taille vient de la croissance, pas de l'éditeur.
func normalize() -> void:
	var peak := 0.0
	for radius in rim:
		peak = maxf(peak, radius)
	for i in KNOTS:
		rim[i] = rim[i] / peak


func fits(item: Dictionary, others: Array[Dictionary]) -> bool:
	var size: float = item["size"]
	if KINDS[item["kind"]]["rim"]:
		if absf(item["lean"]) > MAX_LEAN + 0.001:
			return false
	else:
		if radius_at(item["bearing"]) * (1.0 - float(item["depth"])) < size:
			return false
	var at := position_of(item)
	for other in others:
		# Les organites sont mous : un quart de recouvrement est toléré.
		if at.distance_to(position_of(other)) < (size + float(other["size"])) * 0.75:
			return false
	return true


## Pose un organite à la place valide la plus proche. Rend un organite, deux s'il est
## doublé par la symétrie, aucun s'il n'y a plus de place.
func settle(item: Dictionary, others: Array[Dictionary], paired: bool) -> Array[Dictionary]:
	var direct := place(item, others, paired)
	if not direct.is_empty():
		return direct
	var on_rim: bool = KINDS[item["kind"]]["rim"]
	var wanted := position_of(item)
	var best: Array[Dictionary] = []
	var best_gap := INF
	for i in 72:
		var bearing := TAU * i / 72.0
		var reach := radius_at(bearing)
		var deepest: float = reach - float(item["size"])
		if not on_rim and deepest < 0.0:
			continue
		for ring in 1 if on_rim else 10:
			var candidate := item.duplicate()
			candidate["bearing"] = angle_difference(0.0, bearing)
			candidate["depth"] = 1.0 if on_rim else deepest / reach * (1.0 - ring / 9.0)
			var gap := position_of(candidate).distance_squared_to(wanted)
			if gap >= best_gap:
				continue
			var placed := place(candidate, others, paired)
			if not placed.is_empty():
				best = placed
				best_gap = gap
	return best


## Replace les organites que la membrane a poussés. Faux si l'un d'eux ne tient plus.
func refit(symmetric: bool) -> bool:
	var waiting := organelles.duplicate()
	var kept: Array[Dictionary] = []
	while not waiting.is_empty():
		var item: Dictionary = waiting.pop_front()
		var twin := -1
		if symmetric:
			var wanted := mirrored(item)
			for i in waiting.size():
				if (
					waiting[i]["kind"] == wanted["kind"]
					and position_of(waiting[i]).distance_to(position_of(wanted)) < 0.05
				):
					twin = i
		var placed := settle(item, kept, twin >= 0)
		if placed.is_empty():
			return false
		if twin >= 0:
			waiting.remove_at(twin)
		kept.append_array(placed)
	organelles = kept
	return true


func place(item: Dictionary, others: Array[Dictionary], paired: bool) -> Array[Dictionary]:
	var single := item
	if paired:
		var twin := mirrored(item)
		var gap := position_of(item).distance_to(position_of(twin))
		if gap >= float(item["size"]) * 1.5:
			if fits(item, others) and fits(twin, others):
				return [item, twin]
			return []
		# Près de l'axe, les deux reflets n'en font plus qu'un.
		single = item.duplicate()
		single["bearing"] = 0.0 if cos(item["bearing"]) >= 0.0 else PI
		single["lean"] = 0.0
	if fits(single, others):
		return [single]
	return []


func _mean_radius() -> float:
	var total := 0.0
	for radius in rim:
		total += radius
	return total / KNOTS
