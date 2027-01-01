extends RefCounted
## Tree and shrub species of the first three biomes (spec 019): table, meshes, materials.
##
## Contract used by the forest:
##   of_biome(biome) -> [{id, share, shrub, tall: Vector2, gap, trunk, ports: Array[String]}]
##       biome: "taiga", "temperate", "maquis". `share` sums to 1 among the trees of a biome, and to 1
##       among its shrubs (trees and shrubs have their own densities).
##       tall: height range of the adult trees (m); gap: least distance to a neighbour (m);
##       trunk: radius at 1 m high (m), for the obstacle. `ports[variant]`: "forest" (bare trunk,
##       high crown), "edge" (low branches: edge of the wood or alone), "young", "dead" (standing).
##   variants(id), skins(id) -> [wood, leaves].
##   mesh(id, variant, rank, rng_seed := 0): the game seed changes the shape of every variant, never
##       its species, its port or the number of variants. Same seed = same mesh; ranks 0 and 1 of one
##       (id, variant, seed) are the same tree. Rank 0 under 20 m, rank 1 from 20 to 82 m.
## Meshes are at real size, in metres, foot on y = 0 (roots go below): scale an instance by 0.85 to
## 1.15 only. The young variant is already small.
## Surface 0 wood, surface 1 leaves (reduced to one point-sized triangle on dead trees).
##
## Textures: the leaf cards use `foliage.gdshader` with the landscape's `plants` and `plant_detail`
## arrays, completed by computed layers (6 spruce, 7 birch, 8 small oval evergreen leaf, 9 pine, made
## by `tools/tree_textures.py`, then 10 beech, 11 oak, 12 evergreen oak, 13 juniper, 14 fern). `plants(base, detail)` returns both completed arrays and dresses every
## leaf material with them. Without a call, `skins` bakes the landscape's own arrays itself (main
## thread only). The materials still need the ground maps: `ground.bind(material)` on each.

const Forms := preload("tree_forms.gd")
const DIR := "res://landscape/trees/"
const BARKS := ["spruce", "scots_low", "scots_high", "birch", "birch_dark", "beech", "oak", "holm", "aleppo", "dead"]
const NEW_LEAVES := ["spruce", "birch", "holm", "pine", "beech", "oak", "ilex", "juniper", "fern"] # layers 6 to 14
const CELLS := [9, 10, 11, 12, 13] # two sprigs and two whole boughs in one layer (tree_forms.gd, `_leaf`)
const BIG := ["forest", "forest", "edge", "young", "dead"]
const SHRUB_PORTS := ["forest", "edge", "young"]

## Order inside a biome: trees, then shrubs.
const BIOMES := {
	"taiga": {"spruce": 0.55, "scots": 0.30, "birch": 0.15, "juniper": 0.35, "bilberry": 0.65},
	"temperate": {"beech": 0.62, "oak": 0.38, "hazel": 0.70, "holly": 0.30},
	"maquis": {"holm_oak": 0.74, "aleppo": 0.26, "lentisk": 0.34, "arbutus": 0.20, "heath": 0.18, "cistus": 0.17, "lavender": 0.11},
}

## Recipe of each species. A key named after a port overrides the others for that port.
## spread: crown radius; first: crown base (share of the height); rise: limb angle, bottom then top
## (radians); card: sprig size (m). bark: layers (main, second). leaf: layer, tint, variation, light
## through the blade. sky: the least its cards face the sky; heart: the least light at the core (both for
## a crown that hides its own foot, which else turns black in the shade).
const SPECIES := {
	"spruce": {
		"tall": 23.0, "range": Vector2(19, 28), "gap": 2.6, "trunk": 0.24, "ports": BIG,
		"shape": "cone", "style": "spray", "spread": 2.3, "first": 0.42, "rise": Vector2(-0.35, 0.6), "rise_power": 1.4,
		"curl": -0.13, "tip_curl": 0.2, "zig": 0.05, "limbs": 95, "whorl": 5, "card": 0.95, "narrow": 0.95, "stubs": 26,
		"limb": 0.30, "wood_shade": 0.26, "sky": 0.45, "heart": 0.48, "sweep": 0.004, "crook": 0.0015, "lean": 0.008, "bare_limb": 0.08,
		"edge": {"tall": 20.0, "first": 0.04, "spread": 3.2, "limbs": 98, "stubs": 0},
		"young": {"tall": 6.0, "first": 0.05, "spread": 1.35, "limbs": 55, "card": 0.6, "trunk": 0.08, "stubs": 0},
		"dead": {"tall": 20.0, "stubs": 45},
		"bark": ["spruce", "spruce"], "moss": 0.7,
		"leaf": [6, Vector3(1.50, 1.62, 1.36), 0.22, 0.5],
	},
	"scots": {
		"tall": 21.0, "range": Vector2(17, 25), "gap": 2.8, "trunk": 0.23, "ports": BIG,
		"shape": "pine", "style": "tuft", "spread": 2.7, "first": 0.64, "rise": Vector2(-0.05, 0.7), "rise_power": 1.6,
		"curl": 0.04, "tip_curl": 0.22, "zig": 0.17, "limbs": 24, "card": 0.66, "puff": 0.4, "per_puff": 9, "twigs": 7, "flat": 0.4, "up": 0.35, "far": 1.35, "sheets": 2,
		"stubs": 11, "sweep": 0.018, "crook": 0.004, "lift": 0.45, "bare_limb": 0.3, "limb": 0.45,
		"edge": {"tall": 16.0, "first": 0.28, "spread": 4.6, "limbs": 24, "zig": 0.26, "crook": 0.012, "sweep": 0.06, "lean": 0.06, "stubs": 5},
		"young": {"tall": 6.5, "first": 0.3, "spread": 1.6, "limbs": 18, "card": 0.55, "puff": 0.3, "per_puff": 9, "far": 0.9, "trunk": 0.08, "stubs": 3},
		"dead": {"tall": 18.0, "limbs": 42, "first": 0.4, "rise": Vector2(-0.3, 0.8), "zig": 0.3},
		"bark": ["scots_low", "scots_high"], "upper": Vector2(0.34, 0.58), "moss": 0.45,
		"leaf": [9, Vector3(1.0, 1.0, 1.0), 0.2, 0.5],
	},
	"birch": {
		"tall": 18.0, "range": Vector2(14, 22), "gap": 2.0, "trunk": 0.15, "ports": BIG,
		"shape": "birch", "style": "hang", "spread": 2.4, "first": 0.52, "rise": Vector2(0.55, 1.15),
		"curl": 0.02, "tip_curl": -0.2, "zig": 0.1, "limbs": 30, "card": 0.8, "narrow": 0.7, "per_puff": 2,
		"sweep": 0.035, "crook": 0.005, "lean": 0.04, "limb": 0.38, "flare": 0.35, "roots": 4, "stubs": 3, "bare_limb": 0.3,
		"edge": {"tall": 14.0, "first": 0.22, "spread": 3.2, "limbs": 36, "sweep": 0.06},
		"young": {"tall": 6.0, "first": 0.25, "spread": 1.3, "limbs": 20, "card": 0.42, "trunk": 0.05},
		"dead": {"tall": 13.0, "limbs": 24},
		"bark": ["birch", "birch_dark"], "dark_foot": 1.7, "moss": 0.3,
		"leaf": [7, Vector3(0.92, 0.95, 0.9), 0.3, 0.8],
	},
	"beech": {
		"tall": 24.0, "range": Vector2(20, 29), "gap": 3.6, "trunk": 0.31, "ports": BIG,
		"shape": "dome", "style": "layer", "spread": 5.0, "first": 0.46, "rise": Vector2(0.3, 1.2),
		"curl": -0.03, "tip_curl": -0.1, "zig": 0.1, "limbs": 30, "card": 1.0, "per_puff": 5, "far": 2.3, "limb": 0.4, "flare": 0.3,
		"roots": 7, "stout": 0.55, "sweep": 0.01, "crook": 0.003, "flute": 0.05, "fork": 0.56, "leaders": 3, "open": 0.5, "bare_limb": 0.3,
		"edge": {"tall": 19.0, "first": 0.16, "spread": 6.4, "limbs": 40, "trunk": 0.42, "rise": Vector2(0.15, 1.15), "bare_limb": 0.1, "fork": 0.36, "per_puff": 4},
		"young": {"tall": 7.0, "first": 0.18, "spread": 2.2, "limbs": 20, "card": 0.7, "per_puff": 3, "far": 1.3, "trunk": 0.07, "fork": 0.0},
		"dead": {"tall": 20.0},
		"bark": ["beech", "beech"], "moss": 0.55,
		"leaf": [10, Vector3(1.05, 1.1, 0.8), 0.25, 1.2],
	},
	"oak": {
		"tall": 21.0, "range": Vector2(17, 26), "gap": 4.0, "trunk": 0.36, "ports": BIG,
		"shape": "dome", "style": "clump", "spread": 5.2, "first": 0.42, "rise": Vector2(0.2, 1.15),
		"curl": 0.02, "tip_curl": 0.12, "zig": 0.42, "limbs": 24, "card": 1.1, "puff": 0.8, "per_puff": 14, "twigs": 5, "flat": 0.6, "far": 2.4,
		"limb": 0.55, "flare": 0.38, "roots": 6, "stout": 0.7, "sweep": 0.012, "crook": 0.007, "fork": 0.52, "leaders": 3, "open": 0.5, "bare_limb": 0.3, "stubs": 3,
		"edge": {"tall": 16.0, "first": 0.2, "spread": 6.8, "limbs": 26, "trunk": 0.52, "rise": Vector2(0.1, 1.1), "bare_limb": 0.1, "fork": 0.36},
		"young": {"tall": 6.5, "first": 0.25, "spread": 2.1, "limbs": 14, "card": 0.65, "puff": 0.5, "per_puff": 7, "far": 1.3, "trunk": 0.07, "fork": 0.0},
		"dead": {"tall": 17.0, "limbs": 33},
		"bark": ["oak", "oak"], "moss": 0.8,
		"leaf": [11, Vector3(1.0, 1.05, 0.9), 0.4, 1.0],
	},
	"holm_oak": {
		"tall": 6.2, "range": Vector2(4, 8), "gap": 3.2, "trunk": 0.19, "ports": BIG,
		"shape": "ball", "style": "clump", "spread": 3.3, "first": 0.24, "rise": Vector2(-0.05, 1.25),
		"curl": 0.03, "tip_curl": 0.06, "zig": 0.3, "limbs": 34, "card": 0.75, "puff": 0.5, "per_puff": 10, "twigs": 5, "flat": 0.6, "up": 0.2, "far": 1.45, "sheets": 2,
		"limb": 0.45, "sweep": 0.05, "crook": 0.012, "lean": 0.09, "fork": 0.42, "leaders": 3, "open": 0.5, "bare_limb": 0.45, "lift": 0.25, "roots": 4,
		"edge": {"tall": 5.4, "first": 0.12, "spread": 3.6, "stems": 3, "limbs": 36, "fork": 0.0},
		"young": {"tall": 3.2, "first": 0.12, "spread": 1.6, "limbs": 18, "card": 0.55, "puff": 0.32, "per_puff": 7, "far": 0.9, "trunk": 0.06, "fork": 0.0},
		"dead": {"tall": 5.5},
		"bark": ["holm", "holm"], "moss": 0.15,
		"leaf": [12, Vector3(0.80, 0.84, 0.68), 0.2, 0.4],
	},
	"aleppo": {
		"tall": 8.2, "range": Vector2(6, 10), "gap": 3.6, "trunk": 0.16, "ports": BIG,
		"shape": "cloud", "style": "cloud", "spread": 2.8, "first": 0.4, "rise": Vector2(0.1, 0.95),
		"curl": 0.05, "tip_curl": 0.2, "zig": 0.24, "limbs": 18, "card": 0.62, "puff": 0.42, "per_puff": 14, "twigs": 6, "far": 1.15, "sheets": 3, "flat": 0.45, "up": 0.4,
		"limb": 0.45, "sweep": 0.11, "crook": 0.012, "lean": 0.12, "stubs": 4, "lift": 0.5, "bare_limb": 0.45, "fork": 0.5, "leaders": 2, "open": 0.45,
		"edge": {"tall": 7.0, "first": 0.14, "spread": 3.2, "limbs": 21, "lean": 0.16, "stubs": 2},
		"young": {"tall": 3.8, "first": 0.12, "spread": 1.4, "limbs": 14, "card": 0.5, "puff": 0.35, "per_puff": 11, "far": 0.85, "trunk": 0.06, "sweep": 0.04, "fork": 0.0},
		"dead": {"tall": 7.5, "limbs": 24},
		"bark": ["aleppo", "aleppo"], "moss": 0.05,
		"leaf": [9, Vector3(1.5, 1.42, 0.85), 0.18, 0.65],
	},
	"juniper": {
		"shrub": true, "form": "ball", "tall": 2.1, "range": Vector2(1.0, 2.6), "gap": 1.2, "trunk": 0.03, "ports": SHRUB_PORTS,
		"spread": 0.75, "lobes": 6, "card": 0.42, "spiky": 0.85, "up": 1.2, "cards": 420,
		"edge": {"tall": 1.25, "spread": 1.15, "up": 0.8}, "young": {"tall": 0.65, "spread": 0.55, "up": 0.5, "card": 0.27, "cards": 240},
		"bark": ["holm", "holm"], "moss": 0.2, "leaf": [13, Vector3(0.52, 0.62, 0.56), 0.22, 0.25],
	},
	"bilberry": {
		"shrub": true, "tall": 0.45, "range": Vector2(0.3, 0.6), "gap": 0.7, "trunk": 0.012, "ports": SHRUB_PORTS,
		"spread": 0.6, "stems": 18, "per_stem": 16, "card": 0.19, "up": 0.6,
		"edge": {"spread": 0.85}, "young": {"tall": 0.28, "spread": 0.35, "stems": 10},
		"bark": ["holm", "holm"], "moss": 0.2, "leaf": [7, Vector3(0.62, 0.78, 0.6), 0.4, 0.6],
	},
	"hazel": {
		"shrub": true, "tall": 3.4, "range": Vector2(2.2, 4.5), "gap": 1.8, "trunk": 0.045, "ports": SHRUB_PORTS,
		"spread": 1.9, "stems": 9, "per_stem": 30, "card": 0.68, "up": 0.15,
		"edge": {"spread": 2.3}, "young": {"tall": 1.4, "spread": 0.8, "per_stem": 12, "card": 0.45},
		"bark": ["beech", "beech"], "moss": 0.5, "leaf": [10, Vector3(1.0, 1.08, 0.8), 0.3, 1.2],
	},
	"holly": {
		"shrub": true, "tall": 2.6, "range": Vector2(1.6, 4.0), "gap": 1.6, "trunk": 0.05, "ports": SHRUB_PORTS,
		"spread": 1.0, "stems": 11, "per_stem": 28, "card": 0.55, "up": 0.7,
		"edge": {"spread": 1.3}, "young": {"tall": 1.1, "spread": 0.5, "per_stem": 12, "card": 0.36},
		"bark": ["beech", "beech"], "moss": 0.4, "leaf": [12, Vector3(0.55, 0.85, 0.6), 0.2, 0.3],
	},
	"lentisk": {
		"shrub": true, "form": "ball", "tall": 1.9, "range": Vector2(1.2, 2.6), "gap": 1.6, "trunk": 0.035, "ports": SHRUB_PORTS,
		"spread": 1.5, "lobes": 5, "card": 0.58, "narrow": 1.25, "spiky": 0.4, "up": 0.35,
		"edge": {"tall": 1.6, "spread": 1.65}, "young": {"tall": 0.95, "spread": 0.8, "card": 0.34, "cards": 220},
		"bark": ["holm", "holm"], "moss": 0.1, "leaf": [8, Vector3(0.80, 0.90, 0.40), 0.25, 0.5],
	},
	"arbutus": {
		"shrub": true, "form": "ball", "tall": 2.9, "range": Vector2(1.8, 3.6), "gap": 1.8, "trunk": 0.05, "ports": SHRUB_PORTS,
		"spread": 1.6, "lobes": 6, "card": 0.66, "spiky": 0.5, "up": 0.6,
		"edge": {"tall": 2.4, "spread": 1.7}, "young": {"tall": 1.4, "spread": 0.9, "card": 0.42, "cards": 220},
		"bark": ["holm", "holm"], "moss": 0.0, "leaf": [10, Vector3(0.80, 0.76, 0.52), 0.2, 0.55],
	},
	"heath": {
		"shrub": true, "form": "ball", "tall": 2.4, "range": Vector2(1.5, 3.0), "gap": 1.5, "trunk": 0.03, "ports": SHRUB_PORTS,
		"spread": 1.25, "lobes": 6, "card": 0.62, "spiky": 0.85, "up": 1.5,
		"edge": {"tall": 2.0, "spread": 1.4}, "young": {"tall": 1.1, "spread": 0.7, "card": 0.4, "cards": 220},
		"bark": ["holm", "holm"], "moss": 0.0, "leaf": [3, Vector3(1.75, 1.6, 0.8), 0.25, 0.7],
	},
	"cistus": {
		"shrub": true, "form": "ball", "tall": 0.95, "range": Vector2(0.6, 1.2), "gap": 1.0, "trunk": 0.015, "ports": SHRUB_PORTS,
		"spread": 0.8, "lobes": 4, "card": 0.31, "narrow": 1.25, "spiky": 0.5, "up": 0.6,
		"edge": {"tall": 0.8, "spread": 0.95}, "young": {"tall": 0.5, "spread": 0.45, "card": 0.19, "cards": 200},
		"bark": ["holm", "holm"], "moss": 0.0, "leaf": [8, Vector3(1.95, 1.42, 1.55), 0.2, 0.25],
	},
	"lavender": {
		"shrub": true, "form": "ball", "tall": 0.6, "range": Vector2(0.4, 0.8), "gap": 0.8, "trunk": 0.01, "ports": SHRUB_PORTS,
		"spread": 0.55, "lobes": 4, "card": 0.27, "spiky": 0.9, "up": 1.3,
		"edge": {"tall": 0.5, "spread": 0.65}, "young": {"tall": 0.35, "spread": 0.35, "card": 0.18, "cards": 200},
		"bark": ["holm", "holm"], "moss": 0.0, "leaf": [3, Vector3(2.3, 2.15, 3.1), 0.15, 0.25],
	},
}

static var _bark: Array = []
static var _plants: Array[Texture2DArray] = []
static var _skins := {}


static func of_biome(biome: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var list: Dictionary = BIOMES.get(biome, {})
	for id: String in list:
		var s: Dictionary = SPECIES[id]
		out.append({"id": id, "share": list[id], "shrub": s.get("shrub", false), "tall": s.range,
				"gap": s.gap, "trunk": s.trunk, "ports": s.ports.duplicate()})
	return out


static func variants(id: String) -> int:
	return SPECIES[id].ports.size()


## Rank 0 under 20 m, rank 1 from 20 to 82 m and for shadows.
## `kept`: receives the arrays of the two surfaces, for who needs them again: reading them back stalls the card.
static func mesh(id: String, variant: int, rank: int, rng_seed := 0, kept: Array = []) -> ArrayMesh:
	var s: Dictionary = SPECIES[id]
	var v := posmod(variant, s.ports.size())
	var layer: int = s.leaf[0]
	if layer in CELLS and not s.has("cells"):
		s = s.duplicate()
		s.cells = true
	return Forms.grow(s, s.ports[v], id.hash() % 100000 + 101 * v + 1000003 * rng_seed, clampi(rank, 0, 1), kept)


static func skins(id: String) -> Array[ShaderMaterial]:
	if not _skins.has(id):
		if _plants.is_empty():
			plants()
		if _bark.is_empty():
			_bark = [_array("bark", BARKS, "c"), _array("bark", BARKS, "n")]
		var s: Dictionary = SPECIES[id]
		var shrub: bool = s.get("shrub", false)
		var sway := 0.8 if shrub else 0.3
		var wood := ShaderMaterial.new()
		wood.shader = load(DIR + "bark.gdshader")
		wood.set_shader_parameter("bark_color", _bark[0])
		wood.set_shader_parameter("bark_normal", _bark[1])
		wood.set_shader_parameter("layer_main", float(BARKS.find(s.bark[0])))
		wood.set_shader_parameter("layer_second", float(BARKS.find(s.bark[1])))
		wood.set_shader_parameter("layer_dead", float(BARKS.find("dead")))
		wood.set_shader_parameter("moss", s.moss)
		wood.set_shader_parameter("sway", sway)
		var leaf := ShaderMaterial.new()
		leaf.shader = load("res://landscape/shaders/foliage.gdshader")
		leaf.set_shader_parameter("layer", float(s.leaf[0]))
		leaf.set_shader_parameter("tint", s.leaf[1])
		leaf.set_shader_parameter("variation", s.leaf[2])
		leaf.set_shader_parameter("translucency", s.leaf[3])
		leaf.set_shader_parameter("sway", sway)
		if not shrub or s.leaf[0] in CELLS:
			# Neighbour cards stay close in tone: a bunch is read, not its cards.
			leaf.set_shader_parameter("tone_span", Vector2(0.92, 1.08))
			leaf.set_shader_parameter("mip_gain", 0.08)
			leaf.set_shader_parameter("edge_fade", Vector2(0.10, 0.36) if s.leaf[0] in CELLS else Vector2(0.06, 0.24))
		leaf.set_shader_parameter("reach", Vector2(1e5, 2e5))
		leaf.set_shader_parameter("plants", _plants[0])
		leaf.set_shader_parameter("plant_detail", _plants[1])
		var pair: Array[ShaderMaterial] = [wood, leaf]
		_skins[id] = pair
	return _skins[id]


## Completes the landscape's leaf arrays with the computed sprigs (main thread).
static func plants(base: Texture2DArray = null, detail: Texture2DArray = null) -> Array[Texture2DArray]:
	if base == null or detail == null:
		var bake: RefCounted = load("res://landscape/gpu_bake.gd").new()
		var own: Array[Texture2DArray] = bake.texture_arrays(16, 6, 1024, "leaf", [0, 1, 2, 3, 4, 5])
		base = own[0]
		detail = own[1]
	_plants = [_extend(base, "c"), _extend(detail, "d")]
	for pair: Array in _skins.values():
		pair[1].set_shader_parameter("plants", _plants[0])
		pair[1].set_shader_parameter("plant_detail", _plants[1])
	return _plants


static func _extend(source: Texture2DArray, part: String) -> Texture2DArray:
	var images: Array[Image] = []
	for i in mini(source.get_layers(), 6):
		images.append(source.get_layer_data(i))
	for title: String in NEW_LEAVES:
		var image := _image("leaf_%s_%s" % [title, part], images[0].get_width())
		image.generate_mipmaps()
		images.append(image)
	var out := Texture2DArray.new()
	out.create_from_images(images)
	return out


static func _array(prefix: String, names: Array, part: String) -> Texture2DArray:
	var images: Array[Image] = []
	for title: String in names:
		var image := _image("%s_%s_%s" % [prefix, title, part], 0)
		image.generate_mipmaps()
		images.append(image)
	var out := Texture2DArray.new()
	out.create_from_images(images)
	return out


static func _image(title: String, size: int) -> Image:
	var image := Image.new()
	var path := DIR + "textures/%s.webp" % title
	if image.load_webp_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
		push_error("trees: cannot read " + path)
		image = Image.create_empty(maxi(size, 4), maxi(size, 4), false, Image.FORMAT_RGBA8)
	image.convert(Image.FORMAT_RGBA8)
	if size > 0 and image.get_width() != size:
		image.resize(size, size, Image.INTERPOLATE_LANCZOS)
	return image
