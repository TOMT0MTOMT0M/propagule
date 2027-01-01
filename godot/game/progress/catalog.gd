extends RefCounted
## Le catalogue de la Strate (premier lot, spec 007). Des données, aucune règle de jeu :
## un dépôt ne donne que des parures et des titres. Un identifiant n'est jamais réutilisé.

## `counter` : compteur suivi ; `per_game` : il repart de zéro à chaque partie.
const DEPOSITS: Array[Dictionary] = [
	{
		"id": "stripes",
		"name": "Stries de rescapée",
		"how": "3 frôlements en une partie",
		"counter": "grazed",
		"need": 3,
		"per_game": true,
		"slot": "motif",
		"reward": "Stries de flanc et titre « Lignée Rescapée »",
		"title": "Lignée Rescapée",
		"left": "frôlement",
	},
	{
		"id": "soot",
		"name": "Mouchetures de suie",
		"how": "Être mangée une fois",
		"counter": "deaths",
		"need": 1,
		"per_game": false,
		"slot": "motif",
		"reward": "Mouchetures de membrane",
		"left": "absorption",
	},
	{
		"id": "ember",
		"name": "Braise d'eau",
		"how": "Une série de 12 bouchées en une partie",
		"counter": "streak",
		"need": 12,
		"per_game": true,
		"slot": "glow",
		"reward": "Halo turquoise très léger",
		"left": "bouchée d'affilée",
	},
	{
		"id": "nacre",
		"name": "Orient pâle",
		"how": "10 perles mangées",
		"counter": "ate.pearl",
		"need": 10,
		"per_game": false,
		"slot": "sheen",
		"reward": "Reflet nacré sur la membrane",
		"left": "perle",
	},
	{
		"id": "sigh",
		"name": "Soupir d'étranglement",
		"how": "10 divisions",
		"counter": "divided",
		"need": 10,
		"per_game": false,
		"slot": "voice",
		"reward": "Cri grave à chaque division",
		"left": "division",
	},
	{
		"id": "sisters",
		"name": "Liseré des sœurs",
		"how": "Recroiser une sœur encore vivante",
		"counter": "sister_met",
		"need": 1,
		"per_game": false,
		"slot": "motif",
		"reward": "Liseré pâle et titre « Lignée Fidèle »",
		"title": "Lignée Fidèle",
		"left": "sœur à retrouver",
	},
	{
		"id": "vigil",
		"name": "Anneaux de veille",
		"how": "Un jour et une nuit sans être mordue",
		"counter": "clean_night",
		"need": 1,
		"per_game": false,
		"slot": "motif",
		"reward": "Titre « Lignée Veilleuse » et des anneaux pour ta cellule",
		"title": "Lignée Veilleuse",
		"left": "nuit",
	},
	{
		"id": "runner",
		"name": "Boue de fuyarde",
		"how": "Échapper 3 fois à une bête qui te charge",
		"counter": "fled",
		"need": 3,
		"per_game": false,
		"slot": "title",
		"reward": "Titre « Lignée Fuyarde »",
		"title": "Lignée Fuyarde",
		"left": "fuite",
	},
	{
		"id": "riverside",
		"name": "Limon d'en face",
		"how": "Rejoindre une autre berge à la nage",
		"counter": "crossed",
		"need": 1,
		"per_game": false,
		"slot": "title",
		"reward": "Titre « Lignée Riveraine »",
		"title": "Lignée Riveraine",
		"left": "traversée",
	},
]

## Paliers annoncés : silhouettes et indices, pas encore jouables, hors du pourcentage.
const NEXT: Array[Dictionary] = [
	{"name": "Pourpre de fond", "hint": "Quelque chose de pourpre qui se broute."},
	{"name": "Voile cyan", "hint": "Nager longtemps parmi ceux qui éclairent."},
	{"name": "Grenier perlé", "hint": "La perle, encore, mais digérée."},
	{"name": "Sous la dalle", "hint": "Un passage noyé, quelque part en ville basse."},
]

## Couches de la carotte, de bas en haut.
const LAYERS: Array[String] = ["Vivant", "Vestiges", "Organes", "Parures", "Lieux"]

const SLOTS: Array[String] = ["sheen", "motif", "glow", "voice", "title"]


static func find(id: String) -> Dictionary:
	for deposit in DEPOSITS:
		if deposit["id"] == id:
			return deposit
	return {}


## « encore 2 frôlements », « encore 1 perle ».
static func left_words(deposit: Dictionary, left: int) -> String:
	var noun: String = deposit["left"]
	if left > 1:
		var parts := noun.split(" ", true, 1)
		noun = parts[0] + "s" + (" " + parts[1] if parts.size() > 1 else "")
	return "encore %d %s" % [left, noun]


## « 1 division », « 2 divisions ».
static func many(n: int, noun: String) -> String:
	return "%d %s%s" % [n, noun, "s" if n > 1 else ""]
