extends RefCounted
## Fabrique au chargement la variante « monde continu » d'un shader du paysage, à partir de son
## code tel qu'il est : aucun shader existant n'est copié ni modifié (spec 020, règle 1).
##
## Trois opérations, dans l'ordre :
## 1. les inclusions sont dépliées, une seule fois chacune ;
## 2. toute fonction définie dans le fichier de remplacement prend la place de celle du même nom ;
## 3. chaque appel de bruit posé sur une position devient `open_noise`, qui se répète exactement
##    tous les 1 536 m : décaler l'origine d'un pas de recentrage ne change donc aucun motif.
##
## Pour le sol, une quatrième, avant les autres : ce qui ne change jamais dans ce monde devient une
## constante (`SETTLED`, `OPEN_DRY`), et le compilateur retire ce qui en dépend.
##
## Ce qui ne se laisse pas réécrire est rendu dans `faults`, une erreur par cas : un changement de
## forme du shader d'origine ne passe pas inaperçu.

## Lectures des cartes du terrain : `map_uv` range la couche dans la partie entière.
const READS := {
	"textureLod(map_a,": "open_lod_a(",
	"textureLod(map_b,": "open_lod_b(",
	"texture(map_a,": "open_tex_a(",
	"texture(map_b,": "open_tex_b(",
}
const DROPPED: Array[String] = ["map_a", "map_b"]
## Échelles des matières ramenées à un nombre entier de motifs par pas de recentrage :
## [fonction ou vide pour tout le code, texte, remplacement].
const TUNED := [
	# Maille des hexagones : 7/6 au lieu de 2/√3, un écart de 1 %.
	["", "0.57735027", "0.58333333"],
	["", "1.15470054", "1.16666667"],
	["", "0.8660254", "0.85714286"],
	["far_pair", "0.37", "0.375"],
	["far_pair", "hex_place(", "open_far_place("],
	# Taches lues dans `dice` : 41 et 129 tours du volume de 32 cases par pas de recentrage.
	["fragment", "roll(world * 0.85 ", "roll(world * 0.854166667 "],
	["fragment", "roll(world * 2.7)", "roll(world * 2.6875)"],
	["fragment", "* 0.62", "* 0.625"],
	["fragment", "vec2(0.342, 0.940), vec2(-0.940, 0.342)", "OPEN_SKEW_X, OPEN_SKEW_Y"],
	["fragment", "at.xz * 5.3", "at.xz * 5.302083333"],
	# L'effacement des ombres de nuages au loin se compte depuis l'œil, non depuis l'origine.
	["cloud_sun", "length(at.xz)", "length(at.xz - open_eye)"],
]
## Pour l'herbe : gouttes de rosée et bord de la neige, au tour près (41 et 37 radians par mètre).
const GRASS_TUNED := [
	# À l'image d'un recentrage, le calcul de l'image précédente (vecteurs de mouvement) pose la touffe
	# un pas plus loin, hors des cartes : le pied est lu dans la fenêtre d'aujourd'hui, le brin rendu là
	# où il était. Sans cela tout le pré bave pendant cinq images.
	[
		"vertex",
		"vec3 o = MODEL_MATRIX[3].xyz;",
		(
			"vec3 o = MODEL_MATRIX[3].xyz;\n"
			+ "	vec3 open_fold = vec3(round((o.xz - open_eye) / OPEN_STEP) * OPEN_STEP, 0.0).xzy;\n"
			+ "	o -= open_fold;"
		)
	],
	["vertex", "(VERTEX - o)", "(VERTEX - open_fold - o)"],
	["vertex", "o - vec3(0.0, 500.0, 0.0)", "o + open_fold - vec3(0.0, 500.0, 0.0)"],
	["vertex", "world = VERTEX;", "world = VERTEX;\n		VERTEX += open_fold;"],
	# La houle du vent se compte dans le monde : elle ne se répète pas tous les 1 536 m.
	["vertex", "wind_at(o.xz, ", "wind_at(o.xz + open_home, "],
	["cloud_sun", "length(at.xz)", "length(at.xz - open_eye)"],
	["fragment", "floor(world.xz * 40.0)", "mod(floor(world.xz * 40.0), 61440.0)"],
	["fragment", "world.x * 41.0 + world.z * 37.0", "world.x * 41.000239 + world.z * 36.999616"],
]
const NOISES: Array[String] = ["tone_noise", "wx_grain"]
## Réglages du sol qu'aucun lieu du monde ouvert ne change, figés à la valeur que le shader leur donne :
## le sol lointain de la rive, la carte de teintes cuites, cendre, givre, bancs, litière d'un autre lieu.
## Un `if` sur un uniforme éteint se paie quand même (0,77 ms pour la croûte de sel, 23/12). Jamais ici
## un réglage du joueur : `hex_tiling`, `ground_relief`, `rich_ground`, `trace_relief`.
const SETTLED: Array[String] = [
	"far_ground", "tone_baked", "site_ash", "site_frost", "site_band", "litter_layer"
]
## Les mêmes, vus de `place.gd` : un lieu qui en voudrait un ne passe pas inaperçu.
const PLAIN := {"ash": 0.0, "frost": 0.0, "band": Vector3.ONE, "ground_kit": {}}
## La variante sèche fige aussi la pluie, les flaques et la neige à zéro.
const OPEN_DRY: Array[String] = [
	"wx_wetness", "wx_rain", "wx_puddle", "wx_snow", "wx_snow_depth"
]
## Types d'uniforme que le tampon d'un noyau sait porter, et leur alignement (std430, octets).
const ALIGNED := {"float": 4, "int": 4, "vec2": 8, "vec3": 16, "vec4": 16}
const Place := preload("res://landscape/place.gd")

var faults := PackedStringArray()

var _seen := {}


## Le shader `path`, corrigé par les fonctions de `patch` (deux chemins `res://`). `dry` : la variante sans
## pluie, flaques ni neige ; elle ne réagit à aucun temps. L'autre les suit toutes.
func build(path: String, patch: String, dry := is_dry()) -> Shader:
	faults.clear()
	_seen.clear()
	for key: String in PLAIN:
		if Place.get_value(key) != PLAIN[key]:
			faults.append("the place wants its own '%s', left out of the open ground" % key)
	var settled := SETTLED + OPEN_DRY if dry else SETTLED
	return _shader(_make(path, FileAccess.get_file_as_string(patch), TUNED, settled))


## Le sol du monde ouvert suit le temps qu'il fait, sauf devant un pont qui ne le dit pas, avec `--rain=off`,
## ou sous un temps d'essai sec (`--weather=sec`).
static func is_dry() -> bool:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--weather="):
			return argument == "--weather=sec"
	return "--rain=off" in OS.get_cmdline_user_args() or not ClassDB.class_has_method(&"WorldGround", &"weather")


## L'herbe : les fonctions communes de `patch`, sans ce qui est propre au maillage du sol, et `ours`.
## `cooked` : la variante qui lit ses touffes dans les listes de `grass_cook.gd`.
func build_grass(path: String, patch: String, ours: String, cooked := false) -> Shader:
	var code := _grass_code(path, patch, ours)
	if cooked:
		code = code.replace("#define OPEN_WORLD\n", "#define OPEN_WORLD\n#define GRASS_COOKED\n")
		# Le nœud ne tourne plus rien : le tour d'une touffe vient de la liste (`turn`, dans `vertex()`).
		code = code.replace("mat3(MODEL_MATRIX)", "turn")
	return _shader(code)


## Le même texte, pour un noyau de calcul : ce qui, dans une touffe, ne tient qu'à elle (`open_tuft_maps` et
## `open_tuft`), avec tout ce que ces deux-là et `main` appellent, tiré du shader tel que `build_grass` le
## rend. Un seul texte pour le brin et pour le noyau : rien n'est réécrit, sauf la déclaration des uniformes.
##
## `main` : le reste du noyau (tampons, `void main()`) ; il écrit lui-même les uniformes `given`, qui
## deviennent des variables. `first` : première liaison (`binding`) libre du groupe 0. Rend :
## - `code` : le noyau entier, sans `#version` ni taille de groupe si `main` ne les a pas ;
## - `textures` : à lier dans l'ordre depuis `first`, [nom, filtrée, répétée] ;
## - `uniforms` : les autres uniformes, [nom, type, nombre (0 : pas un tableau)], dans le tampon qui suit
##   (`pack`).
## `roots` : les fonctions du shader dont le noyau part. `copies` : [fonction, {mot: autre mot}], des doubles
## retouchés d'une fonction du shader, posés dans `main` à `//# copies` : le tri y prend le bruit par son majorant.
## Vide si le texte touche à l'heure, à la météo ou à la place de l'œil : ce qui en dépend ne se cuit pas.
func build_cook(
	path: String,
	patch: String,
	ours: String,
	main: String,
	given: Array[String] = ["reed"],
	first := 0,
	roots: Array[String] = ["open_tuft_maps", "open_tuft"],
	copies := []
) -> Dictionary:
	var code := RegEx.create_from_string("//[^\n]*").sub(_grass_code(path, patch, ours), "", true)
	for copy: Array in copies:
		main = main.replace("//# copies\n", _copied(code, copy[0], copy[1]) + "//# copies\n")
	var body := _reached(code, roots.duplicate(), main)
	for told in RegEx.create_from_string("\\b(TIME|focus|open_eye|wx_\\w+)\\b|#").search_all(body):
		faults.append("'%s' has no place in what is cooked" % told.get_string())
	var text := body + main
	var head := ""
	for found in RegEx.create_from_string("(?ms)^struct (\\w+) \\{.*?^\\};").search_all(code):
		if _says(text, found.get_string(1)):
			head += found.get_string() + "\n"
	for found in RegEx.create_from_string("(?m)^varying (\\w+ (\\w+);)").search_all(code):
		if _says(text, found.get_string(2)):
			head += found.get_string(1) + "\n"
	var constants := ""
	var listed := RegEx.create_from_string("(?m)^const \\w+ (\\w+) = [^;]+;").search_all(code)
	listed.reverse()
	for found in listed:
		if _says(text + constants, found.get_string(1)):
			constants = found.get_string() + "\n" + constants
	var textures: Array[Array] = []
	var values: Array[Array] = []
	var told_as := ""
	var finder := RegEx.create_from_string(
		"(?m)^(global |instance )?uniform (\\w+) (\\w+)(\\[(\\d+)\\])?([^;]*);"
	)
	for found in finder.search_all(code):
		var type := found.get_string(2)
		var name := found.get_string(3)
		if not _says(text, name):
			continue
		if name in given:
			head += "%s %s;\n" % [type, name]
		elif found.get_string(1) != "":
			faults.append("%s'%s' cannot be cooked" % [found.get_string(1), name])
		elif type.begins_with("sampler"):
			var hints := found.get_string(6)
			head += "layout(set = 0, binding = %d) uniform %s %s;\n" % [first + textures.size(), type, name]
			textures.append([name, not hints.contains("filter_nearest"), hints.contains("repeat_enable")])
		elif ALIGNED.has(type):
			told_as += "\t%s %s%s;\n" % [type, name, found.get_string(4)]
			values.append([name, type, int(found.get_string(5))])
		else:
			faults.append("uniform '%s' of type %s cannot be cooked" % [name, type])
	if not values.is_empty():
		head += (
			"layout(set = 0, binding = %d, std430) restrict readonly buffer Told {\n%s};\n"
			% [first + textures.size(), told_as]
		)
	for fault in faults:
		push_error("OPEN SHADER: " + fault)
	if not faults.is_empty():
		return {}
	var cut := main.find("//# body")
	var opening := "" if cut < 0 else main.left(cut)
	return {
		"code": opening + constants + head + body + main.substr(maxi(cut, 0)),
		"textures": textures,
		"uniforms": values,
	}


## Une fonction du shader, chaque mot de `words` changé ; une faute si l'un d'eux n'y est pas.
func _copied(code: String, name: String, words: Dictionary) -> String:
	var place := _find(code, name)
	if place.x < 0:
		faults.append("no function " + name)
		return ""
	var body := code.substr(place.x, place.y - place.x)
	for word: String in words:
		if not body.contains(word):
			faults.append("'%s' is not in %s" % [word, name])
		body = body.replace(word, words[word])
	return body + "\n"


## Les valeurs de `build_cook` en octets, rangées comme le tampon `Told` les attend. `read` : nom -> valeur.
static func pack(values: Array[Array], read: Callable) -> PackedByteArray:
	var out := PackedByteArray()
	for entry: Array in values:
		var align: int = ALIGNED[entry[1]]
		while out.size() % align != 0:
			out.append(0)
		var value: Variant = read.call(entry[0])
		var parts: Array = []
		match entry[1]:
			"vec2":
				parts = [value.x, value.y]
			"vec3":
				parts = [value.x, value.y, value.z]
			"vec4":
				parts = [value.x, value.y, value.z, value.w]
			_:
				parts = Array(value) if entry[2] > 0 else [value]
		var at := out.size()
		out.resize(at + parts.size() * 4)
		for i in parts.size():
			if entry[1] == "int":
				out.encode_s32(at + i * 4, parts[i])
			else:
				out.encode_float(at + i * 4, parts[i])
	# Un tampon vide ou coupé au milieu d'un vecteur est refusé.
	while out.is_empty() or out.size() % 16 != 0:
		out.append(0)
	return out


## Les fonctions `names`, celles qu'elles appellent et celles que `main` appelle, dans l'ordre du texte.
func _reached(code: String, names: Array[String], main: String) -> String:
	var all := _functions(code)
	for name in all:
		if not name in names and _says(main, name + "\\("):
			names.append(name)
	var places: Array[Vector2i] = []
	var i := 0
	while i < names.size():
		var place := _find(code, names[i])
		i += 1
		if place.x < 0:
			faults.append("no function " + names[i - 1])
			continue
		places.append(place)
		var body := code.substr(place.x, place.y - place.x)
		for name in all:
			if not name in names and _says(body, name + "\\("):
				names.append(name)
	places.sort()
	var out := ""
	for place in places:
		out += code.substr(place.x, place.y - place.x) + "\n"
	return out


func _says(text: String, name: String) -> bool:
	return RegEx.create_from_string("\\b%s" % name + ("" if name.ends_with("(") else "\\b")).search(text) != null


func _grass_code(path: String, patch: String, ours: String) -> String:
	faults.clear()
	_seen.clear()
	var common := FileAccess.get_file_as_string(patch).split("//# late")[0]
	common = RegEx.create_from_string("(?m)^instance uniform .*$").sub(common, "", true)
	# `//# vertex` : ce qui a besoin du reste du shader et que `vertex()` appelle.
	var parts := FileAccess.get_file_as_string(ours).split("//# vertex")
	var code := _make(path, common + parts[0] + "\n//# late\n", GRASS_TUNED)
	if parts.size() < 2:
		return code
	var place := _find(code, "vertex")
	return code.left(place.x) + parts[1] + "\n" + code.substr(place.x)


func _make(path: String, ours: String, tuned: Array, settled: Array[String] = []) -> String:
	var code := _unfold(path)
	for name in settled:
		code = _settle(code, name)
	for name: String in _functions(ours):
		code = _without(code, name)
	for name in DROPPED:
		code = _drop_uniform(code, name)
	for entry: Array in tuned:
		code = _tune(code, entry)
	for read: String in READS:
		code = code.replace(read, READS[read])
	for name in NOISES:
		code = _reword(code, name)
	return _insert(code, ours)


func _shader(code: String) -> Shader:
	var shader := Shader.new()
	shader.code = code
	for fault in faults:
		push_error("OPEN SHADER: " + fault)
	return shader


## Le texte du fichier, ses inclusions à leur place, chacune une seule fois.
func _unfold(path: String) -> String:
	if _seen.has(path):
		return ""
	_seen[path] = true
	if not FileAccess.file_exists(path):
		faults.append("missing file " + path)
		return ""
	var out := PackedStringArray()
	for line in FileAccess.get_file_as_string(path).split("\n"):
		if line.begins_with("#include"):
			var wanted := line.get_slice('"', 1)
			if not wanted.begins_with("res://"):
				wanted = path.get_base_dir().path_join(wanted)
			out.append(_unfold(wanted))
		else:
			out.append(line)
	return "\n".join(out)


## Noms des fonctions écrites en début de ligne.
func _functions(code: String) -> PackedStringArray:
	var out := PackedStringArray()
	var finder := RegEx.create_from_string("(?m)^\\w+ (\\w+)\\([^;{]*\\)\\s*\\{")
	for found in finder.search_all(code):
		if not found.get_string(1) in out:
			out.append(found.get_string(1))
	return out


## [début, fin] du texte d'une fonction, `Vector2i(-1, -1)` si elle n'existe pas.
func _find(code: String, name: String) -> Vector2i:
	var finder := RegEx.create_from_string("(?m)^\\w+ %s\\([^;{]*\\)\\s*\\{" % name)
	var found := finder.search(code)
	if found == null:
		return Vector2i(-1, -1)
	return Vector2i(found.get_start(), _closing(code, found.get_end() - 1, "{", "}") + 1)


## Place de la fermante qui répond à l'ouvrante en `at`.
func _closing(code: String, at: int, open: String, close: String) -> int:
	var depth := 0
	var i := at
	while i < code.length():
		var c := code[i]
		if c == open:
			depth += 1
		elif c == close:
			depth -= 1
			if depth == 0:
				return i
		elif c == "/" and code.substr(i, 2) == "//":
			i = code.find("\n", i)
			if i < 0:
				break
		i += 1
	faults.append("unbalanced %s at %d" % [open, at])
	return code.length() - 1


func _without(code: String, name: String) -> String:
	var place := _find(code, name)
	return code if place.x < 0 else code.left(place.x) + code.substr(place.y)


func _drop_uniform(code: String, name: String) -> String:
	var finder := RegEx.create_from_string("(?m)^uniform \\w+ %s\\b[^;]*;.*$" % name)
	if finder.search(code) == null:
		faults.append("no uniform " + name)
	return finder.sub(code, "")


## L'uniforme `name` devient une constante, à sa valeur par défaut ; à zéro pour un paramètre global.
func _settle(code: String, name: String) -> String:
	var finder := RegEx.create_from_string(
		"(?m)^(global )?uniform (\\w+) %s( = [^;]+)?;" % name
	)
	var found := finder.search(code)
	if found == null or found.get_string(1).is_empty() == found.get_string(3).is_empty():
		faults.append("cannot settle " + name)
		return code
	var value := found.get_string(3) if found.get_string(1).is_empty() else " = 0.0"
	var line := "const %s %s%s;" % [found.get_string(2), name, value]
	return code.left(found.get_start()) + line + code.substr(found.get_end())


func _tune(code: String, entry: Array) -> String:
	var place := Vector2i(0, code.length())
	if entry[0] != "":
		place = _find(code, entry[0])
	var part := code.substr(maxi(place.x, 0), place.y - place.x)
	if place.x < 0 or not part.contains(entry[1]):
		faults.append("'%s' not found in %s" % [entry[1], entry[0]])
		return code
	return code.left(place.x) + part.replace(entry[1], entry[2]) + code.substr(place.y)


## `bruit(X * F + S)` devient `open_noise(X, vec2(F), vec2(S), période)` ; `/ F` compte comme son
## inverse. Une position nommée `uv` est déjà en unités de matière : elle a sa propre période.
func _reword(code: String, name: String) -> String:
	var finder := RegEx.create_from_string("(?<!float )\\b%s\\(" % name)
	var at := 0
	while true:
		var found := finder.search(code, at)
		if found == null:
			return code
		var open := found.get_end() - 1
		var close := _closing(code, open, "(", ")")
		var inside := code.substr(open + 1, close - open - 1)
		var turned := _turn(inside)
		if turned.is_empty():
			faults.append("cannot rewrite %s(%s)" % [name, inside])
			at = close
			continue
		code = code.left(found.get_start()) + turned + code.substr(close + 1)
		at = found.get_start() + 5
	return code


func _turn(inside: String) -> String:
	var cut := _split(inside, "+-")
	var head := inside if cut < 0 else inside.left(cut)
	var shift := "0.0" if cut < 0 else inside.substr(cut).strip_edges().trim_prefix("+ ")
	var by := _split(head, "*/")
	var spot := head.strip_edges() if by < 0 else head.left(by).strip_edges()
	var pace := "1.0" if by < 0 else head.substr(by + 1).strip_edges()
	if by >= 0 and _split(head.substr(by + 1), "*/") >= 0:
		return ""
	if by >= 0 and head[by] == "/":
		pace = "1.0 / (%s)" % pace
	var span := "OPEN_MATTER" if spot == "uv" else "OPEN_STEP"
	return "open_noise(%s, vec2(%s), vec2(%s), %s)" % [spot, pace, shift, span]


## Premier opérateur de `signs` hors de toute parenthèse, -1 s'il n'y en a pas.
func _split(text: String, signs: String) -> int:
	var depth := 0
	for i in text.length():
		var c := text[i]
		if c == "(" or c == "[":
			depth += 1
		elif c == ")" or c == "]":
			depth -= 1
		elif depth == 0 and i > 0 and signs.contains(c) and text[i - 1] == " ":
			return i
	return -1


## Nos fonctions en deux paquets : ce que tout le code appelle, juste après l'en-tête ; ce qui a
## besoin du reste (`//# late`), avant `fragment`.
func _insert(code: String, ours: String) -> String:
	var halves := ours.split("//# late")
	var head := RegEx.create_from_string("(?m)^render_mode[^;]*;").search(code)
	var body := _find(code, "fragment")
	if head == null or body.x < 0 or halves.size() != 2:
		faults.append("no render_mode, fragment or '//# late'")
		return code
	return (
		code.left(head.get_end())
		+ "\n#define OPEN_WORLD\n"
		+ halves[0]
		+ code.substr(head.get_end(), body.x - head.get_end())
		+ halves[1]
		+ code.substr(body.x)
	)
