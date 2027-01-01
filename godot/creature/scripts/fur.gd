extends RefCounted
## Le pelage d'une créature : où il pousse, dans quel sens, de quelle longueur. Deux couches : la
## peau peinte en poil couché (`skin.gdshader`, `fur`), et des touffes par-dessus (`down.gdshader`),
## semées dans un fil par `living_skin.gd` et portées par les os.
##
##   Fur.worn(look)                                     la peau d'un corps à poil
##   Fur.sow(data, Fur.regions(plan), longest)          les tableaux des touffes, dans un fil
##   Fur.woven(tableaux)                                leur maillage, sur le fil principal
##   Fur.tint(material, look, data)                     la robe, reprise de la peau
##   Fur.comb(material, map, longest)                   le sens du poil, pour la peau
##
## Longueurs d'après un loup en hiver (docs/references/pelage-et-cuir-mouilles.md) : 60 à 70 mm au
## milieu du dos, davantage au garrot et à la nuque, court et serré sous le coude et le jarret. Le
## reste des parts est estimé. Rien ne coupe : la longueur suit les poids des os, qui passent en
## douceur d'une partie à l'autre ; sous `SHORTEST`, le poil ras n'est plus que peint.

## Part de la longueur la plus grande (`longest`), par partie.
const WITHERS := 1.0
const NAPE := 1.0
const RUMP := 0.72
const TAIL := 1.0
const SKULL := 0.32
const MUZZLE := 0.05
## Poil ras autour de l'œil : de tant de rayons d'œil à tant, il reprend sa longueur.
const BROW := Vector2(1.6, 4.5)
## Du museau à la joue, en longueurs de tête depuis le bout ; puis de la joue à la crinière, en
## longueurs de tête depuis la nuque : le poil s'allonge sur toute cette distance, jamais d'un coup.
const CHEEK := Vector2(0.35, 1.3)
const MANE := Vector2(0.15, 1.2)
const THIGH := 0.5
const SHIN := 0.2
const SHANK := 0.13
const FOOT := 0.08
const WING_ARM := 0.3
## Ce que porte le corps sans être ni membre ni colonne : mât, pédoncule, corne de chair.
const CARRIED := 0.12
const SHELLED := 0.7
## Part de la longueur du dos qui reste sous le ventre.
const UNDER := 0.3
## Aucune touffe plus courte, en mètres : la peau peinte suffit. Juste au-dessus, elles se
## raréfient.
const SHORTEST := 0.009
const SHORT := 0.018
## Le plus long poil d'un corps, en mètres : la crinière d'un loup fait 90 à 130 mm.
const LONGEST := 0.09
## Une touffe : largeur en part de sa longueur, bornes en mètres (`WIDEST` du shader).
const ASPECT := 0.2
const NARROWEST := 0.0065
## Une touffe rase reste au moins deux fois et demie plus longue que large : à la borne du dessus,
## elle serait un carré de papier.
const SLIMMEST := 0.4
const WIDEST := 0.08
## Épaisseurs de touffes sur la peau : somme de leurs aires (longueur x largeur) sur celle de la
## peau.
const LAYERS := 4.4
## Sommets de touffes d'un corps, au plus ; au-delà, elles s'élargissent d'autant.
const MOST := 76000
## Élargissement des touffes d'une grande bête, au plus : au-delà, ce sont des feuilles.
const BROADEST := 1.2
## Racine enfoncée, en part de la longueur.
const SUNK := 0.10
## Tronçons d'une touffe ; une courte, sous `STUBBLE` mètres, en a deux.
const STEPS := 3
const STEPS_SHORT := 2
const STUBBLE := 0.055
## Os que connaît le shader (`SHADER_BONES` de la peau) : au-delà, ceux de rendu des voiles.
const BONES := 80
## L'image des touffes : quatre cases côte à côte, la racine en bas.
const CASES := 4
const CASE_WIDTH := 128
const CASE_HEIGHT := 256
const LOCKS := 4
const HAIRS := 26
## Part de la pente du motif suivie le long du poil : il garde surtout la teinte de sa racine, sinon le
## bord d'une tache est coupé net. Les taches se lisent au loin sur la peau peinte, pas sur les touffes.
const ALONG := 0.25
## Longueur gardée au fond d'un creux de la peau.
const IN_FOLD := 0.4
## Une touffe prend sa teinte un peu avant ou après sa racine, en part de sa longueur : le bord se défait
## en mèches.
const TONGUES := 0.9
## Sous le ventre, ce qui reste du lever des touffes : couchées, aucune ne pend sous le contour.
const HUNG := 0.3
## Réglages de la peau que le poil reprend tels quels.
const PIGMENT: Array[String] = [
	"color_base",
	"color_mark",
	"color_edge",
	"color_belly",
	"color_flush",
	"mask_color",
	"mark_level",
	"mark_soft",
	"mark_amount",
	"edge_amount",
	"belly_level",
	"belly_soft",
	"back_shade",
	"mottle",
	"freckles",
	"flush_zone",
	"face_mask",
	"plate_size",
]

## La matière d'une peau couverte de poil : ni écailles, ni plis, ni reflet.
const PELT := {
	"fur": 1.0,
	"fold_depth": 0.0,
	"plate_depth": 0.0,
	"plate_tilt": 0.0,
	"micro_depth": 0.02,
	"wart_depth": 0.0,
	"mosaic": 0.0,
	"dry_roughness": 0.92,
	"wetness": 0.0,
	"bead_size": 0.0,
	"sheen": 0.0,
	"scatter": 0.0,
	"translucency": 0.0,
}

## Tout ce que le semis lit d'un corps, et sa valeur sur un corps qui ne la donne pas (`null` : elle
## est due). `living_skin.gd` transmet et compare cette liste entière : une clé lue par `sow`
## s'ajoute ici et nulle part ailleurs, et `sow` ne la lit que par `data["clé"]`.
## `creature/build/fur_keys_check.gd` le vérifie.
const SOWN := {
	"vertices": null,
	"normals": null,
	"indices": null,
	"coat": null,
	"life": null,
	"muscle": null,
	"bones": null,
	"weights": null,
	"eyes": null,
	"mouth": null,
	"smile": Vector2(0.0, 1.0),
	"nostril": null,
}

static var _tufts: Texture2D
## Vrai quand le jeu se ferme : un semis en cours s'arrête là.
static var closing := false


static func close() -> void:
	closing = true
	_tufts = null


## L'apparence d'un corps, prête pour le poil : tout le corps est peint en pelage, ou rien n'en
## porte.
## Jamais une touffe sur des écailles, du cuir ou une peau nue.
static func worn(look: Dictionary) -> Dictionary:
	if int(look.get("down", 0)) <= 0 or look["skin"].get("fur", 0.0) > 0.0:
		return look
	var furred := look.duplicate()
	furred["skin"] = (look["skin"] as Dictionary).duplicate()
	furred["skin"].merge(PELT, true)
	return furred


## Par os : `length` (part de la longueur), `round` (1 : aussi long dessous que dessus), `flow`
## (sens du poil au repos). `tip` : avancée du bout de la tête, `skull` : longueur de la tête. À
## appeler sur le fil principal ; `plan` (`body_plan.gd`) nul : un seul réglage pour tout le corps.
static func regions(plan: RefCounted) -> Dictionary:
	var length := PackedFloat32Array()
	var round_off := PackedFloat32Array()
	var flow := PackedVector3Array()
	var map := {
		"length": length, "round": round_off, "flow": flow, "head": -1, "tip": 0.0, "skull": 0.1, "face": 0.1
	}
	map["neck"] = plan.neck if plan != null else PackedInt32Array()
	map["joint"] = Vector3.ZERO
	if plan == null:
		return map
	var count: int = plan.bones.size()
	length.resize(count)
	length.fill(-1.0)
	round_off.resize(count)
	flow.resize(count)
	for i in count:
		# Un os d'épaule ou de hanche sort du flanc : suivi tel quel, le poil y rayonnerait en
		# étoile et
		# laisserait un rond nu. Il retombe en arrière, comme autour.
		var way: Vector3 = plan.bones[i].direction()
		var aside := absf(way.x)
		way.x *= 0.3
		flow[i] = (way + Vector3(0.0, -0.7, -0.4) * aside * aside).normalized()
	var trunk: PackedInt32Array = plan.trunk
	for k in trunk.size():
		# De la croupe au garrot ; le poitrail garde un poil long dessous.
		var ahead := float(k) / maxf(trunk.size() - 1.0, 1.0)
		length[trunk[k]] = lerpf(RUMP, WITHERS, ahead)
		round_off[trunk[k]] = 0.4 * ahead * ahead
		flow[trunk[k]] = _combed(plan, trunk[k])
	for bone: int in plan.neck:
		length[bone] = NAPE
		round_off[bone] = 0.6
		flow[bone] = _combed(plan, bone)
	for bone: int in plan.tail:
		length[bone] = TAIL
		round_off[bone] = 1.0
	if plan.head >= 0:
		var skull: RefCounted = plan.bones[plan.head]
		length[plan.head] = SKULL
		round_off[plan.head] = 0.6
		flow[plan.head] = _combed(plan, plan.head)
		map["head"] = plan.head
		# Jusqu'au bout du museau, pas de l'os : sinon le ras du nez monte jusqu'à la joue d'une longue tête.
		var nose: Vector3 = plan.muzzle
		map["tip"] = maxf(nose.z, skull.head.z)
		map["skull"] = maxf(skull.length(), 0.01)
		# La trompe d'un tapir ou d'un saïga finit avant son os : jamais plus court que lui.
		map["face"] = maxf(map["skull"], skull.head.distance_to(nose))
		map["joint"] = skull.head
	for leg: RefCounted in plan.legs:
		for bone: int in leg.bones:
			length[bone] = SHANK
			round_off[bone] = 1.0
		length[leg.upper] = THIGH
		round_off[leg.upper] = 0.6
		if leg.root >= 0:
			# Omoplate ou bassin : encore le flanc.
			length[leg.root] = RUMP
			round_off[leg.root] = 0.2
			flow[leg.root] = (flow[leg.trunk] + flow[leg.upper]).normalized()
		length[leg.lower] = SHIN
		length[leg.paw] = FOOT
	for arm: PackedInt32Array in plan.arms:
		for k in arm.size():
			length[arm[k]] = maxf(lerpf(THIGH, FOOT, minf(k / 3.0, 1.0)), FOOT)
			round_off[arm[k]] = 0.8
	for bone: int in plan.carried:
		length[bone] = CARRIED
		round_off[bone] = 1.0
	for wing: RefCounted in plan.wings:
		for bone: int in wing.spar:
			length[bone] = WING_ARM
			round_off[bone] = 0.6
		# La toile est nue.
		for ray: PackedInt32Array in wing.rays:
			for bone in ray:
				length[bone] = 0.0
	for bone: int in plan.wing_carried:
		length[bone] = 0.0
	if plan.shelled:
		# Un arthropode porte ses soies partout, sauf sur la toile.
		for i in count:
			if length[i] > 0.0:
				length[i] = SHELLED
				round_off[i] = 1.0
		map["head"] = -1
	for i in count:
		if length[i] < 0.0:
			var parent: int = plan.bones[i].parent
			length[i] = length[parent] * 0.7 if parent >= 0 and parent < i else CARRIED
			round_off[i] = 1.0
	map["length"] = length
	map["round"] = round_off
	map["flow"] = flow
	return map


## Sur la colonne, qui court vers l'avant, le poil va vers la queue et retombe un peu.
static func _combed(plan: RefCounted, bone: int) -> Vector3:
	return (Vector3(0.0, -0.35, 0.0) - plan.bones[bone].direction()).normalized()


## La robe et la bouche du corps, telles que la peau les reçoit.
static func tint(material: ShaderMaterial, look: Dictionary, data: Dictionary) -> void:
	var skin: Dictionary = look["skin"]
	for key in PIGMENT:
		if skin.has(key):
			material.set_shader_parameter(key, skin[key])
	if skin.has("flush_for") and skin.has("color_base"):
		# Même règle que la peau : une robe qui change le fond éteint la zone vive du préréglage.
		if not (skin["color_base"] as Color).is_equal_approx(skin["flush_for"]):
			material.set_shader_parameter("flush_zone", 0.0)
	material.set_shader_parameter("mouth", data["mouth"])
	material.set_shader_parameter("smile", data.get("smile", SOWN["smile"]))
	material.set_shader_parameter("tufts", _tuft_image())
	material.set_shader_parameter("grizzle", look.get("grizzle", 0.0))


## Sens et longueur du poil par os, pour la peau peinte (`nap` de `skin.gdshader`).
static func comb(material: ShaderMaterial, map: Dictionary, longest: float) -> void:
	var nap := PackedVector4Array()
	nap.resize(BONES)
	nap.fill(Vector4(0.0, -0.33, -0.94, longest * SHIN))
	var flow: PackedVector3Array = map["flow"]
	for i in mini(flow.size(), BONES):
		var way := flow[i]
		nap[i] = Vector4(way.x, way.y, way.z, longest * maxf(map["length"][i], 0.0))
	material.set_shader_parameter("nap", nap)


## L'image des touffes, peinte une fois : R teinte du poil, G place dans la mèche (0,5 au milieu),
## A le poil. Une touffe est faite de mèches, une mèche de poils de longueurs inégales : le bout se
## défait poil à poil. Réunis en pointe, ils dessinaient un triangle, donc une feuille ou une écaille.
static func _tuft_image() -> Texture2D:
	if _tufts != null:
		return _tufts
	var random := RandomNumberGenerator.new()
	random.seed = 23
	var wide := CASES * CASE_WIDTH
	var bytes := PackedByteArray()
	bytes.resize(wide * CASE_HEIGHT * 4)
	for i in wide * CASE_HEIGHT:
		bytes[i * 4] = 118
		bytes[i * 4 + 1] = 128
	for case in CASES:
		var order := range(LOCKS)
		for k in LOCKS:
			var swap := random.randi_range(k, LOCKS - 1)
			var held: int = order[k]
			order[k] = order[swap]
			order[swap] = held
		for lock: int in order:
			var middle := (lock + 0.5) / LOCKS
			# Les mèches du milieu sont les plus longues : pas de bord droit.
			var tall := lerpf(1.0, 0.72, pow(absf(middle * 2.0 - 1.0), 1.5))
			tall *= random.randf_range(0.78, 1.0)
			var sway := random.randf_range(-0.10, 0.10)
			var tone := random.randf_range(-0.06, 0.06)
			for k in HAIRS:
				var off := random.randf_range(-1.0, 1.0)
				var root := lerpf(0.10, 0.90, middle) + off * 0.17
				var tip := lerpf(0.12, 0.88, middle) + sway + off * 0.13
				var length := tall * lerpf(0.32, 1.0, pow(random.randf(), 1.25))
				var shade := clampi(
					int((0.5 + tone + random.randf_range(-0.20, 0.20)) * 255.0), 0, 255
				)
				var round_off := clampi(int((0.5 + off * 0.42) * 255.0), 0, 255)
				var thick := random.randf_range(1.6, 2.8)
				for y in int(length * (CASE_HEIGHT - 4)):
					var s := y / (length * CASE_HEIGHT)
					var x := lerpf(root, tip, s * s * (3.0 - 2.0 * s)) * CASE_WIDTH
					var half := thick * (1.0 - 0.8 * s * s) * 0.5
					for at in range(
						maxi(int(x - half), 1), mini(int(x + half) + 1, CASE_WIDTH - 1)
					):
						var i := ((CASE_HEIGHT - 1 - y) * wide + case * CASE_WIDTH + at) * 4
						bytes[i] = shade
						bytes[i + 1] = round_off
						bytes[i + 3] = 255
	var image := Image.create_from_data(wide, CASE_HEIGHT, false, Image.FORMAT_RGBA8, bytes)
	image.generate_mipmaps()
	_tufts = ImageTexture.create_from_image(image)
	return _tufts


## Sème les touffes ; `longest` : le poil le plus long, en mètres. Chacune est plantée dans son
## triangle
## (point, normale et attributs interpolés) et pondérée comme le sommet le plus proche. Peut tourner
## dans un fil : ne lit que ses arguments, et ne demande rien au rendu. Rend les tableaux du
## maillage (`woven`), vide si rien ne pousse.
static func sow(data: Dictionary, map: Dictionary, longest: float) -> Array:
	var points: PackedVector3Array = data["vertices"]
	var normals: PackedVector3Array = data["normals"]
	var coat: PackedFloat32Array = data["coat"]
	var life: PackedVector2Array = data["life"]
	var muscle: PackedVector2Array = data["muscle"]
	var skin_bones: PackedInt32Array = data["bones"]
	var skin_weights: PackedFloat32Array = data["weights"]
	var triangles: PackedInt32Array = data["indices"]
	var eyes: Array = data["eyes"]
	var mouth: Vector4 = data["mouth"]
	var smile: Vector2 = data["smile"]
	var nostril: Vector4 = data["nostril"]
	var reach := _reach(data, map)
	var table := _table(points, triangles, reach, longest)
	if closing or table.is_empty() or table[-1] <= 0.0:
		return []
	var wanted := table[-1]
	var most := MOST / ((STEPS_SHORT if longest < STUBBLE else STEPS) * 2 + 2)
	var count := mini(ceili(wanted), most)
	# Une grande bête garde des touffes fines, quitte à en couvrir moins : la peau est peinte dessous.
	var broaden := minf(sqrt(maxf(wanted / most, 1.0)), BROADEST)

	var random := RandomNumberGenerator.new()
	random.seed = 11
	var place := PackedVector3Array()
	var along := PackedVector3Array()
	var hide := PackedFloat32Array()
	var uv := PackedVector2Array()
	var tint_of := PackedVector2Array()
	var follow := PackedFloat32Array()
	var roots := PackedFloat32Array()
	var lively := PackedColorArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var indices := PackedInt32Array()
	for sown in count:
		if closing:
			break
		# Un tirage par part égale de la table : les triangles s'y suivent de proche en proche, les
		# touffes se répartissent sans trou ni paquet.
		var level := (sown + random.randf()) / count * wanted
		var t := mini(table.bsearch(level), table.size() - 1) * 3
		var u := random.randf()
		var v := random.randf()
		if u + v > 1.0:
			u = 1.0 - u
			v = 1.0 - v
		var share := Vector3(1.0 - u - v, u, v)
		var ia := triangles[t]
		var ib := triangles[t + 1]
		var ic := triangles[t + 2]
		var a := ia
		if share.y > share.x and share.y >= share.z:
			a = ib
		elif share.z > share.x and share.z > share.y:
			a = ic
		var part := reach[ia] * share.x + reach[ib] * share.y + reach[ic] * share.z
		if part * longest < SHORTEST:
			continue
		var root := points[ia] * share.x + points[ib] * share.y + points[ic] * share.z
		if not _is_open(root, eyes, mouth, smile, nostril):
			continue
		var out := (
			(normals[ia] * share.x + normals[ib] * share.y + normals[ic] * share.z).normalized()
		)
		var pattern := coat[ia * 4] * share.x + coat[ib * 4] * share.y + coat[ic * 4] * share.z
		var dorsal := (
			coat[ia * 4 + 1] * share.x + coat[ib * 4 + 1] * share.y + coat[ic * 4 + 1] * share.z
		)
		var thin := (
			coat[ia * 4 + 2] * share.x + coat[ib * 4 + 2] * share.y + coat[ic * 4 + 2] * share.z
		)
		var sweep := _sweep(map["flow"], skin_bones, skin_weights, a)
		var lean := sweep - out * sweep.dot(out)
		if lean.length() < 0.05:
			continue
		# De larges ondes dans le sens du poil, et un écart propre à chaque touffe.
		var wave := sin(root.z * 9.0 + root.y * 14.0) * 0.14 + random.randfn() * 0.16
		lean = lean.normalized().rotated(out, wave)
		var length := longest * part * random.randf_range(0.68, 1.15)
		# Dans un creux (épaule, aine), une touffe longue enjambe le pli, et son ombre s'y lit en fentes noires.
		var hollow: float = (
			coat[ia * 4 + 3] * share.x + coat[ib * 4 + 3] * share.y + coat[ic * 4 + 3] * share.z
		)
		length *= lerpf(IN_FOLD, 1.0, smoothstep(0.28, 0.46, hollow))
		var width := clampf(length * ASPECT, NARROWEST, WIDEST * 0.8) * broaden
		width = minf(width, length * SLIMMEST)
		# Le motif varie dans la largeur : chaque bord prend celui de sa propre racine, d'après la
		# pente
		# du motif dans le triangle. Sans cela, une tache a des bords en tuiles.
		var ab := points[ib] - points[ia]
		var ac := points[ic] - points[ia]
		var face := ab.cross(ac)
		var slope := (
			(
				ac.cross(face) * (coat[ib * 4] - coat[ia * 4])
				+ face.cross(ab) * (coat[ic * 4] - coat[ia * 4])
			)
			/ maxf(face.length_squared(), 1e-14)
		)
		var shift := clampf(slope.dot(lean.cross(out)) * width * 0.5, -0.3, 0.3)
		var ahead := clampf(slope.dot(lean) * length * ALONG, -0.4, 0.4)
		var stray := (fposmod(u * 613.7 + v * 271.3, 1.0) - 0.5) * TONGUES
		pattern += clampf(slope.dot(lean) * length * stray, -0.4, 0.4)
		var held := skin_bones.slice(a * 4, a * 4 + 4)
		var pull := skin_weights.slice(a * 4, a * 4 + 4)
		var said := _packed(held, pull, int(muscle[a].x))
		var foot := root - out * length * SUNK
		# Elle sort de la peau à une trentaine de degrés au plus, puis se couche.
		# Là où le poil devient ras, les touffes se font rares : à plat, aucune ne pend seule au
		# contour.
		var rise := random.randf_range(0.14, 0.36) * smoothstep(SHORTEST, SHORT, longest * part)
		rise *= lerpf(1.0, HUNG, smoothstep(0.1, 0.7, -out.y))
		var start := (lean * 0.75 + out * rise).normalized()
		var stop := (lean + out * 0.05).normalized()
		var first := place.size()
		var draw := Vector2(random.randf(), length)
		var packed := random.randi_range(0, CASES - 1) * 64 + random.randi_range(0, 63)
		var lives := Color(
			clampf(life[a].x, 0.0, 1.0),
			clampf(thin, 0.0, 1.0),
			minf(width / WIDEST, 1.0),
			packed / 255.0
		)
		var steps := STEPS_SHORT if length < STUBBLE else STEPS
		for k in steps + 1:
			var s := float(k) / steps
			var at := foot + (start * (s - s * s * 0.5) + stop * s * s * 0.5) * length
			var way := start.lerp(stop, s).normalized()
			for side in 2:
				place.append(at)
				along.append(way)
				hide.append_array([out.x, out.y, out.z, 1.0])
				uv.append(Vector2(side, s))
				tint_of.append(draw)
				follow.append_array(
					[said.x, said.y, dorsal, pattern + shift * (side * 2 - 1) + ahead * s]
				)
				roots.append_array([root.x, root.y, root.z, muscle[a].y])
				lively.append(lives)
				bones.append_array(held)
				weights.append_array(pull)
			if k < steps:
				var i := first + k * 2
				indices.append_array([i, i + 1, i + 2, i + 1, i + 3, i + 2])
	if closing or place.is_empty():
		return []

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = place
	arrays[Mesh.ARRAY_NORMAL] = along
	arrays[Mesh.ARRAY_TANGENT] = hide
	arrays[Mesh.ARRAY_COLOR] = lively
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = tint_of
	arrays[Mesh.ARRAY_CUSTOM0] = follow
	arrays[Mesh.ARRAY_CUSTOM1] = roots
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


## Le maillage des touffes rendues par `sow`, sans surface si rien n'a poussé. Sur le fil principal
## seul : il parle au rendu, et un fil qui l'attend pendant que `LivingSkin._close` attend ce fil
## figerait la fermeture.
static func woven(arrays: Array) -> ArrayMesh:
	var fluff := ArrayMesh.new()
	if arrays.is_empty():
		return fluff
	var format := (
		(Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	)
	fluff.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
	return fluff


## La part de longueur de chaque sommet : celle de ses os selon leurs poids, puis dos ou ventre.
static func _reach(data: Dictionary, map: Dictionary) -> PackedFloat32Array:
	var points: PackedVector3Array = data["vertices"]
	var coat: PackedFloat32Array = data["coat"]
	var bones: PackedInt32Array = data["bones"]
	var weights: PackedFloat32Array = data["weights"]
	var length: PackedFloat32Array = map["length"]
	var round_off: PackedFloat32Array = map["round"]
	var eyes: Array = data["eyes"]
	var head: int = map["head"]
	var tip: float = map["tip"]
	var skull: float = map["skull"]
	var face: float = map["face"]
	var neck: PackedInt32Array = map["neck"]
	var joint: Vector3 = map["joint"]
	var out := PackedFloat32Array()
	out.resize(points.size())
	for i in points.size():
		if closing:
			break
		var over := lerpf(UNDER, 1.0, smoothstep(0.15, 0.9, coat[i * 4 + 1]))
		if length.is_empty():
			# Sans plan : les parties fines (pattes, museau) sont rases.
			out[i] = over * lerpf(1.0, FOOT, smoothstep(0.3, 0.75, coat[i * 4 + 2]))
			continue
		var long := 0.0
		var even := 0.0
		for k in 4:
			var bone := bones[i * 4 + k]
			var weight := weights[i * 4 + k]
			# Un os de rendu d'une toile n'a pas de part : la toile est nue.
			if weight <= 0.0 or bone >= length.size():
				continue
			var own := length[bone]
			if bone == head:
				# Ras du museau au front, il s'allonge à la joue et à la nuque.
				own = lerpf(
					MUZZLE, SKULL, smoothstep(CHEEK.x, CHEEK.y, (tip - points[i].z) / face)
				)
				for eye: Dictionary in eyes:
					var off := points[i].distance_to(eye["center"]) / float(eye["radius"])
					own = minf(own, lerpf(MUZZLE, SKULL, smoothstep(BROW.x, BROW.y, off)))
			elif head >= 0 and neck.has(bone):
				# Au ras du crâne, le cou a le poil de la joue.
				var off := points[i].distance_to(joint) / skull
				own = lerpf(minf(own, SKULL), own, smoothstep(MANE.x, MANE.y, off))
			long += weight * own
			even += weight * round_off[bone]
		out[i] = long * lerpf(over, 1.0, clampf(even, 0.0, 1.0))
	return out


## Nombre de touffes voulu, cumulé de triangle en triangle : assez pour couvrir la peau `LAYERS`
## fois.
static func _table(
	points: PackedVector3Array,
	triangles: PackedInt32Array,
	reach: PackedFloat32Array,
	longest: float
) -> PackedFloat64Array:
	var table := PackedFloat64Array()
	table.resize(triangles.size() / 3)
	var total := 0.0
	for t in table.size():
		if closing:
			break
		var ia := triangles[t * 3]
		var ib := triangles[t * 3 + 1]
		var ic := triangles[t * 3 + 2]
		var length := (reach[ia] + reach[ib] + reach[ic]) / 3.0 * longest
		if length > SHORTEST:
			var area := (points[ib] - points[ia]).cross(points[ic] - points[ia]).length() * 0.5
			var width := clampf(length * ASPECT, NARROWEST, WIDEST * 0.8)
			total += area * LAYERS / (width * length) * smoothstep(SHORTEST, SHORT, length)
		table[t] = total
	return table


## Sens du poil en un sommet, au repos ; sans plan, vers l'arrière et vers le bas.
static func _sweep(
	flow: PackedVector3Array, bones: PackedInt32Array, weights: PackedFloat32Array, at: int
) -> Vector3:
	var sum := Vector3.ZERO
	for k in 4:
		var bone := bones[at * 4 + k]
		if bone < flow.size():
			sum += flow[bone] * weights[at * 4 + k]
	return sum.normalized() if sum.length() > 0.05 else Vector3(0.0, -0.33, -0.94)


## Faux sur les paupières, les lèvres et les narines : la peau y reste nue.
static func _is_open(
	root: Vector3, eyes: Array, mouth: Vector4, smile: Vector2, nostril: Vector4
) -> bool:
	for eye: Dictionary in eyes:
		# Devant l'œil, une touffe couchée vers l'arrière passerait dessus ; derrière, elle borde la
		# paupière.
		var radius: float = eye["radius"]
		var ahead: float = root.z - (eye["center"] as Vector3).z
		var clear := 1.75 if ahead > -0.4 * radius else 1.3
		if root.distance_to(eye["center"]) < radius * clear:
			return false
	if mouth.z > 0.0:
		var back := mouth.x - root.z
		# `slit_height` de `skin_body.gdshaderinc` : la même fente courbe que la peau.
		var run := clampf(back / mouth.z, 0.0, 1.0)
		var sag := mouth.z * smile.x * 4.0 * run * (1.0 - run * smile.y)
		if back < mouth.z and absf(root.y - mouth.y - mouth.w * back + sag) < mouth.z * 0.09:
			return false
	if nostril.w > 0.0:
		var near := Vector3(absf(root.x), root.y, root.z)
		if near.distance_to(Vector3(nostril.x, nostril.y, nostril.z)) < nostril.w * 1.6:
			return false
	return true


## Trois os (sept bits chacun) et leurs poids (huit bits chacun), en deux entiers qu'un flottant de
## 32 bits porte sans arrondi. `main` : l'os dominant de la recette, dont le shader lit le tonus.
static func _packed(bones: PackedInt32Array, weights: PackedFloat32Array, main: int) -> Vector2:
	var names := clampi(main, 0, BONES - 1)
	var parts := 0
	if bones[0] < BONES:
		names = bones[0]
		parts = clampi(roundi(weights[0] * 255.0), 0, 255)
	for k in range(1, 3):
		if bones[k] < BONES:
			names |= bones[k] << (7 * k)
			parts |= clampi(roundi(weights[k] * 255.0), 0, 255) << (8 * k)
	return Vector2(names, parts)
