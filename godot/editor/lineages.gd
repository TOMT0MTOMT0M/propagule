extends RefCounted
## Les trois lignées de départ (décision 48 : trois lignées en cours, une partie chacune).
## Des données : une forme de cellule. Ce qui les distingue en jeu découle de la forme,
## par les règles (`cell_traits`), jamais d'un bonus écrit à la main.

const Recipe := preload("res://editor/recipe.gd")

const ALL: Array[Dictionary] = [
	{
		"id": "darter",
		"name": "La Filante",
		"line": "Deux grandes brosses, un corps effilé.",
		"play": "Vite, mais toujours affamée. Fuir et traquer.",
		"tint": Color(0.55, 0.85, 0.95),
	},
	{
		"id": "gleaner",
		"name": "La Glaneuse",
		"line": "Un large ventre et trois cornues.",
		"play": "Lente, mais tire tout de ce qu'elle mange. Brouter.",
		"tint": Color(0.75, 0.90, 0.55),
	},
	{
		"id": "hoarder",
		"name": "L'Outre",
		"line": "Ronde, gonflée de greniers.",
		"play": "Lourde, mais jeûne longtemps et file fort d'un coup. Attendre.",
		"tint": Color(0.95, 0.75, 0.50),
	},
]


static func find(id: String) -> Dictionary:
	for entry in ALL:
		if entry["id"] == id:
			return entry
	return {}


static func recipe(id: String) -> PackedByteArray:
	const B := Recipe.Kind.BEATER
	const R := Recipe.Kind.RETORT
	const G := Recipe.Kind.GARNER
	const E := Recipe.Kind.EMBER
	var rim: Array
	var parts: Array = []
	match id:
		"darter":
			rim = [255, 240, 214, 188, 166, 150, 142, 140, 144, 152, 164, 178, 190, 196, 190, 178, 170]
			parts.append(Recipe.organelle(E, 0, 0, 46, 0))
			parts.append(Recipe.organelle(R, 0, 150, 42, 0))
			parts.append_array(Recipe.pair(Recipe.organelle(B, 108, 255, 100, 122)))
		"gleaner":
			rim = [216, 224, 236, 246, 252, 255, 250, 240, 228, 218, 212, 210, 212, 218, 224, 226, 224]
			parts.append(Recipe.organelle(E, 0, 0, 52, 0))
			parts.append(Recipe.organelle(R, 128, 130, 62, 128))
			parts.append_array(Recipe.pair(Recipe.organelle(R, 48, 150, 58, 48)))
			parts.append_array(Recipe.pair(Recipe.organelle(B, 100, 255, 60, 122)))
		_:
			rim = [232, 236, 242, 250, 255, 255, 252, 248, 244, 244, 246, 250, 252, 248, 240, 232, 228]
			parts.append(Recipe.organelle(E, 0, 0, 70, 0))
			parts.append(Recipe.organelle(R, 0, 160, 42, 0))
			parts.append_array(Recipe.pair(Recipe.organelle(G, 52, 150, 62, 52)))
			parts.append_array(Recipe.pair(Recipe.organelle(G, 94, 140, 50, 94)))
			parts.append_array(Recipe.pair(Recipe.organelle(B, 112, 255, 66, 124)))
	return Recipe.pack(Recipe.mirrored(rim), parts)
