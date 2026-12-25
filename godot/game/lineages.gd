extends RefCounted
## Teinte et nom des lignées rivales, d'après leur numéro (`owner`). Affichage seulement.
## La mare tirée (spec 021) les donne à l'ouverture de la partie ; les listes fixes servent de
## repli au faux monde et à l'ancien pont.

## Pigments absorbés, comme `PIGMENTS` dans `cell_proof.gd`.
const PIGMENTS: Array[Color] = [
	Color(0.10, 1.20, 0.28),
	Color(1.10, 0.85, 0.02),
	Color(1.30, 0.18, 0.06),
	Color(0.75, 0.08, 1.10),
]
const NAMES: Array[String] = ["Garance", "Indigo", "Lagune", "Mousse"]
## Lignée inconnue (ancien pont) : un gris ardoise, qui n'est à personne.
const STRAY := Color(0.42, 0.36, 0.30)
## Une sœur porte la couleur de sa lignée, ternie d'autant.
const SISTER_FADE := 0.4
## Le joueur est le numéro 1 : la première rivale prend la première teinte.
const FIRST := 2
## Ce qui reste de la lumière après un pigment `p` : `exp(-p * INK_DEPTH)`.
const INK_DEPTH := 1.9

## `owner` -> `{"name", "pigment"}` des rivales de la partie ouverte.
static var _drawn := {}


## Retient les rivales de `pond()` et oublie celles de la partie d'avant.
static func adopt(rivals: Array) -> void:
	_drawn = {}
	for rival: Dictionary in rivals:
		var made := {"name": rival["name"], "pigment": _dye(rival["hue"], rival["depth"])}
		_drawn[rival["owner"]] = made


static func pigment(owner: int) -> Color:
	if _drawn.has(owner):
		return _drawn[owner]["pigment"]
	return PIGMENTS[posmod(owner - FIRST, PIGMENTS.size())]


## Pigment d'une sœur de cette rivale : la même teinte, éteinte.
static func faded(owner: int) -> Color:
	return pigment(owner).lerp(STRAY, SISTER_FADE)


static func title(owner: int) -> String:
	if _drawn.has(owner):
		return _drawn[owner]["name"]
	return NAMES[posmod(owner - FIRST, NAMES.size())]


## Couleur du trait : ce qui reste de la lumière une fois le pigment traversé.
static func ink(owner: int) -> Color:
	var held := pigment(owner)
	return Color(exp(-held.r * INK_DEPTH), exp(-held.g * INK_DEPTH), exp(-held.b * INK_DEPTH))


## Le pigment qui laisse passer la teinte demandée (en degrés) : l'inverse de `ink`.
static func _dye(hue: int, depth: int) -> Color:
	var deep := depth / 1000.0
	var seen := Color.from_hsv(hue / 360.0, lerpf(0.72, 0.90, deep), lerpf(0.98, 0.84, deep))
	return Color(-log(seen.r) / INK_DEPTH, -log(seen.g) / INK_DEPTH, -log(seen.b) / INK_DEPTH)
