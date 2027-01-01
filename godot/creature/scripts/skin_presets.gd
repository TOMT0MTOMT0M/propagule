extends RefCounted
## Trois peaux et leurs prises de vue. Ces nombres viendront plus tard de la recette génétique.
## Longueurs en mètres de créature. Vues : cible en position posée, azimut (0 = face à la tête),
## hauteur, distance en unités de scène (la créature en mesure 2). `close` : décalage depuis l'œil.
## `macro` : fraction de la longueur, sur le flanc.

const LIST: Array[Dictionary] = [
	{
		"name": "amphibian",
		"skin":
		{
			"color_base": Color(0.040, 0.062, 0.068),
			"color_mark": Color(0.56, 0.49, 0.20),
			"color_edge": Color(0.012, 0.018, 0.022),
			"color_belly": Color(0.72, 0.37, 0.24),
			"mark_level": 0.72,
			"mark_soft": 0.07,
			"edge_amount": 0.85,
			"belly_level": 0.20,
			"belly_soft": 0.12,
			"mottle": 0.45,
			"freckles": 0.5,
			"fold_size": 0.030,
			"fold_depth": 0.0009,
			"fold_across": 2.6,
			"plate_size": 0.0021,
			"plate_depth": 0.075,
			"plate_edge": 0.45,
			"micro_ratio": 3.6,
			"micro_depth": 0.06,
			"wart_size": 0.0095,
			"wart_depth": 0.24,
			"wart_density": 0.42,
			"dry_roughness": 0.42,
			"wetness": 1.0,
			"bead_size": 0.0085,
			"scatter": 0.75,
			"blood": Color(0.85, 0.30, 0.18),
			"translucency": 0.9,
			"mouth": [0.775, 0.112, 0.085, -0.10],
			"nostril": [0.011, 0.128, 0.764, 0.0024],
		},
		"eye":
		{
			"iris_inner": Color(0.50, 0.32, 0.09),
			"iris_outer": Color(0.10, 0.05, 0.03),
			"sclera": Color(0.03, 0.02, 0.02),
			"pupil": Vector2(0.40, 0.24),
			"iris_size": 0.86,
		},
		"ground": Color(0.23, 0.215, 0.20),
		"back": Color(0.62, 0.72, 0.80),
		"hair": 0,
		"sink": 0.028,
		"views":
		{
			"wide":
			{"at": [0.50, 0.14], "azimuth": 66.0, "height": 13.0, "distance": 4.9, "fov": 20.0},
			"close":
			{"at": [0.05, -0.05], "azimuth": 58.0, "height": 9.0, "distance": 2.7, "fov": 11.0},
			"macro":
			{"at": [0.62, 0.0], "azimuth": 62.0, "height": 22.0, "distance": 2.4, "fov": 4.6},
		},
	},
	{
		"name": "hide",
		"skin":
		{
			"color_base": Color(0.215, 0.190, 0.178),
			"color_mark": Color(0.145, 0.120, 0.112),
			"color_edge": Color(0.075, 0.058, 0.052),
			"color_belly": Color(0.46, 0.33, 0.28),
			"mark_level": 0.55,
			"mark_soft": 0.30,
			"mark_amount": 0.75,
			"edge_amount": 0.0,
			"belly_level": 0.24,
			"belly_soft": 0.22,
			"mottle": 0.40,
			"freckles": 0.35,
			"fold_size": 0.19,
			"fold_depth": 0.0170,
			"fold_across": 2.4,
			"plate_size": 0.018,
			"plate_depth": 0.13,
			"plate_edge": 0.34,
			"plate_jitter": 1.0,
			"micro_ratio": 3.9,
			"micro_depth": 0.14,
			"dry_roughness": 0.72,
			"wetness": 0.0,
			"scatter": 0.35,
			"translucency": 0.35,
			"dust": 0.42,
			"dust_color": Color(0.46, 0.35, 0.245),
			"mud_height": 0.34,
			"mouth": [3.45, 0.375, 0.34, 0.06],
			"nostril": [0.085, 0.50, 3.425, 0.026],
		},
		"eye":
		{
			"iris_inner": Color(0.20, 0.105, 0.045),
			"iris_outer": Color(0.10, 0.05, 0.025),
			"sclera": Color(0.10, 0.06, 0.05),
			"pupil": Vector2(0.44, 0.20),
			"iris_size": 0.80,
		},
		"ground": Color(0.27, 0.245, 0.215),
		"back": Color(0.80, 0.74, 0.64),
		"hair": 18000,
		"sink": 0.012,
		"views":
		{
			"wide":
			{"at": [0.55, 0.27], "azimuth": 46.0, "height": 7.0, "distance": 5.0, "fov": 20.0},
			"close":
			{"at": [0.05, -0.05], "azimuth": 58.0, "height": 9.0, "distance": 2.7, "fov": 11.0},
			"macro":
			{"at": [0.62, 0.0], "azimuth": 62.0, "height": 22.0, "distance": 2.4, "fov": 4.6},
		},
	},
	{
		"name": "scaled",
		"skin":
		{
			"color_base": Color(0.50, 0.335, 0.170),
			"color_mark": Color(0.135, 0.050, 0.030),
			"color_edge": Color(0.70, 0.56, 0.36),
			"color_belly": Color(0.66, 0.62, 0.52),
			"mark_level": 0.50,
			"mark_soft": 0.10,
			"edge_amount": 0.55,
			"belly_level": 0.27,
			"belly_soft": 0.14,
			"mottle": 0.35,
			"mosaic": 1.0,
			"fold_size": 0.045,
			"fold_depth": 0.0007,
			"fold_across": 1.8,
			"plate_size": 0.0038,
			"plate_depth": 0.24,
			"plate_edge": 0.50,
			"plate_tilt": 0.34,
			"plate_jitter": 0.42,
			"micro_ratio": 5.0,
			"micro_depth": 0.05,
			"wart_size": 0.030,
			"wart_depth": 0.10,
			"wart_density": 0.25,
			"dry_roughness": 0.46,
			"scatter": 0.22,
			"translucency": 0.35,
			"sheen": 0.40,
			"dust": 0.22,
			"dust_color": Color(0.52, 0.42, 0.30),
			"mouth": [0.572, 0.146, 0.066, 0.02],
			"nostril": [0.0095, 0.159, 0.561, 0.0018],
		},
		"eye":
		{
			"iris_inner": Color(0.60, 0.37, 0.10),
			"iris_outer": Color(0.38, 0.14, 0.04),
			"sclera": Color(0.05, 0.03, 0.02),
			"pupil": Vector2(0.18, 0.54),
			"iris_size": 0.94,
		},
		"ground": Color(0.33, 0.29, 0.245),
		"back": Color(0.86, 0.72, 0.56),
		"hair": 0,
		"sink": 0.022,
		"views":
		{
			"wide":
			{"at": [0.54, 0.36], "azimuth": 50.0, "height": 12.0, "distance": 5.0, "fov": 20.0},
			"close":
			{"at": [0.05, -0.05], "azimuth": 58.0, "height": 9.0, "distance": 2.7, "fov": 11.0},
			"macro":
			{"at": [0.62, 0.0], "azimuth": 62.0, "height": 22.0, "distance": 2.4, "fov": 4.6},
		},
	},
]

## Les trois corps de la preuve de locomotion : une matière de `LIST` mise à l'échelle, le motif
## calculé en Rust, le duvet et le timbre. La recette n'a pas encore de gène de couleur : ces
## choix en tiennent lieu.
const SIZES: Array[String] = [
	"fold_size", "fold_depth", "plate_size", "wart_size", "bead_size", "mud_height"
]
const WALKERS: Array[Dictionary] = [
	{
		# Porteur de lichen : grande bête cendrée, face d'os, un jardin sur le dos.
		"title": "Quadrupède",
		"base": 1,
		"scale": 0.62,
		"organs": "lichen",
		"skin":
		{
			"color_base": Color(0.29, 0.26, 0.17),
			"color_mark": Color(0.14, 0.17, 0.08),
			"color_belly": Color(0.62, 0.46, 0.34),
			"mark_level": 0.56,
			"mark_soft": 0.16,
			"mark_amount": 0.85,
			"fold_depth": 0.0045,
			"dust": 0.14,
			"dust_color": Color(0.20, 0.18, 0.13),
			"mud_height": 0.22,
			"lichen": 1.0,
			"lichen_size": 0.16,
			"lichen_glow": 0.30,
			"scars": 1.0,
			"scar_size": 0.28,
			"face_mask": 0.92,
			"translucency": 0.6,
		},
		"eye":
		{
			"iris_inner": Color(0.40, 0.28, 0.13),
			"iris_outer": Color(0.15, 0.09, 0.04),
			"sclera": Color(0.02, 0.015, 0.012),
			"pupil": Vector2(0.54, 0.28),
			"iris_size": 0.90,
			"shine": 0.22,
		},
		"more_eyes": [[2.7, 1.5, 0.62], [4.4, 1.9, 0.40]],
		"pattern": {"feed": 0.034, "kill": 0.0615, "axis": 2.6, "steps": 3000, "seed": 5},
		"down": 0,
		"voice": {"mouth": 0.7, "roughness": 0.25, "diet": 0.3, "individual": 5},
	},
	{
		# Veilleur : peau nue ardoise, voile ambrée, antennes, yeux laiteux.
		"title": "Bipède",
		"base": 2,
		"scale": 3.0,
		"organs": "veil",
		"skin":
		{
			"color_base": Color(0.15, 0.17, 0.30),
			"color_mark": Color(0.34, 0.14, 0.34),
			"color_edge": Color(0.012, 0.010, 0.020),
			"color_belly": Color(0.64, 0.38, 0.40),
			"mark_level": 0.60,
			"edge_amount": 0.35,
			"fold_depth": 0.0032,
			"plate_depth": 0.14,
			"dust": 0.08,
			"dust_color": Color(0.30, 0.27, 0.30),
			"sheen": 0.65,
			"scars": 0.8,
			"scar_size": 0.24,
			"glow": 1.5,
			"glow_size": 0.085,
			"glow_color": Color(0.16, 0.85, 0.68),
			"translucency": 0.8,
		},
		"eye":
		{
			"iris_inner": Color(0.46, 0.30, 0.11),
			"iris_outer": Color(0.17, 0.09, 0.04),
			"sclera": Color(0.06, 0.04, 0.05),
			"pupil": Vector2(0.42, 0.42),
			"iris_size": 0.93,
			"shine": 0.35,
			"lid_side": 1.0,
		},
		"eye_scale": 1.30,
		"more_eyes": [[-3.0, -0.2, 0.34], [-4.6, -0.3, 0.26], [-6.0, -0.4, 0.20]],
		"more_eye":
		{
			"iris_inner": Color(0.03, 0.02, 0.02),
			"iris_outer": Color(0.01, 0.01, 0.012),
			"sclera": Color(0.01, 0.01, 0.01),
			"pupil": Vector2(0.3, 0.3),
			"iris_size": 0.95,
		},
		"pattern": {"feed": 0.039, "kill": 0.0600, "axis": 2.4, "steps": 3000, "seed": 8},
		"down": 0,
		"voice": {"mouth": 0.9, "roughness": 0.45, "diet": 0.9, "individual": 9},
	},
	{
		# Pâle des mares : chair translucide, branchies, bulbes, grappe d'yeux.
		"title": "Six pattes",
		"base": 0,
		"scale": 2.4,
		"organs": "pale",
		"skin":
		{
			"color_base": Color(0.470, 0.455, 0.440),
			"color_mark": Color(0.180, 0.150, 0.230),
			"color_edge": Color(0.20, 0.07, 0.11),
			"color_belly": Color(0.60, 0.46, 0.43),
			"mark_level": 0.66,
			"mark_soft": 0.18,
			"mark_amount": 0.80,
			"edge_amount": 0.5,
			"wetness": 0.40,
			"fold_depth": 0.0030,
			"innards": 0.8,
			"glow": 2.0,
			"glow_size": 0.075,
			"glow_color": Color(0.20, 0.80, 0.90),
			"scars": 0.6,
			"scatter": 0.30,
			"translucency": 0.8,
			"blood": Color(0.75, 0.30, 0.34),
		},
		"eye":
		{
			"iris_inner": Color(0.10, 0.015, 0.02),
			"iris_outer": Color(0.025, 0.006, 0.01),
			"sclera": Color(0.015, 0.008, 0.01),
			"pupil": Vector2(0.20, 0.20),
			"iris_size": 0.92,
			"shine": 0.5,
		},
		"eye_scale": 1.15,
		"more_eyes": [[-2.2, 0.5, 0.55], [1.9, 0.9, 0.60], [3.4, 0.5, 0.40], [0.4, 2.0, 0.36]],
		"pattern": {"feed": 0.037, "kill": 0.0605, "axis": 1.0, "steps": 3000, "seed": 3},
		"down": 0,
		"voice":
		{
			"mouth": 0.6,
			"sac": true,
			"sac_litres": 9.0,
			"roughness": 0.2,
			"diet": 0.4,
			"individual": 2
		},
	},
]

## Les quatre plans de corps de `creature_mesh::families`, à la suite des trois précédents.
const FAMILIES: Array[Dictionary] = [
	{
		# Éventail : corps de velours sombre, voiles rousses à ocelles pâles. Le roux ne touche que la
		# gorge, comme le collier d'une roussette ; les marbrures restent dans la teinte du fond.
		"title": "Éventail",
		"base": 2,
		"scale": 1.0,
		"skin":
		{
			"color_base": Color(0.28, 0.14, 0.25),
			"color_flush": Color(0.66, 0.38, 0.12),
			"flush_zone": 0.9,
			"flush_for": Color(0.28, 0.14, 0.25),
			"color_mark": Color(0.34, 0.19, 0.27),
			"color_edge": Color(0.09, 0.04, 0.11),
			"color_belly": Color(0.62, 0.46, 0.44),
			"mark_level": 0.62,
			"edge_amount": 0.3,
			"dust": 0.05,
			"sheen": 0.55,
			"translucency": 0.7,
		},
		"eye":
		{
			"iris_inner": Color(0.58, 0.36, 0.09),
			"iris_outer": Color(0.24, 0.12, 0.04),
			"sclera": Color(0.03, 0.02, 0.02),
			"pupil": Vector2(0.19, 0.56),
			"iris_size": 0.94,
			"shine": 0.4,
		},
		"eye_scale": 1.35,
		# Le globe couvre le bout du pédoncule : sa coque s'y ferme seule, comme la tourelle d'un caméléon.
		"lid_shell": true,
		"more_eyes": [[1.9, 1.0, 0.45]],
		"veil":
		{
			"root_color": Color(0.27, 0.15, 0.13),
			"edge_color": Color(0.52, 0.32, 0.17),
			"mark_color": Color(0.050, 0.030, 0.045),
			"blood": Color(0.56, 0.28, 0.12),
			"glow_color": Color(0.72, 0.92, 0.78),
			"ocelli": 0.85,
			"glow": 0.12,
		},
		"pattern": {"feed": 0.037, "kill": 0.0600, "axis": 2.0, "steps": 3000, "seed": 4},
		"down": 0,
		"voice": {"mouth": 0.6, "roughness": 0.3, "diet": 0.5, "individual": 14},
	},
	{
		# Dalle : cuir de vase, ventre pâle, nageoire de queue rayée.
		"title": "Dalle",
		"base": 0,
		"scale": 3.4,
		"skin":
		{
			"color_base": Color(0.17, 0.34, 0.22),
			"color_flush": Color(0.82, 0.56, 0.06),
			"flush_zone": 0.9,
			"flush_for": Color(0.17, 0.34, 0.22),
			"color_mark": Color(0.55, 0.47, 0.08),
			"color_edge": Color(0.04, 0.10, 0.08),
			"color_belly": Color(0.82, 0.70, 0.34),
			"mark_level": 0.60,
			"wetness": 0.75,
			"scatter": 0.35,
			"translucency": 0.5,
		},
		"eye_scale": 0.9,
		"more_eyes": [[2.4, 0.9, 0.8]],
		"veil":
		{
			"root_color": Color(0.09, 0.12, 0.10),
			"edge_color": Color(0.46, 0.42, 0.22),
			"mark_color": Color(0.03, 0.05, 0.05),
			"blood": Color(0.55, 0.45, 0.15),
		},
		"pattern": {"feed": 0.030, "kill": 0.0600, "axis": 1.0, "steps": 3000, "seed": 12},
		"down": 0,
		"voice": {"mouth": 0.9, "roughness": 0.5, "diet": 0.5, "individual": 21},
	},
	{
		# Échasses : pelage court gris bleuté, pattes noires, tête d'os qui pend.
		"title": "Échasses",
		"base": 1,
		"scale": 0.55,
		"skin":
		{
			"color_base": Color(0.22, 0.35, 0.50),
			"color_flush": Color(0.06, 0.50, 0.82),
			"flush_zone": 0.9,
			"flush_for": Color(0.22, 0.35, 0.50),
			"color_mark": Color(0.08, 0.07, 0.11),
			"color_belly": Color(0.68, 0.58, 0.44),
			"mark_level": 0.50,
			"mark_amount": 0.9,
			"fold_depth": 0.0050,
			"dust": 0.12,
			"dust_color": Color(0.24, 0.22, 0.20),
			"mud_height": 0.30,
			"face_mask": 0.85,
			"scars": 0.7,
			"scar_size": 0.3,
		},
		"more_eyes": [[1.8, 1.4, 0.7], [3.4, 1.7, 0.5]],
		"pattern": {"feed": 0.035, "kill": 0.0615, "axis": 1.6, "steps": 3000, "seed": 17},
		"down": 1,
		"down_length": 0.10,
		"voice": {"mouth": 0.8, "roughness": 0.35, "diet": 0.8, "individual": 27},
	},
	{
		# Chapelet : perles de laque rouge sombre, jointures claires.
		"title": "Chapelet",
		"base": 2,
		"scale": 2.0,
		"eye":
		{
			"iris_inner": Color(0.36, 0.20, 0.07),
			"iris_outer": Color(0.12, 0.06, 0.025),
			"sclera": Color(0.02, 0.012, 0.01),
			"pupil": Vector2(0.44, 0.44),
			"iris_size": 0.93,
			"shine": 0.4,
		},
		"skin":
		{
			"color_base": Color(0.44, 0.06, 0.04),
			"color_flush": Color(0.90, 0.24, 0.04),
			"flush_zone": 0.9,
			"flush_for": Color(0.44, 0.06, 0.04),
			"color_mark": Color(0.10, 0.04, 0.11),
			"color_edge": Color(0.52, 0.22, 0.06),
			"color_belly": Color(0.82, 0.54, 0.26),
			"mark_level": 0.58,
			"edge_amount": 0.4,
			"dust": 0.06,
			"sheen": 0.8,
			"glow": 1.2,
			"glow_size": 0.07,
			"glow_color": Color(1.0, 0.62, 0.22),
		},
		"more_eyes": [[-1.8, 0.4, 0.6], [1.8, 0.9, 0.7], [3.2, 0.9, 0.5]],
		"pattern": {"feed": 0.038, "kill": 0.0610, "axis": 0.6, "steps": 3000, "seed": 23},
		"down": 0,
		"voice": {"mouth": 0.5, "roughness": 0.5, "diet": 0.4, "individual": 33},
	},
]

## Grain d'une matière d'espèce : longueurs en fraction de la longueur du corps, sauf mention.
## `down` : 1 si le corps porte un pelage (`fur.gd`), 0 sinon.
## Chaque entrée ne dit que ce qu'elle change des défauts du shader.
const COVERS := {
	# Cuir : plis fins en travers, grain fin, peau mate et poussiéreuse. Plus creusés, les plis
	# bossellent les membres minces.
	"leather":
	{
		"fold_size": 0.055,
		"fold_depth": 0.0030,
		"fold_across": 2.8,
		"plate_size": 0.012,
		"plate_depth": 0.10,
		"plate_edge": 0.3,
		"dry_roughness": 0.74,
		"micro_depth": 0.08,
		"scatter": 0.4,
		"dust": 0.22,
		"mottle": 0.45,
		"mark_amount": 0.75,
		"mark_soft": 0.14,
		"edge_amount": 0.3,
	},
	# Écailles : petites tuiles qui se recouvrent ; le motif passe dessus, à peine cassé par elles.
	"scales":
	{
		"plate_size": 0.008,
		"head_plates": 0.5,
		"plate_depth": 0.10,
		"plate_edge": 0.45,
		"plate_tilt": 0.40,
		"plate_jitter": 0.8,
		"mosaic": 0.35,
		"micro_ratio": 6.0,
		"micro_depth": 0.04,
		"dry_roughness": 0.38,
		"sheen": 0.22,
		"scatter": 0.2,
		"translucency": 0.3,
		"mark_amount": 1.0,
		"mark_soft": 0.10,
		"edge_amount": 0.55,
		"mottle": 0.25,
	},
	# Pelage : poil couché, mat, sans grain de peau (`fur.gd` pose les touffes) ; le motif s'y fond.
	"down":
	{
		"fur": 1.0,
		"plate_size": 0.010,
		"plate_depth": 0.0,
		"micro_depth": 0.02,
		"dry_roughness": 0.92,
		"scatter": 0.0,
		"translucency": 0.0,
		"mark_amount": 0.92,
		"mark_soft": 0.13,
		"edge_amount": 0.0,
		"mottle": 0.30,
	},
	# Peau nue d'amphibien : lisse, mouillée, perlée de gouttes, mouchetée.
	"slick":
	{
		"plate_size": 0.016,
		"plate_depth": 0.02,
		"micro_depth": 0.02,
		"dry_roughness": 0.24,
		"wetness": 1.0,
		"bead_size": 0.015,
		"scatter": 0.85,
		"translucency": 0.9,
		"freckles": 0.85,
		"mark_soft": 0.03,
		"edge_amount": 0.9,
		"mottle": 0.3,
	},
	# Plaques : grands boucliers d'un bloc séparés par des sillons sombres.
	"plates":
	{
		"plate_size": 0.13,
		"plate_depth": 0.17,
		"plate_edge": 0.17,
		"plate_jitter": 0.55,
		"plate_tilt": 0.10,
		"mosaic": 1.0,
		"micro_ratio": 16.0,
		"micro_depth": 0.06,
		"dry_roughness": 0.52,
		"scatter": 0.15,
		"translucency": 0.2,
		"dust": 0.12,
		"mark_amount": 0.8,
		"mark_soft": 0.05,
		"edge_amount": 0.35,
		"mottle": 0.3,
	},
	# Cuirasse du tatou (`cuticle.gd`, `shields`) : deux boucliers, des bandes, le reste à petites écailles.
	"banded":
	{
		"armour": 1,
		"plate_size": 0.016,
		"plate_depth": 0.10,
		"plate_edge": 0.30,
		"plate_jitter": 0.7,
		"mosaic": 0.0,
		"micro_ratio": 3.0,
		"micro_depth": 0.05,
		"dry_roughness": 0.65,
		"scatter": 0.15,
		"translucency": 0.15,
		"dust": 0.16,
		# Uni dans la nature : `deal` ne lui donne que des robes unies (`worn_by`, `looks.rs`).
		"mark_amount": 0.10,
		"mark_soft": 0.20,
		"edge_amount": 0.0,
		"mottle": 0.16,
	},
	# Carapace de la tortue (de même) : grands écussons alignés sur le dos.
	"scuted":
	{
		"armour": 2,
		"plate_size": 0.026,
		"plate_depth": 0.13,
		"plate_edge": 0.28,
		"plate_jitter": 0.8,
		"mosaic": 0.0,
		"micro_ratio": 4.0,
		"micro_depth": 0.05,
		"dry_roughness": 0.60,
		"scatter": 0.15,
		"translucency": 0.15,
		"dust": 0.14,
		# Unie, ou sous un filet qui doit se lire (`worn_by`, `looks.rs`).
		"mark_amount": 0.65,
		"mark_soft": 0.16,
		"edge_amount": 0.0,
		"mottle": 0.18,
	},
	# Cuticule d'arthropode : lisse, coupée aux seuls segments et articulations (`cuticle.gd`).
	"cuticle":
	{
		"cuticle": 1.0,
		"plate_size": 0.02,
		"plate_depth": 0.0,
		"micro_depth": 0.0,
		"dry_roughness": 0.27,
		"scatter": 0.05,
		"translucency": 0.1,
		"dust": 0.22,
		"mark_amount": 0.0,
		"edge_amount": 0.0,
		"mottle": 0.22,
	},
	# Verrues : gros tubercules serrés sur le dos et les flancs.
	"warts":
	{
		"wart_size": 0.070,
		"wart_depth": 0.42,
		"wart_density": 0.85,
		"plate_size": 0.015,
		"plate_depth": 0.12,
		"micro_depth": 0.08,
		"dry_roughness": 0.58,
		"wetness": 0.2,
		"scatter": 0.5,
		"freckles": 0.45,
		"mark_amount": 0.8,
		"mark_soft": 0.10,
		"mottle": 0.55,
	},
}
## Le dessin de la cuirasse par stature : le tatou est le seul `armoured`, la tortue la seule `squat` à plaques.
## Toute autre bête à plaques garde le pavage.
const ARMOURED := {"armoured": "banded", "squat": "scuted"}
## La peau nue du ventre d'un tatou : rosée, un peu jaune. La robe tirée n'y entre que pour `BELLY_OF_COAT` :
## seule, elle donnait un gris-bleu clair, blanc au soleil.
const BARE_BELLY := Color(0.60, 0.49, 0.41)
const BELLY_OF_COAT := 0.20
## Statures d'arthropodes : leurs plaques sont une cuticule, pas un pavage.
const JOINTED: Array[String] = ["crown", "hexapod", "myriapod"]
## Clarté la plus haute du fond d'une cuticule.
const CUTICLE_BRIGHTEST := 0.42
## Motif de la robe vers la marque de chaque segment (`plate_mark` du shader).
const MOTIFS: Array[String] = ["", "bands", "spots", "mesh"]
## Les clés de `COVERS` qui sont des longueurs relatives au corps.
const COVER_LENGTHS: Array[String] = [
	"fold_size", "fold_depth", "plate_size", "wart_size", "bead_size"
]


## Apparence complète d'un corps qui marche, prête pour `LivingSkin.dress`.
static func walker(index: int) -> Dictionary:
	var known := WALKERS.size()
	var look := (WALKERS[index] if index < known else FAMILIES[index - known]).duplicate(true)
	var base := LIST[look["base"]]
	var skin: Dictionary = base["skin"].duplicate()
	for key in SIZES:
		if skin.has(key):
			skin[key] *= look["scale"]
	# Repères du visage : ils viennent du corps, pas du préréglage.
	skin.erase("mouth")
	skin.erase("nostril")
	skin.merge(look["skin"], true)
	look["skin"] = skin
	if not look.has("eye"):
		look["eye"] = base["eye"]
	return look


## Teint une apparence avec la robe tirée par `FaunaSim.hide(seed)` : peau, duvet, voiles et motif.
## Les voiles perdent leurs ocelles : ceux-ci restent la marque de la créature du joueur.
static func dyed(look: Dictionary, hide: Dictionary) -> Dictionary:
	var base := _vivid(hide["base"])
	var accent := _vivid(hide["accent"])
	# Les marques plus sourdes que le fond : un bleu clair sur les pattes ne se lit pas en peau.
	accent.v = minf(accent.v, 0.6)
	look.erase("heritage")
	var skin: Dictionary = look["skin"]
	skin["color_base"] = base
	skin["color_mark"] = accent
	skin["color_edge"] = base.darkened(0.75)
	skin["color_belly"] = base.lerp(Color(0.74, 0.62, 0.50), 0.6)
	# Gorge et bas des flancs : l'accent, plus franc.
	skin["color_flush"] = Color.from_hsv(
		accent.h, minf(accent.s * 1.25, _ceiling(accent.h)), clampf(accent.v * 1.3, base.v, 0.8)
	)
	skin["flush_zone"] = 0.55
	# La face nue prend la teinte du corps : un os blanc se lisait comme un masque posé.
	skin["mask_color"] = base.lerp(Color(0.55, 0.38, 0.20), 0.4)
	skin["flush_for"] = base
	look["pattern"] = hide["pattern"]
	if look.has("down_root"):
		look["down_root"] = base.darkened(0.55)
		look["down_tip"] = accent.lerp(base, 0.35)
	if look.has("veil"):
		var veil: Dictionary = look["veil"]
		veil["root_color"] = base.darkened(0.6)
		veil["edge_color"] = accent
		veil["mark_color"] = base.darkened(0.8)
		veil["blood"] = accent.lerp(Color(0.9, 0.8, 0.6), 0.4)
		veil["ocelli"] = 0.0
	return look


## La robe tirée, moins terne : saturation et clarté relevées, rouge et orangé vifs exclus (ils
## restent à la marque des chasseurs et au danger), le jaune à l'objectif.
static func _vivid(color: Color) -> Color:
	var top := _ceiling(color.h)
	# Bleus et violets s'éteignent quand on les sature : on les éclaire plutôt.
	var cold := color.h > 0.53 and color.h < 0.88
	var rich := minf(color.s * (1.5 if cold else 2.8), top) if color.s > 0.05 else color.s
	var bright := clampf(color.v * (1.5 if cold else 1.2), 0.22, 0.74 if cold else 0.68)
	return Color.from_hsv(color.h, maxf(rich, minf(color.s, top)), bright, color.a)


## Saturation la plus forte permise à cette teinte : les chaudes restent des bruns et des ocres.
static func _ceiling(hue: float) -> float:
	if hue < 0.18 or hue > 0.92:
		return 0.62
	# Le bleu franc ne se lit pas comme une peau : il reste ardoise.
	return 0.52 if hue > 0.53 and hue < 0.75 else 0.68


## Ce qu'une espèce prend au corps de départ, et rien d'autre : une clé neuve d'Éventail (sa paupière de tourelle)
## passait à toute la faune.
const OF_START: Array[String] = ["voice", "veil"]
## Tout ce que l'apparence d'une espèce peut porter ; contrôlé par `robe_check.gd`.
const OF_SPECIES: Array[String] = [
	"title", "voice", "veil", "skin", "eye", "eye_scale", "pattern", "mast_face", "bands_drawn",
	"down", "down_length", "down_root", "down_tip", "grizzle"
]


## Apparence d'une espèce (une entrée de `species.json`) : `cover` choisit la famille de matière,
## les entiers de `hide` (`grain_pm`, `depth_pm`, `gloss_pm`, `density_pm`, 0 à 1000) en règlent le
## grain, le relief, le luisant et la densité ; la robe et l'iris viennent aussi de `hide`.
## `size` : longueur du corps en mètres, sur laquelle le grain se règle pour rester lisible.
static func species(species: Dictionary, size: float) -> Dictionary:
	var cover := str(species.get("cover", "leather"))
	var hide: Dictionary = species["hide"]
	var grain := _part(hide, "grain_pm")
	var depth := _part(hide, "depth_pm")
	var gloss := _part(hide, "gloss_pm")
	var density := _part(hide, "density_pm")
	if cover == "plates" and str(species.get("stature", "")) in JOINTED:
		cover = "cuticle"
	elif cover == "plates":
		cover = ARMOURED.get(str(species.get("stature", "")), cover)
	if cover == "down" and species.has("fur"):
		# La fourrure du milieu (0 à 3) prime sur le tirage de la robe.
		density = clampf(float(species["fur"]) / 3.0, 0.0, 1.0)
	var start := walker(WALKERS.size())
	var look := {}
	for key in OF_START:
		look[key] = start[key]
	look["title"] = "Espèce %d" % int(species.get("number", 0))
	look["down"] = 0
	look["eye"] = _iris(hide)
	look["eye_scale"] = 1.1
	var skin: Dictionary = COVERS.get(cover, COVERS["leather"]).duplicate()
	for key: String in COVER_LENGTHS:
		if skin.has(key):
			skin[key] *= size * lerpf(0.7, 1.45, grain)
	var relief := lerpf(0.6, 1.4, depth) * lerpf(0.85, 1.15, _part(hide, "relief_pm"))
	for key: String in ["fold_depth", "plate_depth", "wart_depth"]:
		if skin.has(key):
			skin[key] *= relief
	skin["dry_roughness"] = clampf(skin["dry_roughness"] + lerpf(0.16, -0.18, gloss), 0.18, 0.98)
	match cover:
		"scales":
			skin["sheen"] *= lerpf(0.2, 1.7, gloss)
			# Des écailles si petites brillent ensemble, en nappe : trop penchées et trop lisses, chacune jetait son
			# point blanc.
			skin["plate_tilt"] = lerpf(0.08, 0.20, density)
			skin["dry_roughness"] = lerpf(0.66, 0.54, gloss)
		"slick":
			skin["wetness"] = lerpf(0.55, 1.0, gloss)
			skin["freckles"] = lerpf(0.2, 1.0, density)
		"warts":
			skin["wart_density"] = lerpf(0.45, 0.98, density)
		"banded", "scuted":
			# Corne mate.
			skin["dry_roughness"] = lerpf(0.70, 0.60, gloss)
			look["bands_drawn"] = density
		"plates":
			skin["plate_jitter"] = lerpf(0.25, 0.85, density)
		"cuticle":
			# Lisse et vernie, ou mate et finement grenue.
			var matt := density > 0.62
			skin["dry_roughness"] = lerpf(0.74, 0.64, gloss) if matt else lerpf(0.35, 0.21, gloss)
			skin["cuticle_grain"] = lerpf(0.10, 0.22, depth) if matt else 0.02
			skin["hatch"] = 0.5 if matt else 1.0
			skin["plate_mark"] = maxi(MOTIFS.find(str(hide.get("motif", ""))), 0)
		"leather":
			skin["fold_across"] = lerpf(1.6, 3.6, density)
	skin["mark_level"] = 0.50
	skin["belly_level"] = 0.27
	skin["belly_soft"] = 0.13
	look["skin"] = skin
	_wear(look, hide)
	if cover == "banded":
		skin["color_belly"] = BARE_BELLY.lerp(skin["color_belly"], BELLY_OF_COAT)
	if cover == "cuticle":
		# Le motif reste dans le ton du fond.
		var ground: Color = skin["color_base"]
		# Une cuticule est sombre à moyenne : une robe claire y ferait de la porcelaine.
		if ground.v > CUTICLE_BRIGHTEST:
			ground = Color.from_hsv(ground.h, minf(ground.s * 1.35 + 0.08, 0.8), CUTICLE_BRIGHTEST)
			skin["color_base"] = ground
		# Le liseré reste dans le ton du fond, à peine teinté par l'accent.
		skin["color_cuff"] = ground.lightened(0.14).lerp(skin["color_mark"], 0.10)
		skin["color_mark"] = ground.darkened(0.5) if ground.v > 0.3 else ground.lightened(0.16)
		skin["color_belly"] = ground.lerp(skin["color_belly"], 0.25)
	if cover == "slick" or str(species.get("habitat", "")) == "amphibious":
		# Peau d'amphibien : la limite entre dos et ventre est haute et franche.
		skin["belly_level"] = 0.46
		skin["belly_soft"] = 0.08
	if cover == "down":
		# Entre flanc et ventre, un poil passe d'une teinte à l'autre sans ligne.
		skin["belly_level"] = 0.31
		skin["belly_soft"] = 0.21
		var base: Color = skin["color_base"]
		var accent: Color = skin["color_mark"]
		look["down"] = 1
		# Ras au chaud, long au froid ; `LivingSkin` le borne à 90 mm.
		look["down_length"] = lerpf(0.028, 0.056, density) * size
		look["grizzle"] = lerpf(0.0, 0.08, density)
		# De la teinte de la peau : là où le poil se raréfie, sa limite ne se voit pas.
		look["down_root"] = base
		look["down_tip"] = base.lerp(accent, 0.15).lightened(lerpf(0.08, 0.2, density))
	return look


## La robe d'une espèce, telle que la donne `hide` : à peine plus saturée, sans zone vive. `dyed`,
## qui relève les teintes pour les chasseurs de la rive, n'est pas pour elle.
static func _wear(look: Dictionary, hide: Dictionary) -> void:
	var base := _coat(hide["base"], 1.0)
	var accent := _coat(hide["accent"], 0.55)
	var belly := (
		_coat(hide["belly"], 1.0) if hide.has("belly") else base.lerp(Color(0.74, 0.66, 0.52), 0.5)
	)
	var skin: Dictionary = look["skin"]
	skin["color_base"] = base
	skin["color_mark"] = accent
	skin["color_edge"] = base.darkened(0.6)
	skin["color_belly"] = belly
	skin["back_shade"] = float(hide.get("back_pm", 0)) / 1000.0
	skin["flush_zone"] = 0.0
	if int(hide.get("vivid", 0)) == 2:
		# La touche vive d'une bête à plumes : le bec et la face nue, jamais le duvet.
		skin["mask_color"] = _coat(hide["throat"], 0.6)
		skin["face_mask"] = 0.9
	elif int(hide.get("vivid", 0)) > 0:
		# Celle d'une peau nue ou à écailles : la gorge.
		skin["color_flush"] = _coat(hide["throat"], 0.6)
		skin["flush_zone"] = 0.85
		skin["flush_for"] = base
	# Le sang du shader rougit plis et membres : ramené vers le fond, le sable reste sable.
	skin["blood"] = base.lerp(Color(0.55, 0.32, 0.28), 0.35)
	look["pattern"] = {
		"feed": float(hide["feed_ppm"]) / 1e6,
		"kill": float(hide["kill_ppm"]) / 1e6,
		"axis": float(hide["axis_pm"]) / 1e3,
		"steps": 3000,
		"seed": int(hide["seed"]),
		"marks": int(hide.get("marks", 0)),
	}
	var veil: Dictionary = look["veil"]
	veil["root_color"] = base.darkened(0.6)
	veil["edge_color"] = accent
	veil["mark_color"] = base.darkened(0.8)
	veil["blood"] = accent.lerp(Color(0.9, 0.8, 0.6), 0.4)
	veil["ocelli"] = 0.0
	# Pas de visage fabriqué au bout d'un mât : il donnait la même tête à toutes.
	look["mast_face"] = false


## Une couleur de `hide` ([r, g, b]) : 15 % de saturation en plus au mieux, `top` au plus.
static func _coat(rgb: Array, top: float) -> Color:
	var c := Color8(int(rgb[0]), int(rgb[1]), int(rgb[2]))
	return Color.from_hsv(c.h, minf(c.s * 1.15, top), c.v)


static func _part(hide: Dictionary, key: String) -> float:
	return clampf(float(hide.get(key, 500)) / 1000.0, 0.0, 1.0)


## L'œil que `hide` donne (`robe.rs`) : brun, ambre, jaune ou noir, et sa pupille. Une fiche d'avant ne
## le dit pas : brun, pupille ronde.
static func _iris(hide: Dictionary) -> Dictionary:
	var told: Array = hide.get("iris", [84, 54, 28])
	var inner := Color8(int(told[0]), int(told[1]), int(told[2]))
	return {
		"iris_inner": inner,
		# Le bord de l'iris fonce sans s'éteindre : noir, il ferait un second cerne.
		"iris_outer": inner.darkened(0.55),
		"sclera": Color(0.04, 0.03, 0.025),
		"pupil": Vector2(hide.get("pupil_wide_pm", 340), hide.get("pupil_high_pm", 340)) / 1000.0,
		"iris_size": float(hide.get("iris_pm", 960)) / 1000.0,
	}
