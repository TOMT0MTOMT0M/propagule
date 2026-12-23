extends RefCounted
## Table du semis des petits objets (`landscape/props_sow.gd`) : où chacun a un sens, d'après la
## réalité, et combien de groupes par lieu.

## Un objet : `niche` ; `skin` matière (voir `_skin` du semis) ; `many` par groupe et `spread` (m) ;
## `size` ; `sink` part de la hauteur mise en terre ; `gloss` brillance ; `tone` multiplie la
## couleur, `fade` la grise ; `glade` rayon où l'herbe s'écarte ; `solid` matière du solide, `foot`
## part de la boîte qu'il occupe, `stops` arrête un corps ; `away` distance au tronc ;
## `tilt` dévers ;
## `variants` nombre de modèles (2 par défaut) ; `pile` peut en toucher d'autres et s'enterrer ;
## `radial` part du tronc, `along` suit la rive, `upright` reste droit, `lying` se couche.
const THINGS := {
	"racine_affleurante":
	{
		"niche": "tree",
		"skin": "bark",
		"size": Vector2(0.6, 1.05),
		"sink": 0.10,
		"glade": 0.7,
		"solid": &"bois",
		"foot": 0.7,
		"away": Vector2(0.35, 0.8),
		"radial": true,
	},
	"cone_conifere":
	{
		"niche": "pine",
		"skin": "plain",
		"size": Vector2(1.0, 1.6),
		"sink": 0.12,
		"glade": 0.75,
		"many": Vector2i(3, 6),
		"spread": 0.9,
		"tone": Vector3(0.8, 0.8, 0.8),
		"gloss": 0.12,
		"away": Vector2(0.6, 2.6),
		"fade": 0.15,
	},
	"lichen_buisson":
	{
		"niche": "rock",
		"skin": "lichen",
		"size": Vector2(0.8, 1.8),
		"sink": 0.10,
		"glade": 0.75,
		"many": Vector2i(3, 6),
		"spread": 0.22,
		"tone": Vector3(0.98, 0.98, 0.95),
		"gloss": 0.0,
	},
	"galets_stries":
	{
		"niche": "open",
		"skin": "stone",
		"size": Vector2(1.2, 2.5),
		"sink": 0.25,
		"glade": 0.75,
		"many": Vector2i(1, 2),
		"spread": 0.4,
		"solid": &"pierre",
		"foot": 0.7,
		"tone": Vector3(0.8, 0.8, 0.8),
	},
	"branche_morte":
	{
		"variants": 4,
		"niche": "flood",
		"skin": "plain",
		"size": Vector2(0.6, 1.1),
		"sink": 0.05,
		"glade": 0.5,
		"many": Vector2i(1, 2),
		"spread": 0.8,
		"tone": Vector3(0.6, 0.58, 0.55),
		"gloss": 0.05,
		"along": true,
	},
	"coquillages":
	{
		"variants": 4,
		"niche": "flood",
		"skin": "plain",
		"size": Vector2(1.0, 1.6),
		"sink": 0.10,
		"glade": 0.0,
		"many": Vector2i(2, 5),
		"spread": 0.7,
		"tone": Vector3(0.62, 0.60, 0.56),
		"gloss": 0.35,
		"fade": 0.72,
	},
	"coquille_spirale":
	{
		"variants": 4,
		"niche": "flood",
		"skin": "plain",
		"size": Vector2(1.5, 2.6),
		"sink": 0.15,
		"glade": 0.0,
		"many": Vector2i(1, 3),
		"spread": 0.6,
		"tone": Vector3(0.55, 0.52, 0.48),
		"gloss": 0.35,
		"lying": true,
		"fade": 0.25,
	},
	"verre_poli":
	{
		"niche": "flood",
		"skin": "plain",
		"size": Vector2(0.6, 0.95),
		"sink": 0.12,
		"glade": 0.0,
		"tone": Vector3(0.42, 0.46, 0.45),
		"gloss": 0.4,
		"fade": 0.5,
	},
	"fourmiliere":
	{
		"niche": "open",
		"skin": "thatch",
		"size": Vector2(0.9, 1.7),
		"sink": 0.08,
		"glade": 0.7,
		"solid": &"relief",
		"foot": 0.8,
	},
	"carapace_insecte":
	{
		"niche": "open",
		"skin": "plain",
		"size": Vector2(1.3, 2.0),
		"sink": 0.0,
		"glade": 0.7,
		"tone": Vector3(0.7, 0.7, 0.7),
		"gloss": 0.4,
		"fade": 0.2,
	},
	"plume":
	{
		"niche": "open",
		"skin": "plain",
		"size": Vector2(1.4, 2.2),
		"sink": 0.0,
		"glade": 0.75,
		"tone": Vector3(0.95, 0.95, 0.95),
		"gloss": 0.1,
	},
	"beton_arme":
	{
		"niche": "ruin",
		"skin": "concrete",
		"size": Vector2(0.9, 2.0),
		"sink": 0.16,
		"glade": 0.95,
		"solid": &"ruine",
		"foot": 0.85,
		"stops": true,
		"tilt": 0.35,
	},
	"brique_erodee":
	{
		"variants": 4,
		"pile": true,
		"niche": "ruin",
		"skin": "brick",
		"size": Vector2(0.85, 1.05),
		"sink": 0.02,
		"glade": 0.3,
		"many": Vector2i(1, 2),
		"spread": 0.8,
		"solid": &"ruine",
		"foot": 0.8,
		"tilt": 0.3,
		"tone": Vector3(0.5, 0.52, 0.54),
		"fade": 0.5,
	},
	"tole_rouillee":
	{
		"niche": "ruin",
		"skin": "plain",
		"size": Vector2(0.5, 0.85),
		"sink": 0.20,
		"glade": 0.8,
		"tone": Vector3(0.7, 0.7, 0.7),
		"gloss": 0.05,
		"fade": 0.3,
	},
}

## Petites scènes autour du départ et le long de la grève. `at` : ce qui les porte ;
## `clear` : rayon où l'herbe s'efface (m) ; `parts` : [objet, nombre, distance au centre, taille].
## Un objet que le lieu n'a pas dans `SITES` est sauté. `debris` : brindilles et feuilles du
## paysage en cordon ; `moss` : huit de ses coussins de mousse, à cette distance du centre ;
## `heap` : l'objet mis en tas contre un bloc de béton.
const SCENES := {
	"foot":
	{
		"at": "tree",
		"clear": 2.6,
		"moss": 0.7,
		"parts":
		[
			["racine_affleurante", 4, Vector2(0.15, 0.5), 1.15],
			["cone_conifere", 9, Vector2(0.5, 1.9), 1.3],
			["branche_morte", 1, Vector2(1.0, 1.8), 1.0],
			["plume", 1, Vector2(1.0, 1.7), 1.2],
		],
	},
	"wrack":
	{
		"at": "flood",
		"clear": 0.8,
		"debris": 15,
		"parts":
		[
			["branche_morte", 3, Vector2(0.1, 1.5), 1.0],
			["coquillages", 6, Vector2(0.0, 1.6), 1.0],
			["coquille_spirale", 6, Vector2(0.0, 1.6), 1.25],
		],
	},
	"rubble":
	{
		"at": "ruin",
		"clear": 1.5,
		"moss": 0.85,
		"heap": "brique_erodee",
		"parts":
		[
			["beton_arme", 5, Vector2(0.2, 1.7), 0.5],
			["tole_rouillee", 1, Vector2(0.4, 1.2), 0.9],
			["brique_erodee", 6, Vector2(0.0, 0.5), 1.0],
		],
	},
	"dry":
	{
		"at": "rock",
		"clear": 2.2,
		"parts":
		[
			["lichen_buisson", 8, Vector2(0.1, 1.2), 1.4],
			["galets_stries", 5, Vector2(0.3, 1.6), 1.2],
			["plume", 1, Vector2(0.6, 1.4), 1.2],
			["cone_conifere", 3, Vector2(0.4, 1.4), 1.2],
			["carapace_insecte", 1, Vector2(0.5, 1.1), 1.3],
		],
	},
}

## Les scènes d'un lieu, dans l'ordre où elles choisissent leur place : les ruines, rares, d'abord.
const STAGING := {
	&"low_streets": ["rubble", "wrack", "foot", "wrack", "foot", "rubble", "wrack"],
	&"meltwater_pool": ["dry", "dry", "dry", "dry"],
	&"red_pit": ["dry", "dry"],
	&"chimneys": ["wrack", "dry", "wrack", "dry", "wrack", "dry"],
	&"brine": ["dry", "dry", "dry", "dry"],
	&"sunken_marsh": ["wrack", "foot", "wrack", "foot", "wrack"],
	&"white_lagoon": ["wrack", "wrack", "wrack", "wrack"],
	&"iridescent_slick": ["rubble", "wrack", "wrack", "rubble", "wrack"],
	&"two_water_lake": ["wrack", "foot", "wrack", "foot", "foot", "wrack"],
	&"silent_ring": ["rubble", "dry", "foot", "dry", "foot"],
}

## Nombre de groupes de chaque objet, par lieu. Un lieu absent ne reçoit rien.
const SITES := {
	# Rivière chaude près de la mer, ville rendue à la vase, bois clair.
	&"low_streets":
	{
		"racine_affleurante": 31,
		"branche_morte": 17,
		"coquillages": 37,
		"verre_poli": 8,
		"carapace_insecte": 8,
		"plume": 8,
		"beton_arme": 41,
		"brique_erodee": 21,
	},
	# Toundra : ni arbre ni humain ; rennes, lagopèdes, moraine.
	&"meltwater_pool":
	{
		"lichen_buisson": 94,
		"galets_stries": 94,
		"plume": 12,
	},
	# Garrigue sur déblais de mine : pins parasols, sol nu et sec.
	&"red_pit":
	{
		"cone_conifere": 32,
		"fourmiliere": 11,
		"carapace_insecte": 10,
		"plume": 8,
		"galets_stries": 41,
		"branche_morte": 22,
	},
	# Fjord : aucun arbre, mais le bois y arrive par la mer ; oiseaux nicheurs.
	&"chimneys":
	{
		"branche_morte": 16,
		"coquillages": 37,
		"lichen_buisson": 47,
		"plume": 13,
		"galets_stries": 37,
	},
	# Vallée sèche et salée au bord de la glace : carcasses momifiées, blocs de moraine, lichens.
	&"brine":
	{
		"galets_stries": 125,
		"lichen_buisson": 37,
		"plume": 10,
	},
	# Delta boueux : bois partout, aucun vestige.
	&"sunken_marsh":
	{
		"racine_affleurante": 48,
		"branche_morte": 26,
		"coquille_spirale": 34,
		"carapace_insecte": 12,
		"plume": 12,
	},
	# Lagune de sel : coquilles, bois échoué, terriers de crabes et de rongeurs.
	&"white_lagoon":
	{
		"coquillages": 86,
		"coquille_spirale": 34,
		"branche_morte": 12,
		"plume": 12,
		"carapace_insecte": 7,
	},
	# Steppe et vase noire : coques de la Caspienne, ferrailles, briques.
	&"iridescent_slick":
	{
		"coquillages": 64,
		"verre_poli": 16,
		"branche_morte": 14,
		"tole_rouillee": 7,
		"beton_arme": 17,
		"brique_erodee": 10,
		"fourmiliere": 8,
		"plume": 8,
		"carapace_insecte": 7,
	},
	# Forêt haute de rift.
	&"two_water_lake":
	{
		"racine_affleurante": 60,
		"branche_morte": 17,
		"coquille_spirale": 21,
		"carapace_insecte": 12,
		"plume": 10,
	},
	# Forêt boréale qui a mal poussé autour d'un lac trop rond.
	&"silent_ring":
	{
		"racine_affleurante": 31,
		"cone_conifere": 16,
		"lichen_buisson": 41,
		"plume": 6,
		"beton_arme": 17,
		"brique_erodee": 8,
		"verre_poli": 5,
	},
}


## Les objets d'un lieu.
static func titles(site: StringName) -> Array:
	return SITES.get(site, {}).keys()
