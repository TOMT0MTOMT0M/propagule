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
var _wounds: GDScript = load("res://creature/scripts/wounds.gd")
var _spill: GDScript = load("res://creature/scripts/wound_spill.gd")
var _clay: StandardMaterial3D
var _air: Environment
var _options := {}
var _done := {}
var _species := {}
var _bad: Array[String] = []
var _camera: Camera3D
var _facts := {}
var _sun: DirectionalLight3D
var _lean := 0.0
var _emptied := false


## Une erreur de script n'arrête pas Godot : sans ce compte, une prise cassée finissait par un PASS.
class Errors:
	extends Logger
	var found := PackedStringArray()
	var _lock := Mutex.new()

	func _log_error(
		_function: String, file: String, line: int, code: String, rationale: String, _notify: bool, kind: int, _traces: Array[ScriptBacktrace]
	) -> void:
		if kind != Logger.ERROR_TYPE_WARNING:
			_lock.lock()
			found.append("%s:%d %s" % [file.get_file(), line, rationale if rationale != "" else code])
			_lock.unlock()


var _errors := Errors.new()

## Ce que la tête du mangeur accepte de tourner pour que la lanière tienne, en radians [P].
const YIELD := 0.698


func _initialize() -> void:
	OS.add_logger(_errors)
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
	if not _errors.found.is_empty():
		_bad.append("%d engine errors, first: %s" % [_errors.found.size(), _errors.found[0]])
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
func _raise(number: int, heritage := 0.0) -> Dictionary:
	var entry: Dictionary = _whole(_species[number])
	var recipe := FileAccess.get_file_as_bytes(_options["bodies"].path_join(entry["recipe"]))
	var look: Dictionary = _looks.species(entry, PLAYER_SIZE * pow(float(entry["mass_g"]) / entry["player_g"], 1.0 / 3.0))
	look["pattern"]["levels"] = true
	if heritage > 0.0: # une crête sur l'échine et des antennes, pour voir ce qui est coupé
		look["heritage"] = {"beater": heritage, "retort": 1.0, "garner": 1.0, "ember": 1.0}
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


## Les côtes dessinées sont celles que la table de chair connaît (`rig/flesh_table.rs`) : les deux nombres se comparent.
func _same_ribs() -> void:
	var path := ProjectSettings.globalize_path("res://").path_join("../crates/creature_mesh/src/rig/flesh_table.rs")
	if not FileAccess.file_exists(path):
		print("RIBS: no flesh table here, nothing to compare")
		return
	var text := FileAccess.get_file_as_string(path)
	for name: String in ["RIB_UNDER", "RIB_ROOT"]:
		var found := RegEx.create_from_string("const %s: f32 = ([0-9.]+)" % name).search(text)
		var ours: float = _bone_view.get_script_constant_map()[name]
		if found == null or not is_equal_approx(float(found.get_string(1)), ours):
			_bad.append("%s is %.2f here, %s in flesh_table.rs" % [name, ours, found.get_string(1) if found else "absent"])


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
	if int(bite["bone"]) == plan.trunk[0] and way.y > -0.2:
		most = minf(most, hit[0] * 0.48) # le dos des lombes, sans côtes : jusqu'aux vertèbres, comme la table
	elif plan.trunk.has(int(bite["bone"])) and gap > hit[0] * 0.3:
		most = minf(most, hit[0] * 0.2) # le ventre, sans côtes : sa paroi, jamais la cavité
	most = minf(most, long * 2.4) # une petite bouche ne fore pas
	if bite.has("part_pm"): # un creux de chair seule : tant de millièmes du chemin jusqu'à l'os
		deep = most * bite["part_pm"] / 1000.0
	var placed := {
		"at": at, "away": away, "ahead": ahead, "wide": wide, "long": long, "deep": minf(deep, most), "tear": 0.0, "asked_deep": deep,
		"thick": hit[0], "gap": gap, "bone": int(bite["bone"]), "name": bite["name"], "seed": float(bite.get("seed", 1)) * 3.7,
		"layer": int(bite.get("layer", 2 if deep >= most * 0.98 else 1)), "slid": along - asked, "view": bite.get("view", ""), "grain": bone.direction(),
	}
	placed["turn"] = _posed(one, hit[2], hit[3], at)
	placed["tear"] = bite.get("tear_mm", 0) / 1000.0
	if bite.has("share"):
		placed["tear"] = minf(placed["tear"], minf(long * 4.0, wide * 10.0) - long * 2.0)
	placed["asked_tear"] = placed["tear"]
	placed["mouth"] = int(bite.get("mouth", 4))
	_yield(skin, placed, bone.direction())
	placed.merge(_grain(skin, placed))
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


## La peau cède dans le sens où elle tient : la gueule tourne vers le long de l'os, du plus petit angle qui laisse la
## lanière entière, 40° au plus, parce que la tête du mangeur la suit. Au-delà, elle est plus courte.
func _yield(skin: Dictionary, bite: Dictionary, axis: Vector3) -> void:
	if bite["tear"] <= 0.0:
		return
	var away: Vector3 = bite["away"]
	var from: Vector3 = bite["ahead"]
	var along := (axis - away * axis.dot(away)).normalized()
	var total := from.signed_angle_to(along if from.dot(along) >= 0.0 else -along, away)
	total = clampf(total, -YIELD, YIELD)
	var best := -1.0
	var kept := from
	var turned := 0.0
	# Comme `FleshTable::strip` : des pas de 10°, jamais plus loin que l'os ni que 40°.
	for k in 5:
		var angle := signf(total) * deg_to_rad(10.0 * k)
		if k > 0 and absf(angle) >= absf(total):
			break
		bite["ahead"] = from.rotated(away, angle)
		var held: float = _wounds.carried(skin["vertices"], skin["normals"], skin["vertices"].size(), bite["at"], away, bite["ahead"], bite["long"], bite["tear"])
		if held > best + 0.001:
			best = held
			kept = bite["ahead"]
			turned = angle
		if held >= bite["tear"]:
			break
	bite["ahead"] = kept
	print("TEAR turned %.0f degrees, holds %.0f of %.0f mm" % [rad_to_deg(turned), best * 1000, bite["tear"] * 1000])
	bite["tear"] = best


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
	var one := await _raise(int(scene["species"]), scene.get("heritage", 0.0))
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
	var ribbed: PackedInt32Array = ClassDB.class_call_static("BodyCarcass", "ribbed", body.body)
	print("RIBBED S%02d: %s of trunk %s" % [one["number"], ribbed, body.plan.trunk])
	view.shape(body.plan, one["skin"]["eyes"], one["skin"]["mouth"], body.feet_mesh.merged({"web_from": one["skin"]["vertices"].size(), "ribbed": ribbed}))
	_same_ribs()
	var bones := _bones_at_rest(view, body.plan)
	# Plusieurs jeux de bouchées sur le même corps, vus du même endroit.
	for part: Dictionary in scene.get("sets", [scene]):
		var bites: Array[Dictionary] = []
		for asked: Dictionary in part["bites"]:
			var placed := _place(one, bones, asked)
			if not placed.is_empty():
				bites.append(placed)
		_facts["S%02d%s" % [one["number"], part.get("tag", "")]] = bites.map(_told)
		if _options.has("strips") and not bites.is_empty():
			var held := _open(one)
			var piece: MeshInstance3D = held.morsel(bites[0])
			var laid := piece.mesh.surface_get_arrays(0)
			var text := JSON.stringify({"p": Array(laid[0]).map(func(v: Vector3) -> Array: return [v.x, v.y, v.z]), "uv": Array(laid[4]).map(func(v: Vector2) -> Array: return [v.x, v.y]), "uv2": Array(laid[5]).map(func(v: Vector2) -> Array: return [v.x, v.y]), "coat": Array(laid[6]), "i": Array(laid[12]), "level": held._wearers[0].get_shader_parameter("mark_level"), "soft": held._wearers[0].get_shader_parameter("mark_soft"), "amount": held._wearers[0].get_shader_parameter("mark_amount")})
			FileAccess.open("%s/strip-S%02d%s.json" % [_options["strips"], one["number"], part.get("tag", "")], FileAccess.WRITE).store_string(text)
			# La borne de l'image, sur des lanières que la règle aurait données trop longues.
			for bite in bites:
				var asked := bite.duplicate()
				asked["tear"] = bite["tear"] + 0.12
				print("OVER S%02d %s: asked %.0f mm, shown %.0f" % [one["number"], bite["name"], asked["tear"] * 1000, held._tear(asked) * 1000])
			print("TRIMMED S%02d: %d strips of %d cut back to the skin" % [one["number"], held.trimmed, bites.size()])
			held.close()
			one.erase("wounds")
		if _options.has("dump"):
			_dump(one, bites, "%s/S%02d%s.json" % [_options["dump"], one["number"], part.get("tag", "")])
		if _options.has("shots") and _camera != null and not bites.is_empty():
			var merged := scene.duplicate()
			merged.merge(part, true)
			_lean = merged.get("lean", 0) / 1000.0
			_emptied = merged.get("emptied", false)
			if merged.has("story"):
				await _story(merged, one, bites)
			else:
				await _shoot(merged, one, bites)
	body.queue_free()
	await process_frame


## Les creux et la peau au repos, pour mesurer hors du jeu ce que l'image enlève (`ecart.py` du dossier de la carcasse).
func _dump(one: Dictionary, bites: Array[Dictionary], path: String) -> void:
	var flat := func(v: Vector3) -> Array: return [v.x, v.y, v.z]
	var holes := []
	for bite in bites:
		var told := {}
		for key: String in ["at", "away", "ahead", "sag"]:
			told[key] = flat.call(bite[key])
		for key: String in ["wide", "long", "deep", "tear", "thick", "layer", "mouth", "name"]:
			told[key] = bite[key]
		holes.append(told)
	var skin: Dictionary = one["skin"]
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"holes": holes,
		"mass": one["mass"],
		"points": (skin["vertices"] as PackedVector3Array).to_byte_array().hex_encode(),
		"normals": (skin["normals"] as PackedVector3Array).to_byte_array().hex_encode(),
		"indices": (skin["indices"] as PackedInt32Array).to_byte_array().hex_encode(),
	}))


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


## Pose ou retire les bouchées, par le chemin du jeu (`wounds.gd`). Sans bouchée, la peau est celle du jeu.
func _wear(one: Dictionary, bites: Array[Dictionary]) -> void:
	if one.has("wounds"):
		one["wounds"].close()
		one.erase("wounds")
	if bites.is_empty():
		return
	var body: Node3D = one["body"]
	var wounds := _open(one)
	var list := _rule_list(bites)
	var turns := _turns(bites)
	var lean := PackedInt32Array()
	lean.resize(80)
	lean.fill(roundi(_lean * 1000.0))
	if _emptied:
		lean = _leanness(body.plan)
		wounds.lean_shown = 1.0
	wounds.mark(list, lean, roundi(1000.0 * (1.0 - _lean)))
	wounds.carry(turns)
	# Les os viennent d'un fil, la maigreur d'une seconde et demie.
	while wounds.is_processing():
		await process_frame
	print("TRIMMED S%02d: %d strips of %d cut back to the skin" % [one["number"], wounds.trimmed, wounds.holes.filter(func(h: RefCounted) -> bool: return h.tear > 0.0).size()])
	_tell_bones(wounds)
	var organs: Node3D = body._skin.get("_organs")
	if organs != null:
		var cut := 0
		var all := 0
		for sown: Array in organs._sown:
			cut += sown[2].size()
			all += (sown[1].size() - 2) / 2
		print("ORGANS S%02d: %d strands cut of %d" % [one["number"], cut, all])


## Ce que la règle dirait, à peu près, quand cette part du corps est mangée : ventre, puis cage et cuisses, hanche ; le cou
## et les bas de pattes après tout le reste.
func _leanness(plan: RefCounted) -> PackedInt32Array:
	var lean := PackedInt32Array()
	lean.resize(80)
	var told := func(bone: int, gain: float, late: float) -> void:
		if bone >= 0 and bone < 80:
			lean[bone] = roundi(1000.0 * clampf(_lean * gain - late, 0.0, 1.0))
	for i: int in plan.trunk:
		told.call(i, 1.25, 0.15)
	told.call(plan.trunk[0], 1.5, 0.0)
	for i: int in plan.neck:
		told.call(i, 1.3, 0.35)
	for leg: RefCounted in plan.legs:
		told.call(leg.root, 1.05, 0.05)
		told.call(leg.upper, 1.2, 0.05)
		told.call(leg.lower, 0.7, 0.0)
	return lean


func _open(one: Dictionary) -> Node:
	var body: Node3D = one["body"]
	var wounds: Node = _wounds.new()
	wounds.setup(body._skin, body.plan, body._skeleton, body.feet_mesh, int(one["number"]), body.body)
	one["wounds"] = wounds
	return wounds


## Ces bouchées comme la règle les donne à `mark`. `bare` : des marques de dents, rien d'ouvert.
func _rule_list(bites: Array, bare := false) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for bite: Dictionary in bites:
		var made := bite.duplicate()
		made["fibre"] = bite["grain"]
		made["edge"] = bite["edge_mm"] / 1000.0
		if bare:
			made["deep"] = 0.0
			made["tear"] = 0.0
		list.append(made)
	return list


func _turns(bites: Array) -> Array[Quaternion]:
	var turns: Array[Quaternion] = []
	for bite: Dictionary in bites:
		var q: Vector4 = bite["turn"][0]
		turns.append(Quaternion(q.x, q.y, q.z, q.w))
	return turns


# --- Les gestes : ce qui bouge, image par image ---


## Un geste vu du même endroit, dans l'ordre : `marks`, `tug`, `gave`, `stain`, `flap` ou `merge`.
func _story(scene: Dictionary, one: Dictionary, bites: Array[Dictionary]) -> void:
	var body: Node3D = one["body"]
	var skeleton: Skeleton3D = body._skeleton
	var first := bites[0]
	var tag: String = "S%02d-%s%s" % [one["number"], scene["story"], scene.get("tag2", "")]
	while not _skin_script.down_ready():
		await process_frame
	if one.has("wounds"):
		one["wounds"].close()
		one.erase("wounds")
	var at: Vector3 = skeleton.global_transform * first["turn"][1]
	var out := _world_way(one, first)
	var q: Vector4 = first["turn"][0]
	var ahead: Vector3 = skeleton.global_basis * (Quaternion(q.x, q.y, q.z, q.w) * first["ahead"])
	var lie := Vector3(out.x, 0.0, out.z).normalized() if Vector2(out.x, out.z).length() > 0.3 else Vector3.BACK
	var way := (lie * 0.75 + Vector3(0, 0.66, 0)).normalized()
	if scene.get("low", false):
		way = (lie.rotated(Vector3.UP, 1.1) + Vector3(0, 0.22, 0)).normalized() # de profil : ce qui dépasse du corps
	var far: float = scene.get("far_mm", 2000) / 1000.0
	var aim := at + Vector3(0, scene.get("lift_mm", 0) / 1000.0, 0)
	var foot := at
	if scene["story"] in ["stain", "gave"]:
		# Le mangeur se tient en travers du corps, du côté où regarde la plaie : le point est celui que le jeu donnera.
		var spine: Vector3 = skeleton.global_basis * skeleton.get_bone_global_pose(body.plan.trunk[0]).basis * body.plan.bones[body.plan.trunk[0]].rest.basis.inverse() * body.plan.bones[body.plan.trunk[0]].direction()
		var beside := Vector3(spine.z, 0.0, -spine.x).normalized()
		beside *= signf(beside.dot(lie)) * scene.get("flank", 1.0)
		var asked := _open(one)
		foot = asked.foot(at, at + beside)
		asked.close()
		one.erase("wounds")
		foot.y = 0.0
		print("FOOT %s: %.2f m from the wound" % [tag, Vector2(foot.x - at.x, foot.z - at.z).length()])
		if scene["story"] == "stain":
			way = (beside * 0.75 + Vector3(0, 0.66, 0)).normalized()
			aim = foot.lerp(at, 0.35)
			aim.y = 0.15
	_sun.rotation_degrees.y = scene.get("sun", 35.0)
	if scene.has("facing"):
		# Le soleil du côté de l'œil, tourné de tant de degrés : la face qu'on regarde est au soleil (0) ou à l'ombre (180).
		_sun.rotation_degrees.y = rad_to_deg(atan2(way.x, way.z)) + float(scene["facing"])
	_air.background_energy_multiplier = scene.get("sky", 1.0) # l'ambiante vient du ciel : son énergie propre n'y fait rien
	_clay.albedo_color = Color(0.40, 0.44, 0.33) if scene.get("dark", false) else Color.WHITE
	_done.clear()
	await _snap(tag + "-0", aim, way, far, 32.0)
	_done[tag + "-0"] = true
	var wounds := _open(one)
	var none: PackedInt32Array = []
	match scene["story"]:
		"marks":
			for k in bites.size():
				var bite := bites[k]
				var here: Vector3 = skeleton.global_transform * bite["turn"][1]
				wounds.mark(_rule_list([bite], true), none)
				wounds.carry(_turns([bite]))
				await _snap("%s-%d" % [tag, k * 2 + 1], here, way, far, 32.0)
				await _snap("%s-%d" % [tag, k * 2 + 2], here, way, 0.7, 32.0)
			wounds.mark(_rule_list([first]), none)
			wounds.carry(_turns([first]))
			await _snap("%s-%d" % [tag, bites.size() * 2 + 1], aim, way, far, 32.0)
		"tug":
			if scene.get("opened", false):
				wounds.mark(_rule_list(bites), none)
				wounds.carry(_turns(bites))
			var back := skeleton.global_basis.inverse() * (out * 0.8 - ahead * 0.6).normalized()
			for k: int in [1, 2, 3, 4, 2, 0]:
				wounds.tug(first["at"], first["turn"][1], back * (first["wide"] + first["long"]) * 0.5 * k / 4.0, first["wide"], first["long"], first["away"].cross(first["ahead"]), _turns([first])[0])
				await _snap("%s-%d%s" % [tag, k, "b" if k < 3 and _done.has(tag + "-%d" % k) else ""], aim, way, far, 32.0)
				_done[tag + "-%d" % k] = true
		"gave", "stain":
			var spill: Node3D = _spill.new()
			body.add_child(spill)
			wounds.mark(_rule_list([first]), none)
			wounds.carry(_turns([first]))
			spill.spill(at, foot, first["wide"])
			# En images de 1/60 s.
			var times: Array = scene["at_frames"]
			_camera.position = aim + way * far
			_camera.look_at(aim)
			var now := 0
			for k in times.size():
				if k == scene.get("again", -1):
					spill.spill(at, foot, first["wide"])
				while now < int(times[k]):
					await process_frame
					now += 1
				await _grab("%s-%d" % [tag, k + 1])
			if scene["story"] == "stain":
				await _snap(tag + "-%d" % (times.size() + 1), foot, way, 0.9, 32.0)
			spill.queue_free()
		"flap":
			wounds.mark(_rule_list([first]), none)
			wounds.carry(_turns([first]))
			var strip: MeshInstance3D = wounds.morsel(first)
			root.add_child(strip)
			# Tenu devant la plaie, du côté du mangeur : le flanc est juste derrière, dans la même lumière.
			var span: Vector2 = strip.material_override.get_shader_parameter("span")
			var held := at + lie * 0.12 + Vector3(0, 0.10 + span.y * 0.75, 0)
			for k in 3:
				# Le cuir vers nous, la tranche, la chair.
				strip.global_transform = Transform3D(Basis(Vector3.UP, lie.signed_angle_to(Vector3.BACK, Vector3.DOWN) + PI * k / 2.0), held)
				await _snap("%s-%d" % [tag, k + 1], aim, way, far, 32.0)
				await _snap("%s-%d" % [tag, k + 4], held - Vector3(0, span.y * 0.5, 0), way, 0.9, 32.0)
			strip.queue_free()
		"over":
			# La règle a donné une lanière trop longue : elle s'arrête à la dernière peau qui la porte.
			var asked := first.duplicate()
			asked["tear"] += scene["over_mm"] / 1000.0
			wounds.mark(_rule_list([asked]), none)
			wounds.carry(_turns([first]))
			print("OVER %s: asked %.0f mm, shown %.0f, trimmed %d" % [tag, asked["tear"] * 1000, wounds.holes[0].tear * 1000, wounds.trimmed])
			while wounds.is_processing():
				await process_frame
			await _snap(tag + "-1", aim, way, far, 32.0)
		"merge":
			wounds.mark(_rule_list([first]), none)
			wounds.carry(_turns([first]))
			while wounds.is_processing():
				await process_frame
			await _snap(tag + "-1", aim, way, far, 32.0)
			wounds.mark(_rule_list([bites[1]]), none)
			wounds.carry(_turns([bites[1]]))
			for k in 6:
				await _grab("%s-%d" % [tag, k + 2])
				for i in 6:
					await process_frame
	wounds.close()
	one.erase("wounds")
	for k in 3:
		await process_frame


## L'image telle qu'elle est maintenant, sans attendre que tout se pose.
func _grab(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_options["shots"], name])


## Ce que chaque creux arrivé à l'os a sous lui : un fond nu se lit comme une poche.
func _tell_bones(wounds: Node) -> void:
	var held: RefCounted = wounds._bones
	for h in wounds.holes.size():
		var hole: RefCounted = wounds.holes[h]
		if hole.layer < 2:
			continue
		var told := PackedStringArray()
		for i in held._shapes.size():
			var one: RefCounted = held._shapes[i]
			var seen := 0
			for p: Vector3 in one.points:
				var down: float = hole.depth(p)
				var under: float = hole.under(p)
				if down > 0.0 and under > -0.05 and under < down - 0.001:
					seen += 1
			if seen > 0:
				told.append("%s %d%s" % [one.piece.key, seen, "" if held._bared.has(i) else " hidden"])
		print("BONES hole %d: %s" % [h, ", ".join(told) if not told.is_empty() else "none"])


func _shoot(scene: Dictionary, one: Dictionary, bites: Array[Dictionary]) -> void:
	var body: Node3D = one["body"]
	var skeleton: Skeleton3D = body._skeleton
	var tag := "S%02d%s" % [one["number"], scene.get("tag", "")]
	_sun.rotation_degrees.y = scene.get("sun", 35.0)
	_sun.shadow_enabled = scene.get("shade", true)
	_air.background_energy_multiplier = scene.get("sky", 1.0)
	while not _skin_script.down_ready():
		await process_frame
	await _wear(one, bites)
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
	if views.has("10m"):
		await _snap(tag + "-10m", middle, (flat + Vector3(0.25, 0.16, 0)).normalized(), 10.0, 24.0)
	if views.has("entier"):
		await _snap(tag + "-entier", middle, (flat + Vector3(0, 0.75, 0)).normalized(), span * 1.9, 32.0)
	for bite in bites:
		if bite["view"] == "none" or not (views.has("2m") or views.has("pres")):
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
			await _snap("%s-%s-2m" % [tag, bite["name"]], at, way, scene.get("far_mm", 2000) / 1000.0, 32.0)
		await _snap("%s-%s-pres" % [tag, bite["name"]], aim, way, near, 32.0)
		if not views.has("sans"):
			continue
		await _wear(one, [])
		await _snap("%s-%s-sans" % [tag, bite["name"]], aim, way, near, 32.0)
		await _wear(one, bites)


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
	_air = air
	var world := WorldEnvironment.new()
	world.environment = air
	root.add_child(world)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	var clay := StandardMaterial3D.new()
	_clay = clay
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
