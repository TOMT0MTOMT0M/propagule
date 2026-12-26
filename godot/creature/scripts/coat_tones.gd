extends RefCounted
## Les teintes d'un corps, déduites de sa robe (spec 023, règles 13 et 14). Toute pièce posée sur la
## peau prend ses couleurs ici : aucune n'en écrit une à elle.

## Le sang de `skin.gdshader`, quand la peau ne règle pas le sien.
const BLOOD := Color(0.75, 0.22, 0.14)


## `skin` : les réglages de peau d'une apparence (`look["skin"]`). Rend `base` (le fond, teinte de
## la peau au pied d'une pièce), `dark` et `light` (ses versions sombre et claire), `belly`,
## `throat` (la gorge, touche vive comprise), `flesh` (chair nue), `accent` (la touche vive) et
## `glow` (la même, en lumière).
static func of(skin: Dictionary) -> Dictionary:
	var base: Color = skin["color_base"]
	var belly: Color = skin["color_belly"]
	var zone := flush(skin)
	var accent: Color = skin["color_flush"] if zone > 0.0 else accent_of(base)
	var flesh := belly.lerp(skin.get("blood", BLOOD), 0.65)
	# Une chair, pas un signal : sous le seuil d'une teinte vive.
	flesh.s = minf(flesh.s, 0.5)
	flesh.v = minf(flesh.v, 0.6)
	# Sombre mais encore teinté : un noir mat ne montrait plus que le gris du ciel.
	var dark := Color.from_hsv(base.h, minf(base.s * 1.3, 0.7), maxf(base.v * 0.62, 0.2))
	return {
		"base": base,
		"dark": dark,
		"light": base.lerp(belly, 0.55),
		"belly": belly,
		"throat": belly.lerp(accent, zone),
		"flesh": flesh,
		"accent": accent,
		"glow": Color.from_hsv(accent.h, accent.s, 1.0),
	}


## Force de la touche vive que la peau montre vraiment : elle s'éteint quand le fond n'est plus
## celui auquel elle est liée (`flush_for`, voir `living_skin.gd`).
static func flush(skin: Dictionary) -> float:
	if not skin.has("color_flush"):
		return 0.0
	if skin.has("flush_for") and not (skin["color_base"] as Color).is_equal_approx(skin["flush_for"]):
		return 0.0
	return float(skin.get("flush_zone", 0.0))


## La touche vive d'un fond : la même teinte, plus franche.
static func accent_of(base: Color) -> Color:
	return Color.from_hsv(base.h, clampf(base.s * 1.5, 0.6, 0.75), clampf(base.v, 0.6, 0.8))
