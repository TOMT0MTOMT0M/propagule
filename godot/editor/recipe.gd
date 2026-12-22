extends RefCounted
## Lecture et écriture de la recette d'une cellule (`creature_core::cell::codec`, version 1).
## Aucune règle ici : c'est le pont qui dit si une recette est valide (`cell_traits` vide sinon).

enum Kind { BEATER, RETORT, GARNER, EMBER }

const RIM_KNOTS := 32
const MAX_ORGANELLES := 16
const HEADER := [0x50, 0x50, 0x47, 0x43, 1]
const NAMES: Array[String] = ["Battant", "Cornue", "Grenier", "Braise"]
const ROLES: Array[String] = ["Propulsion", "Digestion", "Réserve", "Effort"]


## `{rim: PackedByteArray, organelles: [{kind, bearing, depth, size, angle}]}` ; vide si illisible.
static func unpack(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 6 + RIM_KNOTS or bytes[4] != 1:
		return {}
	var count := bytes[5]
	if bytes.size() != 6 + RIM_KNOTS + 5 * count:
		return {}
	var organelles := []
	for i in count:
		var at := 6 + RIM_KNOTS + 5 * i
		(
			organelles
			. append(
				{
					"kind": bytes[at],
					"bearing": bytes[at + 1],
					"depth": bytes[at + 2],
					"size": bytes[at + 3],
					"angle": bytes[at + 4],
				}
			)
		)
	return {"rim": bytes.slice(6, 6 + RIM_KNOTS), "organelles": organelles}


static func pack(rim: PackedByteArray, organelles: Array) -> PackedByteArray:
	var sorted := organelles.duplicate()
	sorted.sort_custom(_before)
	var bytes := PackedByteArray(HEADER)
	bytes.append(sorted.size())
	bytes.append_array(rim)
	for item: Dictionary in sorted:
		for key: String in ["kind", "bearing", "depth", "size", "angle"]:
			bytes.append(item[key])
	return bytes


## Membrane symétrique, donnée de l'avant (0°) à l'arrière (180°) en 17 rayons.
static func mirrored(half: Array) -> PackedByteArray:
	var rim := PackedByteArray()
	for i in RIM_KNOTS:
		rim.append(half[mini(i, RIM_KNOTS - i)])
	return rim


static func organelle(kind: int, bearing: int, depth: int, size: int, angle: int) -> Dictionary:
	return {"kind": kind, "bearing": bearing, "depth": depth, "size": size, "angle": angle}


## L'organite et son reflet de l'autre côté de l'axe.
static func pair(item: Dictionary) -> Array:
	var other := item.duplicate()
	other["bearing"] = posmod(-int(item["bearing"]), 256)
	other["angle"] = posmod(-int(item["angle"]), 256)
	return [item, other]


static func _before(a: Dictionary, b: Dictionary) -> bool:
	for key: String in ["kind", "bearing", "depth", "size", "angle"]:
		if a[key] != b[key]:
			return a[key] < b[key]
	return false
