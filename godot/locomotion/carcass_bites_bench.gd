extends SceneTree
## Banc d'une carcasse entamée (spec 054, E0) : un corps couché par `lie_dead`, des bouchées écrites comme la règle les
## écrira (os, part, tour, sens de la gueule, largeur, longueur, creux, en entiers), et des vues fixes.
##
##   godot --headless --path godot --script res://locomotion/carcass_bites_bench.gd -- --bodies=<dossier> --list=31,3,15
##   godot --path godot --script res://locomotion/carcass_bites_bench.gd -- --bodies=<dossier> --plan=<json> --shots=<dossier>
##
## `--bodies` : `species.json` et ses recettes. Sans affichage, `--plan` mesure et ne photographie pas.
## Rend `BITES: PASS`. Le banc change la matière du corps ; rien ici n'est appelé par le jeu.

const FRAME := 1.0 / 60.0
const SEED := 54
const MOST := 24
## Taille de la peau d'une bête : celle de `open_herds.gd`.
const PLAYER_SIZE := 0.85
## Au-delà, un os est « presque vertical » : le tour se compte depuis l'avant.
const STEEP := 0.75
## Une image posée : FSR 2 et le duvet.
const SETTLE := 45

var _creature: GDScript = load("res://locomotion/creature.gd")
var _looks: GDScript = load("res://creature/scripts/skin_presets.gd")
var _skin_script: GDScript = load("res://creature/scripts/living_skin.gd")
var _bone_view: GDScript = load("res://creature/build/bone_view.gd")
var _options := {}
var _species := {}
var _bad: Array[String] = []
var _camera: Camera3D
var _down: Shader
var _facts := {}
var _sun: DirectionalLight3D
var _lean := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var cut := argument.trim_prefix("--").split("=", true, 1)
		_options[cut[0]] = cut[1] if cut.size() > 1 else ""
	var folder: String = _options.get("bodies", "")
	var sheet: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("species.json")))
	if not sheet is Dictionary:
		_fail("no species.json in " + folder)
		return
	for entry: Dictionary in sheet["species"]:
		_species[int(entry["number"])] = entry
	_ground()
	await physics_frame
	await physics_frame
	if _options.has("list"):
		for number: String in _options["list"].split(","):
			await _list(int(number))
		_close()
		return
	if DisplayServer.get_name() != "headless":
		_light()
	var plan: Variant = JSON.parse_string(FileAccess.get_file_as_string(_options.get("plan", "")))
	if not plan is Dictionary:
		_fail("no plan")
		return
	for scene: Dictionary in plan["scenes"]:
		await _scene(scene)
	if _options.has("shots"):
		var file := FileAccess.open("%s/%s.json" % [_options["shots"], plan["name"]], FileAccess.WRITE)
		file.store_string(JSON.stringify(_facts, "\t"))
	_close()


func _fail(why: String) -> void:
	_bad.append(why)
	_close()


func _close() -> void:
	print("BITES: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	quit(0 if _bad.is_empty() else 1)


# --- Les corps ---


## Un nombre de JSON est à virgule ; les fiches n'en ont que d'entiers.
func _whole(value: Variant) -> Variant:
	if value is float:
		return int(value)
	if value is Array:
		return value.map(_whole)
	if value is Dictionary:
		var out := {}
		for key: Variant in value:
			out[key] = _whole(value[key])
		return out
	return value


## Le corps, habillé comme dans `open_herds.gd`, et la peau au repos lue avant que `setup` ne la prenne.
func _raise(number: int) -> Dictionary:
	var entry: Dictionary = _whole(_species[number])
	var recipe := FileAccess.get_file_as_bytes(_options["bodies"].path_join(entry["recipe"]))
	var look: Dictionary = _looks.species(entry, PLAYER_SIZE * pow(float(entry["mass_g"]) / entry["player_g"], 1.0 / 3.0))
	look["pattern"]["levels"] = true
	var body: Node3D = _creature.new()
	if not body.grow(recipe, look):
		_bad.append("S%02d refused" % number)
		return {}
	while not body.is_grown():
		await process_frame
	var skin: Dictionary = body._taken.duplicate()
	root.add_child(body)
	body.setup(Vector2.ZERO, PI * 0.5)
	var mass: float = body.motor.mass
	if absf(mass - entry["mass_g"] / 1000.0) > 0.5:
		_bad.append("S%02d weighs %.1f kg, sheet %.1f" % [number, mass, entry["mass_g"] / 1000.0])
	if _camera != null and not _facts.has("video"):
		_facts["video"] = "%s, FSR2 %s, scale %.2f, msaa %d, shadow atlas 4096, sun 42 degrees high" % [
			root.size, root.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2, root.scaling_3d_scale, root.msaa_3d
		]
		print("VIDEO: ", _facts["video"])
	print("BITES: S%02d %s, %s, %.1f kg, cover %s, fur %d, %d vertices" % [
		number, entry["name"], entry["stature"], mass, entry["cover"], entry["fur"], skin["vertices"].size()
	])
	return {"body": body, "skin": skin, "number": number, "mass": mass}


func _list(number: int) -> void:
	var one := await _raise(number)
	if one.is_empty():
		return
	var plan: RefCounted = one["body"].plan
	var roles := {}
	for i: int in plan.trunk:
		roles[i] = "trunk"
	for i: int in plan.neck:
		roles[i] = "neck"
	for i: int in plan.tail:
		roles[i] = "tail"
	roles[plan.head] = "head"
	for leg: RefCounted in plan.legs:
		for i: int in leg.bones:
			roles[i] = "leg g%d %s" % [leg.girdle, {leg.root: "root", leg.upper: "upper", leg.lower: "lower", leg.metapod: "metapod", leg.paw: "paw"}.get(i, "?")]
	for i: int in plan.bones.size():
		var b: RefCounted = plan.bones[i]
		print("BONE S%02d %2d %-16s side %2d long %.3f r %.3f>%.3f head (%.2f %.2f %.2f) dir (%.2f %.2f %.2f)" % [
			number, i, roles.get(i, "-"), b.side, b.length(), b.radius_head, b.radius_tail,
			b.head.x, b.head.y, b.head.z, b.direction().x, b.direction().y, b.direction().z
		])
	_mouth(one)
	one["body"].queue_free()


## La gueule : longueur de la fente (lèvre à commissure) et largeur de la chair à sa hauteur, en trois points.
func _mouth(one: Dictionary) -> void:
	var mouth: Vector4 = one["skin"]["mouth"]
	var wide := [0.0, 0.0, 0.0]
	for p: Vector3 in one["skin"]["vertices"]:
		var back := (mouth.x - p.z) / maxf(mouth.z, 1e-4)
		var line := mouth.y + mouth.w * (mouth.x - p.z)
		if absf(p.y - line) > mouth.z * 0.12:
			continue
		for k in 3:
			if absf(back - [0.2, 0.5, 0.9][k]) < 0.12:
				wide[k] = maxf(wide[k], absf(p.x) * 2.0)
	print("MOUTH S%02d %.1f kg: slit %.0f mm, wide %.0f mm near the tip, %.0f half way, %.0f at the corner" % [
		one["number"], one["mass"], mouth.z * 1000, wide[0] * 1000, wide[1] * 1000, wide[2] * 1000
	])
	# La ligne des lèvres exacte : où les arêtes du maillage traversent la fente.
	var points: PackedVector3Array = one["skin"]["vertices"]
	var indices: PackedInt32Array = one["skin"]["indices"]
	var lips := PackedFloat32Array()
	lips.resize(11)
	for t in range(0, indices.size(), 3):
		for k in 3:
			var a := points[indices[t + k]]
			var b := points[indices[t + (k + 1) % 3]]
			var ha := a.y - mouth.y - mouth.w * (mouth.x - a.z)
			var hb := b.y - mouth.y - mouth.w * (mouth.x - b.z)
			if ha * hb > 0.0 or ha == hb:
				continue
			var p := a.lerp(b, ha / (ha - hb))
			var slot := roundi((mouth.x - p.z) / maxf(mouth.z, 1e-4) * 10.0)
			if slot >= 0 and slot <= 10:
				lips[slot] = maxf(lips[slot], absf(p.x) * 2000.0)
	var told := Array(lips).map(func(x: float) -> String: return "%.0f" % x)
	print("LIPS S%02d from tip to corner, mm: %s" % [one["number"], ", ".join(told)])


## Les côtes de `bone_view` sont au milieu de la chair, pour la pousse. Ici on les ouvre jusqu'à `RIB_UNDER` de la peau.
## Dans le jeu, c'est à la table de chair et à `bone_view` de s'accorder sur leur place.
const RIB_UNDER := 0.84


func _spread_ribs(view: RefCounted, plan: RefCounted, skin: Dictionary) -> void:
	for piece: RefCounted in view.pieces:
		if not piece.key.contains("rib"):
			continue
		var bone: RefCounted = plan.bones[piece.bone]
		var at: Transform3D = bone.rest * Transform3D(piece.basis, piece.origin)
		var axis: Vector3 = bone.direction()
		var widest := Vector3.ZERO
		for p: Vector3 in piece.mesh.get_faces():
			var q := at * p
			if absf(q.x) > absf(widest.x):
				widest = q
		var hit := _leave(widest - Vector3(widest.x, 0, 0), Vector3(signf(widest.x), 0, 0), skin)
		if hit.is_empty():
			continue
		# Chaque côte à sa façon : plus ou moins ouverte, penchée et courbe. Égales, elles font une échelle.
		var dice := RandomNumberGenerator.new()
		dice.seed = hash(piece.key)
		var open: float = hit[0] * (RIB_UNDER + dice.randf_range(-0.045, 0.02)) / absf(widest.x)
		var middle: Vector3 = bone.head + axis * (widest - bone.head).dot(axis)
		var lean := dice.randf_range(-0.16, 0.10)
		var bow := dice.randf_range(0.5, 1.1)
		var stout := dice.randf_range(1.0, 1.5)
		var arrays: Array = piece.mesh.surface_get_arrays(0)
		var bent: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in bent.size():
			var q := at * bent[i] - middle
			q = Vector3(q.x * open, q.y * lerpf(1.0, open, 0.8), q.z * stout)
			q.z += q.y * lean - bow * q.y * q.y
			bent[i] = middle + q
		arrays[Mesh.ARRAY_VERTEX] = bent
		var tool := SurfaceTool.new()
		tool.create_from_arrays(arrays)
		tool.generate_normals()
		var free_at: Transform3D = bone.rest.affine_inverse()
		piece.mesh = tool.commit()
		piece.node.mesh = piece.mesh
		piece.node.transform = free_at
		piece.basis = free_at.basis
		piece.origin = free_at.origin


# --- La place d'une bouchée ---


## Direction du tour `turn_pm` autour de l'os. Axe (tronc, cou, queue) : 0 le dos, 250 la gauche ; membre presque
## vertical : 0 l'avant. Une queue qui pend droit a son dos vers l'arrière.
func _turn_way(bone: RefCounted, turn_pm: int) -> Vector3:
	var axis: Vector3 = bone.direction()
	var zero := Vector3.UP
	if bone.kind == 1 and absf(axis.y) > STEEP:
		zero = Vector3(0, 0, 1)
	elif absf(axis.y) > 0.995:
		zero = Vector3(0, 0, -1)
	zero = (zero - axis * zero.dot(axis)).normalized()
	var left := zero.cross(axis)
	if left.x < 0.0:
		left = -left
	return zero.rotated(zero.cross(left).normalized(), TAU * turn_pm / 1000.0)


## Première sortie de la peau depuis `from` : [distance, normale lissée, triangle, parts, point], ou vide.
func _leave(from: Vector3, way: Vector3, skin: Dictionary) -> Array:
	var points: PackedVector3Array = skin["vertices"]
	var normals: PackedVector3Array = skin["normals"]
	var indices: PackedInt32Array = skin["indices"]
	var best := INF
	var found := []
	for t in range(0, indices.size(), 3):
		if normals[indices[t]].dot(way) <= 0.0:
			continue
		var a := points[indices[t]]
		var b := points[indices[t + 1]]
		var c := points[indices[t + 2]]
		var hit: Variant = Geometry3D.ray_intersects_triangle(from, way, a, b, c)
		if hit == null:
			continue
		var far := from.distance_to(hit)
		if far < best:
			best = far
			var share := Geometry3D.get_triangle_barycentric_coords(hit, a, b, c)
			var out := normals[indices[t]] * share.x + normals[indices[t + 1]] * share.y + normals[indices[t + 2]] * share.z
			found = [far, out.normalized(), t, share, hit]
	return found


## Les os de `bone_view` au repos, en triangles.
func _bones_at_rest(view: RefCounted, plan: RefCounted) -> PackedVector3Array:
	var out := PackedVector3Array()
	for piece: RefCounted in view.pieces:
		var at: Transform3D = plan.bones[piece.bone].rest * Transform3D(piece.basis, piece.origin)
		var faces: PackedVector3Array = piece.mesh.get_faces()
		out.append_array(at * faces)
	return out


## De la peau au premier os, en descendant : le plus court d'un faisceau de neuf rayons. INF : aucun os.
func _gap(at: Vector3, away: Vector3, spread: float, bones: PackedVector3Array) -> float:
	var side := away.cross(Vector3.UP if absf(away.y) < 0.8 else Vector3.RIGHT).normalized()
	var least := INF
	for t in range(0, bones.size(), 3):
		if bones[t].distance_squared_to(at) > 0.25:
			continue
		for k in 9:
			var from := at if k == 0 else at + side.rotated(away, TAU * k / 8.0) * spread
			var hit: Variant = Geometry3D.ray_intersects_triangle(from, -away, bones[t], bones[t + 1], bones[t + 2])
			if hit != null:
				least = minf(least, from.distance_to(hit))
	return least


## Une bouchée de la règle (entiers) devient ce que lit le shader.
func _place(one: Dictionary, bones: PackedVector3Array, bite: Dictionary) -> Dictionary:
	var skin: Dictionary = one["skin"]
	var plan: RefCounted = one["body"].plan
	var bone: RefCounted = plan.bones[int(bite["bone"])]
	var way := _turn_way(bone, int(bite["turn"]))
	var along: float = bite["along"] / 1000.0
	var asked := along
	var hit := []
	# Au-delà du bout d'un os, l'axe peut sortir du corps : on revient vers le milieu jusqu'à y être.
	for k in 60:
		hit = _leave(bone.head + bone.direction() * bone.length() * along, way, skin)
		if not hit.is_empty():
			break
		along = move_toward(along, 0.5, 0.02)
	if hit.is_empty():
		_bad.append("bite finds no skin on bone %d" % bite["bone"])
		return {}
	var at: Vector3 = hit[4]
	var away: Vector3 = hit[1]
	# La gueule, à plat sur la peau : 0 vers le bout de l'os, 250 vers le tour qui croît.
	var ahead: Vector3 = bone.direction() - away * bone.direction().dot(away)
	if ahead.length() < 0.15:
		ahead = way - away * way.dot(away)
	ahead = ahead.normalized().rotated(away, TAU * bite.get("twist", 0) / 1000.0)
	var wide: float = bite["wide_mm"] / 2000.0
	var long: float = bite["long_mm"] / 2000.0
	if bite.has("share"):
		# Patte fine : en travers, pas plus que cette part de l'épaisseur.
		wide = minf(wide, hit[0] * bite["share"])
		long = minf(long, wide * bite.get("slim", 1.0))
	var gap := _gap(at, away, minf(wide, long) * 0.45, bones)
	var shaft: float = minf((bone.radius_head + bone.radius_tail) * 0.11, bone.length() * 0.11)
	if one["body"].plan.trunk.has(int(bite["bone"])):
		shaft = (bone.radius_head + bone.radius_tail) * 0.018 # une côte, ouverte
	var deep: float = bite["deep_mm"] / 1000.0
	# La règle 5 : jamais au-delà de l'os, à demi pris dans la chair.
	var most := minf(hit[0] * 0.8, gap + shaft * 1.1)
	if plan.trunk.has(int(bite["bone"])) and gap > hit[0] * 0.3:
		most = minf(most, hit[0] * 0.2) # le ventre, sans côtes : sa paroi, jamais la cavité
	elif plan.neck.has(int(bite["bone"])):
		most = minf(most, hit[0] * 0.5)
	most = minf(most, long * 2.4) # une petite bouche ne fore pas
	var placed := {
		"at": at, "away": away, "ahead": ahead, "wide": wide, "long": long, "deep": minf(deep, most), "tear": 0.0, "asked_deep": deep,
		"thick": hit[0], "gap": gap, "bone": int(bite["bone"]), "name": bite["name"], "seed": float(bite.get("seed", 1)) * 3.7,
		"layer": 2 if deep >= gap else 1, "slid": along - asked, "view": bite.get("view", ""), "grain": bone.direction(),
	}
	placed["turn"] = _posed(one, hit[2], hit[3], at)
	placed.merge(_grain(skin, placed))
	placed["tear"] = bite.get("tear_mm", 0) / 1000.0
	placed["asked_tear"] = placed["tear"]
	placed["mouth"] = int(bite.get("mouth", 4))
	placed["tear"] = _hold(skin, placed)
	placed["sag"] = _sag(skin, placed)
	if placed["asked_tear"] > 0.0:
		print("TEAR S%02d %s asked %.0f mm, held %.0f" % [one["number"], bite["name"], placed["asked_tear"] * 1000, placed["tear"] * 1000])
	var line := "BITE S%02d %-12s bone %2d along %5d turn %3d (slid %+.2f) | r %.0fx%.0f mm deep %.0f of %.0f | skin-axis %.0f, skin-bone %.0f mm | %d vertices in it, %d moved, edge %.1f mm, levels %s"
	print(line % [
		one["number"], bite["name"], bite["bone"], bite["along"], bite["turn"], placed["slid"], wide * 1000, long * 1000,
		placed["deep"] * 1000, deep * 1000, hit[0] * 1000, gap * 1000 if gap < INF else -1.0, placed["inside"], placed["moved"],
		placed["edge_mm"], placed["levels"]
	])
	return placed


## Jusqu'où la peau porte la lanière : elle s'arrête où le relief se dérobe ou remonte sur un autre membre.
func _hold(skin: Dictionary, bite: Dictionary) -> float:
	var points: PackedVector3Array = skin["vertices"]
	var across: Vector3 = bite["away"].cross(bite["ahead"])
	var trail := PackedFloat32Array()
	var last := 0.0
	var k := 0
	while k * 0.02 < bite["long"] + bite["tear"]:
		k += 1
		var y := -k * 0.02
		var near := INF
		var high := 0.0
		var turned := 1.0
		for i in points.size():
			var off: Vector3 = points[i] - bite["at"]
			var miss := Vector2(off.dot(across), off.dot(bite["ahead"]) - y).length_squared()
			if miss < near and absf(off.dot(bite["away"]) - last) < 0.10 and skin["normals"][i].dot(bite["away"]) > 0.0:
				near = miss
				high = off.dot(bite["away"])
				turned = skin["normals"][i].dot(bite["away"])
		# La pente sur les douze derniers centimètres : au-delà de sept dixièmes, on grimpe sur l'épaule ou la cuisse.
		trail.append(high)
		var climb: float = (high - trail[maxi(trail.size() - 7, 0)]) / 0.12
		if -y > bite["long"] and (near > 0.0025 or turned < 0.5 or climb > 0.72):
			print("TEAR stops at %.0f mm: near %.0f, turned %.2f, climb %.2f" % [-y * 1000, sqrt(near) * 1000, turned, climb])
			return maxf(-y - bite["long"] - 0.03, 0.0)
		last = high
	return bite["tear"]


## Le galbe de la peau sous la bouchée et sa lanière : trois nombres, par moindres carrés.
func _sag(skin: Dictionary, bite: Dictionary) -> Vector3:
	var across: Vector3 = bite["away"].cross(bite["ahead"])
	var m := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	var right := Vector3.ZERO
	var points: PackedVector3Array = skin["vertices"]
	for i in points.size():
		var off: Vector3 = points[i] - bite["at"]
		var x := off.dot(across)
		var y: float = off.dot(bite["ahead"])
		if absf(x) > bite["wide"] * 1.4 or y > bite["long"] * 1.3 or y < -bite["long"] * 1.3 - bite["tear"]:
			continue
		if skin["normals"][i].dot(bite["away"]) < 0.25 or absf(off.dot(bite["away"])) > bite["thick"]:
			continue
		# En décimètres : les puissances quatrièmes restent loin de zéro.
		var row := Vector3(x * x, y * y, x * y) * 100.0
		m.x += row * row.x
		m.y += row * row.y
		m.z += row * row.z
		right -= row * off.dot(bite["away"])
	return m.inverse() * right * 100.0 if absf(m.determinant()) > 1e-9 else Vector3.ZERO


## Rotation et place, du repos à la pose couchée, mêlées comme la peau : [quaternion, point posé], repère du squelette.
func _posed(one: Dictionary, triangle: int, share: Vector3, at: Vector3) -> Array:
	var skeleton: Skeleton3D = one["body"]._skeleton
	var skin: Dictionary = one["skin"]
	var slots: int = skin["bones"].size() / skin["vertices"].size()
	var sum := Vector3.ZERO
	var turn := Vector4.ZERO
	for k in 3:
		var v: int = skin["indices"][triangle + k]
		for s in slots:
			var w: float = skin["weights"][v * slots + s] * share[k]
			var b: int = skin["bones"][v * slots + s]
			if w <= 0.0 or b >= one["body"].plan.bones.size():
				continue
			var move: Transform3D = skeleton.get_bone_global_pose(b) * one["body"].plan.bones[b].rest.affine_inverse()
			sum += move * at * w
			var q := move.basis.get_rotation_quaternion()
			var as_vector := Vector4(q.x, q.y, q.z, q.w)
			turn += as_vector * w * (-1.0 if turn.dot(as_vector) < 0.0 else 1.0)
	return [turn.normalized(), sum]


## Le grain du maillage sous la bouchée : sommets dedans, sommets qui bougent, arête moyenne, et par niveau de détail.
func _grain(skin: Dictionary, bite: Dictionary) -> Dictionary:
	var points: PackedVector3Array = skin["vertices"]
	var most := maxf(bite["wide"], bite["long"])
	var inside := {}
	var moved := 0
	var across: Vector3 = bite["away"].cross(bite["ahead"])
	for i in points.size():
		var off: Vector3 = points[i] - bite["at"]
		if off.length() > most * 1.3:
			continue
		var high: float = off.dot(bite["away"])
		var q := Vector2(off.dot(across) / bite["wide"], off.dot(bite["ahead"]) / bite["long"]).length()
		if q >= 1.0 or high < -maxf(bite["deep"], most * 0.6):
			continue
		inside[i] = true
		if high + bite["deep"] * sqrt(1.0 - q * q) > 0.0:
			moved += 1
	var total := 0.0
	var edges := 0
	var indices: PackedInt32Array = skin["indices"]
	for t in range(0, indices.size(), 3):
		if points[indices[t]].distance_to(bite["at"]) > maxf(most, 0.07) * 1.2:
			continue
		for k in 3:
			total += points[indices[t + k]].distance_to(points[indices[t + (k + 1) % 3]])
			edges += 1
	var levels := []
	var lods: Dictionary = skin.get("lods", {})
	for size: Variant in lods:
		var seen := {}
		for i: int in lods[size]:
			if inside.has(i):
				seen[i] = true
		levels.append([snappedf(float(size), 0.001), seen.size()])
	return {"inside": inside.size(), "moved": moved, "edge_mm": total / maxi(edges, 1) * 1000.0, "levels": levels}


# --- Une scène : un corps, ses bouchées, ses vues ---


func _scene(scene: Dictionary) -> void:
	var one := await _raise(int(scene["species"]))
	if one.is_empty():
		return
	var body: Node3D = one["body"]
	if scene.has("portrait"):
		await _portrait(one)
		body.queue_free()
		await process_frame
		return
	body.lie_dead(int(scene.get("side", 1)), SEED)
	for k in 30:
		body.advance(FRAME)
		await process_frame
	if not body.is_settled():
		_bad.append("S%02d does not lie" % one["number"])
		return
	var view: RefCounted = _bone_view.new()
	view.shape(body.plan, one["skin"]["eyes"], one["skin"]["mouth"])
	view.attach(body._skeleton)
	view.grow(2.0)
	view._material.shader = load("res://creature/shaders/bone_bitten.gdshader")
	_spread_ribs(view, body.plan, one["skin"])
	var bones := _bones_at_rest(view, body.plan)
	# Plusieurs jeux de bouchées sur le même corps, vus du même endroit.
	for part: Dictionary in scene.get("sets", [scene]):
		var bites: Array[Dictionary] = []
		for asked: Dictionary in part["bites"]:
			var placed := _place(one, bones, asked)
			if not placed.is_empty():
				bites.append(placed)
		_facts["S%02d%s" % [one["number"], part.get("tag", "")]] = bites.map(_told)
		if _options.has("shots") and _camera != null and not bites.is_empty():
			var merged := scene.duplicate()
			merged.merge(part, true)
			_lean = merged.get("lean", 0) / 1000.0
			await _shoot(merged, one, view, bites)
	body.queue_free()
	await process_frame


## La tête de celui qui mord, de profil.
func _portrait(one: Dictionary) -> void:
	if _camera == null:
		return
	var body: Node3D = one["body"]
	for k in 20:
		body.advance(FRAME)
		await process_frame
	while not _skin_script.down_ready():
		await process_frame
	var head: RefCounted = body.plan.bones[body.plan.head]
	var at: Transform3D = body._skeleton.global_transform * body._skeleton.get_bone_global_pose(body.plan.head)
	var middle: Vector3 = at * (head.rest.affine_inverse() * head.head.lerp(head.tail, 0.5))
	await _snap("S%02d-tete" % one["number"], middle, Vector3(0.35, 0.12, -1.0).normalized(), maxf(head.length(), 0.12) * 2.6, 32.0)


func _told(bite: Dictionary) -> Dictionary:
	var out := {}
	for key: String in ["name", "bone", "wide", "long", "deep", "asked_deep", "thick", "gap", "layer", "slid", "inside", "moved", "edge_mm", "levels"]:
		out[key] = bite[key]
	out["gap"] = minf(out["gap"], 9.9)
	return out


## Pose ou retire les bouchées. Sans bouchée, la peau est celle du jeu.
func _wear(one: Dictionary, view: RefCounted, bites: Array) -> void:
	var skin: Node = one["body"]._skin
	var bitten := not bites.is_empty()
	var shown := _bared(one, view, bites)
	for piece: RefCounted in view.pieces:
		piece.node.visible = bitten and shown.has(piece)
	skin._material.shader = load("res://creature/shaders/skin_bitten.gdshader") if bitten else load("res://creature/shaders/skin.gdshader")
	var wearers: Array[ShaderMaterial] = [skin._material]
	if skin._fluff != null:
		skin._fluff.shader = _down_bitten() if bitten else load("res://creature/shaders/down.gdshader")
		wearers.append(skin._fluff)
	if not bitten:
		return
	var rows := {"bite_at": [], "bite_out": [], "bite_ahead": [], "bite_wide": [], "bite_turn": [], "bite_grain": [], "bite_sag": []}
	var box := AABB(bites[0]["at"], Vector3.ZERO)
	var reach := 0.0
	for bite: Dictionary in bites:
		var at: Vector3 = bite["at"]
		rows["bite_at"].append(Vector4(at.x, at.y, at.z, bite["deep"]))
		rows["bite_out"].append(Vector4(bite["away"].x, bite["away"].y, bite["away"].z, bite["seed"]))
		rows["bite_ahead"].append(Vector4(bite["ahead"].x, bite["ahead"].y, bite["ahead"].z, bite["long"]))
		rows["bite_wide"].append(Vector4(bite["wide"], bite["layer"], bite["tear"], bite["mouth"]))
		rows["bite_sag"].append(Vector4(bite["sag"].x, bite["sag"].y, bite["sag"].z, 0.0))
		rows["bite_turn"].append(bite["turn"][0])
		rows["bite_grain"].append(Vector4(bite["grain"].x, bite["grain"].y, bite["grain"].z, bite["edge_mm"] / 1000.0))
		box = box.expand(at)
		box = box.expand(at - bite["ahead"] * bite["tear"])
		reach = maxf(reach, bite["long"] + bite["wide"] * 1.6)
	var middle := box.get_center()
	var thin := _thin(one)
	for material in wearers:
		for key: String in thin:
			material.set_shader_parameter(key, thin[key])
		for key: String in rows:
			var packed := PackedVector4Array(rows[key])
			packed.resize(MOST)
			material.set_shader_parameter(key, packed)
		material.set_shader_parameter("bite_count", bites.size())
		material.set_shader_parameter("bite_hull", Vector4(middle.x, middle.y, middle.z, box.size.length() * 0.5 + reach))


## Le creux en `q`, sans bruit : `bite_shape` du shader, pour le choix des os. À garder d'accord avec lui.
func _depth(bite: Dictionary, q: Vector2) -> float:
	var l: float = bite["long"]
	var w: float = bite["wide"]
	var tear: float = bite["tear"]
	var u := clampf(q.y / l, -1.0, 1.0)
	var torn := clampf((-l - q.y) / tear, 0.0, 1.0) if tear > 0.0 else 0.0
	var half := w
	var fall := 1.0
	match int(bite["mouth"]):
		0: half = w * sqrt(maxf(1.0 - pow((u + 1.0) * 0.5, 2.4), 0.0))
		1: half = w * (1.0 - 0.14 * (u + 1.0))
		2: fall = 0.62
		3: half = w * (1.0 - u) * 0.5
		4: half = w * sqrt(maxf(1.0 - u * u, 0.0))
	half *= lerpf(1.0, 0.42, pow(torn, 1.5))
	var rear := tear + l + q.y
	if absf(q.x) >= half or q.y >= l or rear <= 0.0:
		return 0.0
	var deep: float = bite["deep"] * fall * pow(1.0 - pow(q.x / half, 2.0), 0.42 if bite["layer"] == 2 else 0.55)
	deep *= sqrt(clampf((l - q.y) / (0.38 * l), 0.0, 1.0))
	var own := sqrt(clampf((l + q.y) / (0.75 * l), 0.0, 1.0))
	if tear > 0.0:
		own = maxf(own, lerpf(1.0, 0.10, pow(clampf((0.1 * l - q.y) / (1.1 * l + tear), 0.0, 1.0), 0.8)))
	return deep * own


## Les os que les creux mettent à nu : sur quatre centimètres au moins, et des côtes par deux au moins. Un seul bout qui
## perce la chair se lit comme un éclat.
func _bared(one: Dictionary, view: RefCounted, bites: Array) -> Dictionary:
	var plan: RefCounted = one["body"].plan
	var shown := {}
	for bite: Dictionary in bites:
		var ribs := []
		for piece: RefCounted in view.pieces:
			if shown.has(piece):
				continue
			var at: Transform3D = plan.bones[piece.bone].rest * Transform3D(piece.basis, piece.origin)
			var box := AABB()
			var some := false
			for p: Vector3 in piece.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				var off: Vector3 = at * p - bite["at"]
				var q := Vector2(off.dot(bite["away"].cross(bite["ahead"])), off.dot(bite["ahead"]))
				var sag: Vector3 = bite["sag"]
				var under: float = -off.dot(bite["away"]) - sag.x * q.x * q.x - sag.y * q.y * q.y - sag.z * q.x * q.y
				if under > -0.05 and under < _depth(bite, q) - 0.001:
					box = box.expand(off) if some else AABB(off, Vector3.ZERO)
					some = true
			if some and box.size.length() > minf(0.04, bite["long"]):
				if piece.key.contains("rib"):
					ribs.append(piece)
				else:
					shown[piece] = true
		if ribs.size() >= 2:
			for piece: RefCounted in ribs:
				shown[piece] = true
	return shown


## La maigreur par os, telle que la règle la donnera, et ce qui reste du rayon quand la chair est partie.
func _thin(one: Dictionary) -> Dictionary:
	var plan: RefCounted = one["body"].plan
	var skeleton: Skeleton3D = one["body"]._skeleton
	var keep := {}
	for i: int in plan.trunk:
		keep[i] = 0.88
	keep[plan.trunk[0]] = 0.78 # les lombes et le creux du flanc
	for i: int in plan.neck:
		keep[i] = 0.62
	for i: int in plan.tail:
		keep[i] = 0.60
	keep[plan.head] = 0.95
	for leg: RefCounted in plan.legs:
		keep[leg.root] = 0.78
		keep[leg.upper] = 0.56
		keep[leg.lower] = 0.56
		keep[leg.metapod] = 0.88
	var head := PackedVector4Array()
	var tail := PackedVector4Array()
	var way := PackedVector4Array()
	for i in 80:
		if i >= plan.bones.size():
			head.append(Vector4.ZERO)
			tail.append(Vector4.ONE)
			way.append(Vector4.ZERO)
			continue
		var b: RefCounted = plan.bones[i]
		head.append(Vector4(b.head.x, b.head.y, b.head.z, _lean))
		tail.append(Vector4(b.tail.x, b.tail.y, b.tail.z, keep.get(i, 0.95)))
		var posed: Basis = (skeleton.get_bone_global_pose(i) * b.rest.affine_inverse()).basis
		var to: Vector3 = (posed * b.direction()).normalized()
		# Le compte des vertèbres de `bone_view.gd`.
		var count := clampi(roundi(b.length() / ((b.radius_head + b.radius_tail) * 0.17)), 2, 7)
		way.append(Vector4(to.x, to.y, to.z, float(count) if plan.trunk.has(i) else 0.0))
	return {"lean_head": head, "lean_tail": tail, "lean_way": way}


## Le duvet du jeu, avec les bouchées. Pour le banc seulement : le jeu aura son fichier, comme `skin_bitten`.
func _down_bitten() -> Shader:
	if _down == null:
		_down = Shader.new()
		_down.code = (load("res://creature/shaders/down.gdshader") as Shader).code.replace(
			"shader_type spatial;", "shader_type spatial;\n#define SKIN_BITTEN"
		).replace('"organic.', '"res://creature/shaders/organic.').replace('"bite.', '"res://creature/shaders/bite.')
	return _down


func _shoot(scene: Dictionary, one: Dictionary, view: RefCounted, bites: Array[Dictionary]) -> void:
	var body: Node3D = one["body"]
	var skeleton: Skeleton3D = body._skeleton
	var tag := "S%02d%s" % [one["number"], scene.get("tag", "")]
	_sun.rotation_degrees.y = scene.get("sun", 35.0)
	while not _skin_script.down_ready():
		await process_frame
	_wear(one, view, bites)
	var frame: Dictionary = body.lying_frame()
	var span: float = maxf(frame.get("front", 1.0) + frame.get("back", 1.0), 1.0)
	var trunk: PackedInt32Array = body.plan.trunk
	var middle: Vector3 = skeleton.global_transform * skeleton.get_bone_global_pose(trunk[trunk.size() / 2]).origin
	# L'horizontale vers le ventre ou le dos : là où regardent en moyenne les bouchées.
	var mean := 0.0
	for bite in bites:
		mean += _world_way(one, bite).z
	var flat := Vector3(0, 0, scene.get("from", 1.0 if mean >= 0.0 else -1.0))
	var views: Array = scene.get("views", ["entier", "2m", "pres", "sans"])
	if views.has("entier"):
		await _snap(tag + "-entier", middle, (flat + Vector3(0, 0.75, 0)).normalized(), span * 1.9, 32.0)
	for bite in bites:
		if bite["view"] == "none":
			continue
		var at: Vector3 = skeleton.global_transform * bite["turn"][1]
		var out := _world_way(one, bite)
		# De côté et de haut, comme on la voit debout : la même règle pour toutes.
		var lie := Vector3(out.x, 0.0, out.z)
		lie = lie.normalized() if lie.length() > 0.6 else flat
		var way := (lie * 0.75 + Vector3(0, 0.66, 0)).normalized()
		if out.y < -0.2:
			way = (lie + Vector3(0, 0.15, 0)).normalized()
		var near := maxf(maxf(bite["wide"], bite["long"]) * 6.0, 0.45)
		if scene.has("near_mm"):
			near = scene["near_mm"] / 1000.0
		# `shift_mm` : viser plus loin le long de la lanière.
		var q: Vector4 = bite["turn"][0]
		var along: Vector3 = skeleton.global_basis * (Quaternion(q.x, q.y, q.z, q.w) * bite["ahead"])
		var aim: Vector3 = at - along * (scene.get("shift_mm", 0) / 1000.0)
		if views.has("2m"):
			await _snap("%s-%s-2m" % [tag, bite["name"]], at, way, 2.0, 32.0)
		await _snap("%s-%s-pres" % [tag, bite["name"]], aim, way, near, 32.0)
		if not views.has("sans"):
			continue
		_wear(one, view, [])
		await _snap("%s-%s-sans" % [tag, bite["name"]], at, way, near, 32.0)
		_wear(one, view, bites)


func _world_way(one: Dictionary, bite: Dictionary) -> Vector3:
	var q: Vector4 = bite["turn"][0]
	return one["body"]._skeleton.global_basis * (Quaternion(q.x, q.y, q.z, q.w) * bite["away"])


func _snap(name: String, at: Vector3, way: Vector3, far: float, fov: float) -> void:
	_camera.fov = fov
	_camera.position = at + way * far
	_camera.look_at(at)
	for k in SETTLE:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_options["shots"], name])


# --- Le plateau ---


func _ground() -> void:
	var slab := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	slab.add_child(shape)
	root.add_child(slab)


## Plein jour neutre : soleil à 42 degrés, ciel clair, même courbe de tons que le monde ouvert.
func _light() -> void:
	VideoSettings.apply(root)
	var sun := DirectionalLight3D.new()
	_sun = sun
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.light_color = Color(1.0, 0.965, 0.91)
	sun.light_energy = 2.6
	sun.light_angular_distance = 0.53
	sun.shadow_enabled = true
	sun.shadow_bias = 0.02
	sun.shadow_normal_bias = 0.6
	sun.directional_shadow_max_distance = 14.0
	RenderingServer.directional_shadow_atlas_set_size(4096, true)
	root.add_child(sun)
	var sky := Sky.new()
	var dome := ProceduralSkyMaterial.new()
	dome.sky_top_color = Color(0.36, 0.50, 0.70)
	dome.sky_horizon_color = Color(0.72, 0.77, 0.82)
	dome.ground_bottom_color = Color(0.24, 0.21, 0.17)
	dome.ground_horizon_color = Color(0.60, 0.60, 0.58)
	sky.sky_material = dome
	var air := Environment.new()
	air.background_mode = Environment.BG_SKY
	air.sky = sky
	air.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	air.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	air.ambient_light_energy = 1.0
	air.tonemap_mode = Environment.TONE_MAPPER_AGX
	air.tonemap_exposure = 1.0
	air.ssao_enabled = true
	air.ssao_radius = 0.6
	air.ssao_intensity = 2.2
	air.ssao_power = 1.6
	air.ssao_light_affect = 0.18
	var world := WorldEnvironment.new()
	world.environment = air
	root.add_child(world)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	var clay := StandardMaterial3D.new()
	var grain := FastNoiseLite.new()
	grain.frequency = 0.02
	grain.fractal_octaves = 5
	var stain := NoiseTexture2D.new()
	stain.noise = grain
	stain.seamless = true
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.30, 0.27, 0.22))
	ramp.set_color(1, Color(0.46, 0.42, 0.34))
	stain.color_ramp = ramp
	clay.albedo_texture = stain
	clay.uv1_scale = Vector3(30, 30, 30)
	clay.roughness = 0.95
	plane.material = clay
	floor_mesh.mesh = plane
	root.add_child(floor_mesh)
	_camera = Camera3D.new()
	_camera.near = 0.02
	root.add_child(_camera)
	_camera.make_current()
