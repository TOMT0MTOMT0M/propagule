extends RefCounted
## La phrase du haut : la conséquence du geste, sans chiffre inutile, quel que soit le corps hérité
## (museau ou non, un, deux ou cinq yeux). Tout vient des sens rendus par le pont.

const Membrane := preload("res://ui/membrane.gd")
## Le plus petit texte de l'écran : lisible sur une télévision.
const SMALL_PX := 22

## Le titre du temps, sur la carte de gauche, et la phrase du haut (le temps des yeux et de la
## bouche dit la conséquence du geste, plus bas).
const TITLES := ["D'abord les os", "Sur les os, la chair", "Ce qu'elle mange et voit", "Sa robe"]
const CAPTIONS := [
	"D'abord les os : tout le reste se construit dessus.",
	"Plus de muscle : plus vif, plus affamé.",
	"",
	"La voici entière. Inspire quand tu es prête à sortir.",
]
## Une remarque sur la carte de gauche, pour les temps qui en ont une.
const NOTES := ["", "", "", "La robe ne change ni ses sens ni sa faim."]
## Une place que le nouveau corps n'a plus.
const LOST := {
	"eyes": "Ses yeux n'ont plus leur place sur ce corps : ils reprennent celle de ta lignée.",
	"mouth": "Sa bouche n'a plus sa place sur ce corps : elle reprend celle de ta lignée.",
}


## Ce que les os du corps hérité comptent, dit tel quel.
static func frame(legs: int, wings: int) -> String:
	var words := "Aucune patte" if legs == 0 else "%d pattes" % legs
	return words + (", des ailes" if wings > 0 else "")


## « + 12 % » ou « − 4 % », jamais coupé en bout de ligne.
static func signed(points: int) -> String:
	return "%s\u00a0%d\u00a0%%" % ["+" if points >= 0 else "−", absi(points)]


static func diet(choice: int) -> String:
	if choice == 1:
		return "Brouteur : les plantes te nourrissent bien. Ni œufs, ni proies, ni charogne."
	return "Mêle-tout : tu manges presque tout. La charogne peut te rendre malade."


static func mouth(senses: Dictionary, inherited: Dictionary) -> String:
	if not senses["head_down"]:
		return "Tu manges sans baisser la tête : tu guettes même en mangeant."
	if float(senses["mouth_reach"]) > float(inherited["mouth_reach"]) * 1.02:
		return "Bouche en avant : tu attrapes de plus loin, mais tu baisses la tête."
	return "Plus bas : tu guettes en mangeant. En avant : tu atteins plus loin."


## `eyes` : nombre d'yeux du corps montré.
static func eyes(senses: Dictionary, count: int) -> String:
	var field := roundi(rad_to_deg(float(senses["field"])))
	if count == 1:
		return "Un seul œil au milieu : %d° de vue, et rien n'est vu à deux yeux." % field
	if field >= 250:
		return "Des yeux sur les côtés : tu la verras venir, tu jugeras mal ton saut."
	if rad_to_deg(float(senses["overlap"])) >= 90.0:
		return "Des yeux devant : tu juges bien la distance, mais derrière toi, rien."
	return "Fais glisser tes yeux : sur les côtés pour veiller, devant pour viser."


## Un texte de l'écran, à l'encre des cartes.
static func label(words: String, kind: StringName) -> Label:
	var out := Label.new()
	out.text = words
	out.theme_type_variation = kind
	out.add_theme_color_override("font_color", Membrane.INK)
	if kind == &"Small":
		out.add_theme_font_size_override("font_size", SMALL_PX)
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out
