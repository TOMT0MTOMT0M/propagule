extends RefCounted
## Prépare les maillages des petits objets pendant que le reste du paysage se construit : modèle,
## conversion aux matières du paysage, niveaux de détail, cache disque. Tout se passe dans des fils
## à part, lancés par `remains.setup` ; `landscape/props_sow.gd` reprend le résultat au sous-bois.
## Pas `WorkerThreadPool` : ces fils attendent parfois le rendu, ils boucheraient ceux des autres.

const BakeCache := preload("res://landscape/bake_cache.gd")
const Table := preload("_sow_table.gd")

## À augmenter quand la conversion d'un maillage change (cache disque).
const CONVERSION := 10
const VARIANTS := 2
const THREADS := 4

## objet → par variante : [surfaces compactées, contacts, boîte, triangles, matière par surface].
var _ready := {}
var _queue: Array[String] = []
var _threads: Array[Thread] = []
var _lock := Mutex.new()


func start(site: StringName) -> void:
	if OS.get_cmdline_user_args().has("--props=0"):
		return
	_queue.assign(Table.titles(site))
	for i in mini(THREADS, _queue.size()):
		var thread := Thread.new()
		thread.start(_work, Thread.PRIORITY_LOW)
		_threads.append(thread)


func is_done() -> bool:
	return not _threads.any(func(thread: Thread) -> bool: return thread.is_alive())


## Rend les maillages, une fois les fils finis.
func take() -> Dictionary:
	_join()
	return _ready


## Le paysage s'en va avant la fin : on ne prépare plus rien.
func stop() -> void:
	_lock.lock()
	_queue.clear()
	_lock.unlock()
	_join()


## Un fil peut attendre une réponse du rendu, que le fil principal est seul à donner.
func _join() -> void:
	while not is_done():
		RenderingServer.force_sync()
		OS.delay_msec(1)
	for thread in _threads:
		thread.wait_to_finish()
	_threads.clear()


func _work() -> void:
	while true:
		_lock.lock()
		var title := "" if _queue.is_empty() else _queue.pop_back() as String
		_lock.unlock()
		if title.is_empty():
			return
		var made := _kept(title)
		_lock.lock()
		_ready[title] = made
		_lock.unlock()


## Du disque, sinon fait et rangé. Lecture sans `BakeCache` : une ligne de journal par objet
## coûtait plus que l'objet.
static func _kept(title: String) -> Array:
	var marks := _marks(title)
	if not BakeCache.checking():
		var engine: String = Engine.get_version_info().hash
		var path := DiskCache.key("petits_objets", marks + [engine], BakeCache.VERSION)
		var kept: Variant = DiskCache.load_var(path)
		if kept is Array:
			return kept
	return BakeCache.value("petits_objets", marks, "", "prop " + title, _baked.bind(title))


## Ce dont dépend un maillage converti : la recette et le fichier de l'objet.
static func _marks(title: String) -> Array:
	var out := [title, FileAccess.get_md5("res://props/%s.gd" % title), CONVERSION]
	for key: String in ["skin", "tone", "gloss", "fade", "lying", "size", "variants"]:
		out.append(str(Table.THINGS[title].get(key, "")))
	return out


static func _baked(title: String) -> Array:
	var script: Script = load("res://props/%s.gd" % title)
	var out := []
	for i in int(Table.THINGS[title].get("variants", VARIANTS)):
		var model: Node3D = script.build(i + 1)
		var made := suited(raw(model), Table.THINGS[title])
		model.free()
		var mesh := ArrayMesh.new()
		var skins := PackedStringArray()
		for surface: Array in made[0]:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface[1], [], surface[2])
			skins.append(surface[0])
		out.append([mesh.get(&"_surfaces"), made[1], made[2], made[3], skins])
	return out


## Les surfaces d'un modèle, en données pures : [tableaux, repère, boîte].
static func raw(model: Node3D) -> Array:
	var out := []
	for node: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for surface in node.mesh.get_surface_count():
			out.append(
				[node.mesh.surface_get_arrays(surface), node.transform, node.mesh.get_aabb()]
			)
	return out


## Du contrat des petits objets (couleur sRGB par sommet, matières simples) à ce que lisent les
## matières du paysage : couleur linéaire, brillance en alpha, UV de service, niveaux de détail.
static func suited(raw: Array, thing: Dictionary) -> Array:
	var look: String = thing.skin
	var tone: Vector3 = thing.get("tone", Vector3.ONE)
	var gloss: float = thing.get("gloss", 0.0)
	var fade: float = thing.get("fade", 0.0)
	var lay := Basis(Vector3.RIGHT, PI * 0.5) if thing.get("lying", false) else Basis.IDENTITY
	var box := AABB()
	var parts: Array = []
	for piece: Array in raw:
		var frame: Transform3D = Transform3D(lay) * (piece[1] as Transform3D)
		var here: AABB = frame * (piece[2] as AABB)
		box = here if parts.is_empty() else box.merge(here)
		parts.append([piece[0], frame])
	var rise := -box.position.y if lay != Basis.IDENTITY else 0.0
	box.position.y += rise
	var tools := {}
	for part: Array in parts:
		var from: Array = part[0]
		var points: PackedVector3Array = from[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = from[Mesh.ARRAY_NORMAL]
		var colors: PackedColorArray = from[Mesh.ARRAY_COLOR]
		var order := PackedInt32Array()
		if from[Mesh.ARRAY_INDEX] is PackedInt32Array:
			order = from[Mesh.ARRAY_INDEX]
		if order.is_empty():
			order.resize(points.size())
			for i in points.size():
				order[i] = i
		var frame: Transform3D = part[1]
		for i in range(0, order.size(), 3):
			var face := [order[i], order[i + 1], order[i + 2]]
			var skin := _pick(look, points, normals, colors, face, box)
			if skin.is_empty():
				continue
			if not tools.has(skin):
				tools[skin] = SurfaceTool.new()
				tools[skin].begin(Mesh.PRIMITIVE_TRIANGLES)
			var tool: SurfaceTool = tools[skin]
			for v: int in face:
				var at: Vector3 = frame * points[v]
				at.y += rise
				var dye := _dye(skin, colors[v], tone, gloss, fade)
				if skin == "brick":
					dye = _mossed(dye, at, (frame.basis * normals[v]).normalized().y)
				tool.set_color(dye)
				# Le lichen garde les UV du modèle : `lichen.gdshader` y lit sa texture et sa découpe.
				var keep: bool = skin == "lichen"
				tool.set_uv(from[Mesh.ARRAY_TEX_UV][v] if keep else _service_uv(skin, at, box))
				tool.set_normal((frame.basis * normals[v]).normalized())
				tool.add_vertex(at)
	var surfaces := []
	var faces := 0
	for skin: String in tools:
		var tool: SurfaceTool = tools[skin]
		tool.index()
		var importer := ImporterMesh.new()
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, tool.commit_to_arrays())
		if box.get_longest_axis_size() * float(thing.size.y) > 0.3:
			# Plus petit, l'objet s'éteint avant d'avoir servi un second niveau.
			importer.generate_lods(60.0, 0.0, [])
		var lods := {}
		for i in importer.get_surface_lod_count(0):
			lods[importer.get_surface_lod_size(0, i)] = importer.get_surface_lod_indices(0, i)
		var arrays := importer.get_surface_arrays(0)
		faces += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		surfaces.append([skin, arrays, lods])
	var contacts := _contacts(surfaces, box)
	var upright: bool = thing.get("upright", false)
	if not upright:
		contacts.append_array(_sides(surfaces, box))
	return [surfaces, contacts, box, faces]


## La matière d'un triangle selon l'objet ; vide : le triangle est laissé de côté.
static func _pick(
	look: String,
	points: PackedVector3Array,
	normals: PackedVector3Array,
	colors: PackedColorArray,
	face: Array,
	box: AABB
) -> String:
	var tint: Color = (colors[face[0]] + colors[face[1]] + colors[face[2]]) / 3.0
	match look:
		"concrete":
			# À la date du jeu l'acier exposé a disparu : les barres s'en vont.
			return "" if tint.r > tint.b * 1.75 else "concrete"
		"stump":
			var middle: Vector3 = (points[face[0]] + points[face[1]] + points[face[2]]) / 3.0
			var up: float = (normals[face[0]] + normals[face[1]] + normals[face[2]]).y / 3.0
			return "cut" if middle.y > box.end.y * 0.72 and up > 0.35 else "bark"
		"thatch":
			return "soil" if tint.r < 0.30 else "plain"
	return look


static func _dye(skin: String, from: Color, tone: Vector3, gloss: float, fade: float) -> Color:
	var c := from.srgb_to_linear()
	if skin in ["bark", "soil", "concrete"]:
		# Ces matières ont leur couleur : le sommet n'y dit que le creux.
		var light := clampf(from.get_luminance() / (0.12 if skin == "soil" else 0.16), 0.12, 1.0)
		return Color(light, light, light, 1.0)
	c = c.lerp(Color(1, 1, 1) * c.get_luminance(), fade)
	return Color(c.r * tone.x, c.g * tone.y, c.b * tone.z, gloss)


## Mousse par plaques sur le dessus et les arêtes d'une vieille brique.
static func _mossed(from: Color, at: Vector3, up: float) -> Color:
	var patch := 0.5 + 0.3 * sin(at.x * 37.0 + at.z * 19.0) + 0.3 * sin(at.z * 43.0 - at.x * 23.0)
	var share := clampf(patch * (0.15 + 0.65 * up), 0.0, 0.7)
	return from.lerp(Color(0.040, 0.068, 0.012, 0.05), share)


## `prop.gdshader` lit la pierre choisie dans UV.x, et les cernes du bois coupé en (rayon, tour).
static func _service_uv(skin: String, at: Vector3, box: AABB) -> Vector2:
	match skin:
		"cut":
			var flat := Vector2(at.x, at.z)
			return Vector2(flat.length() / (box.size.x * 0.28), flat.angle() / TAU)
		"brick":
			return Vector2(0.1, 0.0)
		"stone":
			return Vector2.ZERO
	return Vector2(-1.0, 0.0)


## Le point bas de chacun des quatre côtés : rien ne garde un côté en l'air.
static func _sides(surfaces: Array, box: AABB) -> PackedVector3Array:
	var middle := box.get_center()
	var low := {}
	for surface: Array in surfaces:
		for p: Vector3 in surface[1][Mesh.ARRAY_VERTEX]:
			var side := side_of(p, middle, box.size)
			if side >= 0 and (not low.has(side) or p.y < (low[side] as Vector3).y):
				low[side] = p
	return PackedVector3Array(low.values())


## Numéro du côté (0 à 3) d'un point de la moitié extérieure de l'objet, ou -1. Un objet long repose
## sur ses deux bouts : ses flancs, de simples moignons, ne comptent pas.
static func side_of(p: Vector3, middle: Vector3, size: Vector3) -> int:
	var out := Vector2((p.x - middle.x) / size.x, (p.z - middle.z) / size.z) * 2.0
	if size.x > size.z * 2.0 or size.z > size.x * 2.0:
		var along := out.x if size.x > size.z else out.y
		return -1 if absf(along) < 0.5 else int(along > 0.0)
	if out.length() < 0.5:
		return -1
	if absf(out.x) > absf(out.y):
		return 0 if out.x > 0.0 else 1
	return 2 if out.y > 0.0 else 3


## Points par lesquels l'objet touche terre, un par huitième de tour.
static func _contacts(surfaces: Array, box: AABB) -> PackedVector3Array:
	var low := maxf(box.position.y, -0.02) + minf(0.02, box.size.y * 0.3)
	var middle := box.get_center()
	var best := {}
	for surface: Array in surfaces:
		for p: Vector3 in surface[1][Mesh.ARRAY_VERTEX]:
			if p.y > low:
				continue
			var out := Vector2(p.x - middle.x, p.z - middle.z)
			var sector := int(floorf((out.angle() + PI) / TAU * 8.0)) % 8
			var farthest: float = (best[sector] as Array)[0] if best.has(sector) else -1.0
			if out.length_squared() > farthest:
				best[sector] = [out.length_squared(), p]
	var found := PackedVector3Array()
	for entry: Array in best.values():
		found.append(entry[1])
	return found
