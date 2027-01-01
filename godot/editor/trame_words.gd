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
	# Le temps de la chair dit les effets de ce qui est choisi (`body`).
	"",
	"",
	"La voici entière. Inspire quand tu es prête à sortir.",
]
## Une remarque sur la carte de gauche, pour les temps qui en ont une.
const NOTES := ["", "", "", "La robe ne change ni ses sens ni sa faim."]
## Le nom d'une tête, rangé par code (`trame_rules.gd`, `HEADS`) : il dit la forme du crâne, pas
## l'espèce.
const HEADS := [
	"Héritée",
	"Tête de lièvre",
	"Tête de marmotte",
	"Tête de gerbille",
	"Tête de cheval de trait",
	"Tête de cheval de course",
	"Tête de bélier",
	"Tête d'élan",
	"Tête de gazelle",
	"Tête de bœuf",
	"Tête de chat",
	"Tête d'ours",
	"Tête de hyène",
	"Tête de blaireau",
	"Tête de loup",
	"Tête de lévrier",
	"Tête de roussette",
	"Tête de varan",
]
const HEAD := (
	"Essaie une autre forme de tête : elle décide" + " de la plus grande bouche que tu peux porter."
)
## Lettres par ligne dans la phrase du haut (`folded`).
const ACROSS := 44
const WIDEST := "Gratuit. Bouche : jusqu'à %d %%."
## À qui la carte de droite compare : au corps hérité ou, pour une tête, à l'héritée du même
## régime.
const AGAINST := ["par rapport au corps hérité", "par rapport à la tête héritée"]
## Ce que le nouveau corps ne garde pas, par clé du choix.
const LOST := {
	"head": "Nouveau régime : tu retrouves la tête de ta lignée.",
	"mouth_size": "Sa bouche est trop grande pour cette tête : elle rétrécit.",
	"cloth": "Pas assez d'étoffe pour toute sa bouche : elle s'arrête en route.",
	"eyes": "Ses yeux n'ont plus leur place sur ce corps : ils en reprennent une d'office.",
	"second_eyes":
	"Sa seconde paire d'yeux n'a plus sa place sur cette tête : elle en reprend une d'office.",
	"mouth": "Sa bouche n'a plus sa place sur ce corps : elle reprend celle de ta lignée.",
}

## « − » ou « + » au bout du réglage.
const SIZE_ENDS := ["C'est déjà la plus petite taille.", "C'est déjà la plus grande taille."]
## Le pont n'a pas compris ce choix : l'erreur est au journal, le joueur garde son corps.
const NOT_UNDERSTOOD := "Ce choix ne marche pas. Ta créature reste comme elle était."

## Ce qui se compare entre deux corps : [mot, clé des capacités, « en plus », « en moins »].
const MEASURES := [
	["Masse", "mass", "plus lourde", "plus légère"],
	["Course", "sprint", "plus rapide", "plus lente"],
	["Saut", "jump_height", "saute plus haut", "saute moins haut"],
	["Nage", "swim", "nage plus vite", "nage moins vite"],
	["Creuse", "dig_soft", "creuse", "ne creuse plus"],
	["Faim", "hunger", "plus affamée", "moins affamée"],
]
## La phrase n'en dit que quatre : les rangs de `MEASURES`, du plus parlant au moins parlant.
const SPOKEN := [0, 2, 4, 5, 1, 3]


## Une mesure telle qu'elle s'écrit, sans son unité : ce qui se lit pareil n'a pas changé.
static func amount(key: String, value: float) -> String:
	match key:
		"dig_soft":
			return "oui" if value > 0.0 else "non"
		"jump_height":
			return ("%.2f" % value).replace(".", ",")
		"sprint", "swim":
			return ("%.1f" % value).replace(".", ",")
		"eye_height":
			return "%.0f" % (value * 100.0)
	return "%.0f" % value


static func unit(key: String) -> String:
	var units := {"mass": "kg", "sprint": "m/s", "swim": "m/s", "jump_height": "m"}
	units.merge({"eye_height": "cm", "bite": "%", "hunger": "%"})
	return units.get(key, "")


## « 16 kg », ou « 16 → 45 kg » quand le corps s'écarte de l'hérité.
static func change(key: String, was: float, now: float) -> String:
	var old := amount(key, was)
	var next := amount(key, now)
	var words := next if old == next else "%s → %s" % [old, next]
	var after := unit(key)
	return words if after == "" else "%s %s" % [words, after]


## La mesure `key` d'un corps (`capabilities`) ; la faim est 100 plus son surcroît, en %.
static func measure(body: Dictionary, key: String, upkeep: int) -> float:
	return 100.0 + upkeep if key == "hunger" else float(body[key])


## La phrase du temps de la chair : ce que le corps choisi fait de plus ou de moins que l'hérité,
## tiré des mêmes nombres que le panneau de droite.
static func body(now: Dictionary, old: Dictionary, upkeep: int) -> String:
	var said: Array[String] = []
	for rank: int in SPOKEN:
		var row: Array = MEASURES[rank]
		var was := measure(old, row[1], 0)
		var value := measure(now, row[1], upkeep)
		if amount(row[1], was) != amount(row[1], value) and said.size() < 4:
			said.append(row[2] if value > was else row[3])
	if said.is_empty():
		return "La chair de ta lignée : essaie plus ou moins de muscle."
	var words := ", ".join(said)
	return words[0].to_upper() + words.substr(1) + "."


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


## `count` : nombre d'yeux du corps montré ; `free` : une paire se place.
static func eyes(senses: Dictionary, count: int, free: bool) -> String:
	var field := roundi(rad_to_deg(float(senses["field"])))
	var overlap := rad_to_deg(float(senses["overlap"]))
	if count == 1:
		return "Un seul œil au milieu : %d° de vue, et rien n'est vu à deux yeux." % field
	if field >= 250:
		if overlap >= 60.0:
			return "Des yeux sur les côtés et devant : tu vois venir, et tu juges la distance."
		return "Des yeux sur les côtés : tu vois venir, mais tu juges mal la distance."
	if overlap >= 90.0:
		return "Des yeux devant : tu juges bien la distance, mais derrière toi, rien."
	if not free:
		return "Deux yeux dans leurs orbites. Une seconde paire se pose en dehors."
	return "Fais glisser tes yeux : sur les côtés pour veiller, devant pour viser."


## La phrase du haut tient entre les deux cartes, même à 1600 de large : pliée entre deux mots, et
## jamais juste avant un signe double.
static func folded(words: String) -> String:
	var lines: Array[String] = []
	for part in words.split("\n"):
		var line := ""
		for word in part.split(" "):
			if line == "":
				line = word
			elif line.length() + 1 + word.length() > ACROSS and word not in [":", ";", "?", "!"]:
				lines.append(line)
				line = word
			else:
				line += " " + word
		lines.append(line)
	return "\n".join(lines)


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
