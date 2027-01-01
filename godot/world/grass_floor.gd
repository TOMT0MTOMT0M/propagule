extends RefCounted
## Deux variantes FAUSSES de l'herbe triée, pour la mesure seulement (spec 029, étape 3) : jamais en jeu.
## Elles disent, avant de la coder, ce que rendrait une touffe dont les valeurs viendraient toutes du noyau.
##
## - `--grass-cook=floor` : aucune carte du sol ni aucun bruit au sommet. Hauteur, pente, vigueur et taille viennent
##   de l'atlas, donc mêmes brins aux mêmes places ; sécheresse, teinte, plaques et terre sont des constantes.
## - `--grass-cook=floor-maps` : les cartes sont lues comme en jeu, chaque bruit vaut 0,5.
##
## Dans les deux, une touffe de la liste est une touffe qui pousse : le noyau a décidé.

const MODES: Array[String] = ["floor", "floor-maps"]

const BLOCK_FROM := "		vec4 open_a;\n"
const BLOCK_TO := "		vigor = tuft.vigor;\n"
const BLOCK := """		open_spot = o.xz;
		cover = 2.0;
		high = cook_row.g;
		vigor = floor(cook_row.b / 4096.0) * 0.001 + 0.35 * rnd.z;
		slope = vec2(floor(cook_row.a / 4096.0), mod(cook_row.a, 4096.0)) * 0.001 - 2.0;
		open_lawn = vec4(0.7, mod(cook_row.b, 4096.0) * 0.001, 0.5, 0.3);
		tuft = OpenTuft(2.0, high, slope, vigor, open_lawn.y, 0.45, 0.5, 0.5, vec3(0.16, 0.12, 0.07));
"""

const FLOOR := [
	["bool cook_tuft(int n, inout vec3 o, out mat3 turn, out vec4 rnd) {", "bool cook_tuft(int n, inout vec3 o, out mat3 turn, out vec4 rnd, out vec4 row) {"],
	["	int rank = int(texelFetch(cook_atlas,", "	row = texelFetch(cook_atlas,"],
	["cell / cook_grid.y), 0).r);", "cell / cook_grid.y), 0);\n	int rank = int(row.r);"],
	["	bool cook_none = !cook_tuft(INSTANCE_ID, o, turn, rnd);", "	vec4 cook_row;\n	bool cook_none = !cook_tuft(INSTANCE_ID, o, turn, rnd, cook_row);"],
]

## La touffe garde tout son calcul, sauf les bruits : `if` que le compilateur ne peut pas trancher.
const MAPS := [
	["	if (rnd.x > tuft.cover) {", "	if (tuft.cover < -1.0) {"],
	["		cover = tuft.cover;", "		cover = tuft.cover + 2.0;"],
]

## Le noyau du mode `floor` : une case d'atlas porte aussi hauteur, vigueur et taille, pente (deux nombres de douze
## bits par flottant, au millième).
const EVALUATE := [
	["//# body\n", "layout(set = 0, binding = 20, std430) restrict writeonly buffer Rows { vec4 rows[]; };\n//# body\n"],
	[
		"	kept[j * push.cap + i] =",
		"""	if (grows) {
		vec2 at = job.xy + tuft.xy;
		vec4 a;
		vec4 b;
		vec4 shore;
		float tall = open_tuft_maps(at, a, b, shore).y;
		float vigor = 0.42 + 0.75 * max(a.y, 0.0) + 0.9 * (b.w - 0.4);
		vec4 two = clamp(round(vec4(vigor, tall, b.xy + 2.0) * 1000.0), 0.0, 4095.0);
		rows[j * push.cap + i] = vec4(float(i), a.x, two.x * 4096.0 + two.y, two.z * 4096.0 + two.w);
	}
	kept[j * push.cap + i] ="""
	],
]
const PACK := [
	["r32f", "rgba32f"],
	["void main() {", "layout(set = 0, binding = 4, std430) restrict readonly buffer Rows { vec4 rows[]; };\nvoid main() {"],
	["vec4(float(i))", "rows[j * push.cap + i]"],
]


static func shader(shader_: Shader, mode: String) -> void:
	var code := shader_.code
	if mode == "floor":
		var from := code.find(BLOCK_FROM)
		var to := code.find(BLOCK_TO, from)
		if from < 0 or to < 0:
			push_error("GRASS-FLOOR: vertex() has changed")
			return
		code = code.left(from) + BLOCK + code.substr(to + BLOCK_TO.length())
		code = text(code, FLOOR)
	else:
		code = text(code, MAPS)
		var opening := "float open_noise(vec2 at, vec2 pace, vec2 shift, float span) {\n"
		code = text(code, [[opening, opening + "	return 0.5;\n"]])
	shader_.code = code


static func text(code: String, changes: Array) -> String:
	for change: Array in changes:
		if code.count(change[0]) != 1:
			push_error("GRASS-FLOOR: %d times: %s" % [code.count(change[0]), change[0]])
		code = code.replace(change[0], change[1])
	return code
