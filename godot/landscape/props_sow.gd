extends Node3D
## Sème les petits objets de `res://props/` dans la vallée : chacun dans sa niche (pied d'arbre,
## laisse de crue, terrain sec, abri d'une pierre, ruine), par grappes, selon le lieu de naissance.
## Décor seulement. `--props=0` : rien, pour comparer.
## Page : `docs/systemes/petits-objets-du-monde.md`.

const Lichen := preload("res://props/lichen_buisson.gd")
const Ground := preload("ground.gd")
const Place := preload("place.gd")
const Forms := preload("litter_forms.gd")
## Objets, niches et nombres par lieu : c'est là qu'on ajoute un objet.
const Table := preload("res://props/_sow_table.gd")

## Côté d'une maille du terrain proche (`ground.gd`) : on pose sur le triangle dessiné.
const FACET := Ground.NEAR_SIZE / Ground.NEAR_RES
## Demi-longueur de vallée semée, et ce qu'un corps parcourt d'ordinaire autour de l'eau.
const LONG := 105.0
const WIDE := 34.0
## Rien autour du départ du joueur.
const START_ROOM := 1.7
## Bande où `den.gd` cherche la place du gîte : aucun solide qui arrête, pour ne pas la déplacer.
const DEN_BAND := Vector2(-76.0, -44.0)
## Durée d'un bloc de semis avant de rendre une image à l'écran de chargement (µs).
const SLICE := 8000

## Ce qui a été posé : objet → [nombre, triangles]. Lu par la preuve.
var tally := {}
## Durées de la dernière construction (ms) : maillages, pose, plus long bloc.
var spent := Vector3.ZERO
## Les scènes composées : [nom, centre, côté d'où on la regarde, objets posés].
var scenes: Array = []

var _under: Node3D
var _remains: Node3D
var _ground: Node3D
var _rng := RandomNumberGenerator.new()
var _skins := {}
## Un parent par couche : ce qui disparaît avec la litière quand la bête grandit, et le reste.
var _fine := Node3D.new()
var _bulk := Node3D.new()
var _start := Vector2.ZERO
## Points d'attache par niche : [centre, rayon libre au centre, cap].
var _anchors := {}
## Emprises des objets déjà semés, par case de 2 m : Vector3(x, z, rayon).
var _held := {}
## Où chaque variante a été posée : objet → [Vector3(x, z, variante)].
var _twins := {}
## Brindilles et feuilles du paysage, pour les cordons de débris : [maillage, matière].
var _debris: Array = []
## Demi-longueur du dernier objet posé.
var _wide := 0.0
var _slice := 0
var _longest := 0
var _longest_name := ""


func build(under: Node3D, remains: Node3D, start: Vector2) -> void:
	_under = under
	_remains = remains
	_ground = under._ground
	_start = start
	# Son propre hasard : le reste du décor ne bouge pas.
	_rng.seed = hash("petits objets") ^ hash(String(Place.id))
	add_child(_fine)
	add_child(_bulk)
	var list: Dictionary = Table.SITES.get(Place.id, {})
	if list.is_empty() or OS.get_cmdline_user_args().has("--props=0"):
		return
	var began := Time.get_ticks_usec()
	# Les maillages se préparent depuis `remains.setup`, dans des fils à part (`_sow_bake.gd`).
	if _deferred():
		while not remains.props_bake.is_done():
			await get_tree().process_frame
	var kept: Dictionary = remains.props_bake.take()
	var waited := Time.get_ticks_usec() - began
	_slice = Time.get_ticks_usec()
	var kits := {}
	for title: String in list:
		kits[title] = _kit(kept[title])
		await _breathe("mesh " + title)
	var made := Time.get_ticks_usec()
	await _find_anchors()
	# Les scènes d'abord : le semis épars se range autour d'elles.
	for scene: String in Table.STAGING.get(Place.id, []):
		await _compose(scene, kits)
	for title: String in list:
		for i in int(list[title]):
			_group(title, kits[title])
			await _breathe("sow " + title)
	spent = Vector3(made - began, Time.get_ticks_usec() - made, _longest) / 1000.0
	var total := Vector2i.ZERO
	for row: Array in tally.values():
		total += Vector2i(row[0], row[1])
	print(
		(
			"PROPS: %s, %d objects, %d triangles, %d scenes"
			% [Place.id, total.x, total.y, scenes.size()]
		)
	)
	print(
		(
			"PROPS: waited %.1f ms, meshes %.1f ms, sowing %.1f ms, longest block %.1f ms (%s)"
			% [waited / 1000.0, (made - began - waited) / 1000.0, spent.y, spent.z, _longest_name]
		)
	)


## Une créature géante ne voit plus les plus petits : leur couche s'éteint, traitement compris.
func set_scale_factor(layers: RefCounted) -> void:
	_fine.visible = layers.alive("litter")


## Rend une image à l'écran de chargement ; d'un trait quand la scène se construit seule.
func _breathe(what: String) -> void:
	var now := Time.get_ticks_usec()
	if now - _slice > _longest:
		_longest = now - _slice
		_longest_name = what
	if now - _slice < SLICE:
		return
	if _deferred():
		await get_tree().process_frame
	_slice = Time.get_ticks_usec()


func _deferred() -> bool:
	return _under.get_parent().get("deferred_build") == true


# --- Les maillages ---


## Les variantes d'un objet, prêtes à poser : {mesh, contacts, box, faces}.
func _kit(kept: Array) -> Array:
	var out := []
	for entry: Array in kept:
		# Surfaces déjà compactées par le moteur : cent fois plus rapide que de les refaire.
		var mesh := ArrayMesh.new()
		mesh.set(&"_surfaces", entry[0])
		for i in entry[4].size():
			mesh.surface_set_material(i, _skin(entry[4][i]))
		out.append({"mesh": mesh, "contacts": entry[1], "box": entry[2], "faces": entry[3]})
	return out


## Les matières du paysage : mouillé, neige, givre et taches viennent avec.
func _skin(title: String) -> Material:
	if _skins.has(title):
		return _skins[title]
	var out: ShaderMaterial
	match title:
		"stone", "brick":
			out = _under._textured(-1, 1, 0.12)
		"moss":
			out = _under._textured(-1, 4, 0.2)
		"lichen":
			out = _under._material(-1, 0.0, 0.12)
			Lichen.dress(out)
		"cut":
			out = _under._material(-1, 0.0, 0.1)
			out.set_shader_parameter("wood_grain", true)
		"bark":
			out = _remains.material(7, 1.6, 0.6, 0.0, 0.08, 0.8)
		"soil":
			out = _remains.material(0, 0.9, 0.12, 0.0, 0.10, 0.9)
			var soil: Color = Place.get_value("soil")
			out.set_shader_parameter("tint", Vector3(soil.r, soil.g, soil.b))
		"concrete":
			# Le même béton que les débris des ruines.
			out = _remains.material(5, 0.9, 0.6, 0.3, 0.05, 0.9)
			out.set_shader_parameter("facets", 0.8)
		_:
			out = _under._material(-1, 0.0, 0.12)
	_skins[title] = out
	return out


# --- Les niches ---


## Le long de la vallée, plus serré autour du départ ; deux fois sur trois du côté où l'on naît.
func _along() -> float:
	if _rng.randf() < 0.5:
		return clampf(_rng.randfn(_start.y - 4.0, 16.0), -LONG, LONG)
	return _rng.randf_range(-LONG, LONG)


func _bank() -> float:
	return 1.0 if _rng.randf() < 0.64 else -1.0


func _walked(at: Vector2) -> bool:
	return absf(at.y) < LONG and absf(at.x - Ground.river_x(at.y)) - Ground.river_half(at.y) < WIDE


func _find_anchors() -> void:
	_anchors = {"tree": [], "pine": [], "rock": [], "ruin": [], "flood": [], "open": []}
	for index in _under._cover._lods.size():
		var lod: Dictionary = _under._cover._lods[index]
		if lod.tall <= 4.0 or lod.near <= 10.0:
			continue
		var kind: Dictionary = _under._cover.KINDS[index]
		var pine: bool = (
			kind.habit == "pine" or (Place.id == &"red_pit" and kind.habit == "umbrella")
		)
		for tree: Node3D in lod.fine:
			var at := Vector2(tree.position.x, tree.position.z)
			if _walked(at):
				var foot: float = kind.trunk * tree.basis.x.length() * 1.6
				_anchors["tree"].append([at, foot])
				if pine:
					_anchors["pine"].append([at, foot])
	await _breathe("trees")
	for solid: RefCounted in _remains.obstacles.all():
		if not _walked(solid.at):
			continue
		if solid.kind == &"ruine":
			_anchors["ruin"].append([solid.at, solid.reach])
		elif solid.kind == &"pierre" and solid.reach > 0.22 and solid.reach < 1.6:
			_anchors["rock"].append([solid.at, solid.reach])
	# Laisses de crue : quelques anses où tout s'échoue, pas un liseré continu.
	for i in 64:
		var z := _along()
		_anchors["flood"].append([Vector2(0.0, z), 0.0, _bank()])
	await _breathe("solids")
	# Le découvert où un petit objet se voit : autour des plantes à manger, en haut de la grève, et
	# quelques trouées dans le pré.
	for i in _under.edibles.size():
		var spot: Vector3 = _under.edibles[i][0]
		var at := Vector2(spot.x, spot.z)
		_hold(at, 0.3)
		if i % 2 == 0 and _walked(at):
			_anchors["open"].append([at, 0.0])
	for i in 110:
		var z := _along()
		var way := _bank()
		var foot := _flood_line(z, way)
		await _breathe("shore")
		if foot != Vector2.INF:
			_anchors["open"].append([foot + Vector2(way * _rng.randf_range(0.8, 3.0), 0.0), 0.0])
	for i in 70:
		var z := _along()
		var out := Ground.river_half(z) + 2.0 + absf(_rng.randfn(0.0, 0.5)) * WIDE
		_anchors["open"].append([Vector2(Ground.river_x(z) + _bank() * out, z), 0.0])


## Le point de la laisse de crue à cette hauteur de vallée, ou `INF`.
func _flood_line(z: float, way: float) -> Vector2:
	var level := Ground.water_y(z) + _rng.randf_range(0.10, 0.28)
	var x := Ground.river_x(z) + way * (Ground.river_half(z) - 0.6)
	for step in 40:
		if _ground.height(x, z) >= level:
			return Vector2(x, z)
		x += way * 0.2
	return Vector2.INF


## Un point de la niche, tiré autour d'une attache.
func _spot(thing: Dictionary, anchor: Array) -> Vector2:
	var at: Vector2 = anchor[0]
	match thing.niche:
		"flood":
			return _flood_line(at.y + _rng.randfn(0.0, 1.6), anchor[2])
		"tree", "pine":
			var away: Vector2 = thing.away
			return at + _any_way() * (anchor[1] + _rng.randf_range(away.x, away.y))
		"rock":
			# Du côté de l'ombre (le soleil passe au sud, z positif).
			var shade := Vector2(_rng.randfn(0.0, 0.7), -1.0).normalized()
			return at + shade * (anchor[1] + _rng.randf_range(0.08, 0.45))
		"ruin":
			return at + _any_way() * (anchor[1] * 0.8 + absf(_rng.randfn(0.0, 1.1)) + 0.2)
	return at + _any_way() * (0.45 + absf(_rng.randfn(0.0, 0.7)))


func _any_way() -> Vector2:
	return Vector2.from_angle(_rng.randf() * TAU)


# --- Les scènes ---


## Compose une petite scène lisible : un endroit, l'herbe effacée, les objets du plus gros au plus
## petit, tournés vers celui qui arrive du départ.
func _compose(title: String, kits: Dictionary) -> void:
	var scene: Dictionary = Table.SCENES[title]
	var anchor := _stage(scene.at)
	await _breathe("stage " + title)
	if anchor.is_empty():
		return
	var middle: Vector2 = anchor[0]
	var face := (_start - middle).normalized()
	var center := middle + face * float(anchor[1]) if scene.at != "flood" else middle
	var placed := 0
	var heap := []
	var least := INF
	for part: Array in scene.parts:
		if not kits.has(part[0]):
			continue
		for i in int(part[1]):
			for attempt in 12:
				var at := _around(scene.at, anchor, part[2], face)
				if part[0] == scene.get("heap") and not heap.is_empty():
					at = _against(heap, face)
				if at == Vector2.INF or not _put(part[0], kits[part[0]], at, anchor, part[3]):
					continue
				placed += 1
				# Le tas se fait contre le bloc le plus en vue.
				if part[0] == "beton_arme" and at.distance_to(center + face) < least:
					least = at.distance_to(center + face)
					heap = [at, _wide]
				break
			await _breathe("scene " + title)
	if placed == 0:
		return
	if scene.has("debris"):
		await _strew(anchor, scene.debris)
	if scene.has("moss"):
		# Les huit coussins du paysage lui-même.
		var foot := center
		if not heap.is_empty():
			foot = heap[0] + face * float(heap[1]) * 0.6
		_under._moss_foot(foot, face, scene.moss, false)
		placed += 8
	_under._glade(center, scene.clear, 1.0 if scene.at != "flood" else 0.8)
	scenes.append([title, center, face, placed])


## Un point du tas, au pied du bloc de béton `heap` ([centre, demi-longueur]).
func _against(heap: Array, face: Vector2) -> Vector2:
	var way := face.rotated(_rng.randfn(0.0, 0.7))
	return heap[0] + way * (float(heap[1]) * 0.55 + _rng.randf_range(0.05, 0.4))


## Un cordon de débris végétaux le long de la laisse : brindilles et feuilles du paysage,
## jamais deux
## fois le même paquet à la suite. Sans arbre au bord, des brindilles seules.
func _strew(anchor: Array, count: int) -> void:
	if _debris.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = 4100
		var bark: Material = _under._textured(-1, 2, 0.4)
		for i in 3:
			_debris.append([Forms.twigs(rng, 5, true, 5), bark])
			await _breathe("debris")
		if not _anchors["tree"].is_empty():
			var dead: Material = _under._textured(-1, 3, 0.3)
			for i in 2:
				_debris.insert(i * 2 + 1, [Forms.leaves(rng, 9, 5, 3), dead])
				await _breathe("debris")
	for k in count:
		var z: float = anchor[0].y + lerpf(-1.9, 1.9, (k + _rng.randf()) / count)
		var at := _flood_line(z, anchor[2])
		if at == Vector2.INF or not _remains.obstacles.near(at, 0.05).is_empty():
			continue
		var node := MeshInstance3D.new()
		node.mesh = _debris[k % _debris.size()][0]
		node.material_override = _debris[k % _debris.size()][1]
		var lie := Basis(Quaternion(Vector3.UP, _lay(at, 0.3)))
		node.basis = lie * Basis(Vector3.UP, _rng.randf() * TAU) * _rng.randf_range(0.9, 1.4)
		node.position = Vector3(at.x, _facet(at).x - 0.004, at.y)
		node.visibility_range_end = 22.0
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fine.add_child(node)
		_remains._mark(at, 0.25, node)
		await _breathe("debris")


## L'endroit d'une scène : le plus proche du départ qui ne touche pas une autre scène.
func _stage(kind: String) -> Array:
	var best := []
	var reach := 45.0 if kind == "ruin" else 32.0
	var least := INF
	for anchor: Array in _candidates(kind):
		var away := (anchor[0] as Vector2).distance_to(_start)
		if away < 3.6 + float(anchor[1]) or away > reach:
			continue
		if scenes.any(func(s: Array) -> bool: return s[1].distance_to(anchor[0]) < 4.5):
			continue
		# Une berge raide ne garde rien : un sol plus plat vaut quelques mètres de plus.
		var score := away + 60.0 * (1.0 - _lay(anchor[0], 0.8).y)
		if score < least:
			best = anchor
			least = score
	return best


func _candidates(kind: String) -> Array:
	if kind == "flood":
		var out := []
		for i in 24:
			# La rive du départ, puis l'autre.
			var way := 1.0 if i < 18 else -1.0
			var line := _flood_line(_start.y + (i % 18 - 8.5) * 3.2 + _rng.randf(), way)
			if line != Vector2.INF and _remains.obstacles.near(line, 1.3).is_empty():
				out.append([line, 0.0, way])
		return out
	if kind != "open":
		return _anchors[kind]
	var free := []
	for i in 40:
		var at := _start + _any_way() * _rng.randf_range(4.5, 24.0)
		if (
			_facet(at).x - Ground.water_y(at.y) > 0.4
			and _remains.obstacles.near(at, 0.9).is_empty()
		):
			free.append([at, 0.0])
	return free


## Un point de la scène : devant son attache, ou le long de la laisse de crue.
func _around(kind: String, anchor: Array, span: Vector2, face: Vector2) -> Vector2:
	# Serré près du centre, quelques-uns plus loin.
	var out := lerpf(span.x, span.y, pow(_rng.randf(), 1.5))
	if kind == "flood":
		var line := _flood_line(
			anchor[0].y + out * (1.0 if _rng.randf() < 0.5 else -1.0), anchor[2]
		)
		return line + Vector2(anchor[2] * absf(_rng.randfn(0.0, 0.25)), 0.0)
	var spread := 0.85 if anchor[1] > 0.0 else TAU
	return anchor[0] + face.rotated(_rng.randfn(0.0, spread)) * (float(anchor[1]) + out)


# --- La pose ---


func _group(title: String, kit: Array) -> void:
	var thing: Dictionary = Table.THINGS[title]
	var anchors: Array = _anchors[thing.niche]
	if anchors.is_empty():
		return
	for attempt in 7:
		var anchor := _pick_anchor(anchors)
		var home := _spot(thing, anchor)
		if home == Vector2.INF or _staged(home) or not _put(title, kit, home, anchor):
			continue
		var many: Vector2i = thing.get("many", Vector2i.ONE)
		for i in _rng.randi_range(many.x, many.y) - 1:
			var at := home + Vector2(_rng.randfn(), _rng.randfn()) * float(thing.spread)
			if thing.niche == "flood":
				at = _flood_line(at.y, anchor[2])
			if at != Vector2.INF:
				_put(title, kit, at, anchor)
		return


## Dans une scène composée : l'épars n'y entre pas.
func _staged(at: Vector2) -> bool:
	return scenes.any(func(scene: Array) -> bool: return at.distance_to(scene[1]) < 2.6)


## Pose un objet, ou rend faux si la place ne convient pas.
## `boost` : la taille d'un objet de scène, plus grand et plus serré que l'épars.
func _put(title: String, kit: Array, at: Vector2, anchor: Array, boost := 0.0) -> bool:
	var thing: Dictionary = Table.THINGS[title]
	var which := _variant(title, at, kit.size())
	if which < 0:
		return false
	var model: Dictionary = kit[which]
	var span: Vector2 = thing.size
	var size := _rng.randf_range(span.x, span.y)
	if boost > 0.0:
		size = _rng.randf_range((span.x + span.y) * 0.5, span.y) * boost
	var box: AABB = model.box
	var wide := maxf(box.size.x, box.size.z) * size * 0.5
	var facet := _facet(at)
	var over := facet.x - Ground.water_y(at.y)
	var up := _lay(at, wide)
	var fits := (
		over > (0.05 if thing.niche == "flood" or boost > 0.0 else 0.35)
		and up.y > (0.90 if wide > 0.25 and boost == 0.0 else 0.80)
		and absf(at.x) < 180.0
	)
	if not fits or _reserved(at, wide, thing):
		return false
	var turn := _rng.randf() * TAU
	if thing.get("radial", false):
		# Une racine part du tronc : son long côté suit le rayon.
		turn = -(at - (anchor[0] as Vector2)).angle() + _rng.randfn(0.0, 0.25)
	elif thing.get("along", false):
		# L'eau couche le bois le long de la rive.
		turn = PI * 0.5 + _rng.randfn(0.0, 0.45)
	var room := _footprint(at, turn, box, size, _share(thing, boost))
	if room.any(_crowded.bind(thing)):
		return false
	var lean: float = thing.get("tilt", 0.03)
	var tip := Basis.from_euler(Vector3(_rng.randfn() * lean, 0.0, _rng.randfn() * lean))
	var follow := 0.25 if thing.get("upright", false) else 1.0
	var lie := Basis(Quaternion(Vector3.UP, Vector3.UP.slerp(up, follow).normalized()))
	var basis := lie * tip * Basis(Vector3.UP, turn) * Basis.from_scale(Vector3.ONE * size)
	var frame := Transform3D(basis, Vector3(at.x, facet.x, at.y))
	# Aucun jour dessous : le contact le plus haut entre en terre. Sur un sol trop bossu, on renonce.
	var drop := 0.0
	for p: Vector3 in model.contacts:
		var world := frame * p
		drop = maxf(drop, world.y - _facet(Vector2(world.x, world.z)).x)
	var tall := box.end.y * size
	if drop > maxf(tall * (1.0 if thing.has("pile") else 0.6), 0.02):
		return false
	frame.origin.y -= drop + tall * float(thing.sink) + 0.002
	_twins.get_or_add(title, []).append(Vector3(at.x, at.y, which))
	_wide = wide
	for spot in room:
		_hold(Vector2(spot.x, spot.y), spot.z)
	_raise(title, thing, model, frame, wide, tall)
	return true


## La variante à poser ici : au hasard, mais jamais celle d'un même objet à moins d'un mètre. -1 :
## toutes sont déjà là.
func _variant(title: String, at: Vector2, count: int) -> int:
	var free := range(count)
	if Table.THINGS[title].niche == "flood":
		for twin: Vector3 in _twins.get(title, []):
			if at.distance_to(Vector2(twin.x, twin.y)) < 1.0:
				free.erase(int(twin.z))
	return -1 if free.is_empty() else free[_rng.randi_range(0, free.size() - 1)]


## Part de l'emprise à garder libre : les objets d'une scène se serrent, ceux d'un tas se touchent.
func _share(thing: Dictionary, boost: float) -> float:
	if thing.has("pile"):
		return 0.4
	return 0.75 if boost > 0.0 else 1.0


## La place prise au sol, en cercles (x, z, rayon) : un seul, ou une rangée sous un objet long.
func _footprint(at: Vector2, turn: float, box: AABB, size: float, share: float) -> Array[Vector3]:
	var half := Vector2(box.size.x, box.size.z) * 0.5 * size
	var short := minf(half.x, half.y)
	var long := maxf(half.x, half.y)
	if long < short * 2.0:
		return [Vector3(at.x, at.y, long * share)]
	var way := Vector2.from_angle(-turn if half.x > half.y else PI * 0.5 - turn)
	var out: Array[Vector3] = []
	for i in 5:
		var spot := at + way * (long - short) * (i * 0.5 - 1.0)
		out.append(Vector3(spot.x, spot.y, short * 0.7))
	return out


func _raise(
	title: String,
	thing: Dictionary,
	model: Dictionary,
	frame: Transform3D,
	wide: float,
	tall: float
) -> void:
	var node := MeshInstance3D.new()
	node.mesh = model.mesh
	node.transform = frame
	node.set_meta(&"props", StringName(title))
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# Hors de portée l'objet n'existe plus : 5 cm s'éteignent vers 9 m, un bloc de béton vers 90 m.
	node.visibility_range_end = clampf(wide * 2.0 * 150.0, 9.0, 110.0)
	node.lod_bias = 0.6
	if tall < 0.12:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(_fine if wide < 0.2 else _bulk).add_child(node)
	var at := Vector2(frame.origin.x, frame.origin.z)
	# Rangé comme une pierre : le gîte l'efface avec son solide (`remains.clear`).
	_remains._mark(at, wide, node)
	var glade: float = thing.glade
	if glade > 0.0:
		# Sur la rive la roselière reste debout : juste de quoi voir l'objet.
		var reach := wide * 0.5 if thing.niche == "flood" else maxf(glade, wide + 0.4)
		_under._glade(at, reach + 0.15, 0.96)
	if thing.has("solid"):
		_file(thing, model.box, frame, node)
	var row: Array = tally.get_or_add(title, [0, 0])
	row[0] += 1
	row[1] += int(model.faces)


## L'ovale au sol et la hauteur, d'après la boîte ; sous 3 cm hors de terre, rien.
func _file(thing: Dictionary, box: AABB, frame: Transform3D, node: Node3D) -> void:
	var size := frame.basis.x.length()
	var middle := frame * box.get_center()
	var at := Vector2(middle.x, middle.z)
	var base: float = _ground.height(at.x, at.y)
	var top := (frame * Vector3(box.get_center().x, box.end.y, box.get_center().z)).y
	if top - base < 0.03:
		return
	var half := Vector2(box.size.x, box.size.z) * 0.5 * size * float(thing.foot)
	var ahead := frame.basis.x
	_remains.obstacles.add(
		at,
		half,
		Vector2(ahead.x, ahead.z).angle(),
		base,
		top,
		0.5,
		thing.solid,
		node,
		thing.get("stops", false) and top - base > 0.2
	)


## Le départ du joueur, et la bande du gîte pour ce qui arrête un corps.
func _reserved(at: Vector2, wide: float, thing: Dictionary) -> bool:
	for spot: Vector2 in [_start, _start - Vector2(1.2, 0.0)]:
		if at.distance_to(spot) < START_ROOM + wide:
			return true
	return (
		thing.get("stops", false)
		and at.y > DEN_BAND.x
		and at.y < DEN_BAND.y
		and at.x < Ground.river_x(at.y)
	)


## Quelque chose tient-il déjà la place : objet semé, solide du décor, plante à manger ?
func _crowded(spot: Vector3, thing: Dictionary) -> bool:
	var at := Vector2(spot.x, spot.y)
	var wide := spot.z
	var case := Vector2i((at / 2.0).floor())
	for x in range(-1, 2):
		for y in range(-1, 2):
			for other: Vector3 in _held.get(case + Vector2i(x, y), []):
				if at.distance_to(Vector2(other.x, other.y)) < (other.z + wide) * 0.95:
					return true
	# Une racine naît au pied de son arbre, le reste ne traverse rien.
	var room := 0.04 if thing.get("radial", false) else wide * 0.9
	if not _remains.obstacles.near(at, room).is_empty():
		return true
	return false


## Retient une emprise pour les objets suivants.
func _hold(at: Vector2, wide: float) -> void:
	_held.get_or_add(Vector2i((at / 2.0).floor()), []).append(Vector3(at.x, at.y, wide))


## Une attache au hasard ; une fois sur deux, la plus proche du départ parmi quatre : on sème là où
## l'on marche.
func _pick_anchor(anchors: Array) -> Array:
	var best: Array = anchors[_rng.randi_range(0, anchors.size() - 1)]
	if _rng.randf() < 0.5:
		for i in 3:
			var other: Array = anchors[_rng.randi_range(0, anchors.size() - 1)]
			if absf(other[0].y - _start.y) < absf(best[0].y - _start.y):
				best = other
	return best


## La verticale du sol sous un objet : le triangle, ou le plan moyen sous un objet long.
func _lay(at: Vector2, wide: float) -> Vector3:
	if wide < 0.25:
		var facet := _facet(at)
		return Vector3(-facet.y, 1.0, -facet.z).normalized()
	var reach := wide * 0.8
	var x: float = _ground.height(at.x + reach, at.y) - _ground.height(at.x - reach, at.y)
	var z: float = _ground.height(at.x, at.y + reach) - _ground.height(at.x, at.y - reach)
	return Vector3(-x, 2.0 * reach, -z).normalized()


## Le triangle de terrain dessiné sous un point : hauteur, puis pentes selon x et z.
func _facet(at: Vector2) -> Vector3:
	var cell := (at / FACET).floor()
	var part := at / FACET - cell
	var far := part.x + part.y >= 1.0
	var corner := (cell + (Vector2.ONE if far else Vector2.ZERO)) * FACET
	var step := -FACET if far else FACET
	var h: float = _ground.height(corner.x, corner.y)
	var sx: float = (_ground.height(corner.x + step, corner.y) - h) / step
	var sz: float = (_ground.height(corner.x, corner.y + step) - h) / step
	return Vector3(h + (at.x - corner.x) * sx + (at.y - corner.y) * sz, sx, sz)
