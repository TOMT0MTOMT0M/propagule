extends RefCounted
## Teinte et nom des lignées rivales, d'après leur numéro (`owner`). Affichage seulement.

## Pigments absorbés, comme `PIGMENTS` dans `cell_proof.gd`.
const PIGMENTS: Array[Color] = [
	Color(0.10, 1.20, 0.28),
	Color(1.10, 0.85, 0.02),
	Color(1.30, 0.18, 0.06),
	Color(0.75, 0.08, 1.10),
]
const NAMES: Array[String] = ["Garance", "Indigo", "Lagune", "Mousse"]
## Le joueur est le numéro 1 : la première rivale prend la première teinte.
const FIRST := 2


static func pigment(owner: int) -> Color:
	return PIGMENTS[posmod(owner - FIRST, PIGMENTS.size())]


static func title(owner: int) -> String:
	return NAMES[posmod(owner - FIRST, NAMES.size())]


## Couleur du trait : ce qui reste de la lumière une fois le pigment traversé.
static func ink(owner: int) -> Color:
	var held := pigment(owner)
	return Color(exp(-held.r * 1.9), exp(-held.g * 1.9), exp(-held.b * 1.9))
