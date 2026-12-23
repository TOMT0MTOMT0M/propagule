extends RefCounted
## Ce que le lieu de naissance change à la rive et à l'ouverture (décision 14) : relief, eau, sol,
## végétation, lumière, gîte et nourriture. Décor seulement : la règle n'en lit rien.

## Lac parfaitement rond, hors de la liste des sites.
const HIDDEN := &"silent_ring"
const FALLBACK := &"low_streets"

const BASE := {
	# Eau : méandres (amplitudes), demi-largeur et sa variation, élargissements en aval et en
	# amont, lac rond (rayon, centre), profondeur du lit, débit.
	"meander": Vector3(110.0, 13.0, 5.0), "width": Vector2(5.2, 1.6), "open_down": 0.0,
	"open_up": 0.0, "round": Vector2(0.0, 0.0), "bed": 1.35, "discharge": 2.4,
	# Relief : montagnes, distance où elles sont pleines, collines, talus de rive, pente de grève,
	# gradins (hauteur d'un étage, 0 : aucun), trous d'eau, roche à nu, décalage du bruit.
	"peaks": 1.0, "open": 1500.0, "hills": 1.0, "cut": 2.0, "beach": 0.11, "terrace": 0.0,
	"pools": 0.0, "bare": 0.0, "noise": Vector2(0.0, 0.0),
	# Sol : teintes (multiplient les photographies), pré, givre, croûte de sel.
	"soil": Color(1, 1, 1), "stone": Color(1, 1, 1), "moss": Color(1, 1, 1), "silt": Color(1, 1, 1),
	"lush": Vector3(0.036, 0.074, 0.018), "plain": Vector3(0.088, 0.108, 0.032),
	"straw": Vector3(0.168, 0.142, 0.080), "burnt": Vector3(0.120, 0.070, 0.036),
	"woods_a": Vector3(0.026, 0.036, 0.013), "woods_b": Vector3(0.060, 0.066, 0.022),
	"meadow": 1.0, "frost": 0.0, "crust": 0.0,
	# Matières du sol qui jouent « litter » et « silt » : [couche, lectures par mètre, teinte]. Vide :
	# litière (0) et limon (4). Couches 9 (terre craquelée) et 10 (gravier fin) : voir glsl_textures.gd.
	"ground_kit": {},
	# Teinte des bancs de terre fine qui coupent le sol, de quelques mètres à vingt. Un : aucun banc.
	"band": Vector3(1.0, 1.0, 1.0),
	# Eau : absorption par mètre, teinte du fond, irisation, lentilles, lueur.
	"absorb": Vector3(0.85, 0.72, 1.25), "body": Vector3(0.020, 0.021, 0.011), "film": 0.0,
	"scum": 0.0, "shine": Vector3(0.0, 0.0, 0.0),
	# Végétation : nombre par espèce (feuillu, clair, résineux, deux arbustes), taille, teinte,
	# arbres morts, herbe (densité, hauteur), roseaux, fougères, tapis, lierre, lisières.
	"count": [1.0, 1.0, 1.0, 1.0, 1.0], "tall": [1.0, 1.0, 1.0, 1.0, 1.0],
	"leaf": Vector3(1, 1, 1), "dead": [false, false, false, false, false], "grass": 1.0,
	"grass_tall": 1.0, "reeds": 1.0, "ferns": 1.0, "carpet": 1.0, "ivy": 1.0, "far_woods": 1.0,
	"far_pine": 0.0, "tree_floor": 0.6,
	# Silhouette de chaque espèce (vide : celle de `cover.gd`) et forme du terrain (glsl_terrain.gd).
	"habit": [], "shape": 0,
	# Pierres et vestiges.
	"rocks": 1.0, "rock_size": 1.0, "river_rocks": 1.0,
	# Hand-placed boulders of the near bank: (z, metres from the water edge, size, turn).
	"bank_boulders": [], "ruins": true, "features": [],
	# Lumière et air.
	"sun": Color(1, 1, 1), "power": 1.0, "fog": Color(0.62, 0.66, 0.72), "haze": 0.0,
	"mist": 0.0003, "sky": Vector3(1, 1, 1), "saturation": 1.0, "contrast": 1.08,
	# Part de cendre au sol, de 0 à 1 : elle garde les pas (moteur de traces).
	"ash": 0.0,
	# Gîte et nourriture.
	"shelter": "roots",
	"food": ["berry", "shoot", "cap"],
	"berry": Color(0.028, 0.020, 0.095), "shoot": Color(0.20, 0.33, 0.055),
	"cap": Color(0.52, 0.22, 0.035),
}

const SITES := {
	# Côte de Chine : une ville basse rendue à la vase, des dalles et des talus, chaleur humide.
	&"low_streets": {
		"open_down": 26.0, "open_up": 30.0, "hills": 0.7, "peaks": 0.45, "beach": 0.09,
		"noise": Vector2(3.0, 41.0), "pools": 0.25,
		"soil": Color(1.30, 1.02, 0.86), "stone": Color(1.18, 1.12, 1.00), "moss": Color(0.92, 1.18, 0.70),
		"lush": Vector3(0.036, 0.088, 0.016), "plain": Vector3(0.078, 0.122, 0.028),
		"silt": Color(1.05, 0.98, 0.86), "leaf": Vector3(1.05, 1.02, 0.9),
		"absorb": Vector3(0.80, 0.60, 1.05), "body": Vector3(0.026, 0.030, 0.012),
		"count": [1.0, 0.8, 0.15, 1.3, 1.1], "ivy": 1.8, "features": ["city"],
		"shelter": "roots", "bank_boulders": [Vector4(2.65, 2.6, 0.6, 2.1)],
		"habit": ["weeping", "column", "pine", "bush", "bush"], "shape": 7,
	},
	# Calotte du Couchant : toundra givrée, mare limpide, glace et blocs, aucun arbre.
	&"meltwater_pool": {
		"meander": Vector3(60.0, 9.0, 3.0), "width": Vector2(7.0, 2.4), "open_down": 16.0,
		"hills": 0.55, "peaks": 1.25, "open": 1100.0, "cut": 1.2, "bare": 0.22,
		"noise": Vector2(211.0, 7.0), "discharge": 1.2,
		"soil": Color(0.85, 0.82, 0.82), "stone": Color(0.82, 0.90, 1.05), "moss": Color(1.05, 0.75, 0.55),
		"silt": Color(0.75, 0.80, 0.90),
		"lush": Vector3(0.060, 0.062, 0.024), "plain": Vector3(0.130, 0.085, 0.035),
		"straw": Vector3(0.235, 0.170, 0.085), "burnt": Vector3(0.130, 0.040, 0.028),
		"woods_a": Vector3(0.090, 0.070, 0.045), "woods_b": Vector3(0.140, 0.100, 0.055),
		"meadow": 0.62, "frost": 0.54,
		"absorb": Vector3(0.55, 0.20, 0.14), "body": Vector3(0.006, 0.075, 0.105),
		"count": [0.0, 0.0, 0.0, 0.12, 0.45], "tall": [1.0, 1.0, 1.0, 0.45, 0.35],
		"leaf": Vector3(1.35, 0.72, 0.55), "grass": 0.7, "grass_tall": 0.45, "reeds": 0.0,
		"ferns": 0.0, "carpet": 0.6, "far_woods": 0.0,
		"rocks": 1.6, "rock_size": 1.5, "ruins": false, "features": ["ice"],
		"sun": Color(0.90, 0.95, 1.0), "power": 1.05, "fog": Color(0.66, 0.76, 0.92), "haze": 0.0004,
		"sky": Vector3(0.82, 0.94, 1.15), "saturation": 0.95,
		"food": ["lichen", "shoot", "cap"], "berry": Color(0.30, 0.045, 0.030),
		"shoot": Color(0.20, 0.12, 0.09), "cap": Color(0.16, 0.10, 0.06),
		"shelter": "ice",
		"shape": 4,
	},
	# Collines Rouges : mine noyée, eau acide couleur de vin, mesas, garrigue sèche.
	&"red_pit": {
		"meander": Vector3(70.0, 6.0, 2.0), "width": Vector2(6.0, 1.0), "open_down": 30.0,
		"round": Vector2(0.0, 0.0), "hills": 1.5, "peaks": 0.75, "open": 420.0, "cut": 3.4,
		"beach": 0.10, "terrace": 4.5, "bare": 0.42, "noise": Vector2(83.0, 131.0),
		"discharge": 0.5, "bed": 2.2,
		"soil": Color(1.22, 1.00, 0.88), "stone": Color(1.36, 0.94, 0.78), "moss": Color(1.35, 0.95, 0.45),
		"silt": Color(1.24, 0.99, 0.78),
		"band": Vector3(0.90, 0.94, 1.00),
		"ground_kit": {"litter": [10, 0.62, Color(0.80, 0.91, 1.10)], "silt": [9, 0.55, Color(0.82, 0.89, 1.05)]},
		"lush": Vector3(0.075, 0.072, 0.024), "plain": Vector3(0.190, 0.105, 0.036),
		"straw": Vector3(0.330, 0.200, 0.085), "burnt": Vector3(0.230, 0.060, 0.022),
		"woods_a": Vector3(0.045, 0.040, 0.016), "woods_b": Vector3(0.110, 0.072, 0.026),
		"meadow": 0.38,
		"absorb": Vector3(0.22, 1.35, 2.6), "body": Vector3(0.115, 0.012, 0.004),
		"count": [0.04, 0.22, 0.35, 0.9, 0.8], "tall": [0.7, 0.6, 0.55, 0.8, 0.9],
		"leaf": Vector3(0.92, 0.88, 0.62), "dead": [true, false, false, false, false],
		"grass": 0.45, "grass_tall": 0.8, "reeds": 0.0, "ferns": 0.0, "carpet": 0.25, "ivy": 0.2,
		"far_woods": 0.12, "far_pine": 0.8, "tree_floor": 1.0,
		"rocks": 1.7, "rock_size": 1.35, "river_rocks": 0.3, "ruins": false, "features": ["mine"],
		"sun": Color(1.0, 0.90, 0.76), "power": 1.1, "fog": Color(0.80, 0.55, 0.40), "haze": 0.0009,
		"sky": Vector3(1.18, 0.94, 0.76), "contrast": 1.12,
		"berry": Color(0.16, 0.022, 0.012), "shoot": Color(0.26, 0.20, 0.05),
		"cap": Color(0.40, 0.11, 0.03),
		"shelter": "adit",
		"habit": ["broad", "umbrella", "umbrella", "bush", "bush"], "shape": 1,
	},
	# Fjord d'Islande : basalte noir, parois, sources chaudes qui fument, mousse vive.
	&"chimneys": {
		"ash": 0.35,
		"meander": Vector3(80.0, 18.0, 4.0), "width": Vector2(8.0, 2.0), "open_down": 22.0,
		"hills": 1.1, "peaks": 1.7, "open": 260.0, "cut": 2.6, "bare": 0.30,
		"noise": Vector2(17.0, 307.0), "bed": 2.4,
		"soil": Color(0.95, 1.02, 1.15), "stone": Color(0.52, 0.55, 0.62), "moss": Color(0.95, 1.25, 0.55),
		"silt": Color(0.46, 0.50, 0.58),
		# Sable et gravier noirs : le même gravier à deux échelles.
		"ground_kit": {"litter": [10, 0.7, Color(0.62, 0.64, 0.70)], "silt": [10, 1.3, Color(1.0, 1.0, 1.0)]},
		"lush": Vector3(0.046, 0.095, 0.012), "plain": Vector3(0.100, 0.135, 0.020),
		"straw": Vector3(0.170, 0.145, 0.050), "burnt": Vector3(0.060, 0.050, 0.030),
		"woods_a": Vector3(0.030, 0.050, 0.010), "woods_b": Vector3(0.075, 0.095, 0.016),
		"meadow": 0.55,
		"absorb": Vector3(0.90, 0.42, 0.40), "body": Vector3(0.004, 0.038, 0.050),
		"count": [0.0, 0.05, 0.0, 0.25, 0.9], "tall": [0.6, 0.55, 0.6, 0.6, 0.6],
		"leaf": Vector3(0.80, 0.95, 0.70), "grass": 0.6, "grass_tall": 0.55, "reeds": 0.0,
		"ferns": 0.5, "carpet": 1.3, "far_woods": 0.0,
		"rocks": 1.5, "rock_size": 1.6, "river_rocks": 1.5, "ruins": false, "features": ["vents"],
		"sun": Color(0.82, 0.88, 1.0), "power": 1.05, "fog": Color(0.42, 0.50, 0.60), "haze": 0.0022,
		"mist": 0.004, "sky": Vector3(0.98, 1.08, 1.20), "saturation": 0.95, "contrast": 1.12,
		"food": ["mussel", "shoot", "cap"], "berry": Color(0.018, 0.022, 0.050),
		"shoot": Color(0.16, 0.30, 0.02), "cap": Color(0.62, 0.52, 0.34),
		"shelter": "columns",
		"shape": 2,
	},
	# Continent Fendu : sel et glace, lumière rasante, rien ne pousse haut.
	&"brine": {
		"meander": Vector3(50.0, 8.0, 3.0), "width": Vector2(5.5, 1.2), "open_down": 18.0,
		"hills": 0.8, "peaks": 1.5, "open": 700.0, "cut": 2.4, "terrace": 3.0, "bare": 0.35,
		"noise": Vector2(401.0, 53.0), "discharge": 0.4, "bed": 2.0,
		"soil": Color(0.62, 0.55, 0.52), "stone": Color(0.52, 0.55, 0.66), "moss": Color(0.90, 0.62, 0.48),
		"silt": Color(1.25, 0.90, 0.62),
		"lush": Vector3(0.050, 0.045, 0.030), "plain": Vector3(0.110, 0.080, 0.045),
		"straw": Vector3(0.200, 0.140, 0.080), "burnt": Vector3(0.170, 0.070, 0.030),
		"meadow": 0.12, "frost": 0.70, "crust": 0.35,
		"absorb": Vector3(0.30, 0.55, 0.75), "body": Vector3(0.070, 0.038, 0.012),
		"count": [0.0, 0.0, 0.0, 0.0, 0.08], "tall": [1.0, 1.0, 1.0, 0.3, 0.3], "grass": 0.12,
		"grass_tall": 0.35, "reeds": 0.0, "ferns": 0.0, "carpet": 0.15, "far_woods": 0.0,
		"rocks": 1.3, "rock_size": 1.4, "river_rocks": 0.6, "ruins": false,
		"features": ["ice", "salt"],
		"sun": Color(1.0, 0.74, 0.52), "power": 0.62, "fog": Color(0.36, 0.44, 0.66), "haze": 0.0008,
		"sky": Vector3(0.45, 0.55, 0.90), "contrast": 1.12,
		"shelter": "wreck", "food": ["lichen", "shoot", "cap"], "berry": Color(0.40, 0.13, 0.02),
		"shoot": Color(0.22, 0.14, 0.10), "cap": Color(0.45, 0.20, 0.08),
		"shape": 4,
	},
	# Delta coulé du golfe du Mexique : plat, chenaux et trous d'eau couleur de thé, arbres noyés.
	&"sunken_marsh": {
		"meander": Vector3(70.0, 17.0, 7.0), "width": Vector2(6.5, 2.6), "open_down": 14.0,
		"open_up": 16.0, "hills": 0.16, "peaks": 0.04, "cut": 0.5, "beach": 0.055, "pools": 1.0,
		"noise": Vector2(59.0, 211.0), "discharge": 0.8,
		"soil": Color(0.72, 0.64, 0.52), "moss": Color(0.90, 1.05, 0.55), "silt": Color(0.80, 0.62, 0.44),
		"lush": Vector3(0.030, 0.068, 0.012), "plain": Vector3(0.085, 0.120, 0.022),
		"straw": Vector3(0.155, 0.140, 0.055), "burnt": Vector3(0.085, 0.060, 0.020),
		"absorb": Vector3(1.35, 1.9, 3.8), "body": Vector3(0.030, 0.013, 0.003), "scum": 0.75,
		"count": [0.55, 0.9, 0.0, 0.8, 1.1], "tall": [0.85, 1.0, 1.0, 1.0, 1.0],
		"leaf": Vector3(0.92, 1.04, 0.72), "dead": [false, false, false, false, false],
		"grass": 1.0, "grass_tall": 1.25, "reeds": 3.4, "ferns": 1.6, "carpet": 1.4,
		"far_woods": 0.8, "tree_floor": 0.3,
		"rocks": 0.12, "rock_size": 0.6, "river_rocks": 0.0, "ruins": false,
		"features": ["drowned"],
		"sun": Color(1.0, 0.92, 0.72), "power": 0.85, "fog": Color(0.60, 0.66, 0.46), "haze": 0.0015,
		"mist": 0.0035, "sky": Vector3(0.92, 0.98, 0.82),
		"shelter": "stump", "berry": Color(0.42, 0.16, 0.012), "shoot": Color(0.24, 0.34, 0.05),
		"cap": Color(0.62, 0.50, 0.30),
		"habit": ["column", "weeping", "pine", "bush", "bush"],
	},
	# Golfe Persique : lagune turquoise, croûtes de sel, chaleur blanche.
	&"white_lagoon": {
		"meander": Vector3(90.0, 10.0, 6.0), "width": Vector2(8.0, 3.0), "open_down": 44.0,
		"open_up": 40.0, "hills": 0.28, "peaks": 0.12, "cut": 0.5, "beach": 0.06, "terrace": 2.0,
		"noise": Vector2(127.0, 89.0), "discharge": 0.5, "bed": 0.9,
		"soil": Color(3.4, 3.1, 2.5), "stone": Color(2.3, 2.1, 1.75), "moss": Color(2.2, 1.5, 1.25),
		"silt": Color(3.6, 3.4, 2.9),
		"lush": Vector3(0.095, 0.110, 0.040), "plain": Vector3(0.210, 0.170, 0.075),
		"straw": Vector3(0.400, 0.320, 0.180), "burnt": Vector3(0.230, 0.085, 0.085),
		"meadow": 0.10, "crust": 0.80,
		"ground_kit": {"litter": [9, 0.62, Color(0.90, 0.76, 0.64)]},
		"absorb": Vector3(0.75, 0.10, 0.12), "body": Vector3(0.030, 0.230, 0.200),
		"count": [0.0, 0.08, 0.0, 0.10, 0.55], "tall": [1.0, 0.45, 1.0, 0.45, 0.55],
		"leaf": Vector3(1.25, 1.05, 0.80), "dead": [false, true, false, false, false],
		"grass": 0.14, "grass_tall": 0.5, "reeds": 0.0, "ferns": 0.0, "carpet": 0.1, "ivy": 0.25,
		"far_woods": 0.0, "rocks": 0.7, "rock_size": 0.8, "river_rocks": 0.2, "ruins": false,
		"features": ["salt"],
		"sun": Color(1.0, 0.98, 0.93), "power": 1.25, "fog": Color(0.86, 0.82, 0.72), "haze": 0.0009,
		"sky": Vector3(1.08, 1.06, 1.0), "saturation": 1.05,
		"shelter": "salt", "food": ["glasswort", "mussel", "cap"], "berry": Color(0.30, 0.030, 0.045),
		"shoot": Color(0.30, 0.20, 0.06), "cap": Color(0.62, 0.50, 0.32),
		"habit": ["broad", "umbrella", "pine", "bush", "bush"], "shape": 5,
	},
	# Rive de la Caspienne rétrécie : steppe sèche, vase noire, huile irisée, ferrailles.
	&"iridescent_slick": {
		"meander": Vector3(100.0, 7.0, 3.0), "width": Vector2(7.5, 2.0), "open_down": 36.0,
		"hills": 0.3, "peaks": 0.35, "cut": 1.0, "beach": 0.075, "bare": 0.10, "pools": 0.45,
		"noise": Vector2(233.0, 19.0), "discharge": 0.4,
		"soil": Color(1.45, 1.15, 0.85), "stone": Color(1.3, 1.15, 0.92), "silt": Color(0.45, 0.38, 0.30),
		"lush": Vector3(0.085, 0.090, 0.028), "plain": Vector3(0.200, 0.150, 0.055),
		"straw": Vector3(0.360, 0.270, 0.125), "burnt": Vector3(0.110, 0.070, 0.035),
		"meadow": 0.7,
		"absorb": Vector3(1.0, 1.25, 1.9), "body": Vector3(0.016, 0.011, 0.004), "film": 1.0,
		"count": [0.0, 0.12, 0.0, 0.35, 1.0], "tall": [1.0, 0.6, 1.0, 0.6, 0.7],
		"leaf": Vector3(1.1, 0.95, 0.70), "grass": 0.75, "grass_tall": 0.75, "reeds": 0.5,
		"ferns": 0.0, "carpet": 0.3, "ivy": 0.3, "far_woods": 0.0,
		"rocks": 0.5, "rock_size": 0.8, "river_rocks": 0.2, "features": ["pipes"],
		"sun": Color(1.0, 0.86, 0.62), "power": 0.95, "fog": Color(0.66, 0.58, 0.44), "haze": 0.0012,
		"sky": Vector3(1.0, 0.92, 0.78),
		"shelter": "tank", "berry": Color(0.012, 0.010, 0.010), "shoot": Color(0.24, 0.22, 0.07),
		"cap": Color(0.20, 0.13, 0.05),
		"habit": ["broad", "column", "pine", "bush", "bush"], "shape": 5,
	},
	# Rift : vallée profonde, forêt haute, eau claire sur eau dense.
	&"two_water_lake": {
		"meander": Vector3(40.0, 8.0, 3.0), "width": Vector2(8.5, 1.4), "open_down": 36.0,
		"open_up": 18.0, "hills": 1.25, "peaks": 1.55, "open": 340.0, "cut": 2.2,
		"noise": Vector2(347.0, 263.0), "discharge": 0.6, "bed": 3.6,
		"soil": Color(1.35, 0.72, 0.50), "stone": Color(0.75, 0.68, 0.64), "moss": Color(0.80, 1.15, 0.60),
		"silt": Color(1.1, 0.75, 0.55),
		"lush": Vector3(0.022, 0.078, 0.014), "plain": Vector3(0.055, 0.125, 0.020),
		"straw": Vector3(0.140, 0.170, 0.040), "burnt": Vector3(0.130, 0.055, 0.022),
		"woods_a": Vector3(0.012, 0.040, 0.010), "woods_b": Vector3(0.038, 0.078, 0.016),
		"absorb": Vector3(1.0, 0.30, 0.34), "body": Vector3(0.003, 0.055, 0.047),
		"count": [1.5, 1.4, 0.0, 1.5, 1.2], "tall": [1.45, 1.35, 1.0, 1.5, 1.4],
		"leaf": Vector3(0.82, 1.08, 0.72), "grass_tall": 1.3, "ferns": 3.0, "carpet": 1.8,
		"ivy": 1.6, "far_woods": 1.4,
		"rocks": 0.9, "ruins": false, "features": ["lianas"],
		"sun": Color(1.0, 0.93, 0.78), "fog": Color(0.48, 0.66, 0.70), "haze": 0.0013, "mist": 0.0025,
		"sky": Vector3(0.90, 1.02, 1.08), "saturation": 1.08,
		"shelter": "log", "berry": Color(0.30, 0.020, 0.10), "shoot": Color(0.14, 0.34, 0.07),
		"cap": Color(0.66, 0.12, 0.04),
		"habit": ["broad", "umbrella", "column", "bush", "bush"], "shape": 3,
	},
	# L'Anneau Muet : un lac trop rond, de la roche vitrifiée, des plantes qui ont mal poussé.
	&"silent_ring": {
		"meander": Vector3(0.0, 0.0, 0.0), "width": Vector2(5.0, 0.0), "round": Vector2(46.0, 34.0),
		"hills": 0.55, "peaks": 0.55, "open": 500.0, "cut": 1.6, "bare": 0.25,
		"noise": Vector2(509.0, 353.0), "discharge": 0.05, "bed": 4.0,
		"soil": Color(0.85, 0.72, 0.68), "stone": Color(0.55, 0.62, 0.60), "moss": Color(0.70, 0.62, 0.55),
		"silt": Color(0.52, 0.52, 0.50),
		"lush": Vector3(0.032, 0.040, 0.022), "plain": Vector3(0.080, 0.050, 0.042),
		"straw": Vector3(0.130, 0.095, 0.075), "burnt": Vector3(0.070, 0.012, 0.020),
		"woods_a": Vector3(0.018, 0.012, 0.012), "woods_b": Vector3(0.050, 0.022, 0.022),
		"meadow": 0.7,
		"ground_kit": {"litter": [9, 0.62, Color(1.0, 0.95, 0.95)]},
		"absorb": Vector3(1.6, 0.9, 1.0), "body": Vector3(0.001, 0.006, 0.005),
		"shine": Vector3(0.010, 0.115, 0.085),
		"count": [0.55, 0.5, 0.2, 0.5, 0.6], "tall": [0.7, 1.1, 0.7, 1.2, 1.4],
		"leaf": Vector3(0.75, 0.40, 0.48), "dead": [true, false, true, false, false],
		"grass": 0.6, "grass_tall": 1.7, "reeds": 0.0, "ferns": 2.5, "carpet": 1.6, "ivy": 2.2,
		"far_woods": 0.45, "rocks": 0.8, "river_rocks": 0.0, "features": ["glow"],
		"sun": Color(0.90, 0.86, 0.78), "power": 0.95, "fog": Color(0.22, 0.27, 0.24), "haze": 0.0022,
		"mist": 0.004, "sky": Vector3(0.78, 0.86, 0.80), "saturation": 0.82, "contrast": 1.15,
		"shelter": "ruin", "food": ["berry", "cap", "cap"], "berry": Color(0.10, 0.42, 0.34),
		"shoot": Color(0.25, 0.10, 0.12), "cap": Color(0.14, 0.46, 0.36),
		"habit": ["weeping", "weeping", "pine", "weeping", "bush"], "shape": 6,
	},
}

## L'ouverture : où arriver (longitude, latitude) et à quoi ressemble la côte.
## `ground` et `leaf` teintent le sol et les cimes, `sea` l'eau, `shallow` les hauts-fonds.
const OPENING := {
	&"low_streets": {"at": Vector2(121.0, 31.0), "clouds": -0.14, "city": 1.0},
	&"meltwater_pool": {
		"at": Vector2(8.3, 61.6), "clouds": -0.34, "ground": Vector3(1.05, 1.0, 0.95), "woods": 0.0,
		"rocks": 1.0, "snow": 0.75, "hills": 0.55, "lake": 0.55, "sea": Vector3(0.5, 1.5, 1.8),
		"ruins": 0.0,
	},
	&"red_pit": {
		"at": Vector2(-6.6, 37.7), "clouds": -0.36, "ground": Vector3(2.1, 0.85, 0.48),
		"leaf": Vector3(1.35, 0.9, 0.55), "woods": 0.22, "rocks": 1.0, "hills": 0.30, "lake": 0.35,
		"sea": Vector3(14.0, 0.8, 0.25), "ruins": 0.0,
	},
	&"chimneys": {
		"at": Vector2(-18.2, 66.1), "clouds": -0.06, "ground": Vector3(0.28, 0.33, 0.34),
		"leaf": Vector3(1.2, 1.25, 0.6), "woods": 0.0, "rocks": 1.0, "hills": 0.75, "lake": 0.45,
		"sea": Vector3(0.6, 0.9, 1.0), "snow": 0.15, "ruins": 0.0,
	},
	&"brine": {
		"at": Vector2(161.9, -77.4), "clouds": -0.36, "ground": Vector3(0.9, 0.75, 0.65),
		"woods": 0.0, "rocks": 0.8, "snow": 0.95, "hills": 0.65, "lake": 0.30,
		"sea": Vector3(6.0, 1.0, 0.5), "ruins": 0.0,
	},
	&"sunken_marsh": {
		"at": Vector2(-91.0, 30.4), "clouds": -0.40, "ground": Vector3(0.62, 0.70, 0.45),
		"leaf": Vector3(1.0, 1.15, 0.7), "woods": 0.85, "rocks": 0.0, "lake": 0.09, "marsh": 1.0,
		"sea": Vector3(7.0, 1.3, 0.25), "ruins": 0.0,
	},
	&"white_lagoon": {
		"at": Vector2(52.3, 24.0), "clouds": -0.34, "ground": Vector3(3.0, 3.5, 4.2), "woods": 0.0,
		"rocks": 0.15, "sea": Vector3(3.0, 4.2, 2.6), "shallow": 1.0, "ruins": 0.0,
	},
	&"iridescent_slick": {
		"at": Vector2(49.9, 40.4), "clouds": -0.14, "ground": Vector3(1.55, 1.15, 0.72),
		"woods": 0.0, "rocks": 0.25, "sea": Vector3(3.5, 1.1, 0.4), "marsh": 0.5, "ruins": 0.6,
	},
	&"two_water_lake": {
		"at": Vector2(29.2, -2.0), "clouds": -0.22, "ground": Vector3(1.0, 0.85, 0.6),
		"leaf": Vector3(0.8, 1.15, 0.65), "woods": 1.0, "rocks": 0.3, "hills": 0.70, "lake": 0.60,
		"sea": Vector3(0.5, 1.8, 1.4), "ruins": 0.0,
	},
	&"silent_ring": {
		"at": Vector2(-93.5, 52.3), "round": 0.42, "clouds": -0.30, "ground": Vector3(0.45, 0.38, 0.34),
		"leaf": Vector3(1.0, 0.55, 0.65), "woods": 0.45, "rocks": 0.5, "hills": 0.12, "lake": 0.40,
		"sea": Vector3(0.3, 0.6, 0.55), "ruins": 0.0,
	},
}

static var id: StringName = FALLBACK
static var values: Dictionary = {}


static func choose(site: StringName) -> void:
	id = site if SITES.has(site) else FALLBACK
	values = BASE.merged(SITES[id], true)


static func get_value(key: String) -> Variant:
	if values.is_empty():
		choose(id)
	return values[key]


static func has_feature(name: String) -> bool:
	return name in (get_value("features") as Array)


static func opening(site: StringName) -> Dictionary:
	var out := {
		"at": Vector2(-8.9, 37.1), "clouds": 0.0, "ground": Vector3.ONE, "leaf": Vector3.ONE,
		"woods": 0.93, "rocks": 1.0, "snow": 0.0, "hills": 0.0, "lake": 0.0, "marsh": 0.0,
		"sea": Vector3.ONE, "shallow": 0.0, "city": 0.0, "ruins": 1.0, "round": 0.0,
	}
	out.merge(OPENING.get(site, {}), true)
	return out


## Les espèces du couvert, au goût du lieu.
static func kinds(base: Array) -> Array:
	var out: Array = []
	for i in base.size():
		var kind: Dictionary = (base[i] as Dictionary).duplicate()
		kind.count = roundi(kind.count * float(get_value("count")[i]))
		var tall: float = get_value("tall")[i]
		kind.tall = kind.tall * tall
		kind.trunk = kind.trunk * tall
		kind.gap = kind.gap * lerpf(1.0, tall, 0.5)
		kind.tint = kind.tint * (get_value("leaf") as Vector3)
		kind.bare = get_value("dead")[i]
		var habits: Array = get_value("habit")
		if not habits.is_empty():
			kind.habit = habits[i]
			if kind.habit == "umbrella":
				kind.first = 0.62
			elif kind.habit == "column":
				kind.first = 0.14
				kind.gap = kind.gap * 0.6
		out.append(kind)
	return out


## Les couleurs et réglages que les matières du terrain lisent (`ground.gdshaderinc`).
static func bind(material: ShaderMaterial) -> void:
	for key: String in ["soil", "stone", "moss", "silt"]:
		var tint: Color = get_value(key)
		material.set_shader_parameter("site_" + key, Vector3(tint.r, tint.g, tint.b))
	for key: String in [
		"lush", "plain", "straw", "burnt", "woods_a", "woods_b", "meadow", "frost", "crust", "band",
		"absorb", "body", "film", "scum", "shine", "sky", "ash",
	]:
		material.set_shader_parameter("site_" + key, get_value(key))
	var kit: Dictionary = get_value("ground_kit")
	for role: Array in [["litter", 0, 0.62], ["silt", 4, 0.62]]:
		var entry: Array = kit.get(role[0], [role[1], role[2], Color(1, 1, 1)])
		var tint: Color = entry[2]
		material.set_shader_parameter(role[0] + "_layer", int(entry[0]))
		material.set_shader_parameter(role[0] + "_scale", float(entry[1]))
		material.set_shader_parameter(role[0] + "_tint", Vector3(tint.r, tint.g, tint.b))
