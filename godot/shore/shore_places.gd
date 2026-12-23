extends RefCounted
## Les places semées de la rive, données à la règle. Elles ne dépendent que de la graine, du jour
## et du relief : une reprise les retrouve. La règle refuse une sauvegarde dont le nombre de mottes
## a changé : `mounds` en rend toujours MOUNDS.

const MOUNDS := 8
## Les premières sont près de la sortie de l'eau, pour qu'on les trouve.
const CLOSE := 3
## Loin de l'eau, sinon « creuser » prendrait la place de « boire » (m).
const DRY := 3.6


static func mounds(
	land: Node3D, seed_value: int, start: Vector2, den: Vector2
) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("mounds|%d" % seed_value)
	var places := PackedVector2Array()
	var inland := signf(start.x - land.ground.river_x(start.y))
	for i in 600:
		if places.size() == MOUNDS:
			break
		var at: Vector2
		if places.size() < CLOSE:
			var turn := rng.randf_range(-1.2, 1.2)
			at = start + Vector2(inland, 0.0).rotated(turn) * rng.randf_range(5.0, 18.0)
		else:
			at = Vector2(rng.randf_range(-48.0, 48.0), rng.randf_range(-55.0, 55.0))
		if _fits(land, at, den, places):
			places.append(at)
	# Jamais en pratique : le compte doit rester le même quoi qu'il arrive.
	while places.size() < MOUNDS:
		places.append(start + Vector2(inland * (6.0 + places.size() * 3.0), 0.0))
	return places


static func _fits(land: Node3D, at: Vector2, den: Vector2, taken: PackedVector2Array) -> bool:
	if land.shore_gap(at) < DRY or land.tree_gap(at) < 2.0 or at.distance_to(den) < 6.0:
		return false
	if land.clear_of(at, 0.8).distance_to(at) > 0.01 or not land.is_free(at, 0.5):
		return false
	for other in taken:
		if at.distance_to(other) < 4.0:
			return false
	for entry: Array in land.undergrowth.edibles:
		var plant: Vector3 = entry[0]
		if at.distance_to(Vector2(plant.x, plant.z)) < 1.2:
			return false
	return true
