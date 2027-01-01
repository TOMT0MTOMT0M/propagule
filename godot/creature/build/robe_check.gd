extends SceneTree
## Contrôle de la règle 13, relevé de la règle 14 (spec 023) et plancher de clarté (`coat_tones.gd`),
## sans fenêtre et sans le pont :
## `godot --headless --path godot --script res://creature/build/robe_check.gd`
## Test : aucune couleur écrite dans une pièce portée par le joueur. Relevé : familles de teintes
## vives par corps et par robe, lues sur les matières que `organs_heritage.gd` fabrique vraiment, sur
## un corps d'essai (un œuf, un os). Il ne dit rien de l'image.
## Échoue aussi si une espèce garde une clé d'un corps de départ (`OF_SPECIES`).

const Looks := preload("res://creature/scripts/skin_presets.gd")
const Robe := preload("res://editor/trame_robe.gd")
const Organs := preload("res://creature/scripts/organs_heritage.gd")
const Tones := preload("res://creature/scripts/coat_tones.gd")
const Sheet := preload("res://creature/scripts/veil_sheet.gd")
const SOURCES: Array[String] = [
	"res://creature/scripts/organs_heritage.gd", "res://creature/scripts/organs.gd"
]
## Ce que le joueur ne porte pas (chasseuse, trois héritages), et l'iris, qui ne compte pas.
const ELSEWHERE: Array[String] = [
	"_grow_hunter", "_mane", "_grow_lichen", "_grow_veil", "_grow_tail_fan", "_grow_pale", "_on_face"
]
const FAMILIES: Array[String] = ["Éventail", "Dalle", "Échasses", "Chapelet"]
## Teinte vive : saturation d'au moins 0,45 (le violet hérité est à 0,50) ; deux familles : 30° d'écart au moins.
const VIVID := 0.45
const APART := 30.0
## Sous cette clarté, l'œil voit du noir ou du brun, quelle que soit la saturation.
const SEEN := 0.25
## Une lueur plus faible ne se voit pas en plein jour.
const LIT := 0.4
## Bêtes tirées au hasard pour le plancher, et l'arrondi admis.
const BEASTS := 200
const ROUNDING := 0.0002
const COVERS: Array[String] = ["leather", "scales", "slick", "warts", "plates", "down"]


class Bone:
	var head := Vector3.ZERO
	var tail := Vector3.ZERO
	var radius_head := 0.1
	var radius_tail := 0.1

	func length() -> float:
		return head.distance_to(tail)


class Plan:
	extends RefCounted
	var hip_height := 1.0
	var bones: Array[Bone] = []
	var head := 2
	var trunk := PackedInt32Array([0])
	var neck := PackedInt32Array([1])
	var tail := PackedInt32Array()
	var wings: Array = []


func _init() -> void:
	var written := _written()
	for line in written:
		print("ROBE: written colour %s" % line)
	var most := 0
	for family in FAMILIES.size():
		for tint in Robe.TINTS.size() + 1:
			var look := _look(family, tint)
			var colors := _skin_colors(look)
			colors.append_array(_organ_colors(look, family))
			var strict := _hues(colors, 0.0)
			var seen := _hues(colors, SEEN)
			most = maxi(most, seen.size())
			var name: String = "héritée" if tint == 0 else Robe.TINTS[tint - 1]["name"]
			print("ROBE: %s, %s : %d vives (%d sombres comprises) %s" % [
				FAMILIES[family], name, seen.size(), strict.size(), seen
			])
	var dark := _too_dark()
	for line in dark:
		print("ROBE: wrong %s" % line)
	var passed := written.is_empty() and dark.is_empty()
	print("ROBE: %s (%d couleurs écrites, %d familles vives au plus, %d défauts de bête ou de plancher)" % [
		"PASS" if passed else "FAIL", written.size(), most, dark.size()
	])
	quit(0 if passed else 1)


## Ce que porte un corps, lu sur les matières de la peau et de la voile : rien sous le plancher.
func _too_dark() -> PackedStringArray:
	var out := PackedStringArray()
	var worn := 0
	for index in Looks.WALKERS.size() + Looks.FAMILIES.size():
		for tint in Robe.TINTS.size() + 1:
			for motif in Robe.PATTERNS.size() + 1:
				var look := Looks.walker(index)
				if tint + motif > 0:
					look = Robe.apply(look, {"tint": tint, "pattern": motif}, 1.0)
				_weigh(look, "corps %d, teinte %d, motif %d" % [index, tint, motif], out)
				worn += 1
	var dice := RandomNumberGenerator.new()
	dice.seed = 20261227
	var strays := {}
	for k in BEASTS:
		# Une sur quatre presque noire : le vrai tirage n'y va pas toujours.
		var top := 30 if k % 4 == 0 else 255
		var hide := {"seed": k, "feed_ppm": 30000, "kill_ppm": 60000, "axis_pm": 1000}
		hide["pattern"] = Looks.walker(0)["pattern"]
		for key: String in ["base", "accent", "belly"]:
			var rgb := [dice.randi_range(0, top), dice.randi_range(0, top), dice.randi_range(0, top)]
			hide[key] = rgb
		var entry := {"number": k, "cover": COVERS[k % COVERS.size()], "hide": hide}
		var beast := Looks.species(entry, 1.0)
		for key: String in beast:
			if key not in Looks.OF_SPECIES:
				strays[key] = true
		_weigh(beast, "bête %d" % k, out)
		var dyed := hide.duplicate()
		for key: String in ["base", "accent", "belly"]:
			dyed[key] = Color8(hide[key][0], hide[key][1], hide[key][2])
		_weigh(Looks.dyed(Looks.walker(k % Looks.WALKERS.size()), dyed), "chasseuse %d" % k, out)
		worn += 2
	for key: String in strays:
		out.append("bêtes : la clé « %s » vient d'un corps de départ" % key)
	print("ROBE: plancher lu sur %d apparences" % worn)
	return out


func _weigh(look: Dictionary, title: String, out: PackedStringArray) -> void:
	var was := look.duplicate(true)
	var lit := Tones.legible(look)
	if look != was:
		out.append("%s : l'apparence donnée a changé" % title)
	_weigh_part(lit["skin"], look["skin"], Tones.SKIN_LEAST, title, out)
	_weigh_part(lit, look, Tones.DOWN_LEAST, title, out)
	_weigh_part(lit.get("veil", {}), look.get("veil", {}), Tones.VEIL_LEAST, title, out)
	var tones := Tones.of(lit["skin"])
	for key: String in ["base", "dark", "light", "belly", "throat", "flesh"]:
		_weigh_one(tones[key], Tones.LEAST_MARK, "%s, pièce %s" % [title, key], out)
	# La touche vive ne s'éteint pas parce que le fond a été remonté.
	var skin: Dictionary = look["skin"]
	if skin.has("flush_for"):
		var before := (skin["color_base"] as Color).is_equal_approx(skin["flush_for"])
		var after := (lit["skin"]["color_base"] as Color).is_equal_approx(lit["skin"]["flush_for"])
		if before and not after:
			out.append("%s : touche vive éteinte" % title)
	# Ce que la voile donne vraiment à sa matière.
	var paint := ShaderMaterial.new()
	paint.shader = Sheet.VEIL
	var sheet := Sheet.new()
	sheet._color(paint, look)
	sheet.free()
	for key: String in ["root_color", "edge_color", "mark_color", "hide_color"]:
		var value: Variant = paint.get_shader_parameter(key)
		if value != null:
			_weigh_one(value, Tones.LEAST_MARK, "%s, voile %s" % [title, key], out)


func _weigh_part(
	lit: Dictionary, raw: Dictionary, least: Dictionary, title: String, out: PackedStringArray
) -> void:
	for key: String in raw:
		if raw[key] is Color and least.has(key):
			_weigh_one(lit[key], least[key], "%s, %s" % [title, key], out)
	# Deux couleurs distinctes le restent, et dans le même ordre de clarté.
	for one: String in least:
		for other: String in least:
			if not raw.has(one) or not raw.has(other) or least[one] != least[other]:
				continue
			if _clarity(raw[one]) > _clarity(raw[other]) + ROUNDING * 4.0:
				if _clarity(lit[one]) <= _clarity(lit[other]):
					out.append("%s : %s et %s confondues" % [title, one, other])


func _weigh_one(color: Color, least: float, title: String, out: PackedStringArray) -> void:
	if _clarity(color) < least - ROUNDING:
		out.append("%s : %.2f %%" % [title, _clarity(color) * 100.0])


func _clarity(color: Color) -> float:
	return color.srgb_to_linear().get_luminance()


## Les lignes qui écrivent une couleur dans une pièce portée par le joueur.
func _written() -> PackedStringArray:
	var out := PackedStringArray()
	var color := RegEx.create_from_string(
		"Color8?\\(\\s*[\\d.\"#]|Color\\.(html|from_hsv|from_string|hex)\\(|Color\\.(?!TRANSPARENT)[A-Z]"
	)
	for path in SOURCES:
		var function := ""
		var number := 0
		for line in FileAccess.get_file_as_string(path).split("\n"):
			number += 1
			if line.begins_with("func ") or line.begins_with("static func "):
				function = line.get_slice("func ", 1).get_slice("(", 0)
			if function in ELSEWHERE or line.strip_edges().begins_with("#"):
				continue
			if color.search(line) != null:
				out.append("%s:%d %s" % [path.get_file(), number, line.strip_edges()])
	return out


func _look(family: int, tint: int) -> Dictionary:
	var look := Looks.walker(Looks.WALKERS.size() + family)
	return Robe.apply(look, {"tint": tint}, 1.0)


func _skin_colors(look: Dictionary) -> Array[Color]:
	var skin: Dictionary = look["skin"]
	var out: Array[Color] = [skin["color_base"], skin["color_belly"]]
	if float(skin.get("mark_amount", 1.0)) > 0.0:
		out.append(skin["color_mark"])
	if float(skin.get("edge_amount", 0.0)) > 0.0:
		out.append(skin["color_edge"])
	# Éteinte par `living_skin.gd` quand le fond n'est plus celui de la zone vive.
	var lit: bool = not skin.has("flush_for") or skin["color_base"].is_equal_approx(skin["flush_for"])
	if lit and float(skin.get("flush_zone", 0.0)) > 0.0:
		out.append(skin["color_flush"])
	if float(skin.get("glow", 0.0)) > LIT:
		out.append(skin["glow_color"])
	var veil: Dictionary = look.get("veil", {})
	for key: String in ["root_color", "edge_color", "mark_color"]:
		if veil.has(key):
			out.append(veil[key])
	if int(look["down"]) > 0 and look.has("down_root"):
		out.append_array([look["down_root"], look["down_tip"]] as Array[Color])
	return out


## Pose les organes sur l'œuf et relit leurs matières, en plein jour.
func _organ_colors(look: Dictionary, family: int) -> Array[Color]:
	var plan := _plan()
	# Les Échasses et le Chapelet ont ici le visage du mât, pour que son code passe aussi.
	var mast := family >= 2
	var data := _egg(plan, mast)
	var skeleton := Skeleton3D.new()
	root.add_child(skeleton)
	skeleton.add_bone("body")
	skeleton.add_bone("eyes")
	if not mast:
		skeleton.set_bone_rest(1, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
	var organs := Organs.new()
	skeleton.add_child(organs)
	if organs.has_method("wear"):
		organs.call("wear", look["skin"])
	organs.setup(
		data,
		Organs.sort_points(data["vertices"]),
		skeleton,
		skeleton.create_skin_from_rest_transforms(),
		mast
	)
	# Toutes les pièces à la fois : la poche de gorge et la crête demandent plus de 1.
	organs.grow_heritage({"beater": 1.4, "retort": 1.4, "garner": 1.2, "ember": 1.2}, data, plan)
	organs.night(0.0)
	var out: Array[Color] = []
	for node: Node in skeleton.find_children("*", "MeshInstance3D", true, false):
		var made := (node as MeshInstance3D).material_override as ShaderMaterial
		if made == null:
			continue
		for key: String in ["root_color", "tip_color", "skin_color"]:
			var value: Variant = made.get_shader_parameter(key)
			if value != null:
				out.append(value)
		var glow: Variant = made.get_shader_parameter("glow")
		if glow != null and float(glow) > LIT:
			out.append(made.get_shader_parameter("glow_color"))
	skeleton.free()
	return out


func _plan() -> Plan:
	var plan := Plan.new()
	for ends: Array in [[-0.6, 0.4], [0.4, 0.7], [0.7, 1.1]]:
		var bone := Bone.new()
		bone.head = Vector3(0.0, 1.0, ends[0])
		bone.tail = Vector3(0.0, 1.0, ends[1])
		plan.bones.append(bone)
	return plan


func _egg(plan: Plan, mast: bool) -> Dictionary:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for j in 24:
		for i in 32:
			var lat := PI * (j / 23.0 - 0.5)
			var lon := TAU * i / 32.0
			var n := Vector3(sin(lon) * cos(lat), cos(lon) * cos(lat), sin(lat))
			points.append(n * Vector3(0.35, 0.35, 1.0) + Vector3(0.0, 1.0, 0.2))
			normals.append(n)
			bones.append_array([0, 0, 0, 0])
			weights.append_array([1.0, 0.0, 0.0, 0.0])
	var eyes: Array = []
	for side: float in [-1.0, 1.0]:
		eyes.append({"center": Vector3(side * 0.2, 1.2, 0.8), "radius": 0.05, "bone": 1 if mast else 0})
	return {
		"vertices": points,
		"normals": normals,
		"bones": bones,
		"weights": weights,
		"eyes": eyes,
		"head": plan.head,
	}


## Les familles de teintes vives, en degrés : la première teinte de chacune.
func _hues(colors: Array[Color], darkest: float) -> PackedInt32Array:
	var hues: Array[float] = []
	for color in colors:
		if color.s >= VIVID and color.v >= darkest and color.v > 0.0:
			hues.append(color.h * 360.0)
	hues.sort()
	var out := PackedInt32Array()
	if hues.is_empty():
		return out
	# Le cercle s'ouvre à son plus grand vide.
	var start := 0
	var widest := -1.0
	for k in hues.size():
		var gap := fposmod(hues[k] - hues[k - 1], 360.0) if hues.size() > 1 else 360.0
		if gap > widest:
			widest = gap
			start = k
	var first := -1000.0
	for k in hues.size():
		var hue: float = hues[(start + k) % hues.size()]
		if first < 0.0 or fposmod(hue - first, 360.0) >= APART:
			first = hue
			out.append(roundi(hue))
	return out
