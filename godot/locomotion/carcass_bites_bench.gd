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


# --- La place d'une bouchée ---


## Direction du tour `turn_pm` autour de l'os. Tronc et cou : 0 le dos, 250 la gauche ; os presque vertical : 0 l'avant.
func _turn_way(bone: RefCounted, turn_pm: int) -> Vector3:
	var axis: Vector3 = bone.direction()
	var zero := Vector3(0, 0, 1) if absf(axis.y) > STEEP else Vector3.UP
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
	var deep: float = bite["deep_mm"] / 1000.0
	# La règle 5 : jamais au-delà de l'os. L'os y perce de la moitié de son rayon.
	var most := minf(hit[0] * 0.8, gap + shaft * 0.6)
	var placed := {
		"at": at, "away": away, "ahead": ahead, "wide": wide, "long": long, "deep": minf(deep, most), "asked_deep": deep,
		"thick": hit[0], "gap": gap, "bone": int(bite["bone"]), "name": bite["name"], "seed": float(bite.get("seed", 1)) * 3.7,
		"layer": 2 if deep >= gap else 1, "slid": along - asked, "view": bite.get("view", ""),
	}
	placed["turn"] = _posed(one, hit[2], hit[3], at)
	placed.merge(_grain(skin, placed))
	var line := "BITE S%02d %-12s bone %2d along %5d turn %3d (slid %+.2f) | r %.0fx%.0f mm deep %.0f of %.0f | skin-axis %.0f, skin-bone %.0f mm | %d vertices in it, %d moved, edge %.1f mm, levels %s"
	print(line % [
		one["number"], bite["name"], bite["bone"], bite["along"], bite["turn"], placed["slid"], wide * 1000, long * 1000,
		placed["deep"] * 1000, deep * 1000, hit[0] * 1000, gap * 1000 if gap < INF else -1.0, placed["inside"], placed["moved"],
		placed["edge_mm"], placed["levels"]
	])
	return placed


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
	view._material.set_shader_parameter("ivory", Color(0.74, 0.58, 0.48))
	view._material.set_shader_parameter("marrow", Color(0.42, 0.16, 0.13))
	view._material.set_shader_parameter("cartilage", Color(0.66, 0.55, 0.50))
	var bones := _bones_at_rest(view, body.plan)
	var bites: Array[Dictionary] = []
	for asked: Dictionary in scene["bites"]:
		var placed := _place(one, bones, asked)
		if not placed.is_empty():
			bites.append(placed)
	_facts["S%02d%s" % [one["number"], scene.get("tag", "")]] = bites.map(_told)
	if _options.has("shots") and _camera != null and not bites.is_empty():
		await _shoot(scene, one, view, bites)
	body.queue_free()
	await process_frame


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
	for piece: RefCounted in view.pieces:
		piece.node.visible = bitten
	skin._material.shader = load("res://creature/shaders/skin_bitten.gdshader") if bitten else load("res://creature/shaders/skin.gdshader")
	var wearers: Array[ShaderMaterial] = [skin._material]
	if skin._fluff != null:
		skin._fluff.shader = _down_bitten() if bitten else load("res://creature/shaders/down.gdshader")
		wearers.append(skin._fluff)
	if not bitten:
		return
	var rows := {"bite_at": [], "bite_out": [], "bite_ahead": [], "bite_wide": [], "bite_turn": []}
	var box := AABB(bites[0]["at"], Vector3.ZERO)
	var reach := 0.0
	for bite: Dictionary in bites:
		var at: Vector3 = bite["at"]
		rows["bite_at"].append(Vector4(at.x, at.y, at.z, bite["deep"]))
		rows["bite_out"].append(Vector4(bite["away"].x, bite["away"].y, bite["away"].z, bite["seed"]))
		rows["bite_ahead"].append(Vector4(bite["ahead"].x, bite["ahead"].y, bite["ahead"].z, bite["long"]))
		rows["bite_wide"].append(Vector4(bite["wide"], bite["layer"], 0.0, 0.0))
		rows["bite_turn"].append(bite["turn"][0])
		box = box.expand(at)
		reach = maxf(reach, maxf(bite["wide"], bite["long"]) * 1.8)
	var middle := box.get_center()
	for material in wearers:
		for key: String in rows:
			var packed := PackedVector4Array(rows[key])
			packed.resize(MOST)
			material.set_shader_parameter(key, packed)
		material.set_shader_parameter("bite_count", bites.size())
		material.set_shader_parameter("bite_hull", Vector4(middle.x, middle.y, middle.z, box.size.length() * 0.5 + reach))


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
	await _snap(tag + "-entier", middle, (flat + Vector3(0, 0.75, 0)).normalized(), span * 1.9, 32.0)
	for bite in bites:
		if bite["view"] == "none":
			continue
		var at: Vector3 = skeleton.global_transform * bite["turn"][1]
		var out := _world_way(one, bite)
		# De côté et de haut, comme on la voit debout : la même règle pour toutes.
		var lie := Vector3(out.x, 0.0, out.z)
		lie = lie.normalized() if lie.length() > 0.35 else flat
		var way := (lie * 0.75 + Vector3(0, 0.66, 0)).normalized()
		if out.y < -0.2:
			way = (lie + Vector3(0, 0.15, 0)).normalized()
		var near := maxf(maxf(bite["wide"], bite["long"]) * 6.0, 0.45)
		await _snap("%s-%s-2m" % [tag, bite["name"]], at, way, 2.0, 32.0)
		await _snap("%s-%s-pres" % [tag, bite["name"]], at, way, near, 32.0)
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
