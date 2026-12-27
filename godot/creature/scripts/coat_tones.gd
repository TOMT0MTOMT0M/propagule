extends RefCounted
## Les teintes d'un corps, déduites de sa robe (spec 023, règles 13 et 14). Toute pièce posée sur la
## peau prend ses couleurs ici : aucune n'en écrit une à elle.

## Le sang de `skin.gdshader`, quand la peau ne règle pas le sien.
const BLOOD := Color(0.75, 0.22, 0.14)
## Clarté linéaire la plus faible d'un fond, puis d'une marque ou d'un bord : un pelage noir réel est
## vers 3 %, du charbon vers 4 %. Plus bas, un corps à l'ombre n'est plus qu'un trou.
const LEAST_COAT := 0.04
const LEAST_MARK := 0.02
## Les couleurs de `look["skin"]`, de `look["veil"]` et du duvet, et le plancher de chacune.
const SKIN_LEAST := {
	"color_base": LEAST_COAT,
	"color_belly": LEAST_COAT,
	"color_flush": LEAST_COAT,
	"mask_color": LEAST_COAT,
	"color_mark": LEAST_MARK,
	"color_edge": LEAST_MARK,
	"color_cuff": LEAST_MARK,
}
const VEIL_LEAST := {
	"root_color": LEAST_MARK,
	"edge_color": LEAST_MARK,
	"mark_color": LEAST_MARK,
}
const DOWN_LEAST := {"down_root": LEAST_MARK, "down_tip": LEAST_COAT}
## Au-delà, une couleur éclaircie tournerait au néon : le reste vient du gris.
const RICHEST := 4.0


## La même apparence, sans couleur plus noire que ce qui existe : à passer sur tout ce qui habille un
## corps (`living_skin.gd`, `veil_sheet.gd`). `look` n'est pas touchée. Les yeux gardent leurs noirs.
static func legible(look: Dictionary) -> Dictionary:
	var out := _lifted(look, DOWN_LEAST)
	var skin: Dictionary = look["skin"]
	var lit := _lifted(skin, SKIN_LEAST)
	# La touche vive reste liée au fond, à sa nouvelle clarté.
	if skin.has("flush_for") and (skin["color_base"] as Color).is_equal_approx(skin["flush_for"]):
		lit["flush_for"] = lit["color_base"]
	out["skin"] = lit
	if look.has("veil"):
		out["veil"] = _lifted(look["veil"], VEIL_LEAST)
	return out


static func _lifted(colors: Dictionary, least: Dictionary) -> Dictionary:
	var out := colors.duplicate()
	for key: String in least:
		if out.has(key):
			out[key] = lift(out[key], least[key])
	return out


## `color` à la clarté linéaire `least` au moins, de la même teinte. Sous une fois et demie le
## plancher, les clartés se resserrent sans se confondre : la plus sombre de deux couleurs le reste.
static func lift(color: Color, least: float) -> Color:
	var line := color.srgb_to_linear()
	var had := line.get_luminance()
	if had >= least * 1.5:
		return color
	var wanted := least + had / 3.0
	var gain := minf(wanted / maxf(had, 1e-6), RICHEST)
	var grey := wanted - had * gain
	var lit := Color(line.r * gain + grey, line.g * gain + grey, line.b * gain + grey)
	lit = lit.linear_to_srgb()
	lit.a = color.a
	return lit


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
	dark = lift(dark, LEAST_MARK)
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
