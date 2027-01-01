extends Node
## Le vrai `vertex()` contre la liste du tri (`grass_cook.gd`), touffe par touffe. Sert à la preuve
## (`grass_sort_proof.gd`) et au jeu : `--grass-cook=check` regarde, deux fois par seconde, quelques quarts posés
## près de l'œil, tels que l'atlas les tient, et écrit `GRASS-COOK: check …`. Une touffe oubliée est une erreur.

const OpenShader := preload("res://world/open_shader.gd")
const ROW := 1024
## Chargé à la demande : `open_cover.gd` charge lui-même ce script.
var _pose: Script = load("res://world/grass_beds.gd")
## Touffes regardées à la fois en jeu, et pause (s) entre deux regards.
const FEW := 1500
const PAUSE := 0.5

var _bytes := PackedByteArray()
var _done := false
var _cover: Node3D
var _cook: RefCounted
var _turn := 0
var _seen := {"touffes": 0, "poussent": 0, "listees": 0, "oubliees": 0}


func watch(cover: Node3D, cook: RefCounted) -> void:
	_cover = cover
	_cook = cook
	_go.call_deferred()


func _go() -> void:
	var looks := 0
	while is_inside_tree():
		await get_tree().create_timer(PAUSE).timeout
		if not is_inside_tree() or _cook.families.is_empty():
			continue
		_turn += 1
		var index: int = _turn % _cook.families.size()
		var grid: RefCounted = _cover.sorted._grid(index) if _cover.sorted != null else null
		if grid == null or not grid.holder.visible:
			continue
		var some := gather(_cover, _cook, index, FEW, _turn / _cook.families.size())
		if some.points.is_empty():
			continue
		await judge(_cook, "jeu", some, {"jeu": _cover._plain_grass.code}, _seen, {}, false)
		if _cover.sorted != null and not _cook._floored:
			await reread(some)
		looks += 1
		if looks % 14 == 0:
			print("GRASS-COOK: check %d looks, %s" % [looks, _seen])


## Des quarts posés d'une famille, les plus proches de l'œil d'abord, `skip` tuiles passées : leurs touffes, et leur
## rang dans la liste entière. Tels que l'image en cours les a.
func gather(cover: Node3D, cook: RefCounted, index: int, enough: int, skip := 0) -> Dictionary:
	var family: Dictionary = cook.families[index]
	# En jeu, `index` est la place d'un atlas ; à la preuve, qui trie à côté, celle d'une famille.
	var grid: RefCounted = cover.sorted._grid(index) if _cook != null else cover.sorted.grids[index]
	var bed: Dictionary = grid.bed
	var home := Vector2(cover.position.x, cover.position.z)
	# `drawn` : en jeu, ce que chaque nœud dessine à cet instant, et l'œil d'où il a été choisi.
	var some := {
		"index": index, "grid": grid, "bed": bed, "tiles": [], "points": [], "names": [], "corners": [], "ranks": [], "trees": [],
		"eye": cover._eye + home, "reach": bed.material.get_shader_parameter("reach"), "drawn": {}
	}
	var order := range(bed.tiles.size())
	var middle: Vector2 = Vector2(cover._eye) / bed.size - Vector2.ONE * 0.5
	order.sort_custom(
		func(a: int, b: int) -> bool: return (
			middle.distance_squared_to(bed.tiles[a]) < middle.distance_squared_to(bed.tiles[b])
		)
	)
	for n in order.size():
		var place: int = order[(n + skip) % order.size()]
		if bed.tiles[place] == _pose.NEVER:
			continue
		var corner := Vector2(bed.tiles[place]) * float(bed.size)
		# La rangée posée d'avance, pas encore montrée.
		var gap: Vector2 = (corner - cover._eye).max(cover._eye - corner - Vector2.ONE * float(bed.size))
		if _cook != null and maxf(gap.x, gap.y) > grid.edge:
			continue
		var span: Vector2 = cover._span(corner, bed.size)
		if span.x > span.y:
			continue
		var most: float = (
			cover._reeds_most(corner, bed.size) if bed.of == "reeds" else cover._share_most(corner, bed.size)
		)
		var rank := clampi(ceili((most + 0.02) * 4.0) - 1, 0, bed.lists.size() - 1)
		# En jeu, une tuile où rien ne pousse n'a jamais été triée.
		if _cook != null and grid.ranks[place] == _pose.BARE:
			continue
		some.tiles.append(place)
		some.corners.append(corner + home)
		some.ranks.append(rank)
		some.trees.append(cover.sorted._trees_of(grid, bed.tiles[place]))
		for quarter in 4:
			var cell := place * 4 + quarter
			if _cook != null:
				some.drawn[cell] = grid.rungs[cell] * _pose.RUNG if grid.nodes[cell].visible else 0
			var list: Dictionary = bed.lists[rank][quarter]
			var full: PackedFloat32Array = bed.lists[-1][quarter].rows
			var at := 0
			for m in list.picks.size():
				while full[at * 16 + 3] != list.rows[m * 16 + 3] or full[at * 16 + 11] != list.rows[m * 16 + 11]:
					at += 1
				if list.picks[m] < family.shown[rank]:
					some.points.append(
						[
							corner + home + Vector2(full[at * 16 + 3], full[at * 16 + 11]),
							list.rows.slice(m * 16 + 12, m * 16 + 16)
						]
					)
					some.names.append(Vector2i(cell, at))
				at += 1
		if some.points.size() >= enough:
			break
	return some


## `texts` : une ou deux écritures du shader ; `counts` : les comptes rendus par quart, s'ils sont à vérifier. Le
## témoin est pris d'abord sur l'atlas tel qu'il est à l'appel.
func judge(
	cook: RefCounted, title: String, some: Dictionary, texts: Dictionary, sums: Dictionary, counts: Dictionary, loud := true
) -> bool:
	var bed: Dictionary = some.bed
	var family: Dictionary = cook.families[some.index]
	var name := "%s, %s" % [title, bed.name]
	if some.points.is_empty():
		print("  FAUX %s : aucune touffe a regarder" % name)
		return false
	var atlas := (await ask(func() -> void:
		# Rendue entre-temps par l'échange d'une grille : rien à lire.
		if family.has("rid"):
			_bytes = RenderingServer.get_rendering_device().texture_get_data(family.rid, 0)
		_done = true
	)).to_float32_array()
	# La grille a été rendue avant la lecture : en jeu, on regardera la suivante ; au banc, c'est une faute.
	if atlas.is_empty():
		sums["rendues"] = sums.get("rendues", 0) + 1
		if loud:
			print("  FAUX %s : l'atlas n'est plus là" % name)
		return not loud
	var kept := {}
	for text: String in texts:
		kept[text] = await shown(
			bed.material, probed(texts[text], ""), some.points.size(), some.points
		)
		if kept[text].is_empty():
			print("  FAUX %s : rien de dessine (%s)" % [name, text])
			return false
	var listed := {}
	var wrong := 0
	var total := 0
	var cells: Array[int] = []
	for place: int in some.tiles:
		for quarter in 4:
			cells.append(place * 4 + quarter)
	for cell in cells:
		var from: int = (cell / family.columns) * family.columns * family.cap + (cell % family.columns) * family.cap
		var count := 0
		var before := -1.0
		var classes := PackedInt32Array()
		classes.resize(8)
		var ended := false
		for i in family.cap:
			var found := atlas[from + i]
			if found < 0.0:
				ended = true
				continue
			# Rangée, sans trou ni doublon.
			wrong += int(ended or found <= before)
			before = found
			var origin: int = family.orders[cell % 4][int(found)]
			listed[Vector2i(cell, origin)] = count
			count += 1
			var draw: float = bed.lists[-1][cell % 4].rows[origin * 16 + 13]
			for k in range(clampi(ceili(draw * 8.0), 1, 8) - 1, 8):
				classes[k] += 1
		total += count
		if not counts.is_empty():
			var told_counts: PackedInt32Array = counts.get(Vector2i(some.index, cell / 4), PackedInt32Array())
			wrong += int(told_counts.slice(cell % 4 * 8, cell % 4 * 8 + 8) != classes)
	var lost := 0
	var grown := 0
	for text: String in texts:
		var own := 0
		for i in some.names.size():
			if some.points[i][1][0] <= kept[text][i * 4]:
				own += 1
				lost += int(not listed.has(some.names[i]))
				# Listée, mais au-delà de ce que son nœud dessine, alors que le shader la montrerait.
				if not some.drawn.is_empty() and listed.has(some.names[i]):
					var away: float = some.eye.distance_to(some.points[i][0]) * (0.88 + 0.24 * some.points[i][1][1])
					if away > some.reach.x and away < some.reach.w:
						lost += int(listed[some.names[i]] >= some.drawn[some.names[i].x])
		grown = maxi(grown, own)
	var told := ""
	if texts.size() == 2:
		var fate := 0
		var dry := 0
		var clump := 0
		for i in some.names.size():
			var draw: float = some.points[i][1][0]
			var a: bool = draw <= kept.jeu[i * 4]
			var b: bool = draw <= kept.autre[i * 4]
			fate += int(a != b)
			if a and b:
				var parched := absf(kept.jeu[i * 4 + 1] - kept.autre[i * 4 + 1]) > 0.004
				var tinted := absf(kept.jeu[i * 4 + 2] - kept.autre[i * 4 + 2]) > 0.004
				dry += int(parched)
				clump += int(tinted)
				if parched or tinted or a != b:
					var at: Vector2 = some.points[i][0]
					print("STRAY;%s;%.4f;%.4f;%.5f;%.5f;%.5f;%.5f" % [name, at.x, at.y, kept.jeu[i * 4 + 1], kept.autre[i * 4 + 1], kept.jeu[i * 4 + 2], kept.autre[i * 4 + 2]])
		told = " ; entre les deux textes : %d au sort different, %d a la secheresse, %d a la teinte" % [fate, dry, clump]
		for entry: Array in [["sort", fate], ["secheresse", dry], ["teinte", clump]]:
			sums[entry[0]] = sums.get(entry[0], 0) + entry[1]
	for entry: Array in [["touffes", some.points.size()], ["poussent", grown], ["listees", total], ["oubliees", lost]]:
		sums[entry[0]] = sums.get(entry[0], 0) + entry[1]
	var good: bool = lost == 0 and wrong == 0
	if not loud and good:
		return true
	if not loud:
		push_error("GRASS-COOK: %s, %d tufts missing, %d cells wrong" % [name, lost, wrong])
	print(
		"  %s %s : %d touffes, %d poussent, %d dans la liste (%+.1f %%), %d OUBLIEES, %d cases fausses%s"
		% [
			"ok  " if good else "FAUX", name, some.points.size(), grown, total,
			100.0 * (total - grown) / maxi(grown, 1), lost, wrong, told
		]
	)
	return good


## L'adresse que le shader relit, sur un atlas dont chaque case porte son propre numéro : tous les quarts de la grille
## d'une famille, plusieurs recentrages, un joueur de part et d'autre de zéro sur chaque axe, et les mêmes quarts un pas
## d'origine plus loin (l'image d'un recentrage, `open_fold`). `code` : le shader trié. La place attendue est celle du
## noyau : rang de la tuile du monde, modulo le côté.
func address(bed: Dictionary, family: Dictionary, code: String) -> bool:
	var side: int = roundi(sqrt(family.cells / 4.0))
	var size: float = bed.size
	var rows := ceili(float(family.cells) / family.columns)
	var numbers := PackedFloat32Array()
	for y in rows:
		for x in family.columns:
			for n in family.cap:
				numbers.append((y * family.columns + x) * family.cap + n)
	var image := Image.create_from_data(family.cap * family.columns, rows, false, Image.FORMAT_RF, numbers.to_byte_array())
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = code
	material.set_shader_parameter("cook_atlas", ImageTexture.create_from_image(image))
	material.set_shader_parameter("cook_grid", Vector3i(family.cap, family.columns, side))
	material.set_shader_parameter("cook_part", size / 2.0)
	var seen := 0
	var wrong := 0
	var below := 0
	for anchor: Vector2i in [Vector2i.ZERO, Vector2i(29, 14), Vector2i(-3, 7), Vector2i(1, -15)]:
		var home := Vector3(-anchor.x, 0.0, -anchor.y) * 1536.0
		material.set_shader_parameter("cook_shift", _pose.grid_shift(home, size, side))
		for eye: Vector2 in [Vector2.ZERO, Vector2(700.0, 744.0), Vector2(-700.0, -504.0), Vector2(3.0, -760.0), Vector2(-760.0, 5.0)]:
			material.set_shader_parameter("open_eye", eye)
			var points := []
			var wanted := PackedFloat32Array()
			var middle := Vector2i(((eye - Vector2(home.x, home.z)) / size).floor())
			for j in range(-(side / 2), side / 2 + 1):
				for i in range(-(side / 2), side / 2 + 1):
					var tile := middle + Vector2i(i, j)
					for quarter in 4:
						var cell := (posmod(tile.y, side) * side + posmod(tile.x, side)) * 4 + quarter
						var at := Vector2(tile) * size + Vector2(home.x, home.z) + Vector2(quarter % 2, quarter / 2) * size * 0.5
						var n := (cell * 7) % int(family.cap)
						# Une place sur trois, telle que l'image d'avant un recentrage la donne.
						if cell % 3 == 1:
							at += Vector2(1536.0 * (1 - cell % 2 * 2), 1536.0 * (quarter / 2))
						points.append([at, [n, 0.0, 0.0, 0.0]])
						wanted.append(cell * family.cap + n)
						below += int(at.x < 0.0 or at.y < 0.0)
			var read := await shown(material, addressed(code), points.size(), points)
			seen += points.size()
			if read.is_empty():
				print("  FAUX adresse %s : rien de dessine" % bed.name)
				return false
			for i in wanted.size():
				wrong += int(read[i * 4] != wanted[i])
	print(
		"  %s adresse %s : %d places relues, dont %d negatives, %d FAUSSES"
		% ["ok  " if wrong == 0 else "FAUX", bed.name, seen, below, wrong]
	)
	return wrong == 0


## En jeu : ce que le shader relit à la place de chaque nœud montré, contre ce que le noyau a écrit pour sa tuile.
func reread(some: Dictionary) -> void:
	var bed: Dictionary = some.bed
	var nodes: Array = some.grid.nodes
	# Remplacée depuis qu'on l'a regardée.
	if nodes.is_empty():
		return
	var family: Dictionary = _cook.families[some.index]
	var points := []
	var from := PackedInt32Array()
	for place: int in some.tiles:
		for quarter in 4:
			var cell := place * 4 + quarter
			if nodes[cell] == null or not nodes[cell].visible:
				continue
			var at: Vector3 = nodes[cell].global_position
			for n: int in [0, 1, 5, 21]:
				points.append([Vector2(at.x, at.z), [n, 0.0, 0.0, 0.0]])
				from.append(
					(cell / int(family.columns)) * family.columns * family.cap + cell % int(family.columns) * family.cap + n
				)
	if points.is_empty():
		return
	var look := func() -> void:
		# Rendue entre-temps par l'échange d'une grille : rien à lire.
		if family.has("rid"):
			_bytes = RenderingServer.get_rendering_device().texture_get_data(family.rid, 0)
		_done = true
	var atlas := (await ask(look)).to_float32_array()
	var read := await shown(bed.material, addressed(_cover.GRASS.code), points.size(), points)
	var after := (await ask(look)).to_float32_array()
	if read.is_empty() or atlas.is_empty() or after.size() != atlas.size():
		return
	var wrong := 0
	for i in from.size():
		# Une case recuite entre les deux lectures ne dit rien.
		wrong += int(read[i * 4] != atlas[from[i]] and atlas[from[i]] == after[from[i]])
	_seen["relues"] = _seen.get("relues", 0) + from.size()
	_seen["fausses"] = _seen.get("fausses", 0) + wrong
	if wrong > 0:
		push_error("GRASS-COOK: jeu, %s, %d places of %d read elsewhere than cooked" % [bed.name, wrong, from.size()])


func ask(job: Callable) -> PackedByteArray:
	_done = false
	_bytes = PackedByteArray()
	RenderingServer.call_on_render_thread(job)
	while not _done:
		await get_tree().process_frame
	return _bytes


# --- Le vrai `vertex()`, entier, qui écrit ce qu'il a trouvé au lieu de dessiner un brin ---


## Le début de `vertex()` tel quel, jusqu'à `cook_tuft` compris, qui écrit le numéro relu. Le rang dans la liste vient du
## premier tirage de l'instance : c'est la seule chose changée.
func addressed(code: String) -> String:
	var place: Vector2i = OpenShader.new()._find(code, "vertex")
	var body := code.substr(place.x, place.y - place.x)
	var call := "bool cook_none = !cook_tuft(INSTANCE_ID, o, turn, rnd);\n"
	var end := body.find(call)
	if end < 0 or not code.contains("	if (rank < 0) {\n") or not code.contains("uniform ivec3 cook_grid;\n"):
		push_error("GRASS-COOK: the shader no longer reads its list the way the check expects")
		return code
	body = body.left(end) + call.replace("INSTANCE_ID", "int(INSTANCE_CUSTOM.x)") + "#endif\n"
	body = body.replace("void vertex() {", "void vertex() {\n\tvec2 probe_uv = UV;\n\tprobe = vec4(-9.0);")
	body += (
		"\tprobe.x = rnd.x;\n\tprobe.w = float(INSTANCE_ID);\n"
		+ "\tvec2 probe_px = vec2(float((INSTANCE_ID %% %d) * 4), float(INSTANCE_ID / %d));\n" % [ROW / 4, ROW / 4]
		+ "\tprobe_px += probe_uv * vec2(4.0, 1.0);\n"
		+ "\tPOSITION = vec4(probe_px / vec2(%d.0, PROBE_ROWS) * 2.0 - 1.0, 0.5, 1.0);\n}\n" % ROW
	)
	code = code.left(place.x) + body + code.substr(place.y)
	code = code.replace("uniform ivec3 cook_grid;\n", "uniform ivec3 cook_grid;\nvarying flat vec4 probe;\n")
	# Le numéro sort par le premier tirage : une fonction ne peut pas écrire dans un `varying`.
	for line: String in ["	if (rank < 0) {\n", "	rnd = texelFetch(cook_tufts, ivec2(rank * 2 + 1, quarter), 0);\n"]:
		code = code.replace(line, line + "	rnd.x = float(rank);\n")
	return _painted(code)


## `probe` : couverture, sécheresse, teinte de touffe ; -1 pour ce qu'une touffe effacée ne calcule pas.
func probed(code: String, corner: String) -> String:
	var maker := OpenShader.new()
	var place: Vector2i = maker._find(code, "vertex")
	var body := code.substr(place.x, place.y - place.x)
	body = body.replace("void vertex() {", "void vertex() {\n\tprobe = vec4(0.0, -1.0, -1.0, 0.0);")
	if body.contains("open_tuft("):
		body = body.insert(body.rfind("}"), "\tprobe.xyz = vec3(tuft.cover, rnd.x > tuft.cover ? vec2(-1.0) : vec2(tuft.dry, tuft.clump));\n")
	else:
		body = RegEx.create_from_string("(float clump = [^;]+;)").sub(body, "$1\n\t\tprobe.yz = vec2(dry, clump);")
		body = body.insert(body.rfind("}"), "\tprobe.x = cover;\n")
	body = body.insert(
		body.rfind("}"),
		(
			corner
			+ "\tprobe.w = float(INSTANCE_ID);\n"
			+ "\tvec2 probe_px = vec2(float((INSTANCE_ID %% %d) * 4), float(INSTANCE_ID / %d));\n" % [ROW / 4, ROW / 4]
			+ "\tprobe_px += probe_uv * vec2(4.0, 1.0);\n"
			+ "\tPOSITION = vec4(probe_px / vec2(%d.0, PROBE_ROWS) * 2.0 - 1.0, 0.5, 1.0);\n" % ROW
		)
	)
	body = body.replace("void vertex() {", "void vertex() {\n\tvec2 probe_uv = UV;")
	# Trente-deux `varying` au plus, et le shader les a déjà : la neige, que seul le pixel lit, redevient locale.
	body = body.replace("void vertex() {", "void vertex() {\n\tfloat snowy = 0.0;\n\tfloat rise = 0.0;")
	code = code.left(place.x) + "varying flat vec4 probe;\n" + body + code.substr(place.y)
	return _painted(code)


## Le pixel écrit `probe`, une valeur par pixel.
func _painted(code: String) -> String:
	# Trente-deux `varying` au plus, et le shader les a déjà.
	for unused in ["snowy", "rise"]:
		code = code.replace("varying float %s;" % unused, "")
	var place: Vector2i = OpenShader.new()._find(code, "fragment")
	code = (
		code.left(place.x)
		+ "void fragment() {\n\tuint bits = floatBitsToUint(probe[int(FRAGCOORD.x) % 4]);\n"
		+ "\tALBEDO = vec3(float(bits >> 21u), float((bits >> 10u) & 2047u), float(bits & 1023u)) / 2048.0;\n"
		+ "}\n"
		+ code.substr(place.y)
	)
	return code.replace("render_mode ", "render_mode unshaded, ")


## `points` : [place, tirages] ; vide pour les coins, qui ne tiennent qu'à leur numéro. Quatre valeurs par touffe,
## une seule par coin.
func shown(from: ShaderMaterial, code: String, count: int, points: Array) -> PackedFloat32Array:
	var rows := ceili(count * 4.0 / ROW)
	var tufts := not points.is_empty()
	var shader := Shader.new()
	shader.code = code.replace("PROBE_ROWS", "%d.0" % rows)
	var material := ShaderMaterial.new()
	material.shader = shader
	for uniform: Dictionary in shader.get_shader_uniform_list():
		material.set_shader_parameter(uniform.name, from.get_shader_parameter(uniform.name))
	# Toutes les touffes sont dans l'anneau : seule la couverture en écarte.
	material.set_shader_parameter("reach", Vector4(-1.0, 0.0, 1e6, 2e6))
	material.set_shader_parameter("focus", Vector3(1e5, 0.0, 0.0))
	material.set_shader_parameter("clear", 0.3)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = tufts
	multimesh.mesh = QuadMesh.new()
	multimesh.instance_count = count
	if tufts:
		var data := PackedFloat32Array()
		for point: Array in points:
			data.append_array([1.0, 0.0, 0.0, point[0].x, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, point[0].y])
			data.append_array(point[1])
		multimesh.buffer = data
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.material_override = material
	node.custom_aabb = AABB(-Vector3.ONE * 1e5, Vector3.ONE * 2e5)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var view := SubViewport.new()
	view.own_world_3d = true
	view.size = Vector2i(ROW, rows)
	view.use_hdr_2d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var lens := Camera3D.new()
	lens.environment = Environment.new()
	lens.environment.background_mode = Environment.BG_COLOR
	lens.environment.background_color = Color.BLACK
	view.add_child(node)
	view.add_child(lens)
	add_child(view)
	lens.make_current()
	var out := PackedFloat32Array()
	# Le programme peut n'être prêt qu'après quelques images.
	for i in 300:
		await RenderingServer.frame_post_draw
		if i > 4:
			out = _decode(view.get_texture().get_image(), count, rows, tufts)
			if not out.is_empty():
				break
	view.queue_free()
	return out


## Vide tant que rien n'est dessiné. L'image rend le bas en premier ou non selon le chemin : le numéro le dit.
func _decode(image: Image, count: int, rows: int, whole: bool) -> PackedFloat32Array:
	image.convert(Image.FORMAT_RGBAF)
	var raw := image.get_data().to_float32_array()
	var bits := PackedByteArray()
	var write := func(at: int, p: int) -> void: bits.encode_u32(
		at,
		(
			(roundi(raw[p] * 2048.0) << 21)
			| (roundi(raw[p + 1] * 2048.0) << 10)
			| roundi(raw[p + 2] * 2048.0)
		)
	)
	# Le numéro de la deuxième touffe : quatrième valeur, huitième pixel de la première ligne.
	bits.resize(8)
	write.call(0, 7 * 4)
	write.call(4, ((rows - 1) * ROW + 7) * 4)
	var flipped := bits.decode_float(0) != 1.0
	if flipped and bits.decode_float(4) != 1.0:
		return PackedFloat32Array()
	var step := 1 if whole else 4
	bits.resize(count * 16 / step)
	for i in range(0, count * 4, step):
		var row := i / ROW
		write.call(i / step * 4, ((rows - 1 - row if flipped else row) * ROW + i % ROW) * 4)
	return bits.to_float32_array()
